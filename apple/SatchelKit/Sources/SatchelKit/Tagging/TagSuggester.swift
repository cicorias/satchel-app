import Foundation

extension ItemSaver {
    /// Tags to offer for a page that's about to be saved. A saved copy of the page is left out of the history, and the
    /// tags it already has aren't offered again.
    public func tagSuggestions(for content: TagContent) async throws -> [TagSuggestion] {
        let id = try model.itemID(forNormalizedURL: try model.normalizedURL(pageURL: content.url))
        let saved = Set(try await store.item(id: id)?.tags ?? [])
        let library = TagLibrary(items: try await store.taggedItems(), excluding: id)
        return TagSuggester().suggestions(for: content, library: library).filter { !saved.contains($0.tag) }
    }

    /// `first` with any empty places filled with tags in use that Apple's on-device model picks. Returns `first` when
    /// it's full, when this device can't run the model, and when the model fails: it refuses some harmless pages.
    /// Only for a process with UI on screen, because iOS limits the model in the background.
    public func tagSuggestions(_ first: [TagSuggestion], filledByModelFor content: TagContent) async
        -> [TagSuggestion]
    {
        let suggester = TagSuggester()
        let tagger = LanguageModelTagger()
        guard first.count < suggester.limit, tagger.isAvailable,
            let id = try? model.itemID(forNormalizedURL: model.normalizedURL(pageURL: content.url)),
            let items = try? await store.taggedItems()
        else { return first }
        let library = TagLibrary(items: items, excluding: id)
        guard !library.tags.isEmpty,
            let picked = try? await tagger.tags(
                for: content, library: library, limit: suggester.limit, newLimit: suggester.newLimit)
        else { return first }
        let saved = Set((try? await store.item(id: id))?.tags ?? [])
        return TagSuggester.fill(
            first, with: picked.existing.filter { !saved.contains($0) }, limit: suggester.limit)
    }
}

/// Suggests tags from the user's own tagging history and the words of the page (ADR-0021). It needs no model and
/// takes a few milliseconds, so it runs in every process: the app, the Share Extension, and the Safari handler.
///
/// - **Tags in use** score from three signals: the tag's words appear in the page, the site usually gets the tag, and
///   the page's words usually go with the tag.
/// - **New tags** are keywords (`TagKeywords`), at most `newLimit` of them, after the tags in use.
public struct TagSuggester: Sendable {
    public var limit = 5
    public var newLimit = 2
    /// The least evidence a tag in use needs. Higher means fewer, surer suggestions.
    var threshold = 0.8

    public init() {}

    public func suggestions(for content: TagContent, library: TagLibrary) -> [TagSuggestion] {
        let existing = existingTags(for: content, library: library)
        let new = TagKeywords.keywords(in: content)
        return Self.combine(existing: existing, new: new, library: library, limit: limit, newLimit: newLimit)
    }

    /// Tags in use first, then new ones, without two spellings of a tag. A "new" tag that's in use under another
    /// spelling counts as in use.
    static func combine(existing: [String], new: [String], library: TagLibrary, limit: Int, newLimit: Int)
        -> [TagSuggestion]
    {
        var seen = Set<String>()
        var result: [TagSuggestion] = []
        for tag in existing + new.compactMap(library.existing) where result.count < limit {
            if seen.insert(TagText.key(tag)).inserted { result.append(TagSuggestion(tag: tag, isNew: false)) }
        }
        var added = 0
        for tag in new where result.count < limit && added < newLimit && library.existing(tag) == nil {
            guard seen.insert(TagText.key(tag)).inserted else { continue }
            result.append(TagSuggestion(tag: tag, isNew: true))
            added += 1
        }
        return result
    }

    /// Adds tags in use after `first`, which keeps its order: chips on screen shouldn't move under a finger.
    static func fill(_ first: [TagSuggestion], with existing: [String], limit: Int) -> [TagSuggestion] {
        var result = first
        for tag in existing where result.count < limit && !result.contains(where: { $0.tag == tag }) {
            result.append(TagSuggestion(tag: tag, isNew: false))
        }
        return result
    }

    /// Tags in use with enough evidence, best first.
    func existingTags(for content: TagContent, library: TagLibrary) -> [String] {
        guard library.itemCount > 0 else { return [] }
        return scores(for: content, library: library)
            .filter { $0.value >= threshold }
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(limit).map(\.key)
    }

    func scores(for content: TagContent, library: TagLibrary) -> [String: Double] {
        let words = Self.weightedTerms(of: content)
        var scores = mentions(words: words, content: content, library: library)

        // The site: the share of its items with the tag, discounted while there are few of them.
        if let host = content.host, let site = library.sites[host] {
            for (tag, count) in site.tags where count >= 2 {
                scores[tag, default: 0] += 1.6 * Double(count) / Double(site.items + 1)
            }
        }

        // The words: how much more likely the tag is with this word than without it. One item isn't a pattern.
        for (word, weight) in words {
            guard let uses = library.terms[word], uses.items >= 2 else { continue }
            for (tag, count) in uses.tags where count >= 2 {
                let base = Double(library.tagCounts[tag] ?? 0) / Double(library.itemCount)
                let lift = Double(count) / Double(uses.items + 1) - base
                if lift > 0 { scores[tag, default: 0] += min(weight, 1) * lift }
            }
        }
        return scores
    }

    /// Tags whose words all appear in the page, scored by where.
    private func mentions(words: [String: Double], content: TagContent, library: TagLibrary) -> [String: Double] {
        let text = TagText.fold([content.title, content.description ?? ""].joined(separator: "\n"))
        var scores: [String: Double] = [:]
        for tag in library.tagCounts.keys {
            // `c++`, `c#`, and `.net` lose their symbols as words, so look for them as written.
            if tag.contains(where: { "+#.".contains($0) }) {
                if Self.containsToken(TagText.fold(tag), in: text) { scores[tag] = 1 }
                continue
            }
            // For `dev/swift`, the most specific part is what a page mentions.
            let parts = TagText.tagTerms(tag.split(separator: "/").last.map(String.init) ?? tag)
            let weights = parts.compactMap { words[$0] }
            if !parts.isEmpty, weights.count == parts.count { scores[tag] = weights.min() ?? 0 }
        }
        return scores
    }

    /// Each term and the weight of the best place it appears: the title, then the description and URL path, then the
    /// body, where it has to be repeated.
    static func weightedTerms(of content: TagContent) -> [String: Double] {
        var weights: [String: Double] = [:]
        func add(_ text: String, _ weight: Double) {
            for term in TagText.terms(text) { weights[term] = max(weights[term] ?? 0, weight) }
        }
        add(content.title, 1.5)
        add(content.description ?? "", 1)
        add(content.pathText, 1)
        add(content.siteName ?? "", 0.8)
        var counts: [String: Int] = [:]
        for term in TagText.terms(content.body ?? "") { counts[term, default: 0] += 1 }
        for (term, count) in counts where count >= 3 {
            weights[term] = max(weights[term] ?? 0, min(1, 0.25 * Double(count)))
        }
        return weights
    }

    private static func containsToken(_ token: String, in text: String) -> Bool {
        text.ranges(of: token).contains { range in
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            func separates(_ character: Character?) -> Bool {
                character.map { !$0.isLetter && !$0.isNumber && $0 != "+" && $0 != "#" } ?? true
            }
            return separates(before) && separates(after)
        }
    }
}
