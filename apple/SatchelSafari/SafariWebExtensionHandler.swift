import Foundation
import SafariServices
import SatchelKit
import os

#if os(macOS)
    import AppKit
#endif

/// Native side of the Safari Web Extension (spec §9.2.3, ADR-0007). The messages are handled by SatchelKit's
/// `ExtensionMessageHandler`; this only unwraps them and sends the reply. `ping` lets the popup warm this process up
/// before a save: a cold first message took 69 ms on an iPhone and ~1.4 s on the simulator (ADR-0007 addenda).
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    /// Opened on the first message and kept while the process lives.
    private static let handler = Result {
        ExtensionMessageHandler(saver: try ItemSaver.standard(), libraryOpened: { startApp() })
    }
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "satchel", category: "safari")

    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        // Only Sendable values cross into the task: the message as JSON data, and the context in a box.
        let message = ExtensionMessageHandler.json(item?.userInfo?[SFExtensionMessageKey])
        Self.start(message, Request(context: context))
    }

    /// Starts the task outside `beginRequest`, so its closure captures only Sendable values. (Xcode 26.6's
    /// region-based isolation checker crashes on a task created next to the non-Sendable context.)
    private static func start(_ message: Data?, _ request: Request) {
        Task { await answer(message, request) }
    }

    private static func answer(_ message: Data?, _ request: Request) async {
        let reply: [String: Any]
        switch handler {
        case .success(let handler):
            #if os(macOS)
                // macOS doesn't kill a process for its locks, and suspending here would fail the library page's other
                // messages, which run at the same time.
                reply = await handler.reply(toJSON: message)
            #else
                Store.resume()
                reply = await handler.reply(toJSON: message)
                // Release the shared database's locks before this process is suspended (0xDEAD10CC).
                Store.suspend()
            #endif
        case .failure(let error):
            log.error("store unavailable: \(error, privacy: .public)")
            reply = ["ok": false, "error": "Satchel's library couldn't be opened: \(error)", "code": "failed"]
        }
        if reply["ok"] as? Bool != true {
            log.notice("reply error=\(reply["error"] as? String ?? "", privacy: .public)")
        }
        request.complete(with: reply)
    }

    /// Starts the Mac app out of sight if it isn't running. Only the app syncs, so without it the library page would
    /// show what this Mac last knew (ADR-0022). The page picks up what the sync brings. Not needed on iPhone, which has
    /// no library page.
    private static func startApp() {
        #if os(macOS)
            // Satchel.app/Contents/PlugIns/SatchelSafari.appex
            let app = Bundle.main.bundleURL
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            guard let id = Bundle(url: app)?.bundleIdentifier,
                NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
            else { return }
            Task {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = false
                configuration.hides = true
                configuration.addsToRecentItems = false
                do {
                    _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
                } catch {
                    log.error("the app didn't start: \(error, privacy: .public)")
                }
            }
        #endif
    }
}

/// The request's context, carried into the task that answers it. Only that task touches it after `beginRequest`.
private final class Request: @unchecked Sendable {
    private let context: NSExtensionContext

    init(context: NSExtensionContext) {
        self.context = context
    }

    func complete(with reply: [String: Any]) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [response])
    }
}
