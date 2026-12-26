import SatchelKit
import SwiftUI

/// The chips under the search field (idea 2): the active facets, then the selected tags, then the other tags on the
/// matching items with their counts. Tapping a selected chip removes it; tapping another tag narrows to it as well.
struct FilterBar: View {
    @Bindable var model: LibraryModel
    @State private var position = ScrollPosition(edge: .leading)

    private var selection: LibrarySelection { model.query.selection }

    var body: some View {
        if !selection.isEmpty || !model.facets.tags.isEmpty {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    facetChips
                    ForEach(selection.tags, id: \.self) { tag in
                        FilterChip(label: tag, style: .selectedTag) { model.query.selection.remove(tag: tag) }
                            .accessibilityIdentifier("selected-tag-\(tag)")
                    }
                    // A tag just picked is in both lists until the new counts arrive.
                    ForEach(model.facets.tags.filter { !selection.tags.contains($0.value) }) { tag in
                        FilterChip(label: tag.value, style: .tag(count: tag.count)) { model.filter(tag: tag.value) }
                            .accessibilityIdentifier("tag-\(tag.value)")
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            .fixedSize(horizontal: false, vertical: true)
            // Selected chips move to the front, so go back there to show them.
            .onChange(of: selection) { withAnimation { position.scrollTo(edge: .leading) } }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("filter-bar")
        }
    }

    @ViewBuilder private var facetChips: some View {
        if let kind = selection.kind {
            FilterChip(label: kind.filterTitle, style: .facet) { model.query.selection.kind = nil }
        }
        if let period = selection.period {
            FilterChip(label: selection.title(of: period), style: .facet) { model.query.selection.period = nil }
        }
        if let site = selection.site {
            FilterChip(label: site, style: .facet) { model.query.selection.site = nil }
        }
        if selection.untagged {
            FilterChip(label: "Untagged", style: .facet) { model.query.selection.untagged = false }
        }
    }
}

/// Tags are round and tinted when selected; facets are squarer and dark, so the two read apart in one bar.
private struct FilterChip: View {
    enum Style: Equatable {
        case tag(count: Int)
        case selectedTag
        case facet
    }

    let label: String
    let style: Style
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label).lineLimit(1)
                if case .tag(let count) = style {
                    Text(count, format: .number).foregroundStyle(.secondary).monospacedDigit()
                } else {
                    Image(systemName: "xmark").font(.caption2.bold())
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Color(.systemBackground) : .primary)
            .background(background, in: RoundedRectangle(cornerRadius: style == .facet ? 8 : 20))
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(isSelected ? "Removes this filter" : "Adds this tag to the filter")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var isSelected: Bool {
        if case .tag = style { false } else { true }
    }

    private var background: Color {
        switch style {
        case .tag: Color(.secondarySystemFill)
        case .selectedTag: .accentColor
        case .facet: .primary
        }
    }

    private var accessibilityValue: String {
        if case .tag(let count) = style { LibraryView.saves(count) } else { "" }
    }
}

extension ItemKind {
    /// The plural the filters show.
    var filterTitle: String {
        switch self {
        case .page: "Pages"
        case .link: "Links"
        }
    }
}

extension LibrarySelection {
    /// "This Week", or the days picked for a custom range.
    func title(of period: Period) -> String {
        switch period {
        case .thisWeek: "This Week"
        case .thisMonth: "This Month"
        case .custom:
            (min(customStart, customEnd)..<max(customStart, customEnd)).formatted(date: .abbreviated, time: .omitted)
        }
    }
}
