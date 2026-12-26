import Foundation

/// What the library is narrowed to, as `filterLibrary` in `packages/model/src/filter.ts` takes it. Everything set must
/// match. The rules run in JavaScriptCore (`SatchelModel.filter`, ADR-0020), so every client narrows the same way.
public struct LibraryFilter: Codable, Sendable, Hashable {
    /// When an item was first saved: `from` ≤ `createdAt` < `before`, as ISO 8601.
    public struct SavedRange: Codable, Sendable, Hashable {
        public var from: String?
        public var before: String?

        public init(_ interval: DateInterval) {
            from = ItemSaver.timestamp(interval.start)
            before = ItemSaver.timestamp(interval.end)
        }
    }

    public var tags: [String]
    public var kind: ItemKind?
    /// A host, as in `LibraryFacets.sites`.
    public var site: String?
    public var untagged: Bool?
    public var saved: SavedRange?

    public init(
        tags: [String] = [], kind: ItemKind? = nil, site: String? = nil, untagged: Bool? = nil,
        saved: SavedRange? = nil
    ) {
        self.tags = tags
        self.kind = kind
        self.site = site
        self.untagged = untagged
        self.saved = saved
    }

    /// Every field is optional in the JSON, `tags` included.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        kind = try c.decodeIfPresent(ItemKind.self, forKey: .kind)
        site = try c.decodeIfPresent(String.self, forKey: .site)
        untagged = try c.decodeIfPresent(Bool.self, forKey: .untagged)
        saved = try c.decodeIfPresent(SavedRange.self, forKey: .saved)
    }
}

/// `filterLibrary`'s result: the matching items, and how many items each further choice would leave.
public struct LibraryFacets: Decodable, Sendable, Equatable {
    public struct Count: Decodable, Sendable, Equatable, Identifiable {
        public let value: String
        public let count: Int
        public var id: String { value }

        public init(value: String, count: Int) {
            self.value = value
            self.count = count
        }
    }

    /// The matching items' IDs, in the order the items were given.
    public let ids: [String]
    /// Tags on the matching items that aren't selected yet, most used first.
    public let tags: [Count]
    /// Sites with at least one item left, most used first.
    public let sites: [Count]
    public let untagged: Int
    private let kinds: [String: Int]
    private let saved: [String: Int]

    public func count(of kind: ItemKind) -> Int { kinds[kind.rawValue] ?? 0 }
    public func count(of period: LibrarySelection.Period) -> Int { saved[period.rawValue] ?? 0 }

    /// Before the library has loaded.
    public static let empty = LibraryFacets(ids: [], tags: [], sites: [], untagged: 0, kinds: [:], saved: [:])
}

/// The tags and facets the user has picked. `filter(now:calendar:)` turns them into the shared rules' terms.
public struct LibrarySelection: Sendable, Hashable {
    public enum Period: String, Sendable, CaseIterable {
        case thisWeek
        case thisMonth
        /// `customStart` through `customEnd`, both days included.
        case custom
    }

    /// In the order they were picked.
    public private(set) var tags: [String] = []
    public var kind: ItemKind?
    public var site: String?
    public var untagged = false
    public var period: Period?
    public var customStart: Date
    public var customEnd: Date

    public init(now: Date = .now) {
        customStart = now.addingTimeInterval(-30 * 24 * 60 * 60)
        customEnd = now
    }

    public var hasFacets: Bool { kind != nil || site != nil || untagged || period != nil }
    public var isEmpty: Bool { tags.isEmpty && !hasFacets }

    /// Adds a tag. An item can't have it and be untagged, so that choice goes.
    public mutating func add(tag: String) {
        untagged = false
        if !tags.contains(tag) { tags.append(tag) }
    }

    public mutating func remove(tag: String) {
        tags.removeAll { $0 == tag }
    }

    /// Clears everything but the custom dates, which are only a starting point for the next time.
    public mutating func clear() {
        tags = []
        kind = nil
        site = nil
        untagged = false
        period = nil
    }

    public func filter(now: Date = .now, calendar: Calendar = .current) -> LibraryFilter {
        LibraryFilter(
            tags: tags, kind: kind, site: site, untagged: untagged ? true : nil,
            saved: period.map { range(of: $0, now: now, calendar: calendar) })
    }

    /// Every period's dates by raw value, for `SatchelModel.filter` to count.
    public func ranges(now: Date = .now, calendar: Calendar = .current) -> [String: LibraryFilter.SavedRange] {
        Dictionary(
            uniqueKeysWithValues: Period.allCases.map { ($0.rawValue, range(of: $0, now: now, calendar: calendar)) })
    }

    private func range(of period: Period, now: Date, calendar: Calendar) -> LibraryFilter.SavedRange {
        func interval(_ component: Calendar.Component, _ date: Date) -> DateInterval {
            calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 0)
        }
        switch period {
        case .thisWeek: return .init(interval(.weekOfYear, now))
        case .thisMonth: return .init(interval(.month, now))
        case .custom:
            let first = interval(.day, min(customStart, customEnd))
            let last = interval(.day, max(customStart, customEnd))
            return .init(DateInterval(start: first.start, end: last.end))
        }
    }
}
