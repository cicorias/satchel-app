# Full-page library in Safari on the Mac

Source: idea 3 (`../ideas/issues/03-extension-library-manager.md`), `docs/spec.md` FR-7, FR-16, §7.3, §9.1.1, §9.1.3, §9.2, and ADR-0022. Chrome and Edge come second, with Phase 2.

## How the pieces fit

```text
Safari on the Mac                                Satchel.app (SatchelMac)
  library.html ── LibraryAccess                    CKSyncEngine ⇄ CloudKit "Library" zone
    native messages ─▶ SatchelSafariMac handler      one window: extension and iCloud status
      SatchelKit.Store (GRDB, App Group)  ◀──▶     SatchelKit.Store
      edits also go to CloudKit right away
      opening the page starts the app, hidden
```

## Tickets

| # | Ticket | Blocked by |
|---|---|---|
| 01 | The library page and the messages behind it | - |
| 02 | The Mac app that carries the extension | 01 |
| 03 | First run on a Mac: signing, then the extension in Safari (yours) | 02 |
| 04 | Acceptance pass in Safari, and what it turns up | 03 |
| 05 | Mac App Store release | 04 |

## Acceptance criteria

- [ ] The Safari extension saves links and pages on the Mac.
- [ ] The library page lists, searches, filters, and shows every save, and edits titles, notes, and tags.
- [ ] An edit made on the Mac appears on the iPhone, and a save made on the iPhone appears in the page.
- [ ] Edits made with no network sync once the Mac is back online.
