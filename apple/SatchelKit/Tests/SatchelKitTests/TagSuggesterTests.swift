import Foundation
import Testing

@testable import SatchelKit

@Suite struct TagSuggesterTests {
    let suggester = TagSuggester()

    static let saved = [
        makeItem("a", title: "Actors in practice", host: "swiftnotes.example", tags: ["swift", "concurrency"]),
        makeItem("b", title: "Sendable, explained", host: "swiftnotes.example", tags: ["swift"]),
        makeItem("c", title: "Observing a database", host: "swiftnotes.example", tags: ["swift", "sqlite"]),
        makeItem("d", title: "Sourdough on a schedule", host: "bread.example", tags: ["baking"]),
        makeItem("e", title: "Reviving a sourdough starter", host: "crumb.example", tags: ["baking"]),
        makeItem("f", title: "Templates, the good parts", host: "cpp.example", tags: ["c++"]),
        makeItem("g", title: "Gradient descent", host: "ml.example", tags: ["machine-learning"]),
        makeItem("h", title: "Untagged"),
    ]
    static let library = TagLibrary(items: saved)

    func existing(_ title: String, url: String = "https://other.example/x", description: String? = nil) -> [String] {
        suggester.existingTags(
            for: TagContent(url: url, title: title, description: description), library: Self.library)
    }

    @Test func suggestsTagsThePageMentions() {
        #expect(existing("Getting started with SQLite") == ["sqlite"])
        #expect(existing("Notes", description: "A machine learning reading list") == ["machine-learning"])
        #expect(existing("Notes", url: "https://other.example/swift/actors") == ["swift"])
    }

    @Test func matchesTagsWithSymbolsAsWritten() {
        #expect(existing("What's new in C++") == ["c++"])
        #expect(existing("What's new in C") == [])
    }

    @Test func suggestsWhatTheSiteUsuallyGets() {
        #expect(existing("Hello", url: "https://www.swiftnotes.example/hello") == ["swift"])
        // One earlier save isn't a habit.
        #expect(existing("Hello", url: "https://cpp.example/hello") == [])
    }

    @Test func learnsWhichWordsGoWithATag() {
        let scores = suggester.scores(
            for: TagContent(url: "https://other.example/x", title: "My sourdough"), library: Self.library)
        #expect((scores["baking"] ?? 0) > 0)
        #expect(scores["swift"] == nil)
    }

    @Test func anEmptyLibraryHasNoTagsInUse() {
        let suggestions = suggester.suggestions(
            for: TagContent(url: "https://other.example/x", title: "Swift"), library: TagLibrary())
        #expect(suggestions.allSatisfy { $0.isNew })
    }

    @Test func aResaveIsNotJudgedByItsOwnTags() {
        let library = TagLibrary(items: Self.saved, excluding: "u_f")
        #expect(library.tagCounts["c++"] == nil)
        #expect(library.itemCount == 6)
    }

    @Test func newTagsComeLastAndAreLimited() {
        let suggestions = TagSuggester.combine(
            existing: ["swift"], new: ["Machine Learning", "kayaks", "kayak", "rivers", "tides"],
            library: Self.library, limit: 5, newLimit: 2)
        #expect(
            suggestions == [
                TagSuggestion(tag: "swift", isNew: false), TagSuggestion(tag: "machine-learning", isNew: false),
                TagSuggestion(tag: "kayaks", isNew: true), TagSuggestion(tag: "rivers", isNew: true),
            ])
    }

    @Test func theModelOnlyFillsEmptyPlaces() {
        let first = [TagSuggestion(tag: "swift", isNew: false), TagSuggestion(tag: "actors", isNew: true)]
        let filled = TagSuggester.fill(first, with: ["swift", "baking", "sqlite", "concurrency", "c++"], limit: 5)
        // What's already on screen stays where it is.
        #expect(Array(filled.prefix(2)) == first)
        #expect(filled.map(\.tag) == ["swift", "actors", "baking", "sqlite", "concurrency"])
    }

    @Test func suggestsAKeywordThePageRepeatsAsANewTag() {
        let content = TagContent(
            url: "https://news.example/bridge", title: "The harbour bridge reopens",
            description: "Crowds gathered as the restored bridge opened to pedestrians.")
        #expect(TagKeywords.keywords(in: content).contains("bridge"))
    }

    @Test func plainPluralsShareAStem() {
        #expect(TagText.stem("recipes") == TagText.stem("recipe"))
        #expect(TagText.stem("libraries") == TagText.stem("library"))
        #expect(TagText.stem("news") == "news")
        #expect(TagText.key("Machine Learning") == TagText.key("machine-learning"))
        #expect(TagText.key("c++") != TagText.key("c"))
    }

    @Test func normalizesGeneratedTopics() {
        #expect(LanguageModelTagger.normalized("Outdoor Activity") == "outdoor-activity")
        #expect(LanguageModelTagger.normalized("a sentence about many things") == nil)
        #expect(LanguageModelTagger.normalized("") == nil)
    }

    @Test func theStoreReturnsTaggedItemsNewestFirst() async throws {
        let directory = try TempDirectory()
        let store = try directory.store()
        try await store.save(item: makeItem("old", tags: ["one"], createdAt: "2026-10-01T10:00:00.000Z"))
        try await store.save(item: makeItem("new", tags: ["two"], createdAt: "2026-10-02T10:00:00.000Z"))
        try await store.save(item: makeItem("untagged", createdAt: "2026-10-03T10:00:00.000Z"))
        #expect(try await store.taggedItems().map(\.id) == ["u_new", "u_old"])
        #expect(try await store.taggedItems(limit: 1).map(\.id) == ["u_new"])
    }
}
