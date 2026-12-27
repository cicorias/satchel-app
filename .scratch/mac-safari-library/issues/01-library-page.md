# The library page and the messages behind it

Status: resolved
Type: task
Blocked by: -

A tab in the extension with a sidebar of tags and facets, the list, and a detail pane that edits the title, note, and tags and shows the rendered page. The rules are `filterLibrary` and `applyEdit` in `packages/model`. PR #37.

## Answer

- **Page:** `apps/extension/src/library`, tested in jsdom over an in-memory library (`test/page.test.ts`). Search, filters, and the open save are kept in the URL's hash, so a reload keeps them.
- **Data:** `LibraryAccess` (`src/platform/types.ts`). Safari's five native messages are documented on `ExtensionMessageHandler`.
- **Edits:** sent as changes and applied to the server's own copy of the record (ADR-0022).
- **iPhone and iPad:** `platform.library` is null, so the popup doesn't offer the page.

## Comments
