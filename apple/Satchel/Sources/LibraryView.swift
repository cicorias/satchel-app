import SatchelKit
import SwiftUI

/// The library (FR-7, spec §9.2.4): saved items, newest first, with search (FTS5 over title, description, site, tags,
/// and body), filters by tag, kind, site, and date, and each item's sync state (FR-8). Swipe to delete, pull to sync,
/// tap for the detail view, or tap a row's tag or site to filter by it.
struct LibraryView: View {
    @State private var model = LibraryModel()
    @State private var showingSettings = false
    @State private var showingFilters = false

    var body: some View {
        NavigationStack {
            Group {
                if let error = model.error {
                    ContentUnavailableView(
                        "Library unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
                } else if model.items.isEmpty && !model.query.isNarrowed {
                    ContentUnavailableView {
                        Label("Nothing saved yet", systemImage: "bookmark")
                    } description: {
                        Text("Share a link from any app to save it here.")
                    }
                } else if model.items.isEmpty && model.query.selection.isEmpty {
                    ContentUnavailableView.search(text: model.query.text)
                } else if model.items.isEmpty {
                    noMatches
                } else {
                    list
                }
            }
            .safeAreaBar(edge: .top) { FilterBar(model: model) }
            .navigationTitle("Library")
            // Always at the top, so the filter bar sits right under it.
            .searchable(
                text: $model.query.text, placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search titles, tags, and text"
            )
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(
                        "Filter",
                        systemImage: model.query.selection.hasFacets
                            ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
                    ) { showingFilters = true }
                    .accessibilityIdentifier("filter")
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
            }
            .navigationDestination(for: String.self) { id in
                if let item = model.items.first(where: { $0.id == id }) {
                    ItemDetailView(item: item, state: model.unsent[id], library: model)
                } else {
                    ContentUnavailableView("Item not found", systemImage: "questionmark")
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(model: model)
            }
            .sheet(isPresented: $showingFilters) {
                FilterSheet(model: model)
            }
            .fullScreenCover(isPresented: $model.showingOnboarding) {
                OnboardingView(status: model.syncStatus) { model.finishOnboarding() }
            }
        }
        .task { await model.observe() }
        .task(id: model.query) { await model.observeItems() }
    }

    private var list: some View {
        List {
            Section {
                ForEach(model.items) { item in
                    NavigationLink(value: item.id) {
                        ItemRow(
                            item: item, state: model.unsent[item.id], showsImage: model.loadsRemoteImages,
                            selection: model.query.selection, onTag: { model.filter(tag: $0) },
                            onSite: { model.filter(siteOf: item) })
                    }
                }
                .onDelete { offsets in
                    let doomed = offsets.map { model.items[$0] }
                    Task { for item in doomed { await model.delete(item) } }
                }
            } header: {
                if model.query.isNarrowed {
                    Text(Self.saves(model.items.count)).accessibilityIdentifier("match-count")
                }
            }
            if model.showsSyncNote {
                Label(model.syncStatus.explanation.text, systemImage: model.syncStatus.explanation.symbol)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("sync-status")
            }
        }
        .refreshable { await model.refresh() }
        .accessibilityIdentifier("library-list")
    }

    /// The filters stay when the text matches nothing under them, with a way out that keeps the text.
    private var noMatches: some View {
        ContentUnavailableView {
            Label("No Matches", systemImage: "magnifyingglass")
        } description: {
            Text(
                model.query.isSearching
                    ? "Nothing with these filters matches “\(model.query.text)”."
                    : "Nothing in your library matches these filters.")
        } actions: {
            if model.foundCount > 0 {
                Button("Show \(Self.saves(model.foundCount)) without filters") { model.query.selection.clear() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("clear-filters")
            }
        }
    }

    static func saves(_ count: Int) -> String { count == 1 ? "1 save" : "\(count) saves" }
}

private struct ItemRow: View {
    let item: Item
    let state: OutboxState?
    /// Remote images are on (spec §11), so the item's preview image may be fetched from its site.
    let showsImage: Bool
    let selection: LibrarySelection
    let onTag: (String) -> Void
    let onSite: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            details
            Spacer(minLength: 0)
            if showsImage, let url = item.imageURL.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.secondary.opacity(0.15)
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("item-\(item.id)")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title).font(.headline).lineLimit(2)
            HStack(spacing: 6) {
                Button(item.siteName ?? URL(string: item.url)?.host() ?? item.url, action: onSite)
                    .accessibilityHint("Shows only this site")
                if let page = item.page { Text("· page, \(page.readingMinutes) min") }
                if item.metadataStatus == .pending { Text("· details pending") }
                if item.metadataStatus == .failed { Text("· details unavailable") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            if !item.tags.isEmpty {
                HStack(spacing: 12) {
                    // A row has space for about this many; the detail view shows them all.
                    ForEach(item.tags.prefix(4), id: \.self) { tag in
                        Button(tag) { onTag(tag) }
                            .fontWeight(selection.tags.contains(tag) ? .semibold : .regular)
                            .accessibilityHint("Adds this tag to the filter")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.tint)
                .lineLimit(1)
            }
            if let state {
                Label(
                    state == .failed ? "Not synced yet" : "Waiting to sync",
                    systemImage: state == .failed ? "icloud.slash" : "icloud.and.arrow.up"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            }
        }
        // Lets the site and tags take their own taps inside the row's link.
        .buttonStyle(.borderless)
    }
}

#Preview {
    LibraryView()
}
