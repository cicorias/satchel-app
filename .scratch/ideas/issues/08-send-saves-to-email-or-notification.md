# Send saves to email or a notification

Status: needs-triage
Type: task
Blocked by: -

Deliver saved links to your own email, or as a notification, as well as to the library. Expanded from idea 8 on 2026-12-26.

Unlike ideas 1–7, this ticket didn't go through a question-and-answer pass. Everything under "Proposed" is a suggestion to accept or change.

## What the platform allows

There are no developer servers (spec §1.1, §11), so mail has to leave from the device or from your own account.

| Route | Sends without a tap? | Cost |
|---|---|---|
| Mail compose sheet, pre-filled ([`MFMailComposeViewController`](https://developer.apple.com/documentation/messageui/mfmailcomposeviewcontroller)) | No. You approve each message, and it needs a Mail account on the device. | Small |
| A Shortcuts action (App Intents) that returns your recent saves, for your own automation that ends in Send Email | Probably. A Time of Day automation can run on its own, and Send Email has a Show Compose Sheet switch. **VERIFY** on a device. | Medium |
| Your mail account through OAuth (Gmail, Microsoft Graph) | Yes | Large: tokens, a client per provider, and Google's app verification. It overlaps Phase 6. |
| SMTP with an app password | Yes | Satchel would hold a mail password. Not proposed. |

| Notification | How | Limits |
|---|---|---|
| "Saved on another device" | A CloudKit query subscription on new `Item` records, with visible text | Needs notification permission. CloudKit [leaves out the originating device "when appropriate"](https://developer.apple.com/documentation/cloudkit/ckquerysubscription) and coalesces pushes, so it isn't a guaranteed log. |
| Digest or reminder ("6 saves this week") | A local notification scheduled by the host app | The text is only as fresh as the app's last run, because iOS decides when background refresh happens. |

## Proposed

Three parts, each useful alone, in this order:

1. **Email this save:** an action in the detail view and the row menu. It opens the compose sheet addressed to you, with the title, URL, description, tags, and note. A page save attaches its `.md` export (FR-7). Your address is typed once in Settings and stays on that device.
2. **Shortcuts action, "Get Saves":** filters by date, tag, and kind, and returns the title, URL, description, and tags. This covers the automatic email digest without Satchel handling any mail credentials, and it also works with Reminders, Notes, and other apps.
3. **Weekly digest notification:** off by default, with a day and time. Tapping it opens the library filtered to that week. Permission is requested when you turn it on, never at launch.

**Out for now:**

- OAuth or SMTP sending.
- A notification for each save on the device that made it, since the save sheet already confirms it.
- Chrome and Edge. Their saves reach the digest through sync, and the extension would need another permission (spec §3.2).

## Open questions

- **What is it for?** The proposal assumes "remind me to read what I saved". If you want a copy of every save in your inbox the moment you save it, parts 1 and 2 don't do that, and OAuth is the only fully automatic route.
- **Notify on saves from another device?** Useful once Chrome and Edge ship, but noisy if you save a lot. Off by default, or leave it out?
- **Digest contents:** everything saved that week, or only what you haven't opened? "Unopened" needs a new synced field, because the model doesn't record opens.
- **More than one recipient?** Sending to other people is closer to sharing, which is out of scope for v1 (spec §1.2).

## Before building

- **Spec and privacy text:** §11 says data flows only between your devices and your provider, and `site/privacy.html` says the same. Emailing a save sends it to your mail provider, so both need a line.
- **Sync:** `CKSyncEngine` already manages its own CloudKit subscription. If the "another device" notification is accepted, check on two devices that a second, visible subscription doesn't disturb it.

## Done when

- Emailing a link and a page from the detail view opens a correct, pre-filled message. The action is hidden or explained when the device can't send mail.
- A Time of Day automation built on "Get Saves" emails the last 7 days without a tap, or this ticket records why it can't.
- The digest fires at the chosen time with the right count, opens the filtered library, and stops when it's turned off.

## Comments
