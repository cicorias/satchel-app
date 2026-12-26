# Send saves to email or a notification

Status: wontfix
Type: task
Blocked by: -

Deliver saved links to your own email, or as a notification, as well as to the library. Expanded from idea 8 on 2026-12-26.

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

## Answer

Won't do. Shawn closed this on 2026-12-26 as not possible: Satchel has no server to send from, and iOS doesn't let an app send mail from the built-in Mail screen without a tap. The routes that remain are manual, depend on a Shortcuts automation you build yourself, or need Satchel to hold access to your mail account. The tables above are kept in case the idea comes back.

## Comments
