# Generated summaries for links

Status: needs-triage
Type: task
Blocked by: 01

When a save has no metadata description, write a short summary on-device with Apple's Foundation Models, and backfill older items. Expanded from idea 9 on 2026-12-26. It waits for idea 1 because that spike picks and measures the shared engine.

Unlike ideas 1–7, this ticket didn't go through a question-and-answer pass. Everything under "Proposed" is a suggestion to accept or change.

## What exists today

- `description` comes from Open Graph, Twitter, `<meta>`, or JSON-LD (spec §4.2). If all are empty, the capture engine uses the first paragraph of at least 80 characters (§4.3).
- **Nothing records which source was used.** An excerpt looks the same as a real description, so a backfill can find items with an empty description but not items whose description is only an excerpt.
- Links shared from other apps are filled in later by `Enricher` in the host app, which reads metadata only and not the page's text.

## Proposed

- **After the excerpt, not instead of it** (idea 9's open question). The excerpt stays as the instant result at save time, and a summary replaces it later. The capture engine has to give identical output on every platform (§1.1), so generation stays out of `packages/capture`.
- **Never replace a real description.** Only an excerpt or an empty description can be replaced.
- **Record the source:** a new optional field, `descriptionSource`: `metadata`, `excerpt`, or `generated`. Older items have none, which means unknown.
- **Where it runs:** a step after enrichment in the host app, after sync, one item at a time. Not in the Share Extension or the Safari extension: Apple says background processes on battery are [rate limited, and Safari extensions count as background](https://developer.apple.com/forums/thread/789788).
- **Input:** a page uses its saved Markdown. A link needs its page text, so the loader would also return the extracted body. Skip the item when there's too little text to summarize.
- **Size:** the model's context window is [4,096 tokens, at 3–4 characters each in English](https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window). Use the start of the article, measured with the token counter, in one request. The output is one or two sentences within the 300-character limit (§4.2), in the page's language.
- **When the model can't run** (no Apple Intelligence, turned off, unsupported language, or a refusal): keep the excerpt and show no error. Back off when rate limited.
- **Other devices:** the summary syncs like any description, so it also appears on devices that can't generate one, and later in Chrome and Edge.
- **In the UI:** a small "Summary" mark in the detail view, with Regenerate.
- **Backfill:** started from Settings, with progress and a stop button. It covers empty descriptions first.
- **On-device only.** No Private Cloud Compute and no other cloud model, as in idea 1.

## Open questions

- **On by default?** Proposed: on for new saves where the device supports it, with a switch in Settings. Backfill always starts by hand.
- **Older excerpts:** items saved before `descriptionSource` existed can't be told apart from ones with real descriptions. Leave them alone, or re-read each page to find out? Re-reading makes one request per link.
- **Removing a summary:** an empty value never overwrites a non-empty one (§7.3), so "remove" needs its own rule. Is Regenerate enough?
- **Pages too:** idea 9 says links, but pages have the same gap and are easier, since the text is already saved. Proposed: both.

## Before building

- **Merge rule (§7.3):** today the newer capture's description wins, so re-saving a link would replace a summary with an excerpt. It needs a rank: `metadata`, then `generated`, then `excerpt`, with the newer one winning a tie. It goes in `packages/model` with tests, and iOS picks it up through JavaScriptCore (ADR-0020).
- **CloudKit schema:** `descriptionSource` needs a column in `apple/CloudKit/Satchel.ckdb`, `ItemRecordMapper`, and §8.2. Production fields are permanent. Idea 1 needs a provenance field for tags, so design and deploy the two together. The Production deploy is yours to do.
- **ADR:** the data-model change and generated content in the library need one.
- **Privacy text:** `site/privacy.html` says a link's page is downloaded once. Re-reading pages for summaries changes that.
- **Untrusted input:** page text can contain instructions aimed at the model. Give the model no tools, and treat its output as plain text.

## How to judge

About 30 saves without a metadata description: news, documentation, a product page, a forum thread, a very short page, and one that isn't in English. You compare each summary with its excerpt and mark better, same, worse, or wrong. Don't ship if any summary states something the page doesn't say. Also report the time per item, and how many items a backfill finishes before it's rate limited.

## Done when

- A link with no metadata description shows its excerpt at once and a marked summary after the host app runs.
- A real description is never replaced, and re-saving doesn't turn a summary back into an excerpt (tests in `packages/model`).
- With the model unavailable, everything behaves as it does today (tested with a fake generator, like `EnricherTests`).
- A backfill can be stopped and resumed without repeating finished items.

## Comments
