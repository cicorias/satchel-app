import Foundation

/// What the saved items say about how the user tags: which tags each site gets, and which words go with which tags.
/// Built from the store when a save sheet opens; it's never stored or sent anywhere.
public struct TagLibrary: Sendable {
    struct Uses: Sendable {
        /// Tagged items with this site or word.
        var items = 0
        var tags: [String: Int] = [:]
    }

    private(set) var itemCount = 0
    /// Items per tag.
    private(set) var tagCounts: [String: Int] = [:]
    private(set) var sites: [String: Uses] = [:]
    private(set) var terms: [String: Uses] = [:]
    /// The tag in use for each `TagText.key`; the most used spelling wins.
    private(set) var spellings: [String: String] = [:]

    /// - Parameter excluding: an item to leave out, so a re-save isn't judged by its own tags.
    public init(items: [Item] = [], excluding excluded: String? = nil) {
        for item in items where !item.tags.isEmpty && item.id != excluded { add(item) }
        for (tag, count) in tagCounts {
            let key = TagText.key(tag)
            if let other = spellings[key], (tagCounts[other] ?? 0, tag) > (count, other) { continue }
            spellings[key] = tag
        }
    }

    /// Tags in use, most used first.
    public var tags: [String] {
        tagCounts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    /// `tag` in the spelling already in use, if there is one.
    public func existing(_ tag: String) -> String? { spellings[TagText.key(tag)] }

    private mutating func add(_ item: Item) {
        itemCount += 1
        let tags = Set(item.tags)
        for tag in tags { tagCounts[tag, default: 0] += 1 }
        if let host = TagText.host(of: item.url) { sites[host, default: Uses()].add(tags) }
        let words = Set(TagText.terms(item.title) + TagText.terms(item.description ?? ""))
        for word in words { terms[word, default: Uses()].add(tags) }
    }
}

extension TagLibrary.Uses {
    fileprivate mutating func add(_ itemTags: Set<String>) {
        items += 1
        for tag in itemTags { tags[tag, default: 0] += 1 }
    }
}
