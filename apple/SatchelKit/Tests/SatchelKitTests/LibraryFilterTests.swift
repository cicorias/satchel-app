import Foundation
import Testing

@testable import SatchelKit

/// The user's picks (`LibrarySelection`) and the filter they become. The rules themselves are tested in
/// `packages/model/test/filter.test.ts` and, through the bridge, in `SatchelModelTests`.
@Suite struct LibraryFilterTests {
    /// Sunday-first weeks, in a time zone behind UTC.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    static func date(_ iso: String) throws -> Date { try Date(iso, strategy: .iso8601) }

    @Test func keepsTagsInTheOrderPicked() {
        var selection = LibrarySelection()
        #expect(selection.isEmpty)
        selection.add(tag: "swift")
        selection.add(tag: "ios")
        selection.add(tag: "swift")
        #expect(selection.tags == ["swift", "ios"])
        #expect(!selection.isEmpty && !selection.hasFacets)
        selection.remove(tag: "swift")
        #expect(selection.filter() == LibraryFilter(tags: ["ios"]))
    }

    @Test func addingATagDropsUntagged() {
        var selection = LibrarySelection()
        selection.untagged = true
        #expect(selection.filter() == LibraryFilter(untagged: true))
        selection.add(tag: "swift")
        #expect(selection.filter() == LibraryFilter(tags: ["swift"]))
    }

    @Test func clearsEverything() {
        var selection = LibrarySelection()
        selection.add(tag: "swift")
        selection.kind = .page
        selection.site = "example.com"
        selection.period = .thisWeek
        #expect(selection.hasFacets)
        selection.clear()
        #expect(selection.isEmpty)
        #expect(selection.filter() == LibraryFilter())
    }

    @Test func periodsFollowTheCalendar() throws {
        // Friday evening in New York, already Saturday in UTC.
        let now = try Self.date("2026-10-24T01:00:00Z")
        let ranges = LibrarySelection(now: now).ranges(now: now, calendar: Self.calendar)
        #expect(ranges["thisWeek"]?.from == "2026-10-18T04:00:00.000Z")
        #expect(ranges["thisWeek"]?.before == "2026-10-25T04:00:00.000Z")
        // The clocks go back later on November 1, so its midnight is still in summer time.
        #expect(ranges["thisMonth"]?.from == "2026-10-01T04:00:00.000Z")
        #expect(ranges["thisMonth"]?.before == "2026-11-01T04:00:00.000Z")
    }

    @Test func customDatesIncludeBothDaysInEitherOrder() throws {
        var selection = LibrarySelection()
        selection.period = .custom
        selection.customStart = try Self.date("2026-10-05T18:00:00Z")
        selection.customEnd = try Self.date("2026-10-02T12:00:00Z")
        let saved = selection.filter(calendar: Self.calendar).saved
        #expect(saved?.from == "2026-10-02T04:00:00.000Z")
        #expect(saved?.before == "2026-10-06T04:00:00.000Z")
    }

    @Test func filtersALargeLibrary() throws {
        let items = (0..<5_000).map { index in
            Item(
                id: "u_\(index)", kind: index.isMultiple(of: 2) ? .page : .link, url: "https://example.com/\(index)",
                canonicalURL: "https://example.com/\(index)", normalizedURL: "https://example.com/\(index)",
                title: "Item \(index)", tags: ["all", "tag\(index % 100)"], createdAt: "2026-10-10T10:00:00.000Z",
                updatedAt: "2026-10-10T10:00:00.000Z", metadataStatus: .complete,
                source: ItemSource(client: .iosApp, version: "2026.10.0"))
        }
        let facets = try SatchelModelTests.model.filter(items, by: LibraryFilter(tags: ["all"], kind: .page))
        #expect(facets.ids.count == 2_500)
        #expect(facets.count(of: .link) == 2_500)
        #expect(facets.tags.count == 50)
    }
}
