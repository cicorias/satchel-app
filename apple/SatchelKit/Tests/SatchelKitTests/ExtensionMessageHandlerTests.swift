import CloudKit
import Foundation
import Synchronization
import Testing

@testable import SatchelKit

@Suite struct ExtensionMessageHandlerTests {
    typealias Reply = ExtensionMessageHandler.Reply

    let fixture: ItemSaverTests.Fixture
    let handler: ExtensionMessageHandler

    init() throws {
        fixture = try ItemSaverTests.Fixture()
        handler = ExtensionMessageHandler(saver: fixture.saver)
    }

    /// What `itemFromCapture` builds for `url`.
    func item(
        _ url: String, kind: ItemKind = .link, title: String = "Kayaking", tags: [String] = [],
        updatedAt: String = "2026-10-22T12:00:00.000Z"
    ) throws -> Item {
        let model = SatchelModelTests.model
        let normalized = try model.normalizedURL(pageURL: url)
        var item = Item(
            id: try model.itemID(forNormalizedURL: normalized), kind: kind, url: url, canonicalURL: url,
            normalizedURL: normalized, title: title, tags: tags, createdAt: updatedAt, updatedAt: updatedAt,
            metadataStatus: .complete, source: ItemSource(client: .safariIOS, version: "2026.10.0"))
        if kind == .page {
            item.capturedAt = updatedAt
            item.page = PageInfo(wordCount: 120, readingMinutes: 1, engine: "defuddle@0.19.4 + turndown@7.2.4")
        }
        return item
    }

    func save(_ item: Item, body: String? = nil, existingPage: ExtensionMessageHandler.ExistingPage? = nil) async
        -> Reply
    {
        await handler.reply(
            to: .init(type: "save", item: item, body: body, existingPage: existingPage))
    }

    @Test func answersPing() async throws {
        let reply = await handler.reply(toJSONObject: ["type": "ping"])
        #expect(reply["ok"] as? Bool == true)
        #expect(reply["pong"] as? Bool == true)
    }

    @Test func savesALinkFromJSON() async throws {
        let link = try item("https://www.example.com/kayak?utm_source=feed", tags: ["rivers"])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(link))
        let reply = await handler.reply(toJSONObject: ["type": "save", "item": json])

