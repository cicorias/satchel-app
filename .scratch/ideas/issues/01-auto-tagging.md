# Auto-tagging spike

Status: claimed
Type: research
Blocked by: -

Suggest tags for link and page saves, and optionally apply them in the background, with everything running on-device. Expanded from idea 1 on 2026-10-25.

## Behavior

- **At save:** up to 5 suggested tags appear as chips in the save sheet or popup. Tapping a chip accepts it. One-tap save without tags still works (FR-5).
- **Background auto-tagging:** a toggle in the save sheet, on by default, that remembers the last choice on each device. When it's on, tags are applied after the save. This covers anything you didn't decide at save time.
- **Vocabulary:** prefer your existing tags, and allow 1–2 new ones, visually marked as new.
- **Provenance:** store which tags were auto-applied (a spec §7 data-model change). The UI shows them subtly and supports "accept all" and bulk removal.
- **Input text:**
  - At save, a link is tagged from its metadata: title, description, site name, URL path.
  - In the background, the page is fetched and its body is used too. A page save uses its body in both cases.
- **Backfill:** a run over items saved before auto-tagging existed, in the host app.

## Scope

- **In:** the iPhone app, the Share Extension, the Safari extension's save sheet (through native code), and backfilling the existing library.
- **Out for now:** Chrome and Edge (they'd need a different engine), and cloud models. The setting is on-device only (ADR-0006).

## Engines to compare

1. Apple Foundation Models: guided generation; check device support and whether it fits the Share Extension's memory budget.
2. NaturalLanguage embeddings: score the content against each existing tag.
3. Keyword extraction: NLTagger nouns and named entities, plus TF-IDF over the body. These are the candidates for new tags.
4. Site and domain rules, learned from your history (for example, github.com → `code`).

A combination is a valid outcome, for example rules and embeddings for existing tags plus keywords for new ones.

## How to judge

- **Test set:** about 50 items from your library. Hide their tags, run each engine, and score how many of your tags it recovers. You review its new-tag suggestions by eye.
- **Also report:** latency and peak memory in the Share Extension and the Safari extension handler, and which devices each engine supports. Mark which engines can run within the extension's time budget, and which have to run in the background in the host app.

## Answer

2026-12-26. The decision, scores, and limits are in [ADR-0021](../../../docs/adr/0021-on-device-tag-suggestions.md).

- **Engines:** the user's tagging history and the page's words come first, everywhere. In the share sheet, Apple's on-device model fills the places left. Sentence embeddings did poorly and are dropped.
- **Built:** suggestions at save time, in the Share Extension and the Safari popup (PR #35).
- **Scores on the made-up test set:** history and words recovered 57% of the hidden tags, and 82% of its suggestions were right. With the model added, 80% and 69%. That is too imprecise to apply tags without a tap, so background auto-tagging needs a stricter rule.
- **The test set was made up.** The ticket asked for about 50 items from the real library, which isn't reachable from a development machine. `LIBRARY=<file> mise run report:tag-suggestions` scores a real one.

**The model in the background (also needed by idea 9):**
- On an M5 Pro Mac, picking tags from a title and description took 0.5 s at the median and 1.2 s at most. It wasn't measured on an iPhone.
- It refused 2 of 60 harmless pages as unsafe, so every use needs a fallback.
- Apple says calls are rate limited when the process is in the background and the device is on battery ([forum thread 789788](https://developer.apple.com/forums/thread/789788)). One developer there hit the limit after 4 requests, 30 seconds apart. The current limit wasn't measured.

**Still to do:**
- Background auto-tagging with its toggle, "accept all", and bulk removal. It needs a synced field for which tags were applied automatically. CloudKit Production fields are permanent, so design it together with idea 9's proposed `descriptionSource`.
- Backfill of older items, after that.
- Measure time and memory on an iPhone, in the share sheet and in a background refresh.

## Comments
