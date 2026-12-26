import Foundation

/// A tag offered for a save (ADR-0021).
public struct TagSuggestion: Codable, Sendable, Equatable, Identifiable {
    public var tag: String
    /// No saved item has this tag yet; the UI marks it.
    public var isNew: Bool

    public var id: String { tag }

    public init(tag: String, isNew: Bool) {
        self.tag = tag
        self.isNew = isNew
    }
}

/// What a save is tagged from: its metadata, plus the Markdown body of a page.
public struct TagContent: Sendable, Equatable {
    public var url: String
    public var title: String
    public var description: String?
    public var siteName: String?
    public var body: String?

    /// How much of a body is read. The start of an article says what it's about, and a page can be 10 MB.
    static let bodyLimit = 4_000

    public init(url: String, title: String, description: String? = nil, siteName: String? = nil, body: String? = nil) {
        self.url = url
        self.title = title
        self.description = description
        self.siteName = siteName
        self.body = body.map { String($0.prefix(Self.bodyLimit)) }
    }

    public init(item: Item, body: String? = nil) {
        self.init(
            url: item.url, title: item.title, description: item.description, siteName: item.siteName, body: body)
    }

    /// The host without `www.`, the key for what a site is usually tagged.
    var host: String? { TagText.host(of: url) }

    /// The words of the URL's path, which often name the subject (`/swift/concurrency-basics`).
    var pathText: String {
        guard let path = URLComponents(string: url)?.path else { return "" }
        return path.replacing(/\.[a-z]{2,5}$/, with: "")
    }
}
