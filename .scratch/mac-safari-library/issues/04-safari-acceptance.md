# Acceptance pass in Safari

Status: ready-for-human
Type: task
Blocked by: 03

Work through "Library page in Safari (Mac)" in `docs/setup/manual-test-plan.md`. These things haven't been seen in Safari yet, so watch for them:

- **Starting the app from the extension:** it should start hidden, sync, and not take the focus. Is its Dock icon fine, or should it be a menu bar app?
- **Export and copy:** a download from an extension page, and the clipboard.
- **A large library:** how long `library` takes with a few thousand saves, and whether asking every ten seconds shows up in Activity Monitor.
- **The extension's process:** it no longer suspends the store on macOS, because the page's messages overlap.

## Comments
