# Mac App Store release

Status: ready-for-human
Type: task
Blocked by: 03

The user asked on 2026-12-26 for both apps to be made ready for publication, and for the listings to point to each other.

- **One listing:** the Mac app is a second platform on the existing App Store entry (universal purchase). Each platform's description mentions the other, and its last screenshot shows both. Apple's [screenshot guidance](https://developer.apple.com/help/app-review/guideline-reference/2-3-3-screenshots) allows that while more than half of each set shows the app on its own device.
- **Together:** the iPhone version's text and last screenshot mention the Mac, so both versions are submitted together, with manual release, and released once both are approved.
- **Agent:** `deploy:mac-archive` and `deploy:mac-upload`, the store text, the screenshots, and a check that the exported app uses the Production push and CloudKit environments.
- **Human:** add the macOS platform (`docs/setup/apple.md` §6), upload, check both builds in TestFlight, and submit.
- **Review risk:** guideline 2.4.5(iii) limits apps that start by themselves. Opening the library page starts the app, which the app's window and the review notes both say. If Apple objects, drop `startApp()` and have the page ask the user to open Satchel.

## Comments

2026-12-26: the agent's part is done. Both apps are archived and exported as **build 77** of 2026.12.0, from commit e2a8550 (the commits after it change only store artwork and this file):
- **Checked on the exports:** both are signed, and they use the Production push and CloudKit environments and the shared App Group. The Mac app is sandboxed, has its icon, and runs on Apple silicon and Intel.
- **Screenshots:** four for each platform, rendered on a Mac. They have an opaque alpha channel, as release 1's did. If App Store Connect refuses the Mac ones for that, flatten them.
- **Nothing is uploaded.** Upload these builds, or check the build number before making new ones: it's the commit count, so an archive from `main` right after the squash merge is also 77.

2026-12-26: the iPhone build 77 is uploaded. App Store Connect refused the Mac build 77 ("Bad CFBundleExecutable … in the nested bundle SatchelSafari"), because the extension's Resources held the iPhone extension's `Info.plist`. `apple/project.yml` leaves it out now, and `mac-archive.sh` checks for it. The Mac build is **78**, so the two platforms have different build numbers, which Apple allows. The user added the macOS platform the same day.

2026-12-26: uploaded, and waiting for the user's TestFlight check and submission: **Mac build 78** and **iPhone build 79**. Xcode's own sign-in is enough to upload (`xcodebuild -exportArchive` with `destination` set to `upload`), so no API key is needed. The Mac has to be unlocked for it.
