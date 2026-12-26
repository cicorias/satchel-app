# Mac App Store release

Status: needs-triage
Type: task
Blocked by: 04

- **Human:** add the macOS platform to the existing app in App Store Connect, with Mac screenshots and review notes on turning the extension on.
- **Agent:** `deploy:mac-archive` and `deploy:mac-upload`, like the iPhone scripts. Check that the Release build's `aps-environment` and CloudKit environment are Production.
- **Decide:** whether the Mac and iPhone apps are released together, since they share one version (ADR-0015).

## Comments
