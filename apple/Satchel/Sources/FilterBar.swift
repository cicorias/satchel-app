import SatchelKit
import SwiftUI

/// The chips under the search field (idea 2): the active facets, then the selected tags, then the other tags on the
/// matching items with their counts. Tapping a selected chip removes it; tapping another tag narrows to it as well.
struct FilterBar: View {
    @Bindable var model: LibraryModel
    @State private var position = ScrollPosition(edge: .leading)
    /// What the system gives titles and lists: 20 pt on the wider iPhones, 16 pt on the rest. SwiftUI's own paddings
    /// are 16 pt on both.
    @State private var margin: CGFloat = 16

    private var selection: LibrarySelection { model.query.selection }

    var body: some View {
        if !selection.isEmpty || !model.facets.tags.isEmpty {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(chips) { FilterChip(chip: $0) }
                }
                .padding(.horizontal, margin)
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width >= 414 ? 20 : 16
            } action: {
                margin = $0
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

    /// One list, so every chip has its own ID. If a tag kept its ID when selected, the lazy stack would go on showing
    /// the old chip.
    private var chips: [Chip] {
        var chips: [Chip] = []
        if let kind = selection.kind {
            chips.append(Chip(id: "facet-kind", label: kind.filterTitle, style: .facet) { select { $0.kind = nil } })
        }
        if let period = selection.period {
            let title = selection.title(of: period)
            chips.append(Chip(id: "facet-saved", label: title, style: .facet) { select { $0.period = nil } })
        }
        if let site = selection.site {
            chips.append(Chip(id: "facet-site", label: site, style: .facet) { select { $0.site = nil } })
        }
        if selection.untagged {
            chips.append(
                Chip(id: "facet-untagged", label: "Untagged", style: .facet) { select { $0.untagged = false } })
        }
        chips += selection.tags.map { tag in
            Chip(id: "selected-tag-\(tag)", label: tag, style: .selectedTag) { select { $0.remove(tag: tag) } }
        }
        // A tag just picked is in both lists until the new counts arrive.
        chips += model.facets.tags.filter { !selection.tags.contains($0.value) }.map { tag in
            Chip(id: "tag-\(tag.value)", label: tag.value, style: .tag(count: tag.count)) {
                select { $0.add(tag: tag.value) }
            }
        }
        return chips
    }

    private func select(_ change: (inout LibrarySelection) -> Void) {
        change(&model.query.selection)
    }
}

private struct Chip: Identifiable {
    enum Style: Equatable {
        case tag(count: Int)
        case selectedTag
        case facet
    }

    /// Also the accessibility identifier.
    let id: String
    let label: String
    let style: Style
    let action: () -> Void
}

/// Tags are round and tinted when selected; facets are squarer and dark, so the two read apart in one bar.
private struct FilterChip: View {
    let chip: Chip

    private var style: Chip.Style { chip.style }

    var body: some View {
        Button(action: chip.action) {
            HStack(spacing: 6) {
                Text(chip.label).lineLimit(1)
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
        .accessibilityLabel(chip.label)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(isSelected ? "Removes this filter" : "Adds this tag to the filter")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(chip.id)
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
