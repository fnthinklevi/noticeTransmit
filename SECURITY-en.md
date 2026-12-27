# Security Policy (SECURITY)

[中文](SECURITY.md) / English

This document describes the security-support scope, vulnerability-reporting process, and secure-deployment requirements for 通知推送助手 / NoticeTransmit.

---

## 1. Supported Versions

- **Only the latest stable release** receives security fixes. Currently supported: **v1.6.14 (build 234)** (single source: `pubspec.yaml`, guarded by `doc_consistency_test`).
- Older versions (including those no longer maintained) are not patched — please upgrade to the latest release.
- The server runtime follows the same boundary: `server/package.json` declares `engines.node` as
  **`>=24`** (Node.js 24 LTS). Deployments on EOL Node (18 / 20) are unsupported — the dependency
  chain (Express, otplib, …) stops delivering CVE patches there.

---

## 2. Reporting a Vulnerability

> ⚠️ **Do not disclose exploit details or PoC in public Issues.** Use a **private channel** below to avoid abuse.

**Reporting channels (pick one):**
- GitHub repo **Security → Report a vulnerability** (private security advisory — recommended);
- Or a private message to the maintainer: **j@fnthink.com** (the only contact address registered in this repository, see the Enforcement section of [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)).

**Please include, if possible:**
- Vulnerability type and location (file path / endpoint / module);
- Reproduction steps (environment, trigger conditions);
- Impact scope and severity assessment;
- If available, a suggested fix.

**Response expectations:**
- Initial response target within **72 hours**;
- Once confirmed, coordinate a reasonable public-disclosure timeline following responsible-disclosure principles;
- Please do not disclose details publicly before we agree on a time.

---

## 3. Security Design Overview (Scope)

### 3.1 Client (Flutter + Android)

- **Notification content is processed on-device by default**: system notifications are matched against
  rules, keyword-filtered and aggregated locally, then forwarded only to the Webhook / self-built app /
  SMTP targets the user configures, or to paired devices / the user-selected Fnthink server when the user
  explicitly enables Fnthink Push and consents. The optional account system is off by default; only after
  the user actively registers / signs in and binds a device does the chosen account server process account
  data. The read-only web inbox archive requires explicit opt-in on a bound device, is encrypted at rest
  with a server-held subkey (not end-to-end encrypted — the server can decrypt it for read-only display
  after unlock), and defaults to 7 days / 200 records per account. Bypass wake (off by default) matches only
  locally against the source app and keyword, then dismisses the notification without forwarding it,
  writing history or storing its body.
