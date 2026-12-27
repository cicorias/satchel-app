# First run on a Mac

Status: ready-for-human
Type: task
Blocked by: 02

Follow `docs/setup/apple.md` §6: `mise run run:mac`, then turn the extension on in Safari. It needs your signing identity and your iCloud account, so CI can't do it.

Done when the Satchel window says that the extension is on and the library syncs, and **Open library** in the popup shows a save made on that Mac.

## Comments

**2026-12-26, first signed run (arrakis):** the app is signed, stays open, and syncs. It took three fixes or steps:
- The Account Holder had to accept Apple's updated Program License Agreement.
- `scripts/build/mac.sh` needed `-allowProvisioningDeviceRegistration` to register the Mac.
- The app crashed at launch in the callback of `getStateOfSafariExtension`, which Safari calls off the main thread. The async version doesn't.

Still open: turning the extension on, and the library page in Safari.
