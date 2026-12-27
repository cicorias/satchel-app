import Foundation

/// An edit made in a library view (FR-16), as `applyEdit` in `packages/model/src/edit.ts` takes it. A field left `nil`
/// stays as it is. Tags are changes rather than a whole list, so an edit made from an out-of-date view never undoes
/// tags that another device added. The rules run in JavaScriptCore (`SatchelModel.apply`, ADR-0020).
public struct ItemEdit: Codable, Sendable, Equatable {
    /// Not blank.
    public var title: String?
    /// Blank clears the note.
    public var note: String?
    public var addTags: [String]?
    public var removeTags: [String]?

    public init(title: String? = nil, note: String? = nil, addTags: [String]? = nil, removeTags: [String]? = nil) {
        self.title = title
        self.note = note
        self.addTags = addTags
        self.removeTags = removeTags
    }
}
