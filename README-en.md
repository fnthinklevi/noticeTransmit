<div align="center">

<img src="assets/app_icon.png" width="128" alt="NoticeTransmit">

# NoticeTransmit

**[English](README-en.md) / 中文**

A privacy-first Android notification forwarding and device collaboration tool. Three tracks:

- **Notification forwarding** — listen to the notification shade and deliver through 12 Webhook channel types, WeCom/Feishu self-built app channels, or SMTP mail
- **Fnthink Push** — direct device-to-device delivery keyed by address code and Ed25519 keys, with no third-party account required and no platform relay; signed and verifiable, with real delivery receipts. An optional account system (off by default) is only a control plane for device management, status viewing and the read-only web inbox
- **Remote Control** — issued from another paired device across three levels: L1 read-only basic status queries (granted by pairing), L2 app actions, and L3 system settings; item-by-item authorization, cancellable, with receipts

[![Flutter](https://badgen.net/badge/Flutter/3.50.4/02569B?icon=flutter)](https://flutter.dev/)
[![AGP](https://badgen.net/badge/AGP/9.5.3/3DDC84?icon=android)](https://developer.android.com/build/releases/gradle-plugin)
[![Gradle](https://badgen.net/badge/Gradle/9.9.4/02303A?icon=gradle)](https://gradle.org/)
[![Platform](https://badgen.net/badge/Platform/Android/3DDC84?icon=android)](#)
[![Version](https://badgen.net/badge/Version/1.6.14/007AFF?icon=android)](https://github.com/fnthinklevi/noticeTransmit/releases)
[![License](https://badgen.net/badge/License/Apache--2.0/green)](#license)

🌐 **Official site**: [notice.fnthink.top](https://notice.fnthink.top) · [notice.fnthink.com](https://notice.fnthink.com) — introduction, client download and admin console

🌐 **GitHub Pages**: [fnthinklevi.github.io/noticeTransmit](https://fnthinklevi.github.io/noticeTransmit/) — zero-ops static deployment (auto-syncs version config)

</div>

## Table of Contents

- [Introduction](#introduction)
- [Features](#features)
- [Fnthink Push](#fnthink-push)
- [Remote Control](#remote-control)
- [Technology Stack](#technology-stack)
- [Permission Description](#permission-description)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Quality & CI](#quality--ci)
- [Privacy Notice](#privacy-notice)
- [FAQ & Troubleshooting](#faq--troubleshooting)
- [Contribution](#contribution)
- [License](#license)

---

## Introduction

NoticeTransmit is a privacy-first Android notification forwarding and device collaboration tool (Flutter + Kotlin).

**Track 1 — Notification forwarding.** Listen to notification-shade messages and deliver them in real time through 12 Webhook channel types (Generic / WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord), WeCom & Feishu **self-built app channels**, or SMTP mail; the home-screen widget toggles push with one tap. Forwarded content always goes to channels you configured yourself — the developer never handles it.

**Track 2 — Fnthink Push.** Two devices talk directly after pairing, relying on device address codes and Ed25519 keys rather than a third-party account, with no platform relay; every message is signed with the sender's Ed25519 private key and verified by the receiver, and the server stores no plaintext body (undelivered bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry). A delivery state machine plus receipts make "sent" and "received" distinguishable. An optional account system (off by default) is only a control plane for device management, status viewing and the read-only web inbox.

**Track 3 — Remote Control.** Instructions issued from another paired device, managed in three levels: L1 read-only basic status queries (granted by pairing), L2 app actions (granted item by item), and L3 system settings (off by default, granted item by item). Every L2/L3 instruction has a cancellable delay window before execution (10 s by default, 0–60 configurable) and sends two-stage receipts afterwards; L1 queries take no arguments and need no credentials.

Fully bilingual (zh / en ARB with key parity enforced in CI). Apache License 2.0, free and ad-free.

---

## Features

### Listening & Recognition

- 🔔 **Notification Listening** — listen to notification messages from all apps on the system
- 📱 **Multi-type Recognition** — smart recognition of WeChat, QQ, SMS, phone calls, system notifications, etc.
- 📩 **SMS dual-path** — `SMS_RECEIVED` broadcast is the primary path, with an SMS-database ContentObserver catching messages the broadcast misses; both paths are deduplicated by content fingerprint so nothing is pushed twice; verification codes are extracted automatically and delivered as a dedicated field
- 📞 **Call recognition** — incoming-call state is monitored and pushed, optionally with a bilingual "SIM 1, Carrier" info line
- 🎛️ **Separate listener / call-SMS switches** — turning monitoring off now stops call and SMS forwarding; a "forward calls and SMS only" switch (off by default) keeps just those two chains
- 🎚️ **SIM filtering** — SIM-slot filtering shared by the SMS and call paths; auto-disabled on single-SIM devices
- 🛡️ **Listener Reliability** — fallback content extraction for conversation-style notifications whose body only exists in MessagingStyle; the dedup key includes the notification tag to avoid missed reads; warns "listener disconnected · notifications may be missed" and auto-rebinds when notification access is revoked; **after the OS recycles the service, startup re-scans still-visible notifications against a persisted watermark** (up to 6 hours back), greatly reducing missed notifications during long screen-off / background periods
- 🧷 **Persistent Notification Dedup** — ongoing / low-interruption silent notifications are tracked by package + tag + id and compared via a title / body / subtext fingerprint; when the content has not changed the notification is not forwarded again, and when it changes (e.g. earbud battery level) the fingerprint updates and the notification passes — stopping periodic refresh spam from persistent notification cards
- 🔋 **Custom Battery Reminders** — fully customizable battery rules (charging / discharging / level thresholds), add / edit / delete, swipe-left and long-press to delete
- 🌡️ **Device Temperature Push** — three independent dimensions (battery temperature / device overall temperature / screen temperature) with custom thresholds; 30-minute cooldown prevents repeated pushes from fluctuation; shares the same polling source with battery push (no conflict)

### Forwarding channel families

- 🔗 **Webhook, 12 types** — Generic / WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord; configure multiple channels at once, each with an independent on/off switch; hosted endpoints are auto-detected from the URL host, and for self-hosted ntfy / Gotify the manually chosen type is respected across save / send / test
- 🏢 **Self-built App Channels (WeCom / Feishu)** — an app-channel system independent of Webhooks: send as your own app by providing corpsecret / app_secret; WeCom can target touser / @all, Feishu can specify chat_id / open_id; the API base URL can point at self-hosted deployments; secrets are encrypted at rest and delivery / retry behave the same as Webhook channels; **built-in step-by-step setup guide** (tap "?" on a card for how to obtain corpid / AgentId / Secret or App ID / App Secret, plus notes); **layered list page** shows channel name, type and connection status at a glance
- 📧 **SMTP Email Push** — SMTP forwarding (SSL / STARTTLS), customizable subject and body templates
- 📨 **Fnthink Push channel** — a fourth forwarding family: multiple channels, each targeting either a checked bound device or a webhook address; incoming notifications are forwarded automatically. Pairing accepts manual address code / one-time passcode entry or QR scan (the pairing QR is wrapped in an encrypted envelope so the protocol and pairing code are not exposed as plaintext); the local identity can be reset at any time (identity keys are deleted from the system keystore and the address code is regenerated, so all peers must pair again) (see [Fnthink Push](#fnthink-push))
- 📤 **Multi-platform Adaptation** — auto-adapt message format for WeChat Work, DingTalk, Feishu, Telegram, Bark, ServerChan, PushPlus, ntfy, Gotify, Slack, Discord and other platforms (ntfy / Gotify support self-hosted servers); in-app update APKs carry sha256 integrity verification, and Bark business failures are reported truthfully instead of as success
- 💚 **Channel Health Probe** — the Webhook settings page light-probes enabled channels (any HTTP response counts as reachable; only timeout / DNS failure / connection refused is judged unreachable); channels stale for over 6 hours are re-probed in the background and persisted, and each card shows a "✓ reachable · latency · probe time" badge; business-level health is reflected by the delivery log of the most recent real push
- 🧯 **Failed-delivery replay and triage** — failures enter per-channel-family replay queues (Webhook / email / self-built app) and are retried when due; the channel status page gained a "last failure" readout, and delivery cells now record httpCode, attempt count and elapsed time
- 🔎 **One-tap end-to-end self-check** — from the channel page, send one minimal test message through a channel picked from each family (Fnthink uses a probe only: no delivery, no quota; the self-check writes no history)

### Rules & Automation

- 🧠 **Rule Constraints** — visual configuration of notification rules, condition combination (IF) and action configuration (THEN), a feature guide on first entry, built-in default rules including verification-code priority push, marketing ad blocking, night do-not-disturb (off by default) and app notification aggregation (ready out of the box; missing rules are filled in automatically on upgrade); rule priority supports quick presets and custom values (0-500), and each rule can exclude specific apps (a "Quick Select" area auto-detects mainstream messaging / email apps installed on the device, with system SMS & phone components merged into single rows offering three-state group toggles, pinned on top)
- 🧪 **Rule Tester** — enter a simulated notification and see the full trace in real time: filter → rule matching → final action, so rule issues are obvious at a glance
- 📚 **Rule Template Library** — five built-in presets (verification-code priority / marketing ad blocking / night do-not-disturb / social message aggregation / whitelist keyword express) importable in one tap; custom rules can be saved as templates for reuse (same name overwrites); templates export as a `.json` file, optionally password-protected with the same PBKDF2 210k + AES-256-GCM scheme as config backup, and import auto-detects plain / encrypted format
- 📤 **Batch re-push for failed records** — filter failed records in push history and re-push them in one tap; failed pushes are auto-retried (on network recovery / service restart)
- 📦 **App Notification Aggregation** — notifications from the same app are merged into a single push within a window (5 s by default, configurable, 5 s minimum), greatly reducing message floods; supports "flush early at N items" (no need to wait for the window) and "group by conversation" (same app, different contacts aggregate separately); custom templates support `%count%` / `%titles%` variables and rule conditions support the `*` wildcard to match any app; a single message during the window is sent as a normal push; while merging, the foreground notification shows the pending list with a countdown; whether aggregation succeeds or fails, member content is always saved to push history first, and each member record is labeled with its real delivery status
- 🏷️ **Notification Priority Levels** — system notification priority (high / medium / low) extracted natively, matchable via the "notification priority" condition; rule actions truly executed natively — silent ignore / record only / delayed push / push now
- ⏰ **Scheduled / Delayed Push** — "delayed push" action configurable (delay seconds / schedule HH:mm), auto re-push webhook & mail when due (may be delayed by minutes in deep Doze), tasks auto-recover after process kill or reboot
- 📝 **Push Template Engine** — custom message format (text / markdown / json / xml), variable placeholders (`%appName%` / `%title%` / `%content%` / `%battery%` / `%network%`), auto-wrapped and escaped per platform, configured independently per channel
- 🔋 **Device-state conditions** — battery level and network type can be used as rule conditions, evaluated on the native side at the very moment a notification arrives
- 📟 **Home Screen Widget** — 2×2 / 4×2 dual sizes with adaptive width layout, one-tap push toggle from the home screen; shows daily push count (auto-resets at midnight); one-tap add to home screen
- 📱 **App Filtering** — “only selected apps / block selected apps” modes with search, select all / invert, show system apps and refresh; when the “read installed apps” permission is missing, a dedicated guide jumps to system settings (depending on the OEM, the entry may live under Permissions, Other permissions or App permissions). The permission is used only on-device for app filtering, the remote-trigger app list and choosing the bypass-wake doorbell app — never uploaded
- 🏷️ **Keyword Filtering** — whitelist and blacklist keyword filtering for precise push control

### History, Stats & Health

- 📋 **History Records** — locally save push history, support search, detail view and export; long-press for quick block actions (block the app / block notifications containing this content)
- ✅ **Delivery Status Labeling** — each push record on the home page is labeled per-channel delivery status (success / failed / sending / user-paused), determined by official return codes from WeChat Work / Feishu / DingTalk; SMS / call delivery results are reported back in real time; failure reasons (e.g. HTTP 502 / rate-limit hints) are shown inline
- 📈 **Delivery Health Dashboard** — a "delivery health" section on the stats page: per-channel success-rate ranking (green / orange / red), top failure reasons clustered by HTTP status (502 / 429 / network failures), and a 24-hour peak-hours bar chart; toggle between the last 7 / 30 days, aggregated from the delivery log and notification records
- 🗂️ **Daily Auto Archive** — WorkManager exports the previous day's push history as a JSON file every day (the full history stays in the database — archiving is a backup, it never deletes the source records); a custom archive directory (SAF) can be chosen, and foreground startup completes the archive for custom-directory mode

### Experience & Interface

- 🔔 **Bypass Wake (Notification Doorbell)** — a separate settings page reached from the button directly below “Keep receiving while locked” on the Fnthink → Receive page: pick a doorbell app that reliably posts notifications and enter a keyword; matching happens only on-device against the source app and title / body. On a hit the notification is silently dismissed and Fnthink is woken to fetch the real message — the notification itself is not forwarded, not written to message history, and its body is not stored. Off by default; the page explains which app types fit with examples (messaging apps / group bots, email, Bark / ntfy) and warns against private chats, SMS / phone and grouped-summary notifications
- 🧊 **Liquid Glass visuals** — iOS 26 liquid-glass language across the app: a global background layer, a glass bottom-navigation capsule, and glass form / input / progress / picker / action-sheet overlays. The bottom bar floats above content, so content shows around the capsule; the old backing plate outside the capsule is gone, and the last row scrolls clear of it
- 🌐 **Multi-language i18n** — Chinese / English (`app_zh.arb` / `app_en.arb`, generated by gen-l10n; CI locks both key sets together so nothing goes untranslated), switch language freely in settings; the language label is pushed to the native side so the persistent notification and push copy follow suit
- 🖼️ **Launcher Icon Switching** — 17 icon styles × Chinese/English labels = 34 launcher icon aliases, switched in one tap inside the app (only one alias is enabled at a time, the rest are disabled)
- 📄 **Text Selection Menu Adaptation** — menu button labels (copy / cut / paste / select all / share) for all 36 text fields use app-localized strings, eliminating blank or English labels on vendor ROMs
- 🎨 **Unified overlays** — form / input / progress / picker / action-sheet overlays use a glass shell; destructive confirmations keep the Cupertino divider-button layout (cancel = secondary / confirm = blue / delete = red), adaptive for light / dark themes
- 💬 **In-app feedback** — More → About & Update opens the Feishu form inside the app, without jumping to an external browser
- 🆕 **What's-new popup** — the first launch after every upgrade shows what changed; More → What's New keeps it available anytime
- 🔄 **Notification State Machine Optimization** — unified show / hide logic across 5 scenarios (start / stop / process kill / keep-alive / permission missing), the persistent notification syncs in real time with the monitoring state
- 🌙 **Dark Mode** — light / dark / follow system three theme modes
- 📲 **Cupertino Design Language** — the whole app uses the iOS design language; pages share `AppBackground` / `AppPageRoute`, assembled through a single `AppRoot` point
- 🛡️ **Background Survival** — foreground service + long polling / live wake-up channel + battery optimization whitelist + boot auto-start; no permanent wake lock while the doorbell is healthy, and messages still arrive promptly behind a locked screen; built-in OEM ROM keep-alive guide (battery unrestricted / auto-start / associated start / task lock, one-tap jump to vendor settings); a Xiaomi / Redmi / POCO group covers 8 items (power policy, battery optimization, auto-start, task lock), and the receive page offers a one-tap self-check that copies receive / alarm / background / protocol readings at once
- 🩺 **Runtime Diagnostics Switch** — tap the version number 7 times on the More page to toggle diagnostic logs (rule / merge `[diag]` logs in logcat, excluding notification titles / bodies) — troubleshoot without reinstalling
- 💾 **Config Backup & Restore** — export **14 categories of configs** (Webhook / mail / self-built app channels with credentials, notification rules, SMS settings, app filter, blacklist keywords, whitelist keywords, battery / temperature / device-state rules and switches, device name, theme and language, Fnthink intent settings) encrypted as a `.nbackup` file (AES-256-GCM + PBKDF2 210k-iteration passphrase derivation, self-describing KDF header). Restore after switching or reinstalling by picking the file and entering your passphrase; conflict strategy offers "overwrite all / fill gaps only" when existing configs are detected, non-https URLs are skipped automatically; backup format v2 is backward compatible with v1. The Fnthink identity private key, trusted-device list and all tokens are excluded (re-create endpoints and pair again after switching); push history is not included
- 📱 **Home-Screen Widgets Upgraded** — fully redesigned 2×2 / 4×2 layouts (status ring, hint pill, daily counter); the system pin dialog now shows a preview and description, and launchers without pin support automatically open a brand-specific step-by-step guide. New SMS monitoring settings hub: listening toggle / verification-code toggle / SIM-card selection (auto-disabled on single-SIM devices); card filtering applies to both SMS and call paths, and pushed messages can carry a bilingual "SIM 1, Carrier" info line
- 🔐 **Opt-in Crash Reporting** — off by default and initializes only after user consent; toggleable anytime in settings; release builds strip all debug / info logs via R8, and logs never contain notification titles, SMS bodies, verification codes or phone numbers
- ⏸️ **One-tap Pause Push** — pause / resume via the foreground notification action button (monitoring continues, only webhook sending stops), state persists across restarts; messages received while paused show a "user-paused" status in history, with a one-tap "push now" manual resend
- 🔄 **Online Update** — no need to reinstall the APK; downloads via the system downloader (DownloadManager) in the background — no storage permission needed, uninterrupted when the screen is off; multi-source fallback (CDN / GitHub mirror / GitHub direct, matched by device ABI); flexible deployment modes (Node.js server / GitHub Pages static deployment, client auto-compatibility)
- 🔒 **Full Privacy Policy** — in-app 12-chapter privacy policy, last updated 2026-12-27 (covers L1/L2/L3 remote control, local matching for bypass wake, recent-notification-body returns, app-list permission, per-item authorization for location / camera / SMS / contacts / call log, the default-no-collection stance, and the optional account system, user avatars (local initial fallback; images are compressed on-device before upload only when the user chooses one), read-only web inbox archive (not end-to-end encrypted), data export and self-service deletion); the first-launch dialog carries a tappable "Privacy Policy" link, so the full text is readable **before** you consent, and it stays available anytime from the More page
- 📊 **Unified Push Stats** — home / More / status bar push stats share the same database source, daily count syncs in real time
- 🔋 **Wake-up Fallback** — exact alarms plus a one-shot WorkManager task, so a killed process still wakes up on time; the alarm is re-armed after reboot

### Optional Account & Personal Center

- 👤 **Optional account system (off by default)** — device address stays the primary key between devices; skipping registration does not affect forwarding, Fnthink Push or remote control. After signing up / signing in, you can view and manage bound devices on the server you chose (official instance or self-hosted); account profile, device bindings and status snapshots stay in that site's independent account database and are not shared across sites
- 🌐 **Web personal center** — the site header, mobile menu and footer link to "Sign in ↔ Account": email registration (`open` / `invite` / `closed` configurable) with email verification, login CAPTCHA upgraded after a failure (Cap / Turnstile / hCaptcha), forgot / reset password, TOTP two-step verification with one-time recovery codes (8 new codes can be reissued with a current TOTP code, invalidating the old ones), password change, email change and a profile avatar (the chosen image is compressed locally in the current browser before upload, and can be reset to default at any time)
- 📱 **Android Account & Devices** — the top account card on the More page (avatar above, account name below, with a sign-in prompt when signed out) opens Account & Devices; supports sign-in / 2FA / recovery / sign-out, changing or resetting the avatar (the source image is compressed on-device before upload), binding or unbinding a device and viewing account info; once signed in and bound, the device reports a status snapshot (battery / network, etc.) when the switch is on; sessions are stored per site in secure storage
- 🗂️ **Device management** — device list, alias editing, unbinding, last-seen and status snapshot; one device belongs to at most one account at a time; unbinding clears that device's snapshot and archive
- 🔐 **Web read-only inbox archive (phase 3)** — after binding, the device can opt in to archiving: notification title / body / app / package / time are encrypted and uploaded to the account database on the server you chose (AES-256-GCM at rest with a server-derived subkey — not end-to-end encrypted; the server can decrypt for read-only display after unlock); the web personal center unlocks via email code or TOTP / recovery code to view them read-only (unlock duration is adjustable from 5 minutes to 24 hours, default 15 minutes, with remaining validity, expiry time and an immediate refresh action); retained for 7 days and up to 200 records per account by default (1–90 days / 1–1000 records configurable per instance), and the web page cannot send notifications or perform remote control
- ⚡ **Same-account quick requests & trusted-device confirmation (phase 3)** — the web page can create read-only `message` / `L1` requests; the **sender device** polls with its signature, sends to the target over the Fnthink data plane, and returns the signed result (both require the target to have granted the sender in Fnthink pairing, and `L1` additionally requires the target's same-account quick L1 switch); sensitive actions (password change, email change, TOTP disable, export, delete) can require confirmation from a device marked as trusted; trust cannot be self-granted by a device's own signature (first grant and last revocation require website password plus TOTP/recovery code; other grants need approval from another trusted device)
- 🛡️ **Account security** — scrypt password hashing, email verification and anti-enumeration responses, escalating CAPTCHA and short locks after failed logins, HttpOnly + SameSite session cookie (Secure behind HTTPS) with same-origin write checks, TOTP secrets and archive payloads encrypted with AES-256-GCM keys derived from the server's `ENCRYPTION_KEY`, second-factor confirmation on sensitive operations, and data export / account deletion

### Security

- 🔐 **Two-step Verification (TOTP)** — admin panel login requires two-step verification, compatible with Google Authenticator
- 🔑 **bcrypt Hashing** — token verified using bcrypt hashing to prevent brute force attacks
- 🛡️ **IP Blocking** — IP automatically blocked for 1 hour after 5 failed verification attempts within 10 minutes
- 🔢 **Recovery Codes** — 8 recovery codes generated for account recovery when device is lost
- 🔒 **Sensitive Data Encryption** — TOTP secret stored using AES-256-GCM encryption
- 🎭 **Obfuscation Rules Ready** — ProGuard / R8 rules file configured (`proguard-rules.pro`), release builds enable code obfuscation and resource shrinking
- 📡 **Secure Token Transmission** — token only accepted via Header, URL parameters disabled
- 🎲 **Cryptographic Randomness** — session IDs generated using `crypto.randomUUID()`
- 🗄️ **SQLite Encryption** — notification records, Webhook / mail / self-built app channel configs and the delivery log (schema v32, 12 tables) are all stored with SQLCipher AES-256 encryption; the key is held in AndroidKeyStore via flutter_secure_storage
- 🔑 **Webhook Key Protection** — Webhook URLs (including DingTalk / WeCom / Feishu auth keys) encrypted via AndroidKeyStore
- 🔐 **SSL Certificate Pinning (native side only)** — the OkHttp `CertificatePinner` in Kotlin `NetworkClient` is in place, **disabled by default** (requires injecting `CERT_PINS` + `ENABLE_CERT_PINNING`; always off in Debug builds), currently protected indirectly via Cloudflare CDN; see [docs/cert_rotation_runbook.md](docs/cert_rotation_runbook.md) for rotation / enablement. **The Dart side does no certificate pinning** (B11, 2026-12-13): the old `badCertificateCallback` hook only fires when standard TLS validation **fails** — a valid certificate never had its fingerprint checked, and a fingerprint match meant "accept a certificate that would have been rejected", i.e. a back door rather than a guard; it has been removed. The update chain's root of trust is the pre-install **APK signature check** (anchored on the already-installed app's signing certificate, independent of any distribution server)
- 🧩 **Widget Broadcast Guard** — home-screen widget toggle broadcasts are protected by the signature-level custom permission `com.fnthink.notice.permission.WIDGET_CONTROL`, so third-party apps cannot forge a `TOGGLE_PUSH` broadcast to silently pause or resume pushes
- 🔒 **Mandatory HTTPS** — site-wide HTTPS enforced via `network_security_config.xml`

---

## Fnthink Push

> Setup and deployment: [docs/server_deploy_and_update_guide.md](docs/server_deploy_and_update_guide.md). Protocol contract: `server/protocol/fnthink-v1.json`.

### What problem it solves

The usual convention for notification tools is "you hand your content to a third-party platform and it forwards for you". Fnthink Push takes a different route: **two devices talk to each other directly**. The server in the middle only buffers and relays — it holds no body text and does not rely on any third-party account system (an optional account system, off by default, is only a control plane).

- 🔑 **Account optional, no third-party account required** — start pairing by entering the peer's address code / one-time passcode manually or scanning the peer's pairing QR (the QR is wrapped in an `fnp1:` encrypted envelope so the protocol and pairing code are not exposed as plaintext and only this app's scanner can open it; legacy plaintext QR codes and pairing links remain accepted); each device has its own address code, independent of any platform account system, and everything works without registering the optional account
- ✍️ **Verifiable signatures** — every message is signed with the sender's Ed25519 private key and verified before delivery; the key is generated inside AndroidKeyStore and never uploaded
- 🗄️ **Server keeps no plaintext body** — undelivered bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry; otherwise only delivery metadata (sender, type, time, state) is stored (contract `privacy.serverStoresBodyPlaintext = false`)
- 🔁 **Delivery state machine** — `queued → delivering → delivered → acked`; the receiver acks after rendering, and **the ack is the only delivery evidence**; failures and resends have explicit states rather than guesswork
- ↩️ **Revocable** — revoking on the receiver side takes effect immediately, no need to wait for the peer to go offline
- 🌐 **Two regions** — Chengdu `*.fnthink.com` and Los Angeles `*.fnthink.top`; pick one from the More page. Fully self-hostable
- 📨 **Forward onward** — after receiving a message, forward it through your configured **Fnthink channels** to a bound device or a webhook address
- ⚡ **Receiving behind a locked screen** — idle polls are long-polled for 25 s; when the SSE doorbell is healthy the server wakes the device instantly, and a dropped stream falls back to long polling automatically. No permanent wake lock while the doorbell is healthy — an order of magnitude less battery than 5-second polling
- ⚙️ **Automatic cadence** — the poll-interval slider is gone; idle cadence is decided by long polling / the SSE doorbell. An old backup can still restore that setting, but it no longer affects receiving
- 🚀 **Resident engine** — while the app process is alive, a notification is forwarded as soon as it arrives instead of waiting for the next poll; a failed engine start backs off at 60 seconds, and heartbeats follow the UI receive loop
- 🔔 **Bypass Wake (Notification Doorbell)** — enter the standalone settings page below “Keep receiving while locked” on the Receive page: choose one doorbell app and a keyword; matching happens only on-device, and on a hit the notification is silently dismissed while Fnthink is woken to fetch the real message — it is not forwarded, not written to message history, and its body is not stored (see “Experience & Interface” above)

### Capability levels

| Level | Meaning | How it is obtained |
|-------|---------|--------------------|
| **L1** | Messages and read-only basic status queries (battery / battery temperature / signal / network / device info / storage & memory) | Granted by pairing, no per-item selection and no credentials; the six queries are read-only and take no arguments |
| **L2** | App actions (off by default) | Granted item by item; credentials optional |
| **L3** | System settings (off by default) | Each item enabled separately; every execution has a cancellable window and must carry the advanced key or TOTP |

**The grant lives on the receiving device** (confirmed by the receiver at pairing time and written into its own `grantsBy`). The sender's own record carries no grant to read — that is not a stylistic choice: the receiving side reads exactly that one copy.

---

## Remote Control

> The authoritative source is the contract's `capabilities.l1` / `capabilities.remoteExecution` / `.l2` / `.l3` sections; below is their prose equivalent. The permission settings page groups items by **L1 / L2 / L3**, and the sender only lists what the current level allows.

### What each level can do (**closed vocabulary** — anything outside it is rejected)

**L1 read-only basic status queries (6, granted by pairing, no arguments, no credentials)**

| item | What it queries |
|------|-----------------|
| `battery:get` | This device's battery status |
| `temperature:get` | This device's temperature (battery temperature, etc.) |
| `signal:get` | Cellular / Wi-Fi signal status |
| `network:get` | Network connection and validation status |
| `device:info` | Device information (model / OS / runtime state, etc.) |
| `storage:get` | Storage and memory |

L1 only answers the six read-only queries above — it changes no settings and never reads notification bodies, SMS, contacts, location or photos; unknown L1 queries are rejected.

**L2 app actions (10 exposed to users)**

| item | action | argument |
|------|--------|----------|
| `channel:toggle` | Toggle one forwarding channel | channel id (**required**) |
| `device_state:push` | Push the full device snapshot right away | — |
| `notifications:report` | Return the original text of recent notifications | count 1–20 (**required**) |
| `alert:ring` | Ring and vibrate as an alert | — |
| `sms:search` | Search this device's SMS by keyword | keyword 1–32 chars (**required**) |
| `app:launch` | Open a registered entry | entry keyword 1–32 chars (**required**) |
| `calls:search` | Search the call log by keyword | keyword 1–32 chars (**required**) |
| `location:get` | Locate immediately on receipt and return the current position (latitude, longitude, altitude, accuracy, address, provider and time; falls back to the last known fix only when a live fix fails) | — |
| `camera:snap` | Take a photo and return it with the reply (JPEG capped at 32 KiB; over the cap only the factual text is returned with a photo-omitted flag; the app UI must be in the foreground) | — |
| `contacts:search` | Search contacts by keyword (name and number only) | keyword 1–32 chars (**required**) |

> The contract still keeps the legacy `listener:start` / `listener:stop` actions for compatibility with older peers, but hides them from the user-selectable list because they overlap L3 `monitoring`.

**L3 system settings (7, off by default, enabled one at a time)**

| item | action | mode | lands on |
|------|--------|------|----------|
| `notification` | Notification listener access | `grant` | jump to the system settings page for the user to tap |
| `exact_alarm` | Exact alarms | `grant` | jump to the system settings page |
| `battery_optimization` | Battery optimization exemption | `grant` | jump to the system settings page |
| `autostart` | OEM auto-start | `grant` | vendor-specific pages (Xiaomi / Meizu / Huawei / OPPO / vivo each differ) |
| `monitoring` | Notification-forwarding listener switch | `toggle` | local prefs |
| `collect_inbox` | Fnthink inbox switch | `toggle` | local prefs |
| `notification:reply` | Reply to a notification | `execute` | inject the reply text into that notification's quick-reply box through the notification listener service (needs the notification key `sbnKey` and the reply text) |

⚠ **There are exactly three modes**: `grant` hands an authorization to this device (irreversible on the system side — the user must tap), `toggle` flips one of this device's own switches, and `execute` replies to a notification. **There is no "silently change system settings" mode** — the native side has never had that capability, so claiming it would promise something that cannot be done. Unknown items / actions are `reject`ed, never "skip what we don't recognize".

### Security model (every cell is load-bearing)

- 🔑 **Credentials**: an advanced key (remote-control specific, ≥ 8 chars, generated by the receiver and stored only as a hash) or TOTP (6 digits / 30 s, generated by the receiver and **never passing through the server**, handed over in person via QR code or link). L1 queries need no credentials; L2 may carry either or neither; **L3 must carry one of them** — missing or wrong is rejected
- ⏱️ **Delay window**: 10 seconds by default (0–60 configurable) before execution; during the window it can be cancelled from **the status-bar notification** or **the in-app banner**; on timeout it executes by default. Whether the user is standing at the device **does not affect timing** — this is a visible chance to revoke, not a second confirmation dialog; L3's `confirmEveryTime: true` / `allowSkipConfirm: false` land on this non-bypassable window
- 🚫 **Not bypassable**: `allowSkipConfirm: false` — the window cannot be turned off or skipped
- 🧯 **Circuit breaker**: 5 failures per minute downgrades to L1
- 🔄 **Idempotent**: delivery is at-least-once, so an L3 `toggle` may carry a target value (`on` / `off`) — a redelivery will not flip it back; the old form without a target is still accepted and read-modify-flips, so **older peers need no upgrade**
- 📜 **State machine**: `pending → executing → done / failed / cancelled`; five closed states, and `cancelled` (you revoked in the window) is deliberately separate from `failed` (it ran and did not succeed)
- 🧾 **Two-stage receipts**: `started` on receipt and `finished` with the result on completion, both sent as **messages back to the sender**, not as acks — an ack only answers "I received this delivery", a receipt answers "how far did I get with this task"; mixing them lets at-least-once redelivery pollute "executing"
- 📖 **Readable results**: on the sender side, L1 status replies and L2 results are rendered as readable labelled fields (location shows latitude, longitude, altitude, accuracy, address, provider and fix time; status queries show battery, temperature, signal, network, device info, storage and memory separately), not raw JSON
- 🚫 **Endpoints cap at L1**: messages arriving through a third-party platform endpoint reach **at most L1**; webhook is only trusted as an instruction source when it is the Fnthink channel's own webhook — a foreign webhook is never a source, because its payload fields are written by a third party and treating it as an instruction source hands them control of the instruction format
- 📍 **Local triggers are off by default and get no receipt**: a notification from a local whitelisted app can be an optional instruction source (off by default; it can trigger L2 app actions only and cannot execute L3 system settings). With no remote sender to answer, local triggers only land in the local remote-execution history

### Per-item local switches for remote reads

Every L2 action that reads local data (`notifications:report`, `sms:search`, `calls:search`, `contacts:search`, `location:get`, `camera:snap`) must first be granted item by item as an L2 action (**off by default**). In addition:

- `calls:search` / `contacts:search` / `location:get` / `camera:snap` each have an independent local switch under “content readable by a paired device” (off by default); turning one on is when the matching system permission is requested, and turning it off takes effect immediately. `camera:snap` also requires the app UI to be visible in the foreground
- `sms:search` requires SMS monitoring to be on; direct queries against the system SMS store require `READ_SMS`; a separate **SMS retention** switch (off by default) additionally searches SMS already retained on this device, with no extra system permission needed
- `notifications:report` only returns the original text of the latest 1–20 notifications from the local notification history, gated by that L2 grant

What comes back is an ordinary message (with receipts, stored in both sides’ message history) — not read access to the device. When a permission or switch is missing or a precondition fails, the instruction fails with a readable reason instead of silently falling back to other data.

### The two kinds of keys are not the same key

- **Device identity private key** — proves "I am this device"
- **Remote-control advanced key / TOTP** — authorizes "this remote instruction"

⚠ There is deliberately **no "unlock L3 with a local lockscreen or biometric"** step: it was never wired up (the only implementation in the repo always answers "this device has no authenticator"), so keeping it would advertise an action that does not exist. L3's security rests solely on the peer presenting a valid credential.

---

## Technology Stack

| Module | Technology |
|--------|------------|
| Frontend | Flutter 3.50.4 (Dart 3.14.4) |
| State Management / DI | get_it (^9.3.0) + Service classes |
| Local Database | sqflite_sqlcipher (^3.4.1) · SQLCipher AES-256 · schema v32 / 12 tables |
| Key-Value Storage | shared_preferences (^2.5.6) · flutter_secure_storage (^11.2.0; v11 drops the AndroidX EncryptedSharedPreferences backend while keeping its custom cipher format and default key prefix, so v10 data stays readable) · native SecurePrefs uses androidx.security 1.1.0 |
| Native Service | Kotlin 2.5.0 (Android) |
| HTTP Client | http (Dart) / OkHttp 5.5.1 (Kotlin) |
| Email Sending | com.sun.mail:android-mail 1.6.8 (SMTP) |
| Notification Listening | NotificationListenerService |
| Background Survival | Android native Foreground Service + long polling / SSE doorbell (idle `/poll` holds 25 s; polling falls back to 300 s while `/stream` is healthy; the service holds a `PARTIAL_WAKE_LOCK` while the screen is off and "keep receiving while locked" is on) + battery whitelist + boot auto-start |
| Background Tasks | workmanager ^0.10.11 (daily archive + wake-up fallback) |
| Coroutines | kotlinx.coroutines (SupervisorJob + Dispatchers.IO) |
| Cross-platform Communication | MethodChannel `com.fnthink.notice/notification` (ChannelHandlers + workers + resident service-engine reporting entries) |
| **Protocol Contract** | `server/protocol/fnthink-v1.json` (single source of truth, deployed with the server) + `protocol/fnthink-vectors-v1.json` (cross-side vectors) |
| **Shared Protocol Package** | `packages/fnthink_push` (contract validation and vector assertions; both ends and the CLI read one contract and one vector table) |
| **Identity & Signature** | Ed25519 (AndroidKeyStore-backed, API 33+; 30–32 use a KeyStore-wrapped software key) |
| Internationalization | gen-l10n + ARB (zh / en key sets locked together in CI) |
| Crash Statistics | Tencent Bugly 4.1.9.7 (off by default) |
| Server | Node.js 24 LTS (`engines: >=24`) + Express 5.x (token auth + two-step verification + optional account system + Fnthink protocol surface) / GitHub Pages static deploy |
| Server Dependencies | bcryptjs · capjs-core · cors · dotenv · express · nodemailer · otplib · qrcode |
| TOTP / Password Hashing | otplib (^13.6.0) / bcryptjs (^3.0.3) · scrypt (optional account passwords) |
| Data Encryption | Node.js crypto (AES-256-GCM; optional account TOTP and web archive use HKDF-derived subkeys) / AndroidKeyStore + flutter_secure_storage |
| Build Tools | Gradle 9.9.4 + AGP 9.5.3 + JDK 21 · minSdk 24 / compileSdk 37 / targetSdk 37 · Kotlin compiled by AGP built-in Kotlin (2.5.0 pinned on the classpath) |
| Code Quality | flutter_lints ^6.0.0 · dart format · ktlint 1.8.0 · prettier 3.10.3 · Android lint (with baseline) |
| Testing | flutter test (Dart unit tests) · JUnit (Kotlin JVM unit tests) · jest + supertest (server contract tests) · integration_test (on-device smoke and release gate) |
| CI/CD | GitHub Actions (analyze / build-apk / integration_test / deploy-pages) |
| APK Signing | Gradle signingConfig: V1+V2+V3 all enabled (`enableV1/V2/V3Signing`); keys injected only via env vars or `android/key.properties` |

---

## Permission Description

| Permission | Purpose |
|------------|---------|
| `BIND_NOTIFICATION_LISTENER_SERVICE` (service permission) | Listen to system notifications |
| `INTERNET` / `ACCESS_NETWORK_STATE` / `ACCESS_WIFI_STATE` | Send push requests, detect network recovery, answer network / signal status queries |
| `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_DATA_SYNC` / `FOREGROUND_SERVICE_SPECIAL_USE` | Foreground service survival (typed on Android 14+) |
| `WAKE_LOCK` | PARTIAL_WAKE_LOCK while listening / pushing |
| `VIBRATE` | Notification vibration feedback |
| `RECEIVE_BOOT_COMPLETED` | Boot auto-start |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Battery optimization whitelist |
| `POST_NOTIFICATIONS` / `POST_PROMOTED_NOTIFICATIONS` | Persistent notifications on Android 13+; promoted notifications on Android 16+ for Fnthink receive / remote execution notices (falls back to normal notifications when not granted) |
| `SCHEDULE_EXACT_ALARM` | On-time delayed / scheduled pushes and wake-up fallback (falls back to inexact alarms when not granted) |
| `RECEIVE_SMS` / `READ_SMS` | Dual-path SMS listening (broadcast + SMS provider), verification-code extraction; remote keyword SMS search requires SMS monitoring on and a per-item grant |
| `READ_PHONE_STATE` | Incoming call state detection and push |
| `READ_CALL_LOG` | Remote action "search call log by keyword" (per-device user grant required) |
| `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` | Remote action "locate immediately and return the current position" (latitude, longitude, altitude, accuracy and address; per-device user grant required) |
| `CAMERA` | Pairing QR scan and the remote action "take a photo on this device" (per-device user grant required) |
| `READ_CONTACTS` | Remote action "search contacts by keyword" (per-device user grant required) |
| `QUERY_ALL_PACKAGES` | Installed app list (local app filter / rule applicable apps / remote-trigger app list / bypass-wake doorbell app selection; local use only, never uploaded) |
| `REQUEST_INSTALL_PACKAGES` | In-app update install confirmation |
| `READ_EXTERNAL_STORAGE` (≤ API 32) / `WRITE_EXTERNAL_STORAGE` (≤ API 28) | Archive / export directory access on legacy devices |
| `com.fnthink.notice.permission.WIDGET_CONTROL` (signature, custom) | Widget toggle broadcast protection against forged broadcasts |

> Remote reads (call log / location / camera / contacts / SMS / recent notification text, etc.) are usable only after you grant the matching item on this device and satisfy its switch and system-permission conditions. The normal notification-forwarding path never reads them; an ungranted or disabled action fails with a readable reason rather than silently falling back to something else.

---

## Project Structure

```
noticeTransmit/
├── lib/                                  # Flutter code (incl. gen-l10n outputs)
│   ├── main.dart                         # Entry point (init order + WorkManager registration)
│   ├── update_manager.dart               # In-app update (multi-source fallback + sha256 check)
│   ├── database/database_helper.dart     # Database layer (SQLCipher, schema v32)
│   ├── di/service_locator.dart           # get_it service registration
│   ├── l10n/arb/                         # app_zh.arb · app_en.arb (key sets locked together + generated)
│   ├── models/                           # Data models
│   ├── pages/                            # Pages
│   │   ├── main_page*.dart               # Home page (actions / dialogs / update split with same prefix)
│   │   ├── fnthink_push_page.dart · fnthink_channel_list_page.dart · fnthink_receive_page.dart
│   │   │                                 # Fnthink Push: switch / channels / inbox (remote-control instructions land here)
│   │   ├── fnthink_bypass_wake_page.dart # Standalone bypass wake (notification doorbell) settings page
│   │   ├── history_page.dart             # History (search / export / batch re-push / direction filter)
│   │   ├── stats_page.dart               # Stats + delivery health dashboard
│   │   ├── webhook_settings_page.dart · email_settings_page.dart · app_channel_*_page.dart
│   │   ├── rule_list_page.dart · rule_edit_page.dart · rule_tester_page.dart
│   │   ├── battery_page.dart · temperature_page.dart · device_state_page.dart
│   │   ├── account_page.dart · fnthink_account_captcha_page.dart · fnthink_account_scan_page.dart
│   │   │                                 # Optional account: sign-in / 2FA / bind / personal center, CAPTCHA, QR scan
│   │   ├── notification_forwarding_settings_page.dart · app_filter_page.dart · keywords_page.dart
│   │   └── backup_restore_page.dart · permission_settings_page.dart · privacy_policy_page.dart · more_page.dart
│   ├── services/                         # Service layer
│   │   ├── platform_channel.dart         # Unified MethodChannel declaration
│   │   ├── fnthink_receive_coordinator.dart  # Fnthink coordinator (send / receive / poll / record)
│   │   ├── fnthink_stream_service.dart   # SSE doorbell (one-time ticket / heartbeat / backoff / reconnect with a fresh ticket)
│   │   ├── fnthink_channel_mirror.dart   # Cross-end mirror of Fnthink channel configs (native reads it for primary/backup routing)
│   │   ├── fnthink_fanout_entrypoint.dart# Background entry for forwarding an incoming notification
│   │   ├── fnthink_l2_actions.dart · fnthink_l3_executor.dart  # Remote-control executors (L1 queries + L2 actions + L3 settings)
│   │   ├── fnthink_account_service.dart · fnthink_account_phase3.dart # Optional account: session / bind / status, archive / quick requests / trusted confirm
│   │   ├── notification_service.dart · webhook_service.dart · app_channel_service.dart
│   │   ├── filter_service.dart · rule_template_service.dart · rule_trace.dart
│   │   └── archive_worker.dart · pinned_http_client.dart · secure_storage_service.dart · icon_service.dart …
│   ├── theme/                            # Theme configuration (app_colors.dart / app_theme.dart)
│   └── widgets/                          # Reusable widgets (AppRoot assembly point + iOS dialog family + selection menus + pairing QR)
├── packages/fnthink_push/                # Shared protocol package
│   └── lib/src/                          # Contract reading / validation / vectors, shared by both ends and the CLI
├── protocol/                             # Cross-side protocol vectors
│   └── fnthink-vectors-v1.json           # Cross-side vector table (asserted on both ends; the contract source of truth lives in server/protocol/fnthink-v1.json)
├── android/app/src/
│   ├── main/kotlin/com/fnthink/notice/   # Main sourceset
│   │   ├── MainActivity.kt               # Main Activity (MethodChannel dispatch entry)
│   │   ├── NotificationMonitorService.kt  # Listener service (incl. primary/backup routing + forwarding for the Fnthink family)
│   │   ├── NotificationProcessor.kt · BatteryMonitor.kt
│   │   ├── FnthinkIdentityCodec.kt       # Identity policy (native / KeyStore-wrapped paths)
│   │   ├── FnthinkFanoutQueue.kt · FnthinkFanoutWorker.kt   # Forward queue + background engine
│   │   ├── FnthinkPresenceAlarm.kt · FnthinkPresenceWorker.kt # Wake-up fallback (alarm + one-shot task)
│   │   ├── RuleEngine.kt · FilterEngine.kt · TemplateEngine.kt
│   │   ├── RetryQueue.kt · DelayedPushManager.kt · MergePushManager.kt
│   │   ├── SmsReceiver.kt · SmsObserver.kt · PhoneCallReceiver.kt
│   │   ├── PushToggleWidgetProvider.kt · PushToggleWidgetWideProvider.kt
│   │   ├── BootReceiver.kt · NetworkClient.kt · ConfigManager.kt · SecurePrefs.kt
│   │   └── channels/                     # ChannelHandlers: config / permission / device / file / stats / remote actions
│   │                                     #   / Fnthink / remote-exec / mirror-invalidation; plus workers and service-engine reporting entries
│   ├── test/                             # Kotlin JVM unit tests + golden snapshots
│   └── androidTest/                      # Instrumented tests
├── server/                               # Server (update service + TOTP console + optional account system + Fnthink protocol surface)
│   ├── server.js · lib/                  # Entry point + modular layers (incl. lib/account/ and lib/fnthink/)
│   │   ├── lib/account/                 # Optional account modules (config / db[node:sqlite] / security / mailer[nodemailer] / captcha)
│   │   ├── lib/routes/account.js        # /api/account/* routes (register / login / devices / archive / quick requests / trusted confirm)
│   │   └── lib/fnthink/                  # Fnthink surface (pairing / delivery / capabilities / endpoints / ops)
│   ├── test/                             # jest + supertest contract tests
│   ├── public/                           # Official site assets (account page, personal center, CAPTCHA pages; also used by GitHub Pages)
│   ├── github-pages/account.html         # Pages-only account site picker (overrides _pages/account.html on deploy)
│   ├── data/version.json                 # Version info (version/build/sha256/per-ABI download URLs)
│   └── README.md · GITHUB_PAGES.md       # Deployment docs (zh + en each)
├── test/                                 # Dart tests
├── integration_test/                     # On-device smoke (includes the release gate)
├── docs/                                 # server_deploy_and_update_guide.md · cert_rotation_runbook.md · release_regression_matrix.md (internal ledgers stay out of the repo)
├── .github/                              # workflows/ (CI) and scripts/ (format, version consistency, local release)
├── assets/                               # Resource files
├── pubspec.yaml                          # Flutter configuration (version: 1.6.14+234)
└── README.md
```

---

## Quick Start

### Environment Requirements

> **Important**: This project uses **AGP 9.5.3** + **Gradle 9.9.4**, which has minimum version requirements for Flutter / Dart / Android Studio.

| Tool | Minimum Version | Recommended Version | Description |
|------|----------------|--------------------|-------------|
| **Flutter SDK** | 3.50.4 | 3.50.x stable | All three CI workflows and local dev pin 3.50.4 |
| **Dart SDK** | 3.14.0 | 3.14.4 | `pubspec.yaml` declares `sdk: ^3.14.0`, bundled with Flutter 3.50.4 |
| **Android Gradle Plugin (AGP)** | 9.5.3 | 9.5.3 | Already configured in project |
| **Gradle** | 9.9.4 | 9.9.4 | Already configured (see gradle-wrapper.properties) |
| **Kotlin** | 2.5.0 | 2.5.0 | Kotlin is compiled by AGP built-in Kotlin; the KGP declaration in `settings.gradle.kts` carries `apply false` and only pins the compiler version |
| **Android Studio** | Koala (2024.1.1) | Latest stable | Need IDE version that supports AGP 9.x |
| **JDK** | 21 | 21+ | AGP 9.x requires JDK 21+ (`compileOptions` / `jvmTarget` are both 21) |
| **Android SDK** | 24 (minSdk) | 37 (compileSdk / targetSdk) | minSdk 24 (`flutter.minSdkVersion`), compileSdk and targetSdk are both 37 |
| **Node.js** (server only) | 24 | 24 LTS | `server/package.json` declares `engines.node >= 24`; CI and production run the same version |

#### Version Compatibility Notes

- **Flutter below 3.50**: `sdk: ^3.14.0` in `pubspec.yaml` rejects the SDK at `pub get`. Please run `flutter upgrade`.
- **AGP 8.x and below**: This project has migrated to AGP 9.x, cannot be downgraded.
- **Kotlin**: compilation is handled by **AGP 9 built-in Kotlin**; the project does not apply KGP. `settings.gradle.kts` still declares `org.jetbrains.kotlin.android` 2.5.0 with `apply false`, purely as a classpath version pin (AGP 9.5.3 bundles 2.2.10).
- **`android.newDsl=false` compatibility switch has been removed**: Flutter 3.50's Gradle plugin already uses the Variant API, and `android_file_picker 2.4.1` pulled in by `file_picker 13.6.3` also uses the new `LibraryExtension`, so the project now uses the new AGP DSL. `android.builtInKotlin=true` must still be written explicitly — Flutter's migrator only checks whether the key exists and writes `false` back otherwise.

### Build APK

```bash
# Install dependencies
flutter pub get

# Code analysis
flutter analyze

# Build release version
flutter build apk --release --target-platform android-arm64
```

### Tests & Quality Checks

```bash
# Dart unit tests
flutter test

# Shared protocol package tests (must run inside the package directory)
cd packages/fnthink_push && dart test && cd ../..

# Kotlin JVM unit tests
cd android && ./gradlew :app:testDebugUnitTest

# Android lint (errors fail the build; known false positives are held by android/app/lint-baseline.xml)
cd android && ./gradlew :app:lintDebug

# Server HTTP contract tests (requires Node.js 24 LTS)
cd server && npm ci && npm test

# Three-way format check (dart format + ktlint 1.8.0 + prettier 3.10.3; add --fix to rewrite files)
bash .github/scripts/check_format.sh

# Version & documentation consistency gate
bash .github/scripts/check_version_consistency.sh

# On-device smoke test (requires a connected device or emulator; CI: integration_test.yml)
flutter test integration_test/smoke_test.dart
```

### Deploy Server

Two deployment modes are supported, and the client auto-detects between them with no code changes:

- **Node.js Server** (full features) — See [server/README.md](server/README.md) · [English](server/README-en.md)
- **GitHub Pages** (zero-maintenance static) — See [server/GITHUB_PAGES.md](server/GITHUB_PAGES.md) · [English](server/GITHUB_PAGES-en.md)

Fnthink Push deployment (where to upload the contract file, reverse proxy, `TRUST_PROXY`, account module, etc.) is documented in [docs/server_deploy_and_update_guide.md](docs/server_deploy_and_update_guide.md).

---

## Quality & CI

**Test scale** (all executable; every group except the on-device tests is **fully enforced in the PR gate, with no exemptions**; any `[E]` or non-zero exit turns the gate red):

- **Dart unit tests** (`test/`): architecture contracts (bootstrap order, launcher manifest contract, channel-method parity across both ends, the Fnthink mirror key-name guard), database schema and migrations, backup / delivery / filter golden cases, page widget tests
- **Shared protocol package tests** — `packages/fnthink_push`: contract validation and vector assertions, run on both ends
- **Kotlin JVM unit tests** (`android/app/src/test/`): Dart/Kotlin rule-matching parity is locked by golden cases in `rule_engine_golden.json`, and channel behaviour by byte-exact snapshots in `channel_behavior_golden.json`
- **Server contract tests** (`server/test/`, jest + supertest): admin login / TOTP enable & recovery-code consumption / session invalidation / IP blocking, the optional account system (registration, login and risk controls, CAPTCHA, email tokens, TOTP, device binding and status reporting, avatar upload/download/reset, export and deletion, web archive, same-account quick requests, trusted-device confirmation), and the Fnthink protocol surface
- **On-device tests** — `integration_test/smoke_test.dart` runs the main-path smoke test (launch -> inject -> notification page -> delivery status -> history -> service start/stop -> export), plus the `android/app/src/androidTest` instrumented tests, driven by `integration_test.yml` on API 34 and API 37.0 / x86_64 / Pixel 6 emulators

**CI workflows** (`.github/workflows/`, all on `ubuntu-24.04`):

- **`analyze.yml` (PR gate)** — `flutter analyze --fatal-infos` (verdict = exit code) -> version consistency -> release-gate behavior test -> Dart tests -> shared package tests -> Android JVM tests -> Android lint -> server contract tests -> three-way format check -> coverage artifact
- **`build-apk.yml` (on `v*` tags or manual)** — pre-flight analyze -> **4-ABI APK build** (arm64 ≈ 29MB / arm32 ≈ 25MB / x86_64 ≈ 31MB / all ≈ 80MB) -> sign -> ABI purity double gate -> **auto-creates GitHub Release** (bilingual changelog + 4 APK assets)
- **`integration_test.yml` (post-release mandatory + Tue 03:00 UTC weekly)** — two jobs: ① device-basic (smoke hard gate + connectedAndroidTest soft warning); ② walkthrough (release_walkthrough_test.dart **full-feature click gate**, covering history page / three channel families / rules engine / backup round-trip).
- **`deploy-pages.yml` (on changes to `server/public/**` or `server/data/version.json`, or manual)** — zero-maintenance static version source publishing
- **Format unification** — `.github/scripts/check_format.sh` is the same script locally and in CI: `dart format` + ktlint 1.8.0 (rules in `.editorconfig`) + prettier 3.10.3 (config in `server/.prettierrc`)
- **Version consistency gate** — `.github/scripts/check_version_consistency.sh` compares version & build across `pubspec.yaml` / `update_manager.dart` / `MainActivity.kt` / `server/data/version.json`, and additionally validates the sha256 fields of `version.json`, website i18n coverage, README dependency annotations and the zh/en ARB key sets
- **Local release pre-flight** — `.github/scripts/release_local.sh <A.B.C>`: version consistency -> format/analyze -> 4-ABI APK builds & purity checks -> fileSize/sha256 back-fill into version.json -> badge and update.md completeness checks

## Contribution

Welcome to submit Issues and Pull Requests!

- Contributing: See [CONTRIBUTING.md](CONTRIBUTING.md) · [English](CONTRIBUTING-en.md)
- Security Policy: See [SECURITY.md](SECURITY.md) · [English](SECURITY-en.md)
- Code of Conduct: See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) · [中文](CODE_OF_CONDUCT-zh.md)

## Privacy Notice

### Data boundary per track

| Track | Where content goes | Does the server store plaintext bodies |
|-------|-------------------|------------------------------|
| **Notification forwarding** (Webhook / self-built app / SMTP mail) | channels you configured, direct to the target | never touches the project's servers |
| **Fnthink Push** (including forwarding to a device or webhook) | the Fnthink server **you** selected (official instance or self-hosted) | **No** — delivery metadata only; undelivered bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry (contract `privacy.serverStoresBodyPlaintext = false`) |
| **Remote Control** (between paired devices) | the same Fnthink server; instructions, returned results and receipts are relayed and stored in both sides' message history | **No** — instruction bodies travel encrypted, and undelivered bodies are held encrypted server-side for at most 7 days; credentials and instruction bodies never enter the audit log |
| **Optional account system** (off by default) | only after the user signs up, signs in and binds a device: account profile, device bindings and status snapshots live in an independent account database on the server chosen (official instance or self-hosted); avatar images are uploaded only when the user actively changes the avatar; devices with web archiving enabled upload archive content separately; retained 7 days / 200 records per account by default, configurable per instance | **Web archive only (encrypted at rest)** — archive payloads are AES-256-GCM encrypted with a subkey derived from `ENCRYPTION_KEY` (not end-to-end encrypted; the server can decrypt them for read-only display after unlock); avatars are fully decoded and validated by the server and stored as normalized 256×256 JPEG images (≤64KB, with EXIF and trailing data stripped), not end-to-end encrypted; no other notification bodies are stored in the account database |
| **Bypass Wake (Notification Doorbell)** | matched only on-device against the source app and keyword, then silently dismissed to wake Fnthink fetch | **No server involved** — the notification is not forwarded, not written to history, and its body is not stored |

⚠ **Two things that must be said plainly**: Fnthink Push and Remote Control send content to **the server you chose** (the official instance, or one you host yourself). This is not "zero data upload" — that applies to the notification-forwarding track. The difference lies in **who runs that server**: the official instance is run by us, a self-hosted one lives entirely inside your own infrastructure, and under both forms the server never stores plaintext bodies. The optional account **web read-only inbox archive** is a separate feature the user explicitly enables: content is encrypted and stored in the chosen server's account database, and the server holds the decryption subkey for display after unlock — this is not end-to-end encryption.

### Data Collection Statement

Default: nothing is collected beyond what you configured. Except for forwarding notification content through the channels you configure, relaying messages between paired devices through the Fnthink server you choose, and data you actively submit by registering / signing in to the optional account or enabling the read-only web inbox archive, the app does not collect or upload personal data on its own. The data below is read and returned only when the matching feature is enabled item by item, the system permission is granted, and a paired device sends the matching instruction — or is used only for local features:

| Data Type | Collected / sent out | Description |
|-----------|----------------------|-------------|
| **Notification Content** | ⚠️ Depends on the features you enable | By default monitored, filtered and forwarded on-device to the targets you configure; bypass wake only matches locally and neither forwards the notification, writes message history nor stores its body; on the Fnthink path the server stores no plaintext body — undelivered bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry |
| **Recent notification text** | ⚠️ L2 remote reads only | Only after per-item authorization of `notifications:report` does a paired device's command return the original text of the latest 1–20 notifications; results and receipts are relayed through the server you chose and stored in both sides' message history, while the server stores no plaintext body |
| **Contacts / call log** | ⚠️ Remote actions only | The normal forwarding path never reads them. Only after enabling each item under "content readable by a paired device" and granting the permission does a paired device's command search by keyword and return results (name and number only / time, direction, peer, duration); the server stores no plaintext body |
| **SMS** | ⚠️ Depends on the feature you enable | With SMS monitoring on it is used for notification forwarding / verification-code recognition; remote keyword search happens only with SMS monitoring on, per-item authorization granted and a paired-device command received; the server stores no plaintext body |
| **Camera / location** | ⚠️ Remote actions only (camera also for pairing QR scan) | Location is read only after the "Location" switch is on and permission granted; on a command the app locates immediately and returns current latitude, longitude, altitude, accuracy and address (falling back to the last known fix only when a live fix fails). Camera is used for pairing QR scan and, after per-item authorization, for "take a photo" commands (the app must be visible in the foreground). Results go back to the paired device, and the server stores no plaintext body |
| **Installed app list** | ❌ Not uploaded | Used only on-device for app filtering, rule applicable apps, the remote-trigger app list and choosing the bypass-wake doorbell app; a system-settings guide appears when permission is missing |
| **Device ID** | ⚠️ Only when crash reporting is on | Used by Bugly SDK for device deduplication; crash reporting is off by default |
| **Crash Information** | ⚠️ Only when crash reporting is on | Collected via Bugly only after user opt-in |
| **Fnthink delivery metadata** | ✅ Yes | Sender address code, message type, time, delivery state. **No plaintext body text** (undelivered bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry), and the pairing relation plus the grant list live on the receiving device, not on the server |
| **Optional account data** | ⚠️ Only after signing up / signing in | Sent to the chosen site's independent account database only when the user registers, signs in or binds a device: username, email, password hash (scrypt), session cookie (`fn_account_sid`, HttpOnly, 7 days), encrypted TOTP secret and recovery-code hashes (if enabled), login risk-control and security audit records (event, time, IP, UA; kept at most 90 days; no plaintext passwords or tokens), device bindings and status snapshots; not used or uploaded without registering |
| **Optional account avatar** | ⚠️ Only after actively changing the avatar | Avatars are optional: the default is an initial-based avatar generated locally, with no data uploaded. Only when the user actively selects an image to change the avatar is it first compressed locally on the device or in the current browser (at most 256×256, 64KB), then uploaded; the server fully decodes and validates it (at most 1024px per side and 1,048,576 pixels) and center-crops/re-encodes it to a normalized 256×256 JPEG (≤64KB, with EXIF and trailing data stripped) before storing it statically in the account database of the currently selected site (not end-to-end encrypted) for multi-device display under that account on that site; data is not shared across sites. Changing the avatar, resetting to default, signing out (clears the local cache) or deleting the account deletes the server-side image and local cache under the matching rules; data export includes the avatar |
| **Web archive notification content** | ⚠️ Only with archiving enabled on the device and the account bound | Devices with archiving enabled upload encrypted notification title / body / app / package / time to the chosen site's account database (AES-256-GCM with a server-derived subkey, not end-to-end encrypted; the server can decrypt); retained 7 days / 200 records per account by default (1–90 days / 1–1000 records configurable per instance); viewable read-only in the web personal center after unlocking via email code or TOTP / recovery code; not uploaded when archiving is off |

> ⚠️ **Optional account and uninstalling**: optional account data lives in the independent account database of the site you chose, and is never shared across sites or instances. Uninstalling the app removes only local data and locally stored sign-in state (including the local avatar cache) — it does not delete the account, server-side device bindings, status snapshots, avatar or archives; unbind devices or delete the account in the web personal center. Signing out clears the current account's local avatar cache; changing the avatar, resetting to default and deleting the account delete the server-side image and local cache under the matching rules. Deletion removes the account, sessions, bindings, status snapshots, avatar and archives, leaving only security audit records (event, time, IP, UA and summary, no plaintext passwords or tokens) for at most 90 days.

### Bugly Crash Reporting (Off by Default, Opt-in)

- **Default state**: Off. The Bugly SDK is **not initialized** on cold start and makes no network requests; it is initialized only after the "More → Crash Reporting" switch is turned on (treated as user consent)
- **Purpose**: Only for collecting app crash information to help developers quickly locate and fix issues
- **Collected Content**: Crash stack, app version, system version, device model, CPU architecture
- **Log Protection**: Release builds strip all debug/info logs (`Log.v/d/i`) via R8; log output never contains notification titles, SMS bodies, verification codes or phone numbers, and the logs attached to crash reports follow the same rule
- **Data destination**: Uploaded to Tencent Bugly servers ([https://bugly.qq.com](https://bugly.qq.com)), accessible only by the developer for issue analysis
- **Not Collected by Bugly**: User contacts, SMS content, notification content, location information or any personal privacy data
- **How to disable**: Turn off the "More → Crash Reporting" switch; since the SDK cannot be de-initialized at runtime, disabling takes full effect after the next cold start
- **Compliance**: Disclosed per the minimal-necessity principle of China's PIPL; no data leaves the device before the switch is enabled

### Distribution Channels

This app includes sensitive permissions such as `RECEIVE_SMS` / `READ_SMS` / `REQUEST_INSTALL_PACKAGES` (core to its SMS notification recognition/forwarding and in-app update features), which do not comply with Google Play's policy on SMS permissions. It is therefore **not distributed via Google Play**; APKs are distributed through official channels such as the project website and GitHub Releases. Please obtain installation packages only from trusted sources.

## FAQ & Troubleshooting

### Not receiving notifications?
1. Is Notification Access permission enabled
2. Is battery optimization disabled
3. Is foreground service running
4. Is auto-start/background permission enabled for OEM devices
5. Is Webhook URL correct (testable in settings page)
6. Is the notification filtered by app filter / keyword filter

### Fnthink Push will not connect?
1. Is the service address selected on the More page reachable from the current network (China / Global)
2. Did device self-registration succeed (the Fnthink page can show its own identity)
3. Is the peer in your **pairing list**, and is forwarding checked for it
4. Are the certificate and system time correct (signatures are time-sensitive)

### Fnthink Push messages arrive late?
1. Confirm the server runs as a **single process**: `pm2 ls` must show exactly one `update-server`, and the startup log must contain `[single-instance] 检查通过`. A cluster start (`pm2 start ... -i N`) is rejected with a pointed log line; follow the command printed there
2. Make sure the phone is on the **battery-optimization allowlist** and **autostart** is enabled (Xiaomi / Huawei / OPPO require vendor settings; the receive page shows the exemption state)
3. With a healthy wake-up connection the server sends a wake immediately on connect and the client reseats timers on link-state changes; the fallback poll is **60s**, so healthy delivery should be a matter of seconds
4. Two cases can still be slow: reconnect windows after network / NAT changes (up to ~60s), and a genuinely **frozen** process (even alarms do not run; only vendor allowlisting helps)
5. On debug builds run `adb logcat | grep -E "fnthink|SSE"` and check for `SSE 流断了` / `SSE 超过` before the delay

### A remote-control instruction does nothing?
1. Was the matching level granted on the receiver (L1 read-only status queries are granted by pairing; L2 is per item; L3 is off by default)
2. Does the instruction carry an advanced key or TOTP — **L3 must carry one of them**; L1 queries need no credentials but accept only the six closed-vocabulary queries with no arguments
3. Was it cancelled inside the delay window (status bar or the top banner can cancel)
4. Is the item / action inside the closed vocabulary (6 L1 queries / 10 visible L2 actions / 7 L3 settings; anything outside is rejected and the receipt says so)
5. For actions that read local data (SMS / call log / contacts / recent notifications / immediate location / photo), was the item enabled on the receiver and the system permission granted? SMS search also needs SMS monitoring on, and camera snap needs the app UI visible in the foreground

## License

This project is open source under the [Apache License 2.0](LICENSE), with a companion [NOTICE](NOTICE) file for third-party attributions. See [LICENSE_CHANGE-en.md](LICENSE_CHANGE-en.md) for when this took effect and its scope.
