# First update after release 1

Status: ready-for-human
Type: task
Blocked by: 08

Release 1 shipped build 61 (2026.10.0). This list is what's waiting for the next build:

- **Fix: the open library didn't show saves from the extensions.** If a save came from the share sheet or the Safari extension while Satchel was in the background, the library showed it only after a relaunch. The fix is on `main` (`Store.resume()` refreshes every store; `StoreTests.resumingRefreshesObservations`). It was found while recording the app preview.
- **Liquid Glass icon:** PR #23, merged on 2026-12-26 after release 1 was approved.
- **Tag filtering:** PR #36, added to this update by the user on 2026-12-26. It moves the filter button and always shows the search field, so check whether the App Store screenshots need re-rendering (`mise run art:screenshots`).
- **Tag suggestions:** PR #35, added to this update by the user on 2026-12-26. It hasn't run on a real iPhone, so it has its own TestFlight check below.
- **App preview video:** `mise run art:preview` makes `apple/build/preview/app-preview-886x1920.mp4`. Upload it in the large-display iPhone slot with the next version, if it isn't already uploaded.
- **Version:** `2026.12.0`, set in `config/app.config.json` and each `package.json`. If the build is cut in January, change it to `2027.1.0` first (ADR-0015).
- **Fix: one image twice in a row in a saved page** (Phase 3 ticket 08's notes). See the comment below.

**Cut the build only after PRs #34, #35, and #36 are all on `main`.** Done: see build 79 in the comments.

To ship it: `mise run deploy:ios-archive` and `deploy:ios-upload`, the TestFlight check below, then a new version `2026.12.0` in App Store Connect with the text from `store/app-store/listing.md`. Since release 1, "What's new" and the filter line in the description changed.

**TestFlight check for tag suggestions:** use a page like ones you've already tagged. Do this once from Safari's share sheet and once from the Safari extension's popup.
- Tag chips appear under the Tags field.
- Tapping a chip adds the tag.
- Saving still works without tags.
- On an iPhone with Apple Intelligence, more chips may appear in the share sheet a moment later.

**Released together with the first Mac version** (2026-12-26): the text and the last screenshot mention the Mac. See `../../mac-safari-library/issues/05-mac-app-store-release.md`.

## Comments

2026-12-26: the duplicated image has two causes, both reproduced in Chromium with the capture bundle and covered by `fixtures/pages/lazy-images-after-load/`:
- **Lazy-load fallbacks:** once a page's lazy loader has run, the live image no longer looks like a placeholder, so capture kept both it and its `<noscript>` copy. `preprocessImages` now drops the copy.
- **Phone and desktop copies:** a page can hold the same image twice and hide one with CSS, which the cloned document doesn't have. `postprocessContent` now keeps one of two identical images in a row. Icons and runs of three or more are left alone.

The article from the original device check wasn't recorded, so that exact page hasn't been re-tested. Items that are already saved keep their body until they're saved again with Replace.

2026-12-26: **submit iPhone build 79**, uploaded from b13d812. It replaces 77, which doesn't have the share sheet fix (PR #40). TestFlight check for that fix: type a tag of your own in the share sheet, and the suggested tags stay. The Mac version is submitted with it, as build 78.
