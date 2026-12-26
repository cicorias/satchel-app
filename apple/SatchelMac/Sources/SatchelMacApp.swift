import AppKit
import SatchelKit
import SwiftUI

/// The Mac app (ADR-0022): it carries the Safari extension and syncs the library with iCloud. The library itself is a
/// page the extension opens in Safari.
@main
struct SatchelMacApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        Window("Satchel", id: "main") {
            SetupView(model: .shared)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .help) {
                if let site = SetupModel.shared.siteURL {
                    Link("Satchel Support", destination: site.appending(path: "support.html"))
                    Link("Privacy Policy", destination: site.appending(path: "privacy.html"))
                }
            }
        }
    }
}

/// Syncs at launch, when the app comes forward, and when CloudKit pushes a change.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // CKSyncEngine subscribes to the zone's changes; the pushes need this registration.
        NSApplication.shared.registerForRemoteNotifications()
        Task { await SetupModel.shared.sync?.syncNow() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task {
            await SetupModel.shared.refreshExtensionState()
            await SetupModel.shared.sync?.syncNow()
        }
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        Task { await SetupModel.shared.sync?.fetchChanges() }
    }

    /// Closing the window leaves the app running, so the library in Safari stays current.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
