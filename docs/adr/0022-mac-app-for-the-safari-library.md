# ADR-0022: A small Mac app carries the full-page library in Safari

- **Status:** Accepted
- **Amends:** [ADR-0011](0011-delivery-order-iphone-first.md) (the Mac app comes before Chrome and Edge) and [ADR-0007](0007-safari-native-saves.md) (native messages also read and edit the library)
- **Date:** 2026-12-26

## Context

The user wants a full browser page for viewing and editing saves, in Safari first and Chrome second (`.scratch/ideas/issues/03-extension-library-manager.md`). On iPhone and iPad the app is the library, so the page is for the Mac. Safari on the Mac only loads an extension that comes [inside a macOS or Mac Catalyst app](https://developer.apple.com/documentation/safariservices/distributing-your-safari-web-extension), and Satchel had no Mac app. ADR-0011 put it after Chrome and Edge.

The ticket left open where the page gets its data: from the native handler, or by making the Mac app the library and having the extension open it.

## Decision

- **Order:** the Mac app and its Safari extension come before Phase 2 (Chrome and Edge). The user chose this on 2026-12-26.
- **One library page for every browser**, in `apps/extension/src/library`. It knows only the `LibraryAccess` interface (spec §9.1.3). Safari implements it with native messages. Chrome and Edge will implement it over IndexedDB and CloudKit Web Services.
- **A small native Mac app** (`SatchelMac`). It holds the extension, runs the sync, and has one window with the extension's state and iCloud's. It doesn't repeat the library. It uses the iPhone app's bundle IDs, so both can share one App Store listing.
- **The page starts the app.** Only the app runs CKSyncEngine (spec §9.2.3), so the handler starts it, hidden, when a library page opens. The page asks for changes every ten seconds while it's in view, and gets the library again only if its revision changed.
- **Edits are changes, not whole items** (`ItemEdit`: a new title or note, tags to add, tags to remove). The rules are `applyEdit` in `packages/model`. The handler applies an edit to the local store, then to a fresh copy of the CloudKit record, and writes back only the fields an edit can touch.

## Consequences

- An edit from a Mac that hasn't synced for a while doesn't undo what another device did. A tag can be removed for good, which a merge would bring back (§7.3 unions tags).
- An edited title or note lasts until the page is saved again. Then the newer capture's title wins, as §7.3 already says. Keeping an edited title would take a permanent CloudKit field, so it waits until someone needs it.
- While an item has an unsent change, its edits wait for the app's sync, which merges the item as a whole. A tag removed that way can come back if another device changed the item in the meantime.
- Satchel shows in the Dock after a library page has started it, until the user quits it.
- CI only compiles the Mac app. macOS won't run an app with iCloud entitlements unless a development certificate signed it, so running it needs the developer's Mac.
- The iPhone targets, archive, and upload don't change.

## Alternatives considered

- *The Mac app as the library, opened by the extension:* less messaging code, but a second library UI to build and keep in step, and not the browser page that was asked for.
- *Mac Catalyst:* reuses the iPhone app's views, but brings a whole second library along with them and iPhone conventions to undo. The Mac app needs one window.
- *Chrome first:* no app needed, but it depends on Phase 2's sign-in and storage, and the user asked for Safari first.
- *Syncing from the extension:* two CKSyncEngines on one store compete (spec §9.2.3).
