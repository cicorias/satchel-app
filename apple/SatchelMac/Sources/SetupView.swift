import AppKit
import SatchelKit
import SwiftUI

/// The app's one window: how to open the library in Safari, whether the extension is on, and where iCloud stands.
struct SetupView: View {
    let model: SetupModel
    @State private var confirmingStartOver = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Satchel").font(.title.bold())
                    Text("Your library opens in Safari.").foregroundStyle(.secondary)
                }
            }

            Form {
                Section("Safari extension") {
                    LabeledContent {
                        Button("Open Safari Settings…") { Task { await model.openSafariSettings() } }
                    } label: {
                        Label(extensionText, systemImage: extensionSymbol)
                    }
                }

                Section {
                    Text("Click **Satchel** in Safari's toolbar to save the page you're on.")
                    Text("Choose **Open library** there to read, search, and edit everything you've saved.")
                } header: {
                    Text("In Safari")
                }

                Section {
                    Label(model.syncStatus.explanation.text, systemImage: model.syncStatus.explanation.symbol)
                    if model.syncStatus == .otherAccount {
                        Button("Use This iCloud Account…", role: .destructive) { confirmingStartOver = true }
                    }
                } header: {
                    Text("iCloud")
                } footer: {
                    Text(
                        "Satchel gets new saves from your other devices while it's running. Opening the library starts it."
                    )
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .padding(.horizontal, -20)

            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }

            Text("Version \(model.version)").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .task { await model.observeSync() }
        .task { await model.refreshExtensionState() }
        .confirmationDialog(
            "Erase this Mac's library and sync with the iCloud account now signed in?",
            isPresented: $confirmingStartOver
        ) {
            Button("Erase and Sync", role: .destructive) { Task { await model.startOver() } }
        } message: {
            Text(
                "Items saved under the other account stay in that account's iCloud. Unsynced saves on this Mac are lost."
            )
        }
    }

    private var extensionText: String {
        switch model.extensionState {
        case .on: "The extension is on."
        case .off: "Turn on Satchel in Safari's settings."
        case .unknown: "Turn on Satchel under Extensions in Safari's settings."
        }
    }

    private var extensionSymbol: String {
        model.extensionState == .on ? "checkmark.circle" : "puzzlepiece.extension"
    }
}
