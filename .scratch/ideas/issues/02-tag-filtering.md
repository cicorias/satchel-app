# Tag filtering in the library

Status: resolved
Type: prototype
Blocked by: -

Filter the library by one or more tags combined with free-text search. This extends FR-7 and the "filters by tag and kind" line in spec §9.2.4. Expanded from idea 2 on 2026-10-25.

## Decisions so far

- **Layout (iPhone):** a horizontally scrolling chip bar under the search field. Selected tags move to the front with a ✕ to remove them.

  ```
  ┌─────────────────────────────┐
  │ 🔍 Search                   │
  │ [swift ✕][ios ✕] cloudkit ai│
  ├─────────────────────────────┤
  │ How CloudKit Sync Works     │
  │ example.com · swift ios     │
  └─────────────────────────────┘
  ```

- **Logic:** AND only. Each tag narrows the results, and free text narrows them further.
- **Narrowing:** after a selection, the bar shows only tags that appear on the matching items, with counts (`ios 12`), so a filter can never return zero results.
- **Order:** unselected tags by item count in the current results.
- **Other facets:** kind (link/page), site/domain, untagged, and date range (this week, this month, custom). They're reached from a filter button next to the search field. Active facets appear as chips in the same bar (`[page ✕]`, `[this month ✕]`).
- **Tap to filter:** tapping a tag on a row or in the detail view adds it to the active filter. Tapping a site name filters to that site.

## Prototype questions

- Does a single chip bar stay readable with tags and facets mixed together, or should facets get their own row?
- What happens to the selection after a search returns no matches?
- Untagged combined with tags is a contradiction. Should one disable the other?
- Does the filter state survive leaving the screen? Relaunching the app?

## Notes

- The same filter rules should apply in the extension's library manager (idea 3). Define the rules once, in `packages/model` or alongside it, and run them on iOS through JavaScriptCore (ADR-0020).
- Saved filters ("smart collections") are a separate idea (5).

## Prototype answers

Prototype: https://claude.ai/artifact/Y1nPA6Y5AZsaaCbhYd97v9 (layouts A and B side by side; private to the user). Built as A on 2026-12-26; the user chose to ship it in 2026.12.0.

- **One bar or two rows:** one bar (A). Facet chips are dark and square, tag chips round and tinted, so they read apart. B's second row cost list height even when only tags were in use.
- **A search with no matches:** the selection stays, and a button shows what the text finds without the filters.
- **Untagged and tags:** no special case. The counts disable whichever choice would leave nothing.
- **Filter state:** survives opening an item. A relaunch starts clean.

## Answer

- **Rules:** `filterLibrary` in `packages/model/src/filter.ts`, run on iOS through `SatchelModel.filter` (ADR-0020). Text search stays in each client; the filter narrows what it found. Vectors in `fixtures/model/vectors/filter.json`.
- **Sites** are hosts (`siteOf`), since site names can be missing or shared.
- **Dates** use `createdAt`. "This week" and "this month" are calendar periods, worked out by the client.
- **iPhone:** `FilterBar` (chips), `FilterSheet` (facets with counts), tappable tags and sites on rows and in the detail view. The filter button is in the navigation bar, because SwiftUI has no place for it beside the search field.
- **Not done here:** the extension's library page (idea 3) uses the same rules.

## Comments

**2026-12-26, simulator check (iOS 27.3; iPhone 17, 18 Pro, Air):** the library UI tests and a check by hand pass. Two small things are left: a tap in a row's left margin beside the site name filters by site instead of opening the item, and VoiceOver lists an extra action named after the row's title, which does the same as the default one.
