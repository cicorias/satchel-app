import SatchelKit
import SwiftUI

/// The facets behind the filter button (idea 2): kind, when it was saved, untagged, and site. Each choice shows how
/// many items it would leave, and one that would leave none is disabled. Tapping the current choice clears it.
struct FilterSheet: View {
    @Bindable var model: LibraryModel
    @Environment(\.dismiss) private var dismiss

    private var selection: LibrarySelection { model.query.selection }

    var body: some View {
        NavigationStack {
            List {
                Section("Kind") {
                    ForEach([ItemKind.page, .link], id: \.self) { kind in
                        choice(kind.filterTitle, count: model.facets.count(of: kind), isOn: selection.kind == kind) {
                            model.query.selection.kind = $0 ? kind : nil
                        }
                    }
                }
                Section("Saved") {
                    period(.thisWeek, "This Week")
                    period(.thisMonth, "This Month")
                    period(.custom, "Custom Dates")
                    if selection.period == .custom {
                        DatePicker("From", selection: $model.query.selection.customStart, displayedComponents: .date)
                        DatePicker("To", selection: $model.query.selection.customEnd, displayedComponents: .date)
                    }
                }
                Section("Tags") {
                    choice("Untagged", count: model.facets.untagged, isOn: selection.untagged) {
                        model.query.selection.untagged = $0
                    }
                }
                if !sites.isEmpty {
                    Section("Site") {
                        ForEach(sites) { site in
                            choice(site.value, count: site.count, isOn: selection.site == site.value) {
                                model.query.selection.site = $0 ? site.value : nil
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear All") { model.query.selection.clear() }
                        .disabled(selection.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// The sites with items left, and the current one even when it has none, so it can be cleared here.
    private var sites: [LibraryFacets.Count] {
        guard let site = selection.site, !model.facets.sites.contains(where: { $0.value == site }) else {
            return model.facets.sites
        }
        return [.init(value: site, count: 0)] + model.facets.sites
    }

    private func period(_ period: LibrarySelection.Period, _ title: String) -> some View {
        // Custom dates stay available at zero, since picking other days can change that.
        choice(
            title, count: model.facets.count(of: period), isOn: selection.period == period,
            canBeEmpty: period == .custom
        ) { model.query.selection.period = $0 ? period : nil }
    }

    private func choice(
        _ title: String, count: Int, isOn: Bool, canBeEmpty: Bool = false, set: @escaping (Bool) -> Void
    ) -> some View {
        Button {
            set(!isOn)
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(count, format: .number).foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "checkmark").foregroundStyle(.tint).opacity(isOn ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(count == 0 && !isOn && !canBeEmpty)
        .accessibilityLabel(title)
        .accessibilityValue(LibraryView.saves(count))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("filter-\(title)")
    }
}
