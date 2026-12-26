import Foundation

/// Turns text and tags into comparable terms.
enum TagText {
    /// The words of `text`, lowercased, without diacritics, stop words, or plural endings, in order. Splits on ICU
    /// word boundaries, so languages written without spaces work too.
    static func terms(_ text: String) -> [String] {
        words(text).filter { !stopWords.contains($0) && !isNumber($0) }.map(stem)
    }

    /// The words of `text`, lowercased and without diacritics.
    static func words(_ text: String) -> [String] {
        var words: [String] = []
        // Hyphens and underscores separate words in tags and URL paths; ICU keeps underscores inside a word.
        let text = text.replacing("_", with: " ")
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, _, _, _ in
            if let word { words.append(fold(word)) }
        }
        return words
    }

    /// The tag's words as stems. Keeps stop words and numbers, since the user chose them.
    static func tagTerms(_ tag: String) -> [String] { words(tag).map(stem) }

    /// One spelling for `machine-learning`, `machine learning`, and `MachineLearning`, for matching a generated tag
    /// to one in use. Symbols stay, so `c`, `c++`, and `c#` differ.
    static func key(_ tag: String) -> String {
        fold(tag).split { $0.isWhitespace || $0 == "-" || $0 == "_" }.map { stem(String($0)) }.joined()
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }

    /// Drops an English plural ending. Only needs to treat both sides of a comparison the same way.
    static func stem(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !unstemmed.contains(word) else { return word }
        if word.hasSuffix("ss") || word.hasSuffix("us") || word.hasSuffix("is") { return word }
        if word.hasSuffix("ies"), word.count > 4 { return word.dropLast(3) + "y" }
        for ending in ["sses", "xes", "ches", "shes"] where word.hasSuffix(ending) { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }

    static func host(of url: String) -> String? {
        guard let host = URLComponents(string: url)?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    static func isNumber(_ word: String) -> Bool { word.allSatisfy(\.isNumber) }

    /// `news` isn't the plural of `new`.
    private static let unstemmed: Set<String> = ["news"]

    static let stopWords: Set<String> = Set(
        """
        a about after all also an and any are as at be been before best but by can could day did do does every first
        for from get had has have he her here his how i if in into is it its just know last like made make many may me
        more most my need new no not now of off on one only or other our out over part she should so some than that the
        their them then there these they thing things this those through time to top two under up us use used using very
        via was way we week were what when where which while who why will with without work would year you your
        com www http https html index page post posts blog article articles
        """.split(whereSeparator: \.isWhitespace).map(String.init))
}
