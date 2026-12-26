import Foundation
import NaturalLanguage

/// Candidate new tags: the nouns and names a page is about (`NLTagger`), scored by where and how often they appear.
enum TagKeywords {
    /// Best first. Only terms with support in more than one place are returned, because a new tag that's wrong is
    /// worse than none.
    static func keywords(in content: TagContent, limit: Int = 5) -> [String] {
        let site = Set(TagText.terms(content.siteName ?? "") + TagText.terms(content.host ?? ""))
        var scores: [String: Double] = [:]
        var places: [String: Int] = [:]
        var spelling: [String: String] = [:]
        let sources: [(text: String, weight: Double)] = [
            (content.title, 3), (content.description ?? "", 2), (content.body ?? "", 1),
        ]
        for source in sources where !source.text.isEmpty {
            var counts: [String: Int] = [:]
            for noun in nouns(in: source.text) {
                let word = TagText.fold(noun)
                let term = TagText.stem(word)
                guard isTaggable(word), !site.contains(term) else { continue }
                counts[term, default: 0] += 1
                // Prefer the singular when the page uses both.
                if spelling[term].map({ word.count < $0.count }) ?? true { spelling[term] = word }
            }
            for (term, count) in counts {
                scores[term, default: 0] += source.weight * (1 + log(Double(count)))
                places[term, default: 0] += 1
            }
        }
        return scores.filter { places[$0.key, default: 0] >= 2 }
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(limit).compactMap { spelling[$0.key] }
    }

    private static func nouns(in text: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        var nouns: [String] = []
        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass,
            options: [.omitWhitespace, .omitPunctuation, .omitOther]
        ) { tag, range in
            if tag == .noun { nouns.append(String(text[range])) }
            return true
        }
        return nouns
    }

    private static func isTaggable(_ word: String) -> Bool {
        (3...24).contains(word.count) && !TagText.stopWords.contains(word) && !word.contains(where: \.isNumber)
            && word.allSatisfy { $0.isLetter || $0 == "-" }
    }
}
