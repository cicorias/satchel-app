import CryptoKit
import Foundation

/// The messages the Safari Web Extension sends to its native handler (spec §9.2.3, ADR-0007), apart from the
/// extension target so they can be unit-tested. `SafariWebExtensionHandler` passes each message's JSON object in and
/// returns the reply's.
///
/// | `type` | Request | Reply |
/// |---|---|---|
/// | `ping` | — | `pong` (warms the process up before a save) |
/// | `save` | `item`, `body` (pages), `existingPage`: `ask` (default), `replace`, or `keep` | the saved `item` and `synced`, or `confirm: "replace"` |
/// | `tags` | `prefix`, `limit` | `tags`, most used first |
/// | `suggest` | `url`, `title`, `description`, `siteName` | `suggestions` for this page (`tag`, `isNew`), best first |
/// | `status` | `url` | `saved`, and the saved item's `kind` |
/// | `library` | `revision`, if the page has one | all `items`, newest first, `unsent` states by ID, and their `revision` |
/// | `search` | `query` | the matching items' `ids`, best first |
/// | `body` | `id` | the page's Markdown as `body`, if it's on this device |
/// | `edit` | `id`, `edit` (`ItemEdit`) | the edited `item` and `synced` |
/// | `delete` | `id` | `synced` |
///
/// The last five are for the library page (spec §9.1.1). `library` leaves out `page.images`, and leaves out everything
/// but the `revision` when the page already has that one.
///
/// Every reply has `ok`; a failed one has `error` (for the user) and `code`.
public struct ExtensionMessageHandler: Sendable {
    public static let maxBodyBytes = ItemSaver.maxBodyBytes

    public let saver: ItemSaver
    private let libraryOpened: @Sendable () -> Void

    /// `libraryOpened` runs when a library page opens: on the Mac it starts the app, which syncs (ADR-0022).
    public init(saver: ItemSaver, libraryOpened: @escaping @Sendable () -> Void = {}) {
        self.saver = saver
        self.libraryOpened = libraryOpened
    }

    public typealias ExistingPage = ItemSaver.ExistingPage

    public struct Request: Codable, Sendable {
        public var type: String
        public var id: String?
        public var query: String?
        public var revision: String?
        public var edit: ItemEdit?
        public var item: Item?
        public var body: String?
        public var existingPage: ExistingPage?
        public var prefix: String?
        public var limit: Int?
        public var url: String?
        public var title: String?
        public var description: String?
        public var siteName: String?
    }

    public struct Reply: Codable, Sendable, Equatable {
        public enum Code: String, Codable, Sendable {
            /// The message is malformed or the item is inconsistent.
            case invalid
            case tooLarge = "too-large"
            /// The local store couldn't be written.
            case failed
            case unknownType = "unknown-type"
            /// No saved item has this ID.
            case notFound = "not-found"
        }

        public var ok: Bool
        public var pong: Bool?
        public var item: Item?
        /// The save reached CloudKit; `false` means it waits in the outbox for the app (`syncError` says why).
        public var synced: Bool?
        public var syncError: String?
        public var confirm: String?
        public var tags: [String]?
        public var suggestions: [TagSuggestion]?
        public var saved: Bool?
        public var kind: ItemKind?
        public var items: [Item]?
        public var unsent: [String: OutboxState]?
        public var revision: String?
        public var ids: [String]?
        public var body: String?
        public var error: String?
        public var code: Code?

        static func failure(_ code: Code, _ error: String) -> Reply {
            Reply(ok: false, error: error, code: code)
        }
    }

    /// The reply to a message given as a JSON object (`[String: Any]` from Safari).
    public func reply(toJSONObject message: Any?) async -> [String: Any] {
        await reply(toJSON: Self.json(message))
    }

    /// A message as JSON data, or `nil` if it isn't a JSON object. Lets a caller hand the message to a task as a
    /// `Sendable` value.
    public static func json(_ message: Any?) -> Data? {
        guard let message, JSONSerialization.isValidJSONObject(message) else { return nil }
        return try? JSONSerialization.data(withJSONObject: message)
    }

