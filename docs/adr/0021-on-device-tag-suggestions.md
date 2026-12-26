# ADR-0021: Tag suggestions from the user's own history, with Apple's on-device model as a supplement

- **Status:** Accepted
- **Date:** 2026-12-26

**Context.** Satchel should suggest tags as links and pages are saved (FR-15, `.scratch/ideas/issues/01-auto-tagging.md`). Nothing about a save may leave the user's devices (ADR-0006, spec §11). Suggestions have to appear in the Share Extension and in the Safari extension's popup, where memory and time are tight, and on every iPhone that runs iOS 26, not only those with Apple Intelligence.

**Decision.** Two engines, both in `SatchelKit/Tagging`:
- **History and words (`TagSuggester`), everywhere.** Tags in use score from three signals: the tag's words appear in the page, the site usually gets the tag, and the page's words usually go with the tag. The history is read from the local store each time and never stored elsewhere.
- **Apple's on-device model (`LanguageModelTagger`), in the Share Extension only.** When the first engine finds fewer than five tags, the model picks more from the tags in use. Guided generation limits it to that list. Its tags are added after the ones already shown, so chips don't move.
- **New tags** are at most two, from keywords that appear in more than one place on the page (`NLTagger` nouns), and are marked with a plus sign.
- **At most five suggestions.** Nothing is applied without a tap.

**Measurements** (2026-12-26). Each item's tags were hidden and suggested from the other 59 (`MODEL=1 mise run report:tag-suggestions`). MacBook with M5 Pro, macOS 27.3.1, debug build:

| Engine | Tags recovered | Suggestions that were right | Items with a hit | Median | Slowest |
|---|---|---|---|---|---|
| History and words | 57% (60/105) | 82% (60/73) | 71% | 2 ms | 7 ms |
| Sentence embeddings (`NLEmbedding`) | 9% (10/105) | 17% (10/58) | 15% | 589 ms | 702 ms |
| On-device model | 63% (67/105) | 68% (67/98) | 85% | 503 ms | 1200 ms |
| **Both** (this decision, in the share sheet) | 80% (85/105) | 69% (85/123) | 91% | 547 ms | 787 ms |

- **The library is made up** (`fixtures/tagging/library.json`), its tags were written by the same author as the engine, and the score threshold was chosen on it. Read the table as a comparison between engines, not as a prediction for a real library. `LIBRARY=<file>` scores another one.
- **Refusals:** the model refused 2 of the 60 harmless pages as unsafe ("Passkeys, step by step" and "My three-season kit under 5 kg").
- **New tags from the model were poor:** it nearly always offered one, such as `late`, `night`, or `diagnosis`. They aren't used.
- **Not measured:** time and memory on an iPhone, and how the model behaves in the background.

- **Together,** the model's additions were right half the time: 25 more right tags and 25 more wrong ones. That's acceptable only because a wrong chip costs nothing until it's tapped.

**Reasons.**
- History and words is right more often, instant, and works on every device, so it can stand alone.
- The model finds tags for pages that share no words with earlier saves, which is where the first engine finds nothing.
- The Safari popup talks to a background process. Apple says the model is rate limited there on battery ([forum thread 789788](https://developer.apple.com/forums/thread/789788)), so the popup doesn't use it.
- The model runs in a system process and doesn't count toward an extension's memory limit ([forum thread 833575](https://developer.apple.com/forums/thread/833575)).

**Consequences.**
- ✅ No new dependency, no network use, and no change to the Item model or the CloudKit schema.
- ⚠️ The engines are Swift, not part of the shared TypeScript model (ADR-0020), because they use Apple frameworks. They don't affect IDs or merging, so a difference between platforms is harmless. Chrome and Edge show no suggestions until they get an engine.
- ⚠️ Apple updates the model with iOS, so its picks can change between releases. Run the comparison again after a major update.
- ⚠️ Applying tags without a tap needs a record of which tags were applied automatically. That is a permanent CloudKit field and a separate decision, and it should not reuse the model's additions without a stricter rule. Until then, history contains only tags the user chose.

**Alternatives considered.**
- *The model alone:* unavailable on many iOS 26 devices, slower, and less precise.
- *Sentence embeddings:* recovered few tags and were slow without a cache.
- *Cloud models:* ruled out by ADR-0006 and spec §11.
