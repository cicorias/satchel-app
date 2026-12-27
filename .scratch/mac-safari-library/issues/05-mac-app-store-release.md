# Mac App Store release

Status: claimed
Type: task
Blocked by: 03

The user asked on 2026-12-26 for both apps to be made ready for publication, and for the listings to point to each other.

- **One listing:** the Mac app is a second platform on the existing App Store entry (universal purchase). Each platform's description mentions the other, and its last screenshot shows both. Apple's [screenshot guidance](https://developer.apple.com/help/app-review/guideline-reference/2-3-3-screenshots) allows that while more than half of each set shows the app on its own device.
- **Together:** the iPhone version's text and last screenshot mention the Mac, so both versions are submitted together, with manual release, and released once both are approved.
- **Agent:** `deploy:mac-archive` and `deploy:mac-upload`, the store text, the screenshots, and a check that the exported app uses the Production push and CloudKit environments.
- **Human:** add the macOS platform (`docs/setup/apple.md` §6), upload, check both builds in TestFlight, and submit.
- **Review risk:** guideline 2.4.5(iii) limits apps that start by themselves. Opening the library page starts the app, which the app's window and the review notes both say. If Apple objects, drop `startApp()` and have the page ask the user to open Satchel.

## Comments
