# Company admin invites by WhatsApp, SMS or email (TAS-1192)

One link for every channel: `/finish-signup?inviteId=<id>` on the admin website.

## How it works
1. The admin website writes `invites/{id}` with `channel` (`email` | `sms` | `whatsapp`) and a normalized `phoneNumber`. WhatsApp / SMS are for `company-admin` only and carry no email. An invite without `channel` is an older one and behaves as before.
2. `onInviteCreated` (web repo, codebase `default`) sends an email as before, or queues `outbound_messages/{id}`. `sendOutboundMessage` (this repo) sends it and writes `delivery.state` on the invite: `queued`, `sent`, `failed` or `not_configured`.
3. For a WhatsApp / SMS invite the page calls `requestInviteCode`, then `registerInvitedAdmin` with the code. The account gets an internal email `inv-<hash>@phone.tashil.invalid`, which the page gets back as `loginEmail`. `claimInvite` accepts only the account made after a right code.
4. The app signs in by phone as always: `staffPhoneLookup` returns the internal email. Never show that email and never mail it (`isPhoneLoginEmail`).
5. Forgotten password: `requestStaffPasswordReset` sends a code to the phone when the account has no email; `completePhonePasswordReset` sets the new password (web page `/phone-reset`).

Codes: 6 digits, 10 minutes, 5 tries, 5 sends an hour per invite and per phone. Only a salted hash is stored (`phone_codes`, closed to clients).

## Providers
Lines in `functions/.env.<project>` (not secret). A channel with no line is off.

| Line | Values |
| --- | --- |
| `SMS_PROVIDER` | `smsmisr`, or `fake` (tashil-dev only) |
| `SMSMISR_SENDER` | the approved sender name, exact capitals |
| `WHATSAPP_PROVIDER` | `whatsapp_cloud`, or `fake` (tashil-dev only) |
| `WHATSAPP_PHONE_NUMBER_ID` | from the WhatsApp Business account |
| `WHATSAPP_INVITE_TEMPLATE` | approved utility template, body values: 1 company, 2 link |
| `WHATSAPP_CODE_TEMPLATE` | approved authentication template with a copy-code button |
| `WHATSAPP_TEMPLATE_LANG` | template language code as shown in WhatsApp Manager (default `ar`) |

Secrets, in Secret Manager only: `SMSMISR_CLIENT_ID`, `SMSMISR_API_KEY`, `WHATSAPP_TOKEN`. They are bound only when their provider is on, so create them before changing the line, then deploy `requestInviteCode`, `sendOutboundMessage` and `requestStaffPasswordReset` by name.

`fake` sends nothing: the text goes to `fake_outbound_messages`. A number ending in `0000` is refused, to try the failed state.

The request shapes follow SMS Misr API v2 (`beta.smsmisr.com/developers/messaging`) and the WhatsApp Cloud API, but neither has been tried with a real account.

## The link inside the app (TAS-1207)
`/finish-signup?inviteId=…` has a screen in the app (`lib/features/auth/presentation/pages/invite_signup_screen.dart`). It is used only when the Remote Config key `invite_app_signup_enabled` is `true`; the key is not published, so it is off. The web page opens in the app's web view instead when the switch is off, for a chain admin, for an old invite without a channel, or while someone is signed in.

Android: the App Link filter is in the manifest (`inviteLinkHost` per flavor). Firebase Hosting serves `/.well-known/assetlinks.json` by itself from the fingerprints registered for the Android app in the Firebase project (never add that file to the website: it would replace it). Check that the Play app-signing SHA-256 is one of them; if not, add it in Firebase project settings.

iPhone: not wired yet, the link stays in the browser. It needs, in one change: (Firebase already serves `apple-app-site-association`) Associated Domains on the App ID in the Apple account, `com.apple.developer.associated-domains` = `applinks:tashil.sw-point.com` in `ios/Runner/Runner.entitlements`, and a scene delegate that passes only an https `/finish-signup` link to the router. `FlutterDeepLinkingEnabled` must stay `false` (TAS-1014: the Firebase reCAPTCHA return URL would reach the router).