- **Contacts / call log / location / camera / recent notification text are not collected by default**: these permissions / reads are used only by paired remote-execution actions after the matching L2 item is granted item by item on this device (and, for call log / contacts / location / camera, after the local read switch and system permission are enabled); camera is also used for pairing QR scanning. An ungranted or disabled action fails with a readable reason rather than silently falling back to other data. Results and receipts are returned only to the paired device (and stored in both sides' message history); the server stores no plaintext body — while undelivered, bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry. SMS is read only after the user explicitly grants `READ_SMS` / `RECEIVE_SMS`, for verification-code recognition and remote search (which also requires SMS monitoring to be on); the normal forwarding path never reads it.
- **Encrypted local storage**: push history and statistics use SQLCipher (`sqflite_sqlcipher`,
  AES-256); channel credentials and sensitive settings use `flutter_secure_storage` / native
  `SecurePrefs` (AndroidKeyStore-backed EncryptedSharedPreferences, with the same master-key source
  on both sides).
- **Crash reporting (Tencent Bugly) is off by default**: the SDK is initialized only after the user
  opts in on the More page, then collects minimal data (crash stack trace, device model, OS version,
  app version, CPU architecture) and can be disabled at any time; while disabled the SDK never
  initializes and no data leaves the device.
- **Diagnostic logging is off by default**: toggled by tapping the version number **7 times** on the
  More page (native `DiagLog`, state persisted in SharedPreferences). Hard rule: **rule names /
  package names / counters only — never notification titles or bodies**.
- **Webhook signature anti-forgery** (v1.5.49+): WeCom and DingTalk append `timestamp` + `sign` to the
  URL, Feishu adds `timestamp` + `sign` inside the payload (all following each platform's native
  HMAC-SHA256 rule); generic Webhooks use the `X-Signature: sha256=<hex>` + `X-Timestamp` headers —
  prevents push content tampering or forgery.
  - **Replay protection (2026-12-13)**: V1's `X-Signature` signs **only the body**, and `X-Timestamp`
    is not part of the signature — so a captured valid request can be replayed with any timestamp and
    still verify. A coexisting `X-Signature-V2: sha256=<hex(HMAC-SHA256("<timestampMs>.<body>",
    secret))>` is now sent as well: the timestamp is bound into the signature, so a server can reject
    stale or duplicate requests. **V1 is still sent unchanged — no existing self-hosted server
    breaks**; new servers should verify V2 (checking `X-Timestamp` against `X-Signature-V2`).
  - **Signing failures no longer degrade silently (2026-12-13)**: when a secret is configured but no
    signature can be produced, the request used to be pushed **unsigned** (the receiver's
    verification would fail; without verification the secret was simply wasted, and nobody knew the
    request was unsigned). The push path is now **fail-closed**: the message is not sent, it is
    recorded as failed, and it is neither retried nor queued.
- **Webhook delivery verification** (v1.5.49+): parses platform response codes (WeCom errcode=0,
  DingTalk errcode=0, Feishu StatusCode=0, Bark code=200, etc.) to determine real delivery status —
  HTTP 2xx with business failure is no longer misreported as "sent". (Fixed in v1.5.69: Bark business
  failures used to be always marked as success because its response has no `ok` field)
- **Push-toggle state isolation** (v1.5.50+): when push is paused via the foreground notification
  action, monitoring continues but webhook sending is skipped; state persists to SharedPreferences and
  survives restarts.
- **Certificate-pinning framework (disabled by default, native side only)**: `CERT_PINS` +
  `ENABLE_CERT_PINNING` (OkHttp CertificatePinner, SPKI pins). Always off in the debug variant.
  Enablement and rotation are described in `docs/cert_rotation_runbook.md`.
  **The Dart side does no certificate pinning** (B11, 2026-12-13): the fingerprint comparison that
  `pinned_http_client.dart` used to hang on `badCertificateCallback` was backwards — that hook only
  fires when standard TLS validation **fails**, so a certificate issued by a valid CA never had its
  fingerprint checked, while a fingerprint match returned `true`, i.e. "accept a certificate that
  would have been rejected". That block has been removed; the update chain's root of trust is the
  pre-install **APK signature check** (anchored on the already-installed app's signing certificate,
  independent of any distribution server), and `pinned_http_client.dart` now only sets a browser
  User-Agent (to avoid Cloudflare 403).

### 3.2 Admin server (`server/`, Node.js 24 + Express 5)

- **Login authentication**: the admin token is compared with bcrypt against `ADMIN_TOKEN_HASH`; no
  plaintext credential lives in the repo or in logs. TOTP two-factor authentication is supported
  (otplib v13, compatible with Google Authenticator).
- **TOTP secret stored encrypted**: AES-256-GCM with the key from `ENCRYPTION_KEY`; if the key is
  missing or malformed the code refuses to use it, warns loudly, and stores the secret in plaintext
  (see 4.2).
- **One-time recovery codes**: enabling 2FA generates **8** recovery codes (stored as bcrypt hashes),
  for device-loss recovery only. Consumption re-reads the config inside a critical section and is
  **one-time**, so concurrent replays of the same code can succeed only once. Old codes are invalidated
  by `POST /api/admin/totp/regenerate-recovery`.
- **Credentials travel only in headers / POST bodies**: the token and session are accepted only via
  HTTP headers (`x-admin-token` / `x-session-id`), **never as URL parameters**; recovery codes are the
  same (`GET /api/admin/totp/setup` returns 400 when it detects a `recoveryCode` query parameter and
  points to `POST /api/admin/totp/rebind`), keeping them out of access logs and browser history.
- **Session security**: session IDs come from `crypto.randomUUID()`; a fixed 24-hour TTL that is
  **never extended by activity**; `POST /api/admin/logout` revokes the current session;
  **enabling 2FA revokes all sessions** (`revokeAllSessions`), and `authMiddleware` additionally
  rejects token-only sessions minted before 2FA was enabled, so "turning 2FA on later" cannot be
  bypassed by an existing session.
- **Rate limiting counts per route bucket**: each IP is accounted per bucket in a 60-second window
  (`RATE_LIMIT_GENERAL_MAX` default 60, auth bucket `RATE_LIMIT_AUTH_MAX` default 5) rather than per
  exact path — otherwise arbitrary 404s and random query strings would inflate the in-memory table and
  its persisted file. The table also has a hard entry cap, cleaned before refusing to account.
- **IP blocking**: **5 failed 2FA attempts within a 10-minute window block that IP for 1 hour**.
  Blocked-IP state is **memory-authoritative** and written through on change (no per-request synchronous
  file read on the event loop). Public endpoints (`/health`, `/api/version/*`) are exempt from blocking
  and rate limiting, so an accidental block behind a shared NAT egress cannot break everyone's update
  checks. `DISABLE_IP_BLOCKING=1` temporarily counts without blocking, for incident response.
- **Security response headers**: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`,
  `Referrer-Policy`, `X-Permitted-Cross-Domain-Policies: none`, HSTS; the admin page (`admin.html`)
  additionally gets a strict CSP (`script-src 'self'`, `object-src 'none'`, `frame-ancestors 'none'`,
  `form-action 'self'`), and `/api/admin/*` responses are cache-disabled.
- **Version-config writes are a whitelist projection**: `POST /api/admin/version` persists only keys
  registered in `VERSION_CONFIG_FIELDS` (`latestVersion`, `latestBuild`, `forceUpdate*`, `changelog`,
  `downloads`, `fileSizes`, `sha256`, `minSupportedVersion`, plus the legacy-client compatibility
  fields `downloadUrl` / `fileSize`); unregistered keys are ignored, per-field type validation must pass
  before the file is written, and every per-ABI download URL must be `https://`.

### 3.3 Optional Account System (`server/lib/account/` + web personal center + Android)

- **Role and isolation**: optional and off by default. Device address remains the primary key between devices; the account is only a control plane, and a web session is never allowed to call `/api/fnthink/*` in place of a device's Ed25519 signature. Each deployment instance uses its own account database, `.env`, `ENCRYPTION_KEY` and sessions; nothing is shared across instances.
- **Passwords and login risk controls**: account passwords use scrypt hashing; the login identifier bucket locks for 15 minutes after 5 failures in 10 minutes (5th attempt returns 401, 6th returns 429 `too_many_attempts` + `retryAfterSeconds`), the IP bucket locks for 15 minutes after 30 failures; after a single failure, subsequent logins require CAPTCHA and return `captchaRequired` / `resetCaptcha`; route-level rate limits (auth 30/min/IP, captcha 60/min/IP, device 120/min/IP).
- **Sessions and same-origin checks**: the `fn_account_sid` session cookie is HttpOnly / SameSite=Lax / Path=/, gains Secure when the reverse proxy sets `X-Forwarded-Proto: https`, and lasts 7 days; write requests check same-origin `Origin` (origin-less App / curl requests pass); credential comparisons are constant-time; all `/api/account/*` responses are `Cache-Control: no-store`.
- **CAPTCHA**: `CAPTCHA_PROVIDER` supports `cap` (embedded `capjs-core`), `turnstile` and `hcaptcha`; in production `off` or unset fails closed with `503 captcha_misconfigured`; redeemed tokens are stored once to block replay.
- **Email verification and account changes**: registration requires email verification (one-time token with resend cooldown); forgot-password and resend responses are uniform 200 to prevent enumeration; reset tokens are one-time and revoke all old sessions; password change keeps the current session and revokes the others; email change requires the current password plus TOTP / recovery code when enabled, then revokes all sessions and notifies the old address.
- **TOTP and recovery codes**: verified with `otplib`; the TOTP secret is encrypted with AES-256-GCM using an HKDF domain-separated subkey derived from `ENCRYPTION_KEY`; enabling requires confirmation; recovery codes are stored only as scrypt hashes and consumed once; 2FA challenges are time-limited and attempt-limited.
- **Device binding and status reporting**: `/api/account/devices/bind` requires both the account session and a device Ed25519 signature (timestamp window + nonce replay protection); a device can be bound to only one account at a time; status reporting accepts only a device signature (no cookie), and `statusVisible=false` stores no snapshot; the device address code is still generated from the client's local key.
- **Optional avatar**: the default is an initial-based avatar generated locally, with no data uploaded. Only when the user actively changes the avatar is the source image first compressed locally on the device or in the current browser (at most 256×256, 64KB, PNG/JPEG), then uploaded to the `account_avatars` table in the chosen site's independent account database. The server checks the base64 length (≤98304 chars), decoded size 1–65536 bytes, and PNG/JPEG magic bytes matching the declared MIME (rejecting SVG/HTML), then fully decodes it with `sharp`: PNG chunks are checked for length and CRC through IEND, JPEG must contain SOI/EOI, and truncated/corrupt images or images over 1024px per side or 1,048,576 total pixels are rejected; it auto-orients by EXIF, center-crops to 256×256 and re-encodes to JPEG across quality steps (≤64KB, stripping EXIF/ICC and trailing payloads). Only the owner's signed-in session can read or write it, and there is no public URL. Responses are fixed to `image/jpeg` with `Cache-Control: no-store` and `nosniff`, `ETag`/`avatarVersion` increase on every change, and the write path is limited to 10 requests per IP per 10 minutes (`too_many_attempts`). New avatars are stored as normalized JPEG at rest (not end-to-end encrypted) and are not shared across sites; legacy PNG/JPEG rows remain readable as-is; reset and account-deletion transactions remove the server-side image, signing out clears the current account's local cache, and export includes the normalized image when an avatar is set.
- **Web read-only archive and quick requests**: archive payloads are AES-256-GCM encrypted with an HKDF-derived archive subkey (not end-to-end encrypted — the server can decrypt them for read-only display after unlock); web unlock requires an email code or TOTP / recovery code with attempt limits; quick requests only create pending requests, which the sender device polls with its signature and executes via signed `/api/fnthink/*` calls to the target (`message` and `l1` both require the target to authorize the sender in `grantsBy`, and `l1` additionally requires the target's `sameAccountL1`); sensitive actions (password change / email change / TOTP disable / export / delete) pass a trusted-device confirmation gate whose confirmation is one-time, time-limited, bound to its target/action and never self-approved; trust cannot be self-granted by a device's signature — first grant and last revocation require website password (plus TOTP/recovery code).
- **Export and deletion**: export requires the current password (plus TOTP / recovery code when enabled) and trusted-device confirmation when a trusted device is configured; after writing an audit entry it returns account profile, active device bindings, decrypted archive records (plus the raw avatar image when an avatar is set) and up to 100 recent security audit events (excluding IP / UA and high-frequency status/archive events) as JSON. Deletion requires password + TOTP / recovery code (if enabled) + typing the current username to confirm (plus trusted-device confirmation when applicable); a transaction removes the account, sessions, email tokens, TOTP secret and recovery codes, login risk/challenge records, device bindings, status snapshots, archives and unlock state, avatar, quick requests and trusted confirmations, clears the cookie and best-effort sends a deletion notice email; only security audit records are retained for at most 90 days (event, time, IP, UA and summary, never plaintext passwords, tokens or recovery codes).
- **Data boundary and third-party processors**: account data stays in the independent account database of the site you choose and is never shared across instances; official instances are operated by the project, while self-hosted or third-party instances are operated by their deployers. Transactional email goes through the SMTP service configured for that instance; human verification uses Cap (self-hosted on the site), Cloudflare Turnstile or hCaptcha, whose widgets may process IP address, browser environment and interaction data. Account data is never used for advertising, and web archives are decryptable by the server only for read-only display after unlock.
- **Deployment requirements**: production must configure `ENCRYPTION_KEY`, SMTP seven variables and a valid CAPTCHA provider; the reverse proxy / CDN must allow `/captcha.html`, `/captcha.js` and Cap static assets, and pass `X-Forwarded-Proto: https` from the TLS terminator; see the deployment guide for variables and acceptance checks.

---

## 4. Secure Deployment & Operations

### 4.1 Secret Management (Important)

`server/.env` holds the real secrets (`ADMIN_TOKEN_HASH` and `ENCRYPTION_KEY`); **do not commit it to the repo** (it is ignored by `.gitignore`; the repo keeps only the `.env.example` placeholder template).

Deployment rules:

1. The real `.env` is **not under version control** — it exists on the deploy host only; never commit it;
2. Inject secrets via environment variables; **never hardcode** them in code or config. When
   `ADMIN_TOKEN_HASH` is missing the server exits immediately instead of booting with empty credentials (fail-closed);
3. `ADMIN_TOKEN_HASH` can be rotated periodically; once `ENCRYPTION_KEY` has been used for admin TOTP or the optional account system (TOTP secrets / web archive) it is **not rotatable** — existing ciphertext becomes undecryptable; back it up together with the account database and keep it offline. APK signing key rotation is covered separately in 4.5;
4. Optional-account SMTP passwords, CAPTCHA secrets and `ACCOUNT_INVITE_CODE` also belong only in `.env`; never commit them, log them, or include them in exports;
5. The same applies to Android release signing material: locally via the ignored
   `android/key.properties`, and in CI only `build-apk.yml` receives it from GitHub Actions Secrets —
   the PR-gate workflow holds no signing material at all.

### 4.2 Encryption & Transport

- `ENCRYPTION_KEY` must be **64 hex characters** (AES-256-GCM needs 32 bytes). An invalid format is ignored and the admin TOTP secret is stored in **plaintext** — self-check before committing; the optional account system fails closed in that case (`503 encryption_key_missing`) instead of falling back to plaintext.
- The optional-account session cookie only gets `Secure` when the HTTPS-terminating reverse proxy sets `X-Forwarded-Proto: https`; set `TRUST_PROXY` to your own hop count, otherwise login risk controls and rate limits account the wrong client IP.
- CORS by default **allows only origin-less (native / curl) requests**; browser cross-origin access to the web admin requires an explicit `ALLOWED_ORIGINS` allowlist — **do not set it to `*`**.
- Behind a reverse proxy (e.g. Nginx), configure proxy hops via `TRUST_PROXY` (default `0` = trust no `X-Forwarded-For`). Leaving it unset accounts all IP blocking/rate limiting against the proxy IP (hurting every user); setting it too loosely lets attackers forge headers to bypass blocks.
- Admin endpoints (`/api/admin/*`) must sit on a trusted network or behind extra access control (e.g. internal-only bind, WAF / credential gateway).
- The server **supports single-instance deployment only**: rate-limit counters, sessions and IP blocks live in process memory, so PM2 cluster mode, Docker multi-replica or multi-host load balancing make state drift (a session created on instance A is invalid on B, blocks drift).
- Pin the runtime to Node.js 24 LTS (`engines.node >= 24`); CI and production match, so the authentication chain never runs on an EOL runtime.

### 4.3 Client

- Release builds enable R8 obfuscation and resource shrinking (`isMinifyEnabled` / `isShrinkResources` + `proguard-rules.pro`); keep the deobfuscation mapping file for readable crash logs.
- Notification-listener, battery-optimization whitelist, and auto-start permissions are granted by the user; missing permissions are functional limitations, not security vulnerabilities.
- Optional-account site sessions and cookies are stored only in secure storage, requests go through `PinnedHttpClient`, and CAPTCHA runs in an in-app same-origin WebView; account passwords never enter diagnostic logs or configuration backups. Avatar source images are compressed on-device before upload; local avatar caches are isolated by site and account and cleared on sign-out, reset or account deletion, and never enter configuration backups or diagnostic logs.
- The app requests only what its features need. Contacts, location, call log, camera, SMS and recent notification text are used only by paired remote reads after per-item user grants (camera also serves pairing QR scanning); `QUERY_ALL_PACKAGES` is used only on-device for app filtering, rule applicable apps, the remote-trigger app list and choosing the bypass-wake doorbell app, and is never uploaded.

### 4.4 APK Integrity Verification — sha256 (v1.5.69+)

- **Transport-layer additional check**: `server/data/version.json` carries the sha256 of each ABI's
  APK (64-char lowercase hex). The app computes the value natively after download and **before**
  signature verification.
- **Behavior**: mismatch → delete the APK and block installation (fail-closed); field absent on the server → skipped (legacy server compatibility, the signature check remains the root of trust); verification channel error → skipped.
- **Positioning**: the signature check is the root of trust (independent of the distribution server); sha256 protects against CDN corruption / in-transit tampering — the two layers complement each other.
- `bash .github/scripts/release_local.sh` backfills the `sha256` field automatically, and
  `bash .github/scripts/check_version_consistency.sh` verifies that all four ABI entries exist and are
  well-formed.

### 4.5 APK Signing Keys & In-App Updates (Important)

In-app updates trust **whether the downloaded package's signing certificate matches the installed app**
(`ApkSignatureVerifier`, fail-closed: any parse/read error counts as a failure), and additionally reject
version downgrades (any `versionCode` lower than the installed one is refused). This root of trust is
independent of the distribution server, which defends against a compromised server, poisoned mirrors and
CDN hijacking.

> ⚠️ **Operational risk**: precisely because the root of trust is the on-device signature,
> **rotating the signing key makes existing users unable to upgrade via in-app update forever**
> (the new package's signature necessarily mismatches — they must uninstall and reinstall).
> Before rotating, read Section 7 of `docs/cert_rotation_runbook.md` and use the
> **multi-signing transition**.

If you must switch keys immediately (e.g. after a leak) with no transition window, state clearly in the release notes that users must uninstall and reinstall.

---

## 5. Out of Scope

- Security of third-party Webhook / SMTP targets configured by the user.
- Local data protection after the device is rooted / privilege-escalated.
- Functional failures caused by missing system permissions (not a security vulnerability).
- Configuration defects of a self-hosted instance (a guessable admin token, `.env` or recovery codes pasted into a public channel, etc.): still welcome to report, but triaged as a configuration issue rather than a vulnerability in this project (see 4.1 for the configuration requirements).
- Upstream vulnerabilities in dependencies: report via the dependency's own channel and upgrade in this project accordingly.

---

## 6. Acknowledgments

Thanks to every security researcher who reports issues through responsible disclosure.
