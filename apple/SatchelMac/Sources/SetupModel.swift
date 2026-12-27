import Foundation
import Observation
import SafariServices
import SatchelKit

/// The app's store and sync, and whether the Safari extension is on.
@MainActor
@Observable
final class SetupModel {
    static let shared = SetupModel()

    enum ExtensionState {
        case unknown, off, on
    }

    let sync: LibrarySync?
    let siteURL: URL?
    let version: String
    private(set) var syncStatus = SyncStatus.starting
    private(set) var extensionState = ExtensionState.unknown
    /// What went wrong, for the user.
    private(set) var problem: String?

    /// The Safari extension's bundle ID, from Info.plist.
    private let extensionID = Bundle.main.object(forInfoDictionaryKey: "SatchelSafariExtensionID") as? String ?? ""

    private init() {
        let environment = try? AppEnvironment.current()
        siteURL = environment?.siteURL
        version = environment?.version ?? ""
        do {
            let environment = try AppEnvironment.current()
            let store = try Store(environment: environment, merge: try SatchelModel.bundled().itemMerge)
            sync = LibrarySync(store: store, environment: environment)
        } catch {
            sync = nil
            problem = "The library couldn't be opened: \(error)"
        }
    }

    /// Sync status, for as long as the window is open.
    func observeSync() async {
        guard let sync else { return }
        for await status in sync.statusUpdates() { syncStatus = status }
    }

    func refreshExtensionState() async {
        extensionState = await Self.isExtensionOn(extensionID).map { $0 ? .on : .off } ?? .unknown
    }

    /// `nil` until Safari has noticed the extension, which can take a moment after the first launch.
    private nonisolated static func isExtensionOn(_ id: String) async -> Bool? {
        // Not the completion handler version: the SDK says that its handler runs on the main thread, but Safari calls it
        // on another queue, and Swift stops the app for it.
        try? await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: id).isEnabled
    }

    /// Opens Safari's Extensions settings with Satchel selected.
    func openSafariSettings() async {
        do {
            try await SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionID)
            problem = nil
        } catch {
            problem = "Safari didn't open its settings. In Safari, choose Safari → Settings → Extensions."
        }
    }

    /// Erases this Mac's library and syncs the iCloud account now signed in (for `SyncStatus.otherAccount`).
    func startOver() async {
        do {
            try await sync?.startOver()
        } catch {
            problem = "Couldn't start over: \(error)"
        }
    }
}