    /// The reply, as a JSON object, to a message given as JSON data.
    public func reply(toJSON message: Data?) async -> [String: Any] {
        let reply: Reply
        if let message, let request = try? JSONDecoder().decode(Request.self, from: message) {
            reply = await self.reply(to: request)
        } else {
            reply = .failure(.invalid, "The message isn't valid.")
        }
        guard let data = try? JSONEncoder().encode(reply),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return ["ok": false, "error": "The reply couldn't be encoded.", "code": "failed"] }
        return object
    }

    public func reply(to request: Request) async -> Reply {
        switch request.type {
        case "ping":
            return Reply(ok: true, pong: true)
        case "save":
            return await save(request)
        case "tags":
            do {
                let tags = try await saver.store.tags(prefix: request.prefix, limit: min(request.limit ?? 20, 100))
                return Reply(ok: true, tags: tags)
            } catch {
                return .failure(.failed, "Tags couldn't be read: \(error)")
            }
        case "suggest":
            return await suggest(request)
        case "status":
            return await status(request.url)
        case "library", "search", "body", "edit", "delete":
            do {
                return try await library(request)
            } catch {
                return .failure(.failed, "Satchel's library couldn't be used: \(error)")
            }
        default:
            return .failure(.unknownType, "Unknown message type “\(request.type)”.")
        }
    }

    private func save(_ request: Request) async -> Reply {
        guard let item = request.item else { return .failure(.invalid, "The save has no item.") }
        do {
            switch try await saver.saveCapture(item, body: request.body, existingPage: request.existingPage ?? .ask) {
            case .confirmReplace:
                return Reply(ok: false, confirm: "replace")
            case .saved(let outcome):
                return Self.reply(outcome.cloud, item: outcome.item)
            }
        } catch let problem as ItemSaver.CaptureProblem {
            switch problem {
            case .invalid: return .failure(.invalid, problem.description)
            case .tooLarge: return .failure(.tooLarge, problem.description)
            }
        } catch {
            return .failure(.failed, "Couldn't save: \(error)")
        }
    }

    /// The library page's messages.
    private func library(_ request: Request) async throws -> Reply {
        switch request.type {
        case "library":
            if request.revision == nil { libraryOpened() }
            var items = try await saver.store.items(filter: ItemFilter(order: .recentlyCreated))
            // The page doesn't use the image lists, which can outweigh everything else.
            for index in items.indices { items[index].page?.images = [] }
            let unsent = try await saver.store.unsentStates()
            let revision = try Self.revision(of: items, unsent)
            if revision == request.revision { return Reply(ok: true, revision: revision) }
            return Reply(ok: true, items: items, unsent: unsent, revision: revision)
        case "search":
            let found = try await saver.store.items(matching: request.query, filter: ItemFilter(order: .relevance))
            return Reply(ok: true, ids: found.map(\.id))
        default:
            break
        }
        guard let id = request.id else { return .failure(.invalid, "The \(request.type) request has no ID.") }
        switch request.type {
        case "body":
            return Reply(ok: true, body: try await saver.store.body(for: id))
        case "edit":
            guard let edit = request.edit else { return .failure(.invalid, "The edit request has no edit.") }
            if let title = edit.title, title.allSatisfy(\.isWhitespace) {
                return .failure(.invalid, "A title can't be blank.")
            }
            guard let outcome = try await saver.edit(id: id, edit) else {
                return .failure(.notFound, "This save was deleted.")
            }
            var item = outcome.item
            item.page?.images = []
            return Self.reply(outcome.cloud, item: item)
        default:
            return Self.reply(try await saver.delete(id: id))
        }
    }

    /// A digest of what the library page shows, so a page that looks for changes only gets the library if there are any.
    private static func revision(of items: [Item], _ unsent: [String: OutboxState]) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var hash = SHA256()
        hash.update(data: try encoder.encode(items))
        hash.update(data: try encoder.encode(unsent))
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Whether a change reached CloudKit, with the item it made.
    private static func reply(_ cloud: ItemSaver.CloudOutcome, item: Item? = nil) -> Reply {
        switch cloud {
        case .saved: Reply(ok: true, item: item, synced: true)
        case .queued(let failure): Reply(ok: true, item: item, synced: false, syncError: failure.description)
        }
    }

    private func suggest(_ request: Request) async -> Reply {
        guard let url = request.url else { return .failure(.invalid, "The suggest request has no URL.") }
        let content = TagContent(
            url: url, title: request.title ?? "", description: request.description, siteName: request.siteName)
        do {
            return Reply(ok: true, suggestions: try await saver.tagSuggestions(for: content))
        } catch SatchelModelError.unsupportedURL(_) {
            return Reply(ok: true, suggestions: [])
        } catch {
            return .failure(.failed, "Tags couldn't be suggested: \(error)")
        }
    }

    private func status(_ url: String?) async -> Reply {
        guard let url else { return .failure(.invalid, "The status request has no URL.") }
        do {
            let id = try saver.model.itemID(forNormalizedURL: try saver.model.normalizedURL(pageURL: url))
            let item = try await saver.store.item(id: id)
            return Reply(ok: true, saved: item != nil, kind: item?.kind)
        } catch SatchelModelError.unsupportedURL(_) {
            return Reply(ok: true, saved: false)
        } catch {
            return .failure(.failed, "Status couldn't be read: \(error)")
        }
    }
}
