# The Mac app that carries the extension

Status: claimed
Type: task
Blocked by: 01

`SatchelMac` and `SatchelSafariMac` in `apple/project.yml`, per ADR-0022. PR #37.

## Answer

- **App:** `apple/SatchelMac`, one window. It syncs at launch, when it comes forward, and on pushes, and keeps running when the window is closed.
- **Extension:** the same handler source and web build as on iPhone. Opening a library page starts the app out of sight.
- **Build:** `mise run build:mac` (unsigned, also in CI) and `mise run run:mac` (signed for development).
- **Not checked yet:** anything that needs the app to run. See 03 and 04.

## Comments
