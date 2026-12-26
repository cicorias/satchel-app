import Foundation
import NaturalLanguage
import Testing

@testable import SatchelKit

/// Compares the tag engines the way ticket `.scratch/ideas/issues/01-auto-tagging.md` asks: hide each item's tags,
/// suggest from the rest of the library, and count how many hidden tags come back. Informational, so it runs only
/// when asked: `mise run report:tag-suggestions`.
///
/// - `TAG_EVAL=1` runs the engines that need no model, `TAG_EVAL=all` adds Apple's on-device model.
/// - `TAG_EVAL_LIBRARY=<file>` uses another library: a JSON array of `url`, `title`, `description`, `siteName`,
///   and `tags`. The default is `fixtures/tagging/library.json`, which is made up.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TAG_EVAL"] != nil))
struct TagEvaluationTests {
    static let environment = ProcessInfo.processInfo.environment

    struct Saved: Decodable {
        var url: String
        var title: String
        var description: String?
        var siteName: String?
        var tags: [String]
    }

    static func library() throws -> [Item] {
        let file =
            environment["TAG_EVAL_LIBRARY"].map { URL(filePath: $0) }
            ?? repositoryRoot.appending(path: "fixtures/tagging/library.json")
        return try JSONDecoder().decode([Saved].self, from: Data(contentsOf: file)).enumerated().map { index, saved in
            var item = makeItem("\(index)", title: saved.title, siteName: saved.siteName, tags: saved.tags)
            item.url = saved.url
            item.description = saved.description
            return item
        }
    }

    static var repositoryRoot: URL {
        var url = URL(filePath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    struct Score {
        var recoverable = 0
        var recovered = 0
        var offered = 0
        var items = 0
        var itemsWithAHit = 0
        var errors: [String: Int] = [:]
        var times: [Duration] = []

        /// `hidden` keeps only the tags some other item has: no engine can recover the rest.
        mutating func add(existing: [String], hidden: Set<String>, time: Duration) {
            let hits = existing.filter(hidden.contains).count
            recoverable += hidden.count
            recovered += hits
            offered += existing.count
            if !hidden.isEmpty {
                items += 1
                if hits > 0 { itemsWithAHit += 1 }
            }
            times.append(time)
        }

        func row(_ name: String) -> String {
            func percent(_ part: Int, _ whole: Int) -> String { whole == 0 ? "—" : "\(100 * part / whole)%" }
            let sorted = times.sorted()
            func milliseconds(_ duration: Duration?) -> String {
                duration.map { String(format: "%.0f ms", Double($0 / .microseconds(1)) / 1000) } ?? "—"
            }
            return "| \(name) | \(percent(recovered, recoverable)) (\(recovered)/\(recoverable)) "
                + "| \(percent(recovered, offered)) (\(recovered)/\(offered)) | \(percent(itemsWithAHit, items)) "
                + "| \(milliseconds(sorted.isEmpty ? nil : sorted[sorted.count / 2])) | \(milliseconds(sorted.last)) "
                + "| \(errors.isEmpty ? "—" : "\(errors)") |"
        }
    }

    typealias Engine = (TagContent, TagLibrary, [Item]) async throws -> (existing: [String], new: [String])

    static func evaluate(_ name: String, _ items: [Item], _ engine: Engine) async -> String {
        var score = Score()
        var new: [String] = []
        for item in items {
            let library = TagLibrary(items: items, excluding: item.id)
            let hidden = Set(item.tags.filter { library.tagCounts[$0] != nil })
            let clock = ContinuousClock()
            let start = clock.now
            do {
                let result = try await engine(TagContent(item: item), library, items.filter { $0.id != item.id })
                score.add(existing: result.existing, hidden: hidden, time: clock.now - start)
                if !result.new.isEmpty {
                    new.append("  \(item.title.prefix(48)): \(result.new.joined(separator: ", "))")
                }
            } catch {
                score.errors["\(type(of: error)): \(error)".prefix(80).description, default: 0] += 1
                score.add(existing: [], hidden: hidden, time: clock.now - start)
            }
        }
        print("\n\(name): new tags\n" + new.joined(separator: "\n"))
        return score.row(name)
    }

    @Test func compareEngines() async throws {
        let items = try Self.library()
        var rows: [String] = []

        let suggester = TagSuggester()
        rows.append(
            await Self.evaluate("History and words", items) { content, library, _ in
                (suggester.existingTags(for: content, library: library), TagKeywords.keywords(in: content, limit: 2))
            })
        if let embedding = NLEmbedding.sentenceEmbedding(for: .english) {
            rows.append(
                await Self.evaluate("Sentence embeddings", items) { content, _, others in
                    (Self.neighbours(of: content, in: others, embedding: embedding), [])
                })
        }
        if Self.environment["TAG_EVAL"] == "all" {
            let tagger = LanguageModelTagger()
            print("On-device model available: \(tagger.isAvailable)")
            if tagger.isAvailable {
                rows.append(
                    await Self.evaluate("On-device model", items) { content, library, _ in
                        try await tagger.tags(for: content, library: library, limit: 5, newLimit: 2)
                    })
                // What the share sheet shows: history and words first, then the model in the places left.
                rows.append(
                    await Self.evaluate("Both", items) { content, library, _ in
                        let first = suggester.suggestions(for: content, library: library)
                        guard first.count < suggester.limit else {
                            return (first.filter { !$0.isNew }.map(\.tag), [])
                        }
                        let more = try? await tagger.tags(for: content, library: library, limit: 5, newLimit: 2)
                        let all = TagSuggester.fill(first, with: more?.existing ?? [], limit: suggester.limit)
                        return (all.filter { !$0.isNew }.map(\.tag), [])
                    })
            }
        }
        print(
            """

            \(items.count) items
            | Engine | Recall | Precision | Items with a hit | Median | Slowest | Errors |
            |---|---|---|---|---|---|---|
            \(rows.joined(separator: "\n"))
            """)
    }

    /// The tags of the five most similar items, weighted by similarity.
    static func neighbours(of content: TagContent, in items: [Item], embedding: NLEmbedding) -> [String] {
        let text = [content.title, content.description ?? ""].joined(separator: ". ").lowercased()
        let nearest = items.map { item in
            let other = [item.title, item.description ?? ""].joined(separator: ". ").lowercased()
            return (item, 1 - embedding.distance(between: text, and: other, distanceType: .cosine) / 2)
        }.sorted { $0.1 > $1.1 }.prefix(5)
        var votes: [String: Double] = [:]
        for (item, similarity) in nearest { for tag in item.tags { votes[tag, default: 0] += similarity } }
        return votes.filter { $0.value >= 1.0 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(5).map(\.key)
    }
}