        #expect(reply["ok"] as? Bool == true)
        #expect(reply["synced"] as? Bool == true)
        #expect((reply["item"] as? [String: Any])?["id"] as? String == link.id)
        #expect(try await fixture.saver.store.item(id: link.id) == link)
        #expect(try await fixture.saver.store.outboxState(for: link.id) == .sent)
    }

    @Test func savesAPageWithItsBody() async throws {
        let page = try item("https://example.com/kayak", kind: .page)
        let reply = await save(page, body: "# Kayaking\n\nBody\n")
        #expect(reply.ok)
        #expect(try await fixture.saver.store.body(for: page.id) == "# Kayaking\n\nBody\n")
        let record = try #require(fixture.database.state.withLock { $0.records.values.first })
        #expect(record["body"] as? String == "# Kayaking\n\nBody\n")
    }

    @Test func aLinkUpgradesToAPageWithoutAsking() async throws {
        _ = await save(try item("https://example.com/kayak"))
        let reply = await save(
            try item("https://example.com/kayak", kind: .page, updatedAt: "2026-10-22T13:00:00.000Z"), body: "# K\n")
        #expect(reply.ok)
        #expect(reply.item?.kind == .page)
    }

    @Test func asksBeforeReplacingASavedPage() async throws {
        let first = try item("https://example.com/kayak", kind: .page, tags: ["old"])
        _ = await save(first, body: "# Old\n")
        let second = try item(
            "https://example.com/kayak", kind: .page, tags: ["new"], updatedAt: "2026-10-22T13:00:00.000Z")

        #expect(await save(second, body: "# New\n") == Reply(ok: false, confirm: "replace"))
        #expect(try await fixture.saver.store.body(for: first.id) == "# Old\n")

        let kept = await save(second, body: "# New\n", existingPage: .keep)
        #expect(kept.ok)
        #expect(try await fixture.saver.store.body(for: first.id) == "# Old\n")
        #expect(kept.item?.tags == ["old", "new"])
        #expect(kept.item?.capturedAt == first.capturedAt)

        let replaced = await save(second, body: "# New\n", existingPage: .replace)
        #expect(replaced.ok)
        #expect(try await fixture.saver.store.body(for: first.id) == "# New\n")
    }

    @Test func rejectsAPageOver10MB() async throws {
        let body = String(repeating: "a", count: ExtensionMessageHandler.maxBodyBytes + 1)
        let reply = await save(try item("https://example.com/huge", kind: .page), body: body)
        #expect(reply.code == .tooLarge)
        #expect(reply.error?.contains("Save it as a link") == true)
        #expect(try await fixture.saver.store.items().isEmpty)
    }

    @Test func rejectsInconsistentItems() async throws {
        var wrongID = try item("https://example.com/a")
        wrongID.id = "u_00000000000000000000000000000000"
        #expect(await save(wrongID).code == .invalid)
        #expect(await save(try item("https://example.com/a", kind: .page)).code == .invalid)
        #expect(await save(try item("https://example.com/a"), body: "# A\n").code == .invalid)
        #expect(await handler.reply(toJSONObject: ["type": "save", "item": ["id": 1]])["code"] as? String == "invalid")
        #expect(await handler.reply(toJSONObject: "nonsense")["code"] as? String == "invalid")
        #expect(try await fixture.saver.store.items().isEmpty)
    }

    @Test func reportsAQueuedSave() async throws {
        let fixture = try ItemSaverTests.Fixture(recordErrors: [CKError(.networkUnavailable)])
        let handler = ExtensionMessageHandler(saver: fixture.saver)
        let reply = await handler.reply(to: .init(type: "save", item: try item("https://example.com/a")))
        #expect(reply.ok)
        #expect(reply.synced == false)
        #expect(reply.syncError == "network unavailable")
    }

    @Test func listsTagsAndStatus() async throws {
        _ = await save(try item("https://example.com/a", tags: ["swift", "ios"]))
        _ = await save(try item("https://example.com/b", tags: ["swift"]))

        #expect(await handler.reply(to: .init(type: "tags")).tags == ["swift", "ios"])
        #expect(await handler.reply(to: .init(type: "tags", prefix: "I")).tags == ["ios"])
        let saved = await handler.reply(to: .init(type: "status", url: "https://www.example.com/a?utm_source=x"))
        #expect(saved == Reply(ok: true, saved: true, kind: .link))
        #expect(await handler.reply(to: .init(type: "status", url: "https://example.com/c")).saved == false)
        #expect(await handler.reply(to: .init(type: "status", url: "about:blank")).saved == false)
    }

    // MARK: The library page

    func serverRecord(_ item: Item) throws -> CKRecord {
        try #require(fixture.database.state.withLock { $0.records.values.first { $0.recordID.recordName == item.id } })
    }

    @Test func listsTheLibraryNewestFirst() async throws {
        var page = try item("https://example.com/a", kind: .page, updatedAt: "2026-10-22T12:00:00.000Z")
        page.page?.images = [ImageRef(originalURL: "https://example.com/a.png")]
        let link = try item("https://example.com/b", updatedAt: "2026-10-23T12:00:00.000Z")
        _ = await save(page, body: "# A\n\nTokens\n")
        _ = await save(link)

        let reply = await handler.reply(to: .init(type: "library"))
        #expect(reply.ok)
        #expect(reply.items?.map(\.id) == [link.id, page.id])
        #expect(reply.items?.last?.page?.images == [])
        #expect(reply.unsent == [:])
        #expect(await handler.reply(to: .init(type: "search", query: "tokens")).ids == [page.id])
        #expect(await handler.reply(to: .init(type: "body", id: page.id)).body == "# A\n\nTokens\n")
        #expect(await handler.reply(to: .init(type: "body", id: link.id)) == Reply(ok: true))
    }

    @Test func sendsTheLibraryAgainOnlyWhenItChanged() async throws {
        let link = try item("https://example.com/a")
        _ = await save(link)
        let revision = try #require(await handler.reply(to: .init(type: "library")).revision)
        let same = await handler.reply(to: .init(type: "library", revision: revision))
        #expect(same == Reply(ok: true, revision: revision))
        _ = await handler.reply(to: .init(type: "edit", id: link.id, edit: .init(note: "Read")))
        let changed = await handler.reply(to: .init(type: "library", revision: revision))
        #expect(changed.items?.first?.note == "Read")
        #expect(changed.revision != revision)
    }

    /// Looking for changes, as an open page does every few seconds, isn't opening the library.
    @Test func reportsALibraryPageOpening() async throws {
        let opened = Mutex(0)
        let handler = ExtensionMessageHandler(saver: fixture.saver, libraryOpened: { opened.withLock { $0 += 1 } })
        let first = await handler.reply(to: .init(type: "library"))
        _ = await handler.reply(to: .init(type: "library", revision: first.revision))
        #expect(opened.withLock { $0 } == 1)
    }

    @Test func editsFromJSON() async throws {
        let page = try item("https://example.com/a", kind: .page, tags: ["swift", "ios"])
        _ = await save(page, body: "# A\n")
        let reply = await handler.reply(toJSONObject: [
            "type": "edit", "id": page.id,
            "edit": ["title": "New title", "note": "Read", "addTags": ["Sync"], "removeTags": ["swift", "ios"]],
        ])
        #expect(reply["ok"] as? Bool == true)
        #expect(reply["synced"] as? Bool == true)

        let stored = try #require(try await fixture.saver.store.item(id: page.id))
        #expect(stored.title == "New title")
        #expect(stored.note == "Read")
        #expect(stored.tags == ["sync"])
        #expect(stored.updatedAt > page.updatedAt)
        #expect(stored.createdAt == page.createdAt)
        #expect(try await fixture.saver.store.body(for: page.id) == "# A\n")
        #expect(try await fixture.saver.store.outboxState(for: page.id) == .sent)
        let record = try serverRecord(page)
        #expect(record["title"] as? String == "New title")
        #expect(record["tags"] as? [String] == ["sync"])
        #expect(record["body"] as? String == "# A\n")
        #expect(!fixture.database.state.withLock { $0.fetchedKeys }.contains("body"))
    }

    @Test func removingTheLastTagReachesTheServer() async throws {
        let link = try item("https://example.com/a", tags: ["swift"])
        _ = await save(link)
        #expect(await handler.reply(to: .init(type: "edit", id: link.id, edit: .init(removeTags: ["swift"]))).ok)
        #expect(try serverRecord(link)["tags"] as? [String] == nil)
    }

    /// This device hasn't fetched another device's changes yet.
    @Test func anEditKeepsWhatAnotherDeviceChanged() async throws {
        let link = try item("https://example.com/a", tags: ["swift"])
        _ = await save(link)
        let server = try serverRecord(link)
        server["tags"] = ["swift", "ios"] as [String]
        server["title"] = "Renamed on the iPhone"
        let reply = await handler.reply(to: .init(type: "edit", id: link.id, edit: .init(addTags: ["sync"])))
        #expect(reply.synced == true)
        #expect(try serverRecord(link)["tags"] as? [String] == ["swift", "ios", "sync"])
        #expect(try serverRecord(link)["title"] as? String == "Renamed on the iPhone")
    }

    @Test func anEditAfterAnUnsentSaveStaysQueued() async throws {
        let fixture = try ItemSaverTests.Fixture(recordErrors: [CKError(.networkUnavailable)])
        let handler = ExtensionMessageHandler(saver: fixture.saver)
        let link = try item("https://example.com/a")
        _ = await handler.reply(to: .init(type: "save", item: link))
        let reply = await handler.reply(to: .init(type: "edit", id: link.id, edit: .init(note: "Later")))
        #expect(reply.ok)
        #expect(reply.synced == false)
        #expect(fixture.database.state.withLock { $0.records.isEmpty })
        #expect(await handler.reply(to: .init(type: "library")).unsent == [link.id: .pending])
    }

    @Test func anEditRestoresAnItemDeletedElsewhere() async throws {
        let page = try item("https://example.com/a", kind: .page)
        _ = await save(page, body: "# A\n")
        fixture.database.state.withLock { $0.records.removeAll() }
        #expect(await handler.reply(to: .init(type: "edit", id: page.id, edit: .init(note: "Keep"))).synced == true)
        #expect(try serverRecord(page)["body"] as? String == "# A\n")
        #expect(try serverRecord(page)["note"] as? String == "Keep")
    }

    @Test func rejectsBadEdits() async throws {
        let link = try item("https://example.com/a")
        _ = await save(link)
        #expect(await handler.reply(to: .init(type: "edit", id: link.id, edit: .init(title: " "))).code == .invalid)
        #expect(await handler.reply(to: .init(type: "edit", id: link.id)).code == .invalid)
        #expect(await handler.reply(to: .init(type: "edit", edit: .init(note: "x"))).code == .invalid)
        #expect(await handler.reply(to: .init(type: "edit", id: "u_0", edit: .init(note: "x"))).code == .notFound)
        #expect(try await fixture.saver.store.item(id: link.id) == link)
    }

    @Test func deletes() async throws {
        let link = try item("https://example.com/a")
        _ = await save(link)
        #expect(await handler.reply(to: .init(type: "delete", id: link.id)) == Reply(ok: true, synced: true))
        #expect(try await fixture.saver.store.items().isEmpty)
        #expect(fixture.database.state.withLock { $0.records.isEmpty })
        #expect(try await fixture.saver.store.outboxState(for: link.id) == .sent)
        // Deleting it again changes nothing.
        #expect(await handler.reply(to: .init(type: "delete", id: link.id)).ok)
    }

    @Test func aDeleteWithoutANetworkIsQueued() async throws {
        let link = try item("https://example.com/a")
        _ = await save(link)
        fixture.database.state.withLock { $0.recordErrors = [CKError(.networkUnavailable)] }
        #expect(await handler.reply(to: .init(type: "delete", id: link.id)).synced == false)
        #expect(try await fixture.saver.store.outboxState(for: link.id) == .failed)
    }

    @Test func suggestsTagsForAPage() async throws {
        _ = await save(try item("https://example.com/a", title: "Reading river levels", tags: ["rivers", "kayaking"]))

        let reply = await handler.reply(toJSONObject: [
            "type": "suggest", "url": "https://other.example/x", "title": "A map of rivers",
        ])
        let suggestions = try #require(reply["suggestions"] as? [[String: Any]])
        #expect(suggestions.first?["tag"] as? String == "rivers")
        #expect(suggestions.first?["isNew"] as? Bool == false)

        // The page's own saved tags aren't offered again.
        let resave = await handler.reply(
            to: .init(type: "suggest", url: "https://example.com/a", title: "Reading river levels"))
        #expect(resave.ok)
        #expect(resave.suggestions?.contains { $0.tag == "rivers" } == false)

        #expect(await handler.reply(to: .init(type: "suggest", url: "about:blank")).suggestions == [])
        #expect(await handler.reply(to: .init(type: "suggest")).code == .invalid)
    }

    @Test func rejectsUnknownTypes() async throws {
        #expect(await handler.reply(to: .init(type: "launch")).code == .unknownType)
    }
}
