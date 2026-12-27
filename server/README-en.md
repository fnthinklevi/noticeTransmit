# Notification Push Helper — Update Server

Version update service, built with Node.js + Express.

> 💡 **Don't want to maintain a server?** This project also supports [GitHub Pages static deployment](GITHUB_PAGES-en.md), zero-maintenance and free. The client auto-compatibles with both modes.

## Official instance vs. your own instance (read this first)

"Official instance" and "self-hosted instance" are two different things, and the difference is not a setting — it is a promise:

| | Official instance | Self-hosted instance (yours) |
|---|---|---|
| What it is | The maintainer's default service address | The `server/` you run on your own VPS / NAS / home connection |
| Who maintains it | The maintainer | **You** |
| Availability promise | Per the published status page | **None** — downtime, reboots and expired certificates are yours |
| Support | Handled by the maintainer | **Not provided**, and it does not represent the official one |
| Version upgrades | Ship together with the App | You track them yourself (see below) |

Concretely, that means three things:

1. **Work out which side you are on before reporting a problem.** The App shows the service address it is currently using (fnthink Push page → Settings → Service address). If you changed it to your own instance, "it will not connect" is your server's business — not something this repository's issues cover.
2. **Everything on a self-hosted instance is your responsibility.** It runs the same code, but it handles your data: who may register, who may push to this device, and what gets delivered are decided by that instance's configuration and credentials.
3. **A third-party instance sees your message bodies.** fnthink Push relays message content through whichever server you connected to (the in-app privacy notice says so too). If that is the official instance, bodies pass through a service operated by the maintainer; if it is someone else's, **they can read the message body and metadata** — the same exposure as pointing a webhook at a target. Only connect to instances you trust.

***

## 🔢 Version policy: stay in step, or stay put

**The only thing the maintainer guarantees is that the App and the official instance upgrade together.**

- **Official instance**: follows the App release. Nothing for you to do.
- **Self-hosted instance**: **pinned to whenever you choose.** This repository does not keep your instance aligned with any App version.

That is not "we don't support self-hosting" — it is that nobody can decide this for you: your machine may have been powered off for three months.

### How you find out

There is a **contract version gate**: if the client brings a contract version this server does not implement, it **refuses outright** rather than making the best of it — half-understanding a new protocol is more dangerous than an error. You will see it in two places:

1. The App: it cannot connect, or it reports a protocol mismatch.
2. The server: the verdict of `npm run fnthink:doctor` (next section).

### How you upgrade

```bash
# 1) take the new code — the whole server/ tree (the contract is inside server/protocol/)
# 2) upload — see the upload red lines above; never overwrite data/ or .env
#    server/server-manifest.json must go up too: without it /health can only report serverVersionStatus: unknown
# 3) run the self-check
npm run fnthink:doctor -- --url https://your-instance.example
```

> ⚠ **Overwriting only part of the tree and missing `server/protocol/fnthink-v1.json` is the most common mismatch.** New code with an old contract throws at startup, and the symptom is "the service is up but every push endpoint returns 503". That is exactly what `fnthink:doctor` reports.

***

## 🩺 One-command self-check: `npm run fnthink:doctor`

The failure mode of the fnthink Push layer is most often a **version mismatch**, which never says "I am broken" — it just says "cannot connect". This command turns that vague symptom into a verdict.

```bash
# check the local copy only (no server needs to be running)
npm run fnthink:doctor

# also ask a deployed instance to report its contract version and reconcile it
npm run fnthink:doctor -- --url https://your-instance.example
```

**The exit code has three levels**, and that is the command's entire contract:

| Code | Meaning | What to do |
| --- | --- | --- |
| `0` | Everything matches | Nothing |
| `1` | **Mismatch** | Contract and code are from different generations. Upload a matching pair |
| `2` | **Cannot tell** | A file is missing, or the instance is unreachable. That is **not** a version problem — do not go swapping contracts |

> ⚠ Level 2 exists on purpose: "unreachable" and "wrong version" are different problems, and collapsing them sends you re-uploading contract files at a networking problem.

It only reads: it issues no state-changing request and never touches your `data/`.

***
***

## 🚀 Quick Start (5 minutes)

### Step 1: Prepare the Environment

**Node.js 24 LTS or newer is required**: `engines.node` in `server/package.json` is `>=24`, and both CI (`setup-node` in `.github/workflows/analyze.yml`) and the contract tests are verified on Node 24. The old "v14 or above / 18.x / 20.x" wording is obsolete.

**Check if installed:**

```bash
node -v
npm -v
```

The version must be `v24.x` or higher. If you see `v18.x` / `v20.x`, upgrade to 24 LTS before deploying.

**Not installed? Download here:**

- Official site: <https://nodejs.org/> (pick 24 LTS)
- Windows: download the .msi installer, click through
- Linux: recommended to use nvm for multi-version management (`nvm install 24 && nvm use 24`)

### Step 2: Upload Files to Server

Upload the `server` folder to your server, e.g. to `/opt/update-server/`.

> ⚠️ **The protocol contract lives at `server/protocol/fnthink-v1.json` and ships with `server/`**: the public face of fnthink push (`/api/fnthink/*`) reads that file by default; there is no separate copy beside the code directory any more. If you overwrite only part of the tree and miss it, that face **degrades to 503 at startup**, with `[fnthink] 协议入口没有起来` plus the missing file named on the first screen of the log (the admin console and the update channel are unaffected).
>
> That degradation is **deliberate**: a contract that cannot be read must never be treated as "no limits / no checks", so the whole segment is switched off instead. If you want `/api/fnthink/*` to work, make sure `server/protocol/fnthink-v1.json` is uploaded. The code resolves it two levels up from `lib/fnthink`, i.e. `server/protocol/`.
>
> ⚠ **Non-standard layouts only** (contract not under `server/protocol/`): set `FNTHINK_CONTRACT=<absolute path to your contract>/fnthink-v1.json` in `.env`. Standard deployments do not need it.
>
> **Re-upload it whenever the contract changes** (new or renamed fields): new code against an old contract throws at startup (e.g. `limits.unauthenticatedPerMinute` missing) and the face degrades to 503 — the error names the missing key.

> ⚠️ **Upload red lines (this project is deployed by *uploading the `server/` folder*, not by `git pull`)**: an upload must **never overwrite or delete** the following — losing them means redoing configuration, or locking the admin out of the console:
>
> - `server/data/` — holds `totp.json` (TOTP secret + recovery-code hashes), `sessions.json`, `blocked_ips.json`, `failed_attempts.json`, `rate_limit.json`, `version.json`. The repository's `data/` contains **only** `version.json`; everything else is runtime state produced on the server. The five fnthink tables (`fnthink_devices.json` / `fnthink_pair_requests.json` / `fnthink_endpoints.json` / `fnthink_nonces.json` / `fnthink_messages.json`) are **identity data** too: losing the device table means every device re-registers, losing the pairing table means every established grant is gone (devices must re-pair by QR code).
> - `server/.env` — live secrets (`ADMIN_TOKEN_HASH` / `ENCRYPTION_KEY`); only `.env.example` is committed.
> - `server/node_modules/` and `package-lock.json` (`.gitignore` excludes `server/node_modules/`).
>
> **Never use a `--delete` style sync** (`rsync --delete`, or the "mirror directory" mode of some SFTP clients): it deletes server-only files such as `data/totp.json`, and the result is **the 2FA secret and all recovery codes are gone — the owner can no longer log into the admin console** (only the "Manually Resetting Two-Step Verification" procedure below recovers access). Overwrite file by file, or only code files (`server.js` / `lib/` / `public/` / `package.json` / `server-manifest.json` / docs). ⚠️ `server-manifest.json` is the manifest behind the version self-check: **missing it does not break the update channel, but `/health` can only report `serverVersionStatus: unknown`**.

### Step 3: Install Dependencies

On the server, in the `server` directory:

```bash
cd server
npm install
```

When you see `added X packages`, it's done.

After the first deployment, copy `.env.example` to `.env` and fill it in (`ADMIN_TOKEN_HASH` is mandatory — the service exits immediately without it).
**On every later code upload**, reproduce dependencies exactly from the lock file (`npm rebuild` is a fallback when a dependency needs rebuilding across a Node major bump; bcryptjs itself is pure JS):

```bash
npm ci        # installs strictly from package-lock.json (clears node_modules, leaves data/ and .env alone)
# or npm install (installs within the package.json ranges)
```

### Step 4: Start the Service

```bash
npm start
```

When you see output like the following, the service has started (the banner is hardcoded Chinese in `server.js`):

```
==============================
  更新服务已启动          (update service started)
  端口: 3456              (port: 3456)
  时间: ...               (time)
==============================
```

After it, the process lists every endpoint, the 2FA diagnostics line (`二步验证诊断: enabled=… secret=… 恢复码=… ENCRYPTION_KEY=…`) and the `DISABLE_IP_BLOCKING` state — the first place to look when a TOTP code mysteriously fails.

**Default port is 3456**. Change it with the `PORT` environment variable.

### Step 5: Verify the Service

Open in your browser:

```
http://your-server-ip:3456/health
```

If it returns:

```json
{ "status": "ok", "timestamp": "..." }
```

The service is running normally! 🎉

### Step 6: Publish Your First Update

**Publish an APK update:**

1. Place the APK under `server/public/apks/` (this repo's release script archives as `server/public/apks/<version>/notice_<flavour>_<version>.apk`). It is served from the web root: `https://your-domain/apks/<version>/xxx.apk` (the legacy `/public/apks/...` prefix still works).
2. Edit `server/data/version.json` (current contract: four-arch `downloads` / `fileSizes` / `sha256`):

```json
{
  "latestVersion": "1.2.0",
  "latestBuild": 19,
  "forceUpdate": false,
  "forceUpdateVersion": "1.0.0",
  "forceUpdateBuild": 1,
  "changelog": "1. New feature\n2. Bug fixes",
  "downloads": {
    "arm64": "https://cdn.example.com/app/notice/update/1.2.0/notice_arm64_1.2.0.apk",
    "arm32": "https://cdn.example.com/app/notice/update/1.2.0/notice_arm32_1.2.0.apk",
    "x86_64": "https://cdn.example.com/app/notice/update/1.2.0/notice_x86_1.2.0.apk",
    "all": "https://cdn.example.com/app/notice/update/1.2.0/notice_all_1.2.0.apk"
  },
  "fileSizes": {
    "arm64": 27711096,
    "arm32": 23787240,
    "x86_64": 29809646,
    "all": 76161926
  },
  "sha256": {
    "arm64": "<64 lowercase hex chars for the arm64 APK>",
    "arm32": "<sha256 of the arm32 APK>",
    "x86_64": "<sha256 of the x86_64 APK>",
    "all": "<sha256 of the universal APK>"
  },
  "minSupportedVersion": "1.0.0"
}
```

Every `downloads` value must be an absolute `https://` URL when submitted through `POST /api/admin/version` (the server validates it); a relative path (e.g. `/public/apks/app-release.apk`) only works when you hand-edit the file, because the client resolves it as "server URL + relative path".

3. Save the file — **no need to restart the service** (config is read on each request)

***

## 📁 Directory Structure

```
server/
├── server.js              # Entry point (startup + graceful shutdown + periodic persistence)
├── lib/                   # Modular layers
│   ├── app.js             # App assembly (CORS/headers/static/rate limits/mounts; exports app for tests)
│   ├── store.js           # Storage / persistence (rate limits, sessions, IP blocks, TOTP, recovery-code lock)
│   ├── otp.js             # TOTP wrapper (otplib v13, explicit crypto/base32 plugins)
│   ├── middleware.js      # Security headers / rate limit / blocking / auth / errors
│   ├── routes/            # Routes (auth.js / version.js / alerts.js / ops.js / echo.js / account.js)
│   ├── account/           # Optional account module (config / db / security / mailer / captcha — 5 modules)
│   └── fnthink/           # Fnthink surface (25 modules: routes / delivery / pairing / endpoints / long-poll waiters / SSE doorbell / rate limit / version echo …)
├── test/                  # HTTP contract tests (jest + supertest: security headers, admin surface, fnthink surface, optional account phases 1–3)
├── package.json           # Dependencies and scripts (engines.node = ">=24")
├── package-lock.json      # Lock file used by npm ci
├── babel.config.js        # Jest ESM compatibility
├── .env.example           # Environment variable template (copy to .env and fill in)
├── .env                   # Live secrets (git-ignored; never commit, never overwrite on deploy)
├── .prettierrc            # Code style (used by npm run format)
├── README.md / README-en.md
├── GITHUB_PAGES.md / GITHUB_PAGES-en.md
├── data/                  # Runtime state directory (auto-created when missing)
│   ├── version.json       # APK version config (the only file tracked in git)
│   ├── totp.json          # TOTP secret (AES-256-GCM) + recovery-code bcrypt hashes
│   ├── sessions.json      # Admin sessions (24h TTL)
│   ├── blocked_ips.json   # IP block list (memory-authoritative, write-behind)
│   ├── failed_attempts.json # 2FA failure counters (10-minute window)
│   ├── rate_limit.json    # Rate-limit counters (only entries inside the current window)
│   └── account/           # Optional account SQLite DB (account.sqlite by default; runtime state, never commit/overwrite)
├── github-pages/          # Pages-only template (account.html site picker; copied over _pages/ by deploy-pages.yml for GitHub Pages, not served by the Node site)
└── public/                # Static assets (tracked in the repo; NOT auto-created)
    ├── index.html         # Marketing site
    ├── admin.html         # Admin console page
    ├── admin.js           # Console script (external file, required by the strict CSP)
    ├── account.html / account.js / account.css / account-entry.js  # Optional account entry & personal center
    ├── captcha.html / captcha.js  # Native WebView captcha page (Cap / Turnstile)
    ├── i18n.js            # zh/EN dictionary for the marketing site
    ├── app_icon.png / favicon.ico
    └── apks/              # APK archive dir (git-ignored; exists on the server only)
```

> 💡 **Tip**: only `data/` is auto-created on startup (`fs.mkdirSync(DATA_DIR, {recursive:true})` in `lib/store.js`). If `public/` is missing, static files simply 404 — ship it with the code.
> Everything in `data/` except `version.json` is runtime state, not tracked in git, and **must never be overwritten by a deployment upload**.

***

## ⚙️ Configuration Details

### Environment Variables

Provided via `.env` (template: `server/.env.example`) or real environment variables; `.env` is git-ignored.

| Variable | Description | Default |
| --- | --- | --- |
| `PORT` | Server listen port | `3456` |
| `ADMIN_TOKEN_HASH` | bcrypt hash of the admin token (not the plaintext). **If unset, the process logs an error and calls `process.exit(1)`** | none (mandatory) |
| `ENCRYPTION_KEY` | AES-256-GCM master key for the admin / account TOTP secrets and web archive payloads, **must be 64 hex characters** (32 bytes). The account module derives separated TOTP and archive subkeys via HKDF (loss means TOTP unavailable and archives undecryptable); an invalid admin key format is discarded with a warning and the admin secret is stored in plaintext | none (strongly recommended) |
| `NODE_ENV` | Runtime environment. Only affects whether error responses leak internals: `development` adds the `error` field, anything else returns just "服务器内部错误" | unset (`.env.example` ships `production`) |
| `TRUST_PROXY` | Reverse-proxy hops to trust. `0` = trust no proxy headers (fail-safe default for direct deployments); a single Nginx layer needs `1`, Nginx + CDN needs `2`. Left unset behind a proxy, IP blocking and rate limiting all count the proxy IP; set without a proxy, attackers can spoof `X-Forwarded-For` to evade blocks | `0` |
| `FNTHINK_GEO_TRUST` | **Declares which geo header this instance treats as trustworthy**: `cf` (trust `cf-ipcountry`) / `header` (trust the `FNTHINK_GEO_HEADER` one) / `cf,header`. Only set this when you have verified that your reverse proxy / CDN **overwrites or generates** that header; if your edge forwards client-supplied headers verbatim, do not declare trust (clients can forge it). **Undeclared = no conclusion** (`country:null`, the app falls back to latency alone); writing `1` / `true` also counts as undeclared | unset |
| `FNTHINK_GEO_HEADER` | Custom geo header name for `GET /api/version/region`. Only fill it when your edge provides a trustworthy geo header and you set `FNTHINK_GEO_TRUST=header`; the header name alone keeps the endpoint at `country:null` (deliberate: behind a forwarding CDN anyone can write that name) | unset |
| `FNTHINK_EDGE` | The **only** source of the edge label (e.g. `cloudflare` / `edgeone` / your edge name). The presence of `cf-*` headers is only a fact (`sawCfHeaders` in the response), never used to infer the edge. Falls back to `unknown` | unset |
| `FNTHINK_GEO_ECHO` | Temporary instrument: with `1` the endpoint also returns the **names** of the request headers (names only, never values), so one curl reveals what the edge in front actually sends. **Turn it back off after measuring** | unset (off) |
| `ALLOWED_ORIGINS` | CORS allow-list, comma separated. Requests without an Origin (native app / curl / same-origin) are always allowed; `*` restores allow-all. **Unset means a cross-origin browser request carrying an Origin is refused** (the same-origin console is unaffected) | empty |
| `DATA_DIR` | Runtime state directory (`version.json` / `totp.json` / `sessions.json` / …), used for test isolation | `<server>/data` |
| `RATE_LIMIT_GENERAL_MAX` | Global limit: max requests per IP per **route bucket** per 60 s | `60` |
| `RATE_LIMIT_AUTH_MAX` | Extra limit for `/api/admin`: max requests per IP per minute | `5` |
| `RATE_LIMIT_FNTHINK_MAX` | Rate limit for the **whole** public face (`/api/fnthink/*`), per IP per minute — a flood brake only. The per-endpoint quotas (per IP: `register` = 30/min · 3000/day; per device address: the three pairing steps and `/message` = 60/min · 5000/day; `poll`/`ack` derived from `presence` = 14/min, no daily cap) all come from the contract's `limits` section and are **not** configured here — tune the contract for those; this knob only bounds "one IP fanning out across every endpoint" | `300` |
| `FNTHINK_CONTRACT` | Override for the contract file path. The default is derived from the code location (`server/lib/fnthink`, two levels up, then `server/protocol/fnthink-v1.json`, shipped with `server/`). **Only set an absolute path when the contract does not live under `server/protocol/`** | auto-detected |
| `ECHO_TOKEN` | Secret for `/api/echo` (the T09 generic intake echo). **If unset, the endpoint always returns 404**, indistinguishable from an unknown route | unset (endpoint off) |
| `METRICS_ENABLED` | Master switch for the metrics surface (T187 slice 1). **On by default**; `0` / `false` / `no` / `off` (case-insensitive) stops both collection and the endpoint | on |
| `METRICS_TOKEN` | Read secret for `GET /metrics` (Prometheus text surface). Only announced when set, via `Authorization: Bearer <token>`; **when unset the endpoint returns 404, indistinguishable from an unknown route** — a deliberate fail-closed default: a metrics page is operational read-out meant for the outside world. Surrounding whitespace is trimmed, so a trailing space in `.env` is not treated as unset | unset (endpoint off) |
| `DISABLE_IP_BLOCKING` | `1` / `true` / `yes` disables IP blocking (failures are still counted, nothing is rejected) — emergency escape hatch for a wrongly blocked NAT egress | off |

Generate the two secrets (after `npm install`; substitute real values, **never paste them into a doc or commit them**):

```bash
# ADMIN_TOKEN_HASH: bcrypt cost 10
node -e "console.log(require('bcryptjs').hashSync('<your-admin-token>', 10))"
# ENCRYPTION_KEY: 64 hex characters
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

> ⚠️ Once `ENCRYPTION_KEY` has been used to enable 2FA or the optional account module it **can never be rotated**: with a different key the ciphertext in `data/totp.json` and the account DB cannot be decrypted (admin verification answers 500 "服务端二步验证密钥配置错误" — not counted as a failure, no IP block; account features answer `encryption_key_missing`). When you back up `data/` (including `data/account/`), keep the `ENCRYPTION_KEY` from `.env` in the same off-site backup.

**Optional account module configuration (phases 1–3; leaving it unset does not affect update / Fnthink endpoints)**: each deployment instance keeps its own database, `.env`, `ENCRYPTION_KEY` and sessions — never share or copy them across instances. Full template in `.env.example`; see "Account Module Deployment Tutorial (Generic)" below for step-by-step setup and acceptance, and the deployment guide for parameter details.

| Variable | Description | Default / constraint |
| --- | --- | --- |
| `ACCOUNT_SITE_URL` | Public site origin used for email links (verify / reset / email change) | Falls back to request origin; no trailing `/` |
| `ACCOUNT_REGISTRATION_MODE` | `open` / `invite` / `closed` | Default `invite`; invalid values behave as `closed` |
| `ACCOUNT_INVITE_CODE` | Shared invite code for `invite` mode | Unset rejects registration in invite mode; never commit the real value |
| `ACCOUNT_MAIL_LOCALE` | Account transactional email language: `zh` Chinese / `en` English (also accepts region suffixes such as `zh-CN` / `en-US`) | Unset or invalid falls back to `zh`; site-level setting independent of domain, request headers or account profile; restart to apply; covers verification, reset, email-change confirm/notice, deletion notice, sign-in notice and archive access code |
| `ACCOUNT_DATA_DIR` / `ACCOUNT_DB_FILE` | Override the account SQLite directory or file (WAL) | `<DATA_DIR>/account/account.sqlite` |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_SECURE` / `SMTP_USER` / `SMTP_PASSWORD` / `SMTP_FROM` / `SMTP_FROM_NAME` | Generic standard SMTP variables (verification, password reset, email change confirm/notice, deletion notice, archive unlock codes, login notices) | Any missing credential makes `mailConfigured=false` (fail closed); port `465`, `SMTP_SECURE` defaults `true`; when `SMTP_FROM_NAME` is unset it defaults by mail language (`zh` →「通知推送助手」, `en` → `NoticeTransmit`) |
| `CAPTCHA_PROVIDER` | `off` / `cap` / `turnstile` / `hcaptcha` | In production `off` or unset is treated as misconfigured (fail closed `503 captcha_misconfigured`); `off` only for local dev/tests |
| `CAPTCHA_SECRET` / `CAPTCHA_SITE_KEY` / `CAPTCHA_VERIFY_URL` | Cap secret (≥32 bytes) or Turnstile/hCaptcha secret; site key (not used by Cap); optional siteverify URL override (private proxy/tests) | empty; Turnstile/hCaptcha need both secret + site key |
| `ACCOUNT_ARCHIVE_RETENTION_DAYS` | Read-only web archive retention in days (1–90) | `7`; invalid values fall back to default |
| `ACCOUNT_ARCHIVE_MAX_RECORDS` | Max archived records per account (1–1000) | `200`; invalid values fall back to default |
| `ENCRYPTION_KEY` (reused) | Master key for account TOTP and archive encryption (64 hex chars) | Required by account TOTP/archive; missing returns `encryption_key_missing` |

> Reverse proxy / CDN must pass through `/captcha.html` and `/captcha.js` (same-origin WebView captcha page); all `/api/account/*` responses carry `Cache-Control: no-store`. See "Account Module Deployment Tutorial (Generic)" below for the full pass-through list including account assets and `/cap-wasm/*`.

**Changing the port:**

**Windows (PowerShell / CMD):**

```powershell
# PowerShell
$env:PORT=8080; npm start
```

```cmd
:: CMD
set PORT=8080 && npm start
```

**Linux / macOS:**

```bash
PORT=8080 npm start
```

### version.json Fields (APK Version Config)

`POST /api/admin/version` accepts only the 12 fields below (whitelist projection); **any other field is never persisted** (the server logs `已忽略未知字段`).

| Field | Type | Description | Example |
| --- | --- | --- | --- |
| `latestVersion` | string | Latest version number (semver), mandatory non-empty | `"1.2.0"` |
| `latestBuild` | number | Latest build number, mandatory positive integer | `19` |
| `forceUpdate` | boolean | Enable forced update | `false` |
| `forceUpdateVersion` | string | Force update below this version; required non-empty when `forceUpdate=true` | `"1.0.0"` |
| `forceUpdateBuild` | number | Force update below this build; required non-negative integer when `forceUpdate=true` | `1` |
| `changelog` | string | Changelog, `\n` for newlines | `"1. Bug fix"` |
| `downloads` | object | Per-arch download URLs, keys `arm64`/`arm32`/`x86_64`/`all`; absolute `https://` when submitted to the admin API, empty string means the arch is not published | `{"arm64":"https://.../notice_arm64_1.5.74.apk",...}` |
| `fileSizes` | object | Per-arch file sizes in bytes (non-negative integers) | `{"arm64":27711096,...}` |
| `sha256` | object | Per-arch APK sha256 (64 **lowercase** hex chars; empty/absent = that arch skips verification). The app compares it after download, before install (N3 transport-layer check). **The console form has no such field, but the existing value is preserved on save** — sha256 is written by the release script | `{"arm64":"<64 lowercase hex chars>",...}` |
| `minSupportedVersion` | string | Minimum supported version (passed through to the client) | `"1.0.0"` |
| `downloadUrl` | string | (legacy compat, only validated when `downloads` is absent) single download URL, must be absolute `https://` | `"https://cdn.example.com/..."` |
| `fileSize` | number | (legacy compat) file size in bytes, non-negative | `56623104` |

> Deprecated field: `platform`. The server neither reads nor accepts it (not in the whitelist) and the client never consumes it — stop writing it.

***

## 🔌 API Reference

All endpoints (admin routes in `lib/routes/{auth,version,alerts,ops}.js`; public face in `lib/fnthink/routes.js` and `lib/routes/echo.js`; optional account module in `lib/routes/account.js` and `lib/account/*`):

| Method | Path | Auth | Description |
| --- | --- | --- | --- |
| `GET`  | `/api/version/check` | public (exempt from IP blocks) | App version check |
| `GET`  | `/api/version/region` | public (exempt from IP blocks) | Geo read-back `{country,source,edge}` — reports the country code the edge saw; **the client decides which host to use**. ⚠ whether that header is trustworthy must be declared by the deployment (`FNTHINK_GEO_TRUST`); undeclared means `country:null` |
| `GET`  | `/health` | public (exempt from IP blocks) | Health check: `status` / `timestamp` / `supportedMajor` / `contractVersion` / `protocolVersion` / `clientContractVersionMismatch` (`null` = no versioned request seen yet) |
| `POST` | `/api/echo` | `ECHO_TOKEN` (404 when unset) | Generic intake echo (T09; used for generic stamping) |
| `GET`  | `/metrics` | `METRICS_TOKEN` (404 when unset) | Prometheus text exposition, hand-written with zero new dependencies (T187 slice 1). Process / HTTP / security families; labels are route **templates** and bucket names only — never raw paths, bodies, credentials or address codes |
| `POST/GET` | `/api/fnthink/*` | per route (signature / secret / rate limit) | Fnthink surface, **20 routes**: 16 protocol routes + 4 `/p/…` intake forms; full table below |
| `GET/POST/PATCH/DELETE` | `/api/account/*` | per route (session cookie / device Ed25519 signature / rate limit) | Optional account module (grouped by session vs device signature): register/login / 2FA / TOTP / password & email changes / device bindings & status / export & deletion / read-only web archive / same-account quick requests / trusted-device confirmation; groups in "6. Optional Account Module" below |
| `POST` | `/api/admin/login` | Token (+ OTP / recovery code) | Login, returns `sessionId` |
| `POST` | `/api/admin/logout` | Session/Token | Revoke the current session |
| `GET`  | `/api/admin/totp/setup` | Session/Token | Generates secret + QR when 2FA is off; only status when it is on (secret never leaked again) |
| `POST` | `/api/admin/totp/enable` | Session/Token | Verifies the OTP, enables 2FA, returns 8 recovery codes **and revokes every existing session** |
| `POST` | `/api/admin/totp/disable` | Session/Token | Disables 2FA after OTP or recovery code |
| `GET`  | `/api/admin/totp/status` | Session/Token | `{enabled, hasRecoveryCodes}` |
| `POST` | `/api/admin/totp/rebind` | Session/Token | Submits a recovery code (one-time consumption) to get a new secret + QR, e.g. after switching phones |
| `POST` | `/api/admin/totp/regenerate-recovery` | Session/Token | Issues a fresh set of 8 recovery codes after OTP or recovery code |
| `GET`  | `/api/admin/version` | Session/Token | Echoes `data/version.json` verbatim |
| `POST` | `/api/admin/version` | Session/Token | Validates, projects onto the whitelist, then persists |

**Credentials (headers only, never URL parameters):**

- `x-admin-token: <your-admin-token>` — bcrypt-compared against `ADMIN_TOKEN_HASH`;
- `x-session-id: <sessionId from login>` — returned as `sessionId` in the `POST /api/admin/login` response body (when a protected endpoint is hit with a bare token, the server mints a session and echoes it in the `x-session-id` **response header**). Session TTL is a fixed **24 hours** with no sliding renewal; a session dies on `POST /api/admin/logout` or when the TTL lapses, and it **survives a restart** because `sessions.json` is reloaded at startup (entries past the TTL are dropped then).

> 🔒 **Once 2FA is enabled, only OTP-verified sessions carry admin rights**: bare-token requests — and token-only sessions minted before 2FA was switched on — get `401 {code:-2, require2FA:true}`. `/totp/enable` calls `revokeAllSessions()`, clearing both memory and `sessions.json`, so everyone must re-login with Token + OTP. Forging `x-session-id` (`__proto__`, `constructor`, …) does not work: the session table is `Object.create(null)` and every lookup goes through `isValidSession()`, which requires an own property with `authenticated === true`.

### 1. Check APK Version Update

```
GET /api/version/check
```

**Request parameters:**

| Parameter | Type | Required | Description |
| --- | --- | --- | --- |
| `version` | string | No | Current version, e.g. `1.1.7`; missing/invalid compares as `0` (so an update is always reported) |
| `build` | number | No | Current build, e.g. `18`; missing compares as `0` |
| `platform` | string | No | Picks which arch fills `downloadUrl`/`fileSize`: `x86_64` → x86_64, `armeabi-v7a` → arm32, anything else (including the `android` the app sends) → arm64; falls back to `all` when that arch is empty |

`hasUpdate = latestVersion > version || latestBuild > build`; the `forceUpdate` in the response is the computed result of "`forceUpdate` is true **and** the client is below `forceUpdateVersion`/`forceUpdateBuild`", not the raw config value.

**Response example (these are all the keys the server returns):**

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "hasUpdate": true,
    "latestVersion": "1.2.0",
    "latestBuild": 19,
    "forceUpdate": false,
    "changelog": "1. New feature\n2. Bug fix",
    "downloadUrl": "https://cdn.example.com/app/notice/update/1.2.0/notice_arm64_1.2.0.apk",
    "fileSize": 27711096,
    "downloads": {
      "arm64": "https://cdn.example.com/app/notice/update/1.2.0/notice_arm64_1.2.0.apk",
      "arm32": "https://cdn.example.com/app/notice/update/1.2.0/notice_arm32_1.2.0.apk",
      "x86_64": "https://cdn.example.com/app/notice/update/1.2.0/notice_x86_1.2.0.apk",
      "all": "https://cdn.example.com/app/notice/update/1.2.0/notice_all_1.2.0.apk"
    },
    "fileSizes": {
      "arm64": 27711096,
      "arm32": 23787240,
      "x86_64": 29809646,
      "all": 76161926
    },
    "sha256": {
      "arm64": "<sha256 of the arm64 APK>",
      "arm32": "<sha256 of the arm32 APK>",
      "x86_64": "<sha256 of the x86_64 APK>",
      "all": "<sha256 of the universal APK>"
    },
    "minSupportedVersion": "1.0.0"
  }
}
```

### 2. Get Version Config (Admin)

```
GET /api/admin/version
```

Requires authentication. Returns the full content of `data/version.json` (no field projection).

### 3. Update Version Config (Admin)

```
POST /api/admin/version
Content-Type: application/json
```

The body is the version.json content (what the console's "版本管理" tab submits). Server behaviour:

1. **Field validation** (`validateVersionConfig` in `lib/routes/version.js`): failures → `400 {code:-4, message:"字段校验失败: …"}` listing every reason;
2. **Whitelist projection**: only the 12 known fields survive — **unknown fields are neither persisted nor echoed back** (the log prints `已忽略未知字段（不落盘）：…`);
3. **sha256 carry-over**: when the body omits `sha256`, the value already in the file is kept (the console form has no such field, so saving never loses the hashes written at release time); an explicit `sha256` still overwrites;
4. Atomic write (`.tmp` then `rename`): `{code:0,message:"保存成功"}` on success, `{code:-1,message:"保存失败"}` if the write fails.

> After receiving `/api/version/check`, the app **picks its own APK from `downloads` by device ABI** (with `platform=android` the server's `downloadUrl` is only an arm64 hint), verifies it against the matching `sha256` entry, and then lets the native `ApkSignatureVerifier` compare signing certificates (see section 7 of `../docs/cert_rotation_runbook.md`).

### 4. Health Check

```
GET /health
```

For monitoring service liveness; currently returns `status` / `timestamp` / `supportedMajor` / `contractVersion` / `protocolVersion` / `clientContractVersionMismatch`. The last field is the T155 contract-version echo: `null` = no versioned request seen yet, otherwise `match` / `mismatch` / `unreadable`. **A mismatch is reported with HTTP 200 and never blocks service.** Exempt from IP blocking along with `/api/version/*`, so a wrong block never stops existing devices from checking for updates.

### 5. Metrics surface (`GET /metrics`, T187 slice 1)

```
GET /metrics
Authorization: Bearer <METRICS_TOKEN>
```

Prometheus text exposition (`text/plain; version=0.0.4`), **hand-written with zero new dependencies** — pulling in `prom-client` would contradict the deliberately tiny server dependency surface, and all this needs are counters, histograms and scrape-time gauges.

Both gates read `process.env` **per request** (editing `.env` needs no restart):

- `METRICS_ENABLED` off, or `METRICS_TOKEN` unset ⇒ the router calls `next()` and the app-level **404** answers, byte-identical to an unknown route. ⚠ When troubleshooting, do not go looking for a 401: that only appears when a token *is* configured and this request did not carry the right one.
- Wrong or missing token while configured ⇒ `401 {"error":"unauthorized"}`, nothing else.
- The secret travels **only** in a header, never `?token=` (a query string lands in the reverse proxy access log — the same rule as T89).

Three families (all prefixed `notice_`):

| Family | Metrics | Labels |
|---|---|---|
| process | `notice_process_up` / `notice_process_uptime_seconds` / `notice_process_heap_used_bytes` / `notice_process_heap_total_bytes` / `notice_process_rss_bytes` / `notice_process_event_loop_lag_ms` / `notice_process_build_info` | lag quantiles carry `quantile` (0.5 / 0.9 / 0.99 over the window since the previous scrape, reset each scrape; with no samples the family is simply absent for that scrape — no fabricated zero); `build_info` carries `node` |
| HTTP | `notice_http_requests_total` / `notice_http_request_duration_ms` (`_bucket` / `_sum` / `_count`) / `notice_http_inflight_requests` | `route` / `method` / `status` |
| security | `notice_security_auth_failures_total` / `notice_security_ip_block_refusals_total` / `notice_security_ip_blocks_applied_total` / `notice_metrics_series_overflow_total` | `kind` ∈ `admin_token` / `login_2fa` / `recovery_rebind` (closed vocabulary, each seeded with a 0 at startup); `family` only on the overflow counter |

⚠ **Cardinality and privacy** (so the next person adding a metric does not have to guess): `route` is either a route **template** (e.g. `/api/fnthink/p/:endpointId/:secret` — parameter *names*, never their values) or one of the four `store.rateLimitBucket()` names; `method` goes through a nine-value whitelist and folds into `OTHER` otherwise. Raw paths, query strings, request bodies, credentials, tokens and address codes **never** reach the exposition — a random path used as a label is a permanent new time series (unbounded memory), and address codes happen to live in path segments. Beyond 500 series in one family new label sets are dropped **and counted** in `notice_metrics_series_overflow_total`: a drop must stay visible.

⚠ This surface is **not** in the IP-blocking exemption list (unlike `/health`, `/api/version`, `/api/fnthink`; decided in slice 1): being flooded is exactly when you need the trace, and blocking it costs read-out only. It falls under the general rate limiter (`static` bucket, default 60 req/min/IP); a 15s Prometheus scrape is 4/min. Raise `RATE_LIMIT_GENERAL_MAX` for many scrapers or denser intervals.

Scrape config sample (token read from a file, not pasted into yaml):

```yaml
scrape_configs:
  - job_name: notice-server
    metrics_path: /metrics
    authorization:
      credentials_file: /etc/prometheus/notice-metrics-token
    static_configs:
      - targets: ["127.0.0.1:3456"]
```

### 6. Optional Account Module (phases 1–3)

Mounted at `/api/account/*` (`lib/routes/account.js` + 5 modules in `lib/account/`), backed by a separate SQLite database (Node built-in `node:sqlite`, default `<DATA_DIR>/account/account.sqlite`, WAL) and physically isolated from `fnthink_*` device data. The account session cookie is `fn_account_sid` (7 days); device-side endpoints authenticate with Ed25519 signatures + timestamp/nonce (no cookie). Each deployment instance stores its own accounts and data; nothing is shared across instances.

| Group | Routes | Notes |
| --- | --- | --- |
| Config / captcha | `GET /config`, `POST /captcha/challenge`, `POST /captcha/redeem` | Returns registration mode, mail and captcha config (never the invite code); Cap challenge + one-time token; production `off` fails closed |
| Register / verify / login | `POST /register`, `POST /verify-email`, `POST /resend-verification`, `POST /login`, `POST /login/2fa`, `POST /logout`, `GET /me` | Email verification + invite mode + login risk checks / escalating captcha; login skips device confirmation, writes an audit row, and sends a best-effort login notice email (unset SMTP or send failure never blocks login); 2FA challenge 5 min, session 7 days |
| Password / email / TOTP | `POST /password/forgot`, `POST /password/reset`, `POST /password/change`, `POST /email/change/request`, `POST /email/change/confirm`, `POST /totp/setup`, `POST /totp/enable`, `POST /totp/disable`, `POST /totp/recovery-codes/regenerate` | Password change / email change request / disabling TOTP require 428 confirmation while a trusted device exists; email change revokes all sessions and notifies the old address; TOTP recovery codes are one-time; `POST /totp/recovery-codes/regenerate` verifies the current 6-digit TOTP code, reissues 8 new recovery codes and invalidates all old ones immediately (plaintext returned once in the response only) |
| Device management | `GET /devices`, `PATCH /devices/:addressCode`, `PATCH /devices/:addressCode/report-interval`, `DELETE /devices/:addressCode`, `POST /devices/bind`, `POST /devices/status` | List / rename / unbind (clears that device's archive) / set status report interval; device-signed bind accepts `statusVisible` / `sameAccountL1` / `archiveEnabled` and preserves `role` and report interval on rebind; signed status snapshots default to a 60s interval (configurable integer 30–3600s via web or App, delivered back to the device in `/devices/status` and quick-request poll responses) |
| Export / delete | `POST /export`, `POST /delete` | Export includes devices, audit log and decrypted archive; deletion requires password + TOTP (if enabled) + username confirmation, cascades phase-3 data in the account DB and sends a best-effort deletion notice |
| Avatar | `POST /me/avatar`, `GET /me/avatar`, `DELETE /me/avatar` | Optional avatar, readable/writable only by the owner's session, with no public URL; accepts only `image/png` / `image/jpeg` with a base64 string ≤98304 chars and 1–65536 decoded bytes whose magic bytes match the MIME (rejecting SVG/HTML); the server fully decodes it with `sharp` (PNG chunk length/CRC through IEND, JPEG SOI/EOI, at most 1024px per side and 1,048,576 pixels), center-crops and re-encodes it to a 256×256 JPEG ≤64KB (stripping EXIF and trailing data; legacy PNG/JPEG rows remain readable); the write path is limited to 10 requests per IP per 10 minutes (`429 too_many_attempts`); `avatarVersion` / `ETag` increase monotonically, `hasAvatar` is returned with account objects, and `DELETE` idempotently restores the default avatar while bumping the version |
| Read-only web archive | `POST /devices/archive`, `GET /archive/status`, `POST /archive/unlock`, `POST /archive/lock`, `GET /archive`, `GET /archive/:id`, `DELETE /archive/:id` | Archive encrypted at rest with AES-256-GCM (server can decrypt — **not E2EE**), default retention 7 days / 200 records per account; unlock for a chosen 5 minutes–24 hours per session (default 15 minutes, `ttlMinutes` 5–1440; remaining validity and expiry time are shown after unlock, with an immediate refresh action) via email code (10-min TTL, 60-s cooldown, 5 failures → 15-min lock) or TOTP/recovery code; list sorted by `postedAt/occurredAt` descending, `before` takes a list item id cursor |
| Same-account quick requests | `POST /requests`, `GET /requests`, `POST /devices/requests/poll`, `POST /devices/requests/:id/result` | The website only creates 10-minute pending `message` / `l1` requests; the sender device performs the real send via signed `/api/fnthink/*` calls. Both `message` and `l1` require an existing target→sender Fnthink pairing grant (`grantsBy`); `l1` additionally requires the target's `sameAccountL1` switch (it never bypasses pairing); plain text and read-only L1 only — no L2/L3 |
| Trusted-device confirmation | `POST /devices/trust`, `POST /devices/:addressCode/trust`, `POST /devices/confirmations/poll`, `POST /devices/confirmations/:id/decide`, `GET /confirmations/:id` | **Self-signed privilege escalation is forbidden**: web `POST /devices/:addressCode/trust` requires current password (plus TOTP/recovery code when enabled); when another trusted device already exists, it also requires a 428 approval from another trusted device. The first trusted grant can only use this web route (self-signed grant returns 403 `trust_grant_requires_password`). A device self-sign request to become trusted when other trusted devices exist only queues a pending confirmation (428, 5-minute one-time, `summary` bound to the target address code; approver must be another currently valid trusted device — self-approval and cross-target reuse rejected), consumed atomically on retry with `confirmationId` after approval. Revocation: non-last web revocation needs password + TOTP/recovery code and a 428 approval from another trusted device; device-signed revocation is immediate only while other trusted devices remain, while revoking the last trusted device requires password + TOTP/recovery code on the web (otherwise 403 `trust_revoke_requires_password`, preventing silent shutdown of the 428 gate). Password change / email change request / TOTP disable / export / delete likewise return `428 trusted_confirmation_required` (5-minute one-time) while an effective trusted device exists |

**Data and privacy boundary**: the account system is off by default; device address code and Ed25519 identity remain the primary key between devices, and account sessions cannot call `/api/fnthink/*`. The account database stores username, email, scrypt password hash, sessions (`fn_account_sid` cookie, 7 days; only token hashes on the server), optional TOTP ciphertext and recovery-code hashes, device bindings and status snapshots, login risk-control data and security audit records kept for at most 90 days (event / time / IP / UA / summary, no plaintext passwords or tokens). The read-only web inbox archive uploads notification title / body / app / package / time only after explicit opt-in on the device, encrypted at rest with AES-256-GCM using a subkey derived from `ENCRYPTION_KEY` (the server can decrypt — **not end-to-end encrypted**), retained 7 days / 200 records per account by default (1–90 days / 1–1000 records configurable per instance), and read-only on the web after unlock. Transactional email goes through the SMTP service configured for the instance; human verification uses Cap (self-hosted) / Cloudflare Turnstile / hCaptcha, whose widgets may process IP address, browser environment and interaction data. The personal center supports export (account profile, active bindings, decrypted archives, up to 100 recent security audit events without IP/UA) and self-service deletion (transactionally removes the account, sessions, bindings, status snapshots, archives, etc., retaining only security audit records for at most 90 days); uninstalling the app is not account deletion. Avatars are optional: the default is a locally generated initial-letter avatar with no data uploaded; only when the user actively chooses an image is it first compressed locally on the device or in the current browser (at most 256×256, 64KB), then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (≤64KB, stripping EXIF and trailing data) before storing it statically in the selected site's account database (dedicated `account_avatars` table, readable only by the owner's session, **not end-to-end encrypted**) for display across the user's devices on that site; sites do not share avatars; changing/resetting the avatar, signing out (local cache) or deleting the account removes the server-side image and local cache under the matching rules, and data export includes the avatar. The in-app Privacy Policy is the authoritative full disclosure.

**Note**: account endpoints use `{ok:false,error:<code>,...}` (not the admin `code` style). Common codes: `invalid_credentials` / `email_not_verified` / `too_many_attempts` / `captcha_required` / `captcha_invalid` / `captcha_misconfigured` / `mail_not_configured` / `invalid_archive` / `archive_locked` / `archive_not_enabled` / `target_not_authorized` / `request_already_finished` / `trusted_confirmation_required` / `trusted_confirmation_rejected` / `trusted_confirmation_expired` / `trusted_device_required` / `trust_grant_requires_password` / `trust_revoke_requires_password` / `invalid_avatar` / `avatar_too_large` / `avatar_not_set`. A `401` clears the account page's local login state.

### Error codes

| HTTP | `code` | Meaning | What to do |
| --- | --- | --- | --- |
| 200  | `0`    | Success | — |
| 401  | `-1`   | Unauthorized / session expired / wrong 2FA code (login responses carry `remainingAttempts`) | Log in again |
| 401  | `-2`   | Second factor required (`require2FA: true`) | Prompt for the OTP; **do not** drop the local session (the console only logs out on `-1`) |
| 403  | `-3`   | IP blocked (`blocked: true`, `remainingHours`) | Wait for expiry, or use "Manual Unblock" below |
| 400  | `-4`   | Field validation failed / body is not a JSON object | Fix per `message` and retry |
| 429  | `-4`   | Rate limited (includes `retryAfter` seconds) | Back off and retry |
| 500  | `-5`   | Internal error; `-2` is also used for "服务端二步验证密钥配置错误" (`ENCRYPTION_KEY` missing/mismatched — not counted as a failure, no IP block) | Check the server log and `ENCRYPTION_KEY` |

### How rate limiting counts

- The key is `IP:route-bucket`. `store.rateLimitBucket()` collapses the requester-controlled path into four buckets: `api-admin` (`/api/admin*`), `api-fnthink` (`/api/fnthink*`), `api` (other `/api/*`), `static` (everything else). Probing random 404 paths no longer creates one entry each.
- 60-second window: `static` / `api` allow `RATE_LIMIT_GENERAL_MAX` (default 60) requests per IP per minute; `/api/admin` additionally gets `RATE_LIMIT_AUTH_MAX` (default 5).
- Hard cap of 20 000 entries in the limit table: on overflow expired entries are purged first, and if still over the cap the request is *not* counted (pass-through rather than self-DoS).
- Every 60 s the counters are cleaned up and flushed to `data/rate_limit.json` (only in-window entries; the file is deleted when everything expired).

***

## 🧾 Server version manifest (T-SV)

"Which build is this server actually running?" used to depend on memory: `contractVersion` is always 1, and `status:ok` only means the process is alive. It is now **one manifest plus one self-check**:

- **File set**: `tools/server_file_set.json` (the single source of truth, 48 files: `server.js`, `lib/**` including the 5 `lib/account/` modules and `lib/routes/account.js`, `package.json` / `package-lock.json`, and `protocol/fnthink-v1.json`). Its scope is recursively verified by `tools/runtime_files.cjs`: `server.js` + `lib/**/*.js` (including subdirectories such as `lib/account/`) + `package*.json` + the `protocol` contract; a missing or extra entry makes `server:manifest` / `server:verify` fail. Static `public/**` assets and `public/apks/` artifacts are intentionally outside this list.
- **Header block**: every included file starts with a `/* @fnthink-file` block (JSON uses a top-level `_file`) carrying the file version, server release version (from the root `pubspec.yaml`), author, last editor and date. A script maintains it — **do not edit it by hand**.
- **Manifest**: `server/server-manifest.json` (a build artifact, uploaded together with `server/`), sha256 per file. Hashes are **line-ending normalized** (CRLF→LF) so a Windows checkout and CI cannot disagree.

After changing server code, run these two **in your local repository** (the `server/` directory) before releasing, and commit the result with the change. The version is resolved in the order `SERVER_VERSION` → `--version` → root `pubspec.yaml` release version → existing manifest fallback, with **no git tag lookup**; the local standard release script stamps everything before releasing:

```bash
cd server
npm run server:stamp     # write/update header blocks (file version +1 only when the body changed)
npm run server:manifest  # regenerate server-manifest.json
```

> ⚠ These are **build-time commands — do not run them on the server**: `tools/` exists only to generate the manifest locally/in CI and is not part of the running code, and the server has no `.git`, so `server:stamp` cannot read authors/dates and will only dirty the files. The server just needs the generated `server-manifest.json`.

`npm run server:verify` in CI checks two things: header versions match the manifest, and manifest hashes match the files. **Change `server/` and forget to regenerate the manifest, and this step goes red.** Run it locally before uploading if you like. After deployment, `curl https://your-instance/health` — `serverVersionStatus` should be `match`; if it is `unknown`, first check whether `server-manifest.json` was uploaded with the code.

> ⚠ The manifest checks the contract at `server/protocol/fnthink-v1.json`. A standard whole-directory upload of `server/` includes it. If you use `FNTHINK_CONTRACT` to point the runtime contract elsewhere, the protocol face still works, but the manifest still checks `server/protocol/`; a missing file or hash mismatch there reports `drift` (listed in `serverVersionDrifted`). To get `match`, keep an identical copy (same hash) under `server/protocol/`.

The self-check reads three places from the same source: `serverVersion*` in `GET /health`, the admin footer, and the "Server version" row in the app (**Fnthink push → Server**). All three report one of three states: `match` names the version; `drift` only says "not that version + how many files differ"; `unknown` (old server, or manifest not uploaded) makes no version claim at all.

> ⚠ Report-only, never blocking: `/health` always returns 200. On a version mismatch, re-upload `server/` (including `server-manifest.json` and `server/protocol/fnthink-v1.json`); do not switch the update channel off.

***

## 📦 Full Release Workflow

### Publishing an APK Version Update

> The complete choreography lives in `docs/base/base.md` (`base_audit.md` holds the dated audit log); the reusable automation is `.github/scripts/release_local.sh` (build → ABI purity check → backfill `latestVersion`/`latestBuild`/`downloads`/`fileSizes`/`sha256` into `version.json` → archive into `server/public/apks/<version>/`), with CI builds in `.github/workflows/build-apk.yml`. The manual equivalent:

**Step 1: Prepare the APKs**

Build release APKs. This project ships four flavours, named `notice_<flavour>_<version>.apk` where `<flavour>` is `arm64` / `arm32` / `x86` / `all` (`all` being the universal package).

**Step 2: Compute size and sha256 per package**

- Size (bytes): Linux `stat -c%s notice_arm64_1.5.74.apk`; Windows right-click → Properties → Size
- Checksum (64 lowercase hex chars, verified by the app after download and before install): `sha256sum notice_arm64_1.5.74.apk`

**Step 3: Upload the packages**

Whatever `version.json`'s `downloads` says is where the client goes:

- Self-hosted: put them under `server/public/apks/<version>/`, served from the web root as `https://your-domain/apks/<version>/xxx.apk` (this directory is git-ignored, it exists only on the server — **deployment uploads must not overwrite or delete it**)
- Repo archive: keep a copy in `server/public/apks/<version>/` for the release script and local verification
- The live config points at the CDN (`https://cdn.example.com/app/notice/update/<version>/…`); the app also has GitHub Release mirrors as fallback (`xget.example.com` / `github.com`, same `notice_<flavour>_<version>.apk` naming)

**Step 4: Update the config**

Two equivalent paths:

- **Admin console**: open `/admin.html` → version tab → edit `latestVersion`, `latestBuild`, `changelog`, `minSupportedVersion`, per-arch `downloads`/`fileSizes`, `forceUpdate` (and its thresholds) → Save. The form has no `sha256` field; the server carries the existing value over.
- **Edit the file directly**: change `server/data/version.json` (including `sha256`); saving is enough.

**Step 5: Save — done!**

The file takes effect immediately after saving, no service restart needed (it is read per request). Once `version.json` changes are committed, `bash .github/scripts/check_version_consistency.sh` verifies version/build consistency and `sha256` completeness (the same gate runs in CI).

## 🧭 Decide first: how much are you installing?

| Form | What you do | What you get | What it costs you to skip |
| --- | --- | --- | --- |
| **A. Update service only** (default, most people) | The six Quick-Start steps | Website + admin console + `/api/version/check` + APK downloads | Nothing. `/api/fnthink/*` answers **503**, and the log carries `[fnthink] 协议入口没有起来` |
| **B. Update service + fnthink push public face** | A, plus the "Adding fnthink push" chapter | All of the above plus `/api/fnthink/{register,poll,stream,ack,message,pair-arm,pair,pair-confirm,…}`; `/poll` supports long polling and `/stream` is the T185 SSE doorbell | Nothing. The two halves do not interfere |

> ⚠️ **If you are on form A**: `/api/fnthink/*` returning 503 and that log line mean **"this segment is not
> installed"**, not "the server is broken". You do not need the protocol contract and you do not need
> `FNTHINK_CONTRACT`. Do **not** copy the contract JSON into `server/`: it is a *live source of truth*, and a
> copy inside the server folder will silently be the one being read (edits to the repo copy then do nothing).

***

## 🧩 Adding the fnthink push public face (to an already-running update service)

This chapter is **incremental**: steps 1–3 can be done online without touching the update channel; only step 4
restarts the process (a second or two).

**Step 1 — make sure the protocol contract is in place.** It is `server/protocol/fnthink-v1.json` and is already
on the server when you upload the whole `server/` tree. Just confirm it exists; no separate upload is needed:

```bash
ls -l <code directory>/protocol/fnthink-v1.json
```

> ⚠️ Only if your last upload cherry-picked files and skipped the `protocol/` subdirectory, copy it in:
> `rsync -av ./server/protocol/fnthink-v1.json user@host:<code directory>/protocol/`.

**Step 2 — one line in `.env`** (optional for standard deployments)

```ini
#FNTHINK_CONTRACT=<absolute path for non-standard layouts>/fnthink-v1.json  # default: server/protocol/fnthink-v1.json
#RATE_LIMIT_FNTHINK_MAX=300                                                # whole-face flood brake per IP, default 300/min
```

**Step 3 — a separate server block for the push hostnames.** Do not squeeze the push hostnames into the update
site's block and then edit that block — add a **new** one that serves only what the public face needs, so the
two hostnames are separated by configuration rather than memory:

```nginx
server {
    listen 443 ssl;
    server_name push.example.com push-cn.example.com;      # your actual push hostnames
    ssl_certificate     /path/to/fullchain.pem;
    ssl_certificate_key /path/to/privkey.pem;

    client_max_body_size 64k;        # the protocol face enforces 64 KiB itself; smaller here means Nginx rejects first

    location /api/fnthink/ { proxy_pass http://127.0.0.1:3456; proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for; }
    location /health       { proxy_pass http://127.0.0.1:3456; }
    location /             { return 404; }                   # website/admin console stay on the update hostname
}
```

```bash
nginx -t && systemctl reload nginx      # reload, not restart
```

**Step 4 — restart and read the banner**

```bash
pm2 restart update-server && pm2 logs update-server --lines 40
```

Expect these lines (do not continue if any is missing):

```
协议面（fnthink-v1，公网可达）:
  POST /api/fnthink/register  - 按 IP 30/分钟 · 3000/天（身份未证明，只能按 IP）
  POST /api/fnthink/poll      - 按设备地址 14/分钟（数字从 presence 节奏推导，验签后计）
  请求体上限（公网面，取自契约 limits.requestBodyMaxBytes）：65536 字节
  突增告警：near 线 = 额度的 50%，同一主体同一结论 300s 内合并，内存环上限 200 条
    ⚠ 告警不落盘（契约 alerts.persistToDisk=false）：列表为空只代表"本进程起来以后没触发"
```

> The sample above is abbreviated. The current banner lists **all 20 public routes** from `router.stack` (16 protocol + 4 `/p/…` intake forms), each with its rate-limit tier.
(last two lines are the anomaly-report banner; the log is Chinese-only by design)

**Step 5 — acceptance (5 curls, including the "update channel still works" regression)**

```bash
curl -s  https://notice.example.com/health                                   # {"status":"ok",...}
curl -s "https://notice.example.com/api/version/check?version=1.5.76&build=116&platform=android"   # {"code":0,...}  ← regression
curl -s -X POST https://push.example.com/api/fnthink/poll -H 'Content-Type: application/json' -d '{}'
#   403 {"receipt":"rejected_unsigned"} expected; 503 = contract unavailable (two causes, see below); 404 = push hostname missing from server_name
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://push.example.com/api/admin/login    # 404 expected (admin stays on the update host)
curl -s -X POST https://push.example.com/api/fnthink/poll -H 'Content-Type: application/json' -d "{\"pad\":\"$(head -c 70000 /dev/zero | tr '\0' 'x')\"}"
#   413 with body {} expected (protocol shape); an HTML 413 means client_max_body_size is below 64 KiB
```

**Step 6 — how to remove it.** Delete the server block from step 3, reload, move the contract away (or drop the
two `.env` lines) and restart: the face goes back to "503 = not installed", with the update channel untouched
throughout.

**A 503 has two different causes, and the log names which one.** Don't fix the wrong thing:

| Boot log line | Cause | Fix |
| --- | --- | --- |
| `读不到契约文件 …` (contract file unreadable) | The file really is missing (`FNTHINK_CONTRACT` points nowhere, or the upload skipped the `protocol/` subdirectory) | Upload `server/protocol/fnthink-v1.json`, or point that variable at it |
| `契约文件在、也能解析，但内容缺这台服务端要读的数` (present, parses, but missing keys) | **Code is from this batch, contract is from the previous one** — this happens every time the server starts reading a new contract key | Upload **this batch's** contract file and restart. `.env` is not the problem |

Either way only `/api/fnthink/*` degrades; `/api/version` and the admin UI keep working. That is the design,
not "the whole box is down".

### Step 7: how you find out that someone is being throttled (anomaly report)

A rate limiter that rejects a request normally leaves **no trace**: the counters live in memory, and after a
429 nothing anywhere answers "whom, against which limit, since when". The field symptom is always "my friend's
push stopped arriving", never "someone is being throttled". This layer exists purely to say it out loud.

```bash
# Log in to get a sessionId (same token + 2FA as the admin UI; with 2FA disabled this returns one directly)
SESSION=$(curl -s -X POST https://notice.example.com/api/admin/login -H 'Content-Type: application/json' \
  -d '{"token":"<admin token>"}' | sed -n 's/.*"sessionId":"\([^"]*\)".*/\1/p')
curl -s https://notice.example.com/api/admin/fnthink/alerts -H "x-session-id: $SESSION"
```

Expected shape (not content):

```json
{"code":0,"message":"success","data":{"generatedAt":1760000000000,"persisted":false,
 "nearQuotaRatio":0.5,"cooldownSeconds":300,"maxActiveAlerts":200,"count":1,
 "alerts":[{"subjectKind":"device","subject":"<18-char address>","kind":"message","window":"minute",
            "outcome":"near","count":32,"limit":60,"times":4,"firstAt":…,"lastAt":…}]}}
```

How to read it, and the three limits of that reading:

- **Two outcomes.** `near` = the counter reached `nearQuotaRatio` of that window's quota (not rejected yet —
  worth a look). `denied` = already rejected with 429. Each subject gets one row per outcome, because
  "almost full" and "currently refusing" call for different actions.
- **`persisted:false` is the part people get wrong.** Alerts live in the current process only and are **gone on
  restart**. So `count:0` means "nothing tripped since this process started", **not** "nothing happened".
  That is a deliberate trade, not an oversight: every disk write on an unauthenticated public face is one
  request bought with one write amplification (this repo already made the same call for reject counters),
  alerts are a "look now" signal, and the audit ledger is a separate feature.
- **`times`, not repeated rows.** Same subject + same window + same outcome merge inside `cooldownSeconds` while
  the total keeps counting. Without that, the alert output rate is proportional to the request rate — the
  report would be the second flood.
- Behind a reverse proxy / CDN, rows with `subjectKind:"ip"` carry the **proxy's** address (often whole CDN
  ranges). That is the "origin can't see the real client IP" problem, not an alert bug — see the two XFF
  options in the Nginx section below.

The thresholds have exactly one source: the contract's `alerts` section (`nearQuotaRatio` / `cooldownSeconds` /
`maxActiveAlerts` / `persistToDisk`). Environment variables do not change them; changing them means shipping
that JSON along with the code.
This endpoint is **read-only**: unfreezing and revoking are a different set of actions, and the two do not
share one endpoint — one accidental click on "revoke everything" costs an entire fleet of devices.

### Step 8: acting on what the report showed (ops endpoints)

The alert says "this device is throttling itself". The usual next moves are: freeze it, unfreeze it, or revoke it.

```bash
# What is in what state (statuses covers every contract state, even with a zero count)
curl -s https://notice.example.com/api/admin/fnthink/devices -H "x-session-id: $SESSION"

# Freeze one (record and public key stay, nothing is delivered, reversible — hence no confirm needed)
curl -s -X POST https://notice.example.com/api/admin/fnthink/devices/freeze \
  -H "x-session-id: $SESSION" -H 'Content-Type: application/json' \
  -d '{"addressCode":"<18-char address>"}'

# Unfreeze
curl -s -X POST https://notice.example.com/api/admin/fnthink/devices/resume \
  -H "x-session-id: $SESSION" -H 'Content-Type: application/json' \
  -d '{"addressCode":"<18-char address>"}'

# Revoke one / revoke everything: these two classes require confirm:true, else 400 and the table is untouched
curl -s -X POST https://notice.example.com/api/admin/fnthink/devices/revoke \
  -H "x-session-id: $SESSION" -H 'Content-Type: application/json' \
  -d '{"addressCode":"<18-char address>","confirm":true}'
curl -s -X POST https://notice.example.com/api/admin/fnthink/devices/revoke-all \
  -H "x-session-id: $SESSION" -H 'Content-Type: application/json' -d '{"confirm":true}'
```

What to read out of it:

- Every success is `{"code":0,…,"data":{"action":"…","affected":N,…}}`. **`affected` counts rows that were
  changed**, not rows in the table: clicking `revoke-all` a second time should give `affected: 0` with `total`
  unchanged — that is "nothing left to act on", as opposed to "this button does nothing".
- Single-device actions return `data.device` with exactly six keys:
  `addressCode / name / status / createdAt / lastSeenAt / statusChangedAt`. **No public key, no pairing-code
  digest, no grant list** — the address code is a public identifier, "which senders this device has accepted" is not.
- Which actions need confirmation is decided by "can a misclick be undone in place": `freeze / resume` do not
  (reversible, nothing lost), while `revoke / revokeAll / rebuildInvalidation` do (the peer must pair again).
  The list lives in the contract: `ops.confirmationRequiredFor`.
- **Revoking never deletes the record** (`revocation.dataNeverDeletedByRevoke`): revocation answers "can it still
  receive me", clearing history is a separate explicit action. So you can still see who it used to be, and re-pair.
- The list cap comes from `ops.listMaxRows` (a larger `?limit=` gets clamped), and `truncated` says out loud
  whether the list is complete — "not everything" and "that's all of them" read as opposite conclusions.
- An address that is not in the table is a 404 naming which one (this endpoint is already authenticated; the
  indistinguishable-shape rule exists for the unauthenticated face). A malformed code is a 400 — no garbage
  gets used as a lookup key.

⚠ These are admin-face only. The device's own actions (reset the pairing code, rebuild the identity key, drop a
sender) travel as device-signed protocol events; doing them from the server on someone's behalf would mean
handing the server a new signing key.

⚠ The device state names (deliverable / frozen / revoked / awaiting rebuild) all come from the four
`revocation` keys (`resumableStatus` / `frozenStatus` / `revokedStatus` / `afterRebuildStatus`). Renaming a state
means shipping the contract with it — the implementation keeps no hidden default.

### Public route table (as of 2026-10-25, 20 routes)

`server/lib/fnthink/routes.js` registers **16 protocol routes + 4 `/p/…` intake forms**. The startup banner reads this list from `router.stack` instead of keeping a second copy.

| Route (all under `/api/fnthink`) | Purpose |
|---|---|
| `POST /message` | Deliver one Fnthink message (signature-checked; L1/L2/L3 all use it) |
| `POST /poll` | Pull pending messages for a device (rate-limited by device address; long polling since T185, enabled by the client with `x-fnthink-wait`, held for up to 45 s) |
| `GET /stream` | T185 SSE doorbell (one-time short ticket; `event: wake` only wakes the client — delivery still goes through `/poll`; 20 s heartbeat) |
| `POST /ack` | Acknowledge receipt (the only delivery proof) |
| `POST /probe` | Non-intrusive probe (does not deliver; returns `PROBE_READY_FIELD` + server time) |
| `POST /register` | Device registration (rate-limited by IP) |
| `POST /pair-arm` / `POST /pair` / `POST /pair-confirm` / `POST /pair-revoke` | Pairing three-step and revoke |
| `POST /pair-grant-update` | Per-device permission update after pairing (T174; updates an existing grant only, never creates one) |
| `POST /endpoint-create` / `POST /endpoint-list` / `POST /endpoint-revoke` / `POST /endpoint-rotate` | Local endpoint management (T38–T41 / T120) |
| `POST /peer-presence` | Peer "last fetched X seconds ago" readout (T156; empty payload, cannot query a specific peer) |
| `POST /p/:endpointId/probe` | Intake endpoint probe |
| `GET /p/:endpointId/:secret` / `POST /p/:endpointId/:secret` | Intake entry (secret in path) |
| `POST /p/:endpointId` | Intake entry (secret in `Authorization: Bearer`) |

> The historical "seven routes" wording refers to the first T38–T41 batch (`message/poll/ack/register/pair-arm/pair/pair-confirm`); `probe`, `peer-presence`, `pair-revoke`, endpoint management and the four `/p/…` intake forms were added later.

### Endpoints: current state (since T38–T41)

An endpoint is a long-lived shared-secret entry point for "something else pushes notifications into this
instance" (a NAS, a cron job, a monitoring platform). Separating what exists from what doesn't is more
useful than a document that looks complete:

| Capability | Now | What is missing |
| --- | --- | --- |
| Endpoint table (digest only, name, owning device, `postOnly`, IP allowlist, bounded call log) | ✅ done | — |
| Storage functions for create / rotate / revoke / policy (incl. the rotation grace window) | ✅ done | — |
| Operator view: `GET /api/admin/fnthink/endpoints` | ✅ done | response carries neither secret nor digest |
| Operator revocation: `POST /api/admin/fnthink/endpoints/revoke` (needs `confirm`) | ✅ done | — |
| Operator minting: `POST /api/admin/fnthink/endpoints/create` / `/rotate` / `/policy` | ✅ done | — |

#### How an operator mints a secret (and why these ports had to exist)

With the intake URLs public but the admin side only able to *list* and *revoke*, a deployed instance
would have **no way to mint a secret** — "third parties can push" would stay a documentation claim. These
write ports are the other half of the same feature:

```bash
# mint one: `owner` must be a device that has ALREADY registered
curl -sS -X POST "https://push.example.com/api/admin/fnthink/endpoints/create" \
  -H "x-session-id: <session>" -H "Content-Type: application/json" \
  -d '{"owner":"8K3FJ6QPTM9WZ4VHNS","name":"home NAS"}'
# → {"code":0,"data":{"action":"createEndpoint","endpoint":{...},"secret":"…","secretShownOnce":true}}
```

- ⚠ **`secret` appears in this response exactly once.** The table stores a digest, the list port cannot read
  plaintext, and no port can hand it back later — if it is lost there is one route: `/rotate` (the old
  secret keeps working inside the grace window, so nothing breaks immediately, but the third party must be
  updated). These ports log only the id, never the response body.
- Requiring a registered owner is deliberate: minting an entry point for a recipient that does not exist
  looks like `202` to the caller and *nothing on any screen*, with the message sitting in the queue until
  it expires — far harder to explain than an error today.
- Every `ipAllowlist` item must be a whole IPv4/IPv6 address; **CIDR is not accepted** (`10.0.0.0/24` gets
  a 400). The reason is not that range matching is hard, it is that it would be dead code: an empty list is
  already "any source", and a mistyped item shows up as "the secret is clearly right, yet everything 401s"
  — a response byte-identical to a wrong secret, so the debugger suspects the secret instead of their own
  pasted line.
- `/rotate` does **not** need `confirm` (`/revoke` does). The criterion is "can a misclick be undone in
  place": after rotation the old secret still works inside the grace window, while revocation forces the
  other side to pair again.
| The two intake URLs: `GET /api/fnthink/p/<id>/<secret>` and `POST /api/fnthink/p/<id>` + `Authorization: Bearer` | ✅ done | — |
| Field aliases, per-endpoint quota, L1-only, HTTPS-only, secret kept out of logs and out of the rate-limit "kind" | ✅ done | — |
| The receiving device creating its own endpoint (in-app "My endpoints") | ⬜ not yet | ships with the device-side client |

So the honest state is: **operators can mint endpoints and third parties can push, but the receiving device
still has no self-service screen** (the secret is handed out from the admin side).

#### Choosing between the two intake forms

```bash
# 1) secret in the path segment: easiest to paste into a curl line, and the whole URL then gets copied
#    into access logs, browser history and intermediate proxies
curl -sS "https://push.example.com/api/fnthink/p/ep_xxxxxxxx/<secret>?title=NAS&body=63%C2%B0C"

# 2) secret in Authorization (preferred). New endpoints default to postOnly=true, so form 1 answers 405.
curl -sS -X POST "https://push.example.com/api/fnthink/p/ep_xxxxxxxx" \
  -H "Authorization: Bearer <secret>" -H "Content-Type: application/json" \
  -d '{"title":"backup","body":"disk 3 finished"}'
```

Field names follow the contract's `fieldTolerance`, first non-empty wins: title
`title|subject|message|text|msg`, body `body|content|description|text.content|content.text|data.content`
(whitespace does not count as non-empty). When a value is an object or an array that alias is **skipped** and the
search continues — so DingTalk/WeCom's `text.content` and Feishu's `content.text` can be posted straight in without
that container ever being read as `[object Object]`. Keys outside that list are neither read nor echoed back.
A `type`／`level`／`item` in a third-party payload is **not** a protocol field either — it is that sender's own
classification. An unrecognised `type` is folded into the tier declared by `endpoint.ingress.unknownTypeAs`
(currently `notice`) before the capability check, and `item` is ignored per `ignoreItemField` (the queued record
always carries an empty one). The only payloads still refused are those that spell a vocabulary escalation word
(`type=action`／`setting`, or a `level` above L1) — an explicit request this key cannot grant (T120).
A POST body field overrides a query parameter of the same name. The delivery target cannot be chosen by the request —
it is always the endpoint's own device.

#### Reading the outcome (this surface is not a probe)

| Outcome | Meaning | Body |
| --- | --- | --- |
| `202` | queued; `{messageId, action, evicted}` where `action` is `new` / `refreshed` (same `dedupe`, still queued ⇒ body replaced, no new record) / `duplicate` (already dispatched ⇒ nothing changes) | yes |
| `401` | **endpoint missing / wrong secret / source IP not allowlisted** — byte-for-byte identical | `{}` |
| `403` | plain http without the escape hatch; a payload **spelling a vocabulary escalation word** (`type=action`／`setting`, or a `level` above L1); or the endpoint is not bound to a valid device | `{"receipt":"rejected_capability"}` for the capability case, `{}` otherwise |
| `405` | this endpoint has GET disabled (`postOnly`) | `{}` |
| `400` | title and body both empty; or over `maxTitleChars` / `maxBodyChars` (**rejected, not truncated**) | `{}` |
| `429` | quota exhausted, with `Retry-After` | `{}` |

The three-way `401` identity is deliberate: anything distinguishable would turn this surface into a probe
for "which endpoints exist / which sources are allowed". So **debug from the call log, not the response
body**: `GET /api/admin/fnthink/endpoints` returns per-endpoint `calls` with exactly `at` / `ip` / `outcome`.
`outcome` is an operator word (never in a response, never in the contract's `receipts`): `queued`,
`duplicate`, `rate_limited`, `rejected_ip`, `rejected_method`, `rejected_capability`,
`rejected_transport`, `empty_payload`, `payload_too_large`, `unbound_endpoint`, `unknown_endpoint`.
**No body, no title, no secret, no path in there.**

#### Quota, capability boundary, plaintext

- Quota is counted **per endpoint** (contract `endpoint.ingress.quota`, currently 15/min · 500/day) and a
  request is only charged **after** the secret checks out. Counting by IP makes endpoints behind one NAS
  squeeze each other; counting by an *unverified* `endpointId` is worse — that is DoS deflection: an
  attacker floods someone else's id and that someone else gets the 429. The startup banner says
  `按端点 15/分钟 · 500/天（口令验完后由端点收单计，不占 IP 那三档）`; this fourth class is deliberately
  absent from the three `limits` lists.
- Endpoints can only produce **L1 notifications**, and that is decided by **this surface's tier, not by the
  payload** (T41 + T120): an unrecognised `type` is folded into the tier `endpoint.ingress.unknownTypeAs`
  declares (currently `notice`), and `item` is ignored per `ignoreItemField` — the queued record carries an
  empty one. Only a payload that spells a vocabulary escalation word (`type=action`／`setting`, or a `level`
  above L1) answers `403 + rejected_capability`, and **no message is created at all**. The judgement runs
  through `capabilities.endpointGrant`; the server keeps no second tier table.
  ⚠ The fold may only point downwards, and both directions are pinned by the contract validators on each side:
  `unknownTypeAs` must be a key of `capabilities.messageTypes` (folding onto a brand-new word would push the
  unknown-type gate downstream to the device) and its `minLevel` must not exceed
  `capabilities.endpointMaxLevel` (otherwise "we could not read it, so treat it as an action request" — the
  fold itself would be the escalation).
- HTTPS-only is on by default; plain http is refused. Local or intranet setups must opt in with
  `FNTHINK_ALLOW_INSECURE_ENDPOINT=1` — an environment variable rather than a contract field, because it
  is a deployment fact, not a protocol fact.
- A rotated secret keeps working for `endpoint.rotation.graceSeconds` (currently 3600): without a grace
  window every integration 401s at the moment of rotation, so operators learn to "not rotate yet", which
  is worse than a weak secret.

#### Where remote control actually lives

Remote control has **no endpoint of its own** — reading `server/lib/fnthink/routes.js`, what is
registered is `/message`, `/poll`, `/ack`, `/register`, `/pair-arm`, `/pair`, `/pair-confirm`,
`/pair-revoke`, `/endpoint-create`, `/endpoint-list`, `/endpoint-revoke`, `/endpoint-rotate`,
plus the three endpoint-ingress entries. An instruction is a **signed message**: the sender posts
it to `/message` in the same envelope shape as a notification, the controlled device picks it up
from `/poll` and acks on `/ack`. For an operator that means three things:

- **Enabling remote control needs no configuration change here.** It rides along with the Fnthink
  Push public face; turning it off is done on the **receiving device** (revoke its L2/L3 grants)
  or by removing that pairing server-side (`/pair-revoke`) — not by flipping a server switch.
- **Credentials never reach the server.** The advanced key and the TOTP ride inside the encrypted
  body; the server only uses the device public key to verify the signature. The contract pins
  "L3 must carry one of them" (`capabilities.remoteExecution.auth`), and whether it does is judged
  **on the device**. => the audit log can never contain a credential: by design, not by omission.
- **The audit trail keeps metadata only** (sender address code, type, time, state) and **no
  instruction bodies** (`privacy.auditStoresMetadataOnly = true` and
  `capabilities.execution.storesBody = false`).

⚠ **Watch the L1 cap on the third tier**: messages arriving through an ingress endpoint (the three
`/p/...` entries) reach **at most L1** — `type=action` is always `403 + rejected_capability`.
So "have my NAS / script also flip a light" is not reachable today; remote control is issued only
from an **already-paired device**.

***

## 🔥 Production Deployment (Ops Guide)

The following are recommended production deployment options, from simple to advanced.

### Option 0: Uploading the `server/` directory (what this project actually does)

This service is updated by **uploading the `server/` folder and overwriting the code files** — the server has no git checkout, so `git pull` is not the workflow. Every release is these three steps:

```bash
# 1) Overwrite code only: server.js, lib/, public/, protocol/, server-manifest.json, package.json, package-lock.json, *.md
#    ⚠️ Never with --delete (rsync --delete / SFTP "mirror directory" wipes data/ and .env)
rsync -av --exclude 'data/' --exclude '.env' --exclude 'node_modules/' ./server/ user@host:/opt/update-server/
# 1b) The contract ships inside server/ as protocol/fnthink-v1.json — no separate upload needed.
#     Only if the last upload skipped protocol/:
# rsync -av ./server/protocol/fnthink-v1.json user@host:/opt/update-server/protocol/
#     Standard layouts do not need FNTHINK_CONTRACT; non-standard ones set it to an absolute path.

# 2) Install/update dependencies exactly from the lock file (leaves data/ and .env alone)
cd /opt/update-server && npm ci        # npm rebuild if a dependency needs it

# 3) Restart the process
pm2 restart update-server && pm2 logs update-server --lines 20
```

> ⚠️ **Red lines restated (highest-incident operational pitfall)**
> - An upload must **never overwrite or delete `server/data/`**: `totp.json` holds the encrypted TOTP secret plus the recovery-code bcrypt hashes — lose it and the owner cannot pass 2FA (the only recovery is resetting 2FA and re-binding the authenticator). `sessions.json` / `blocked_ips.json` / `failed_attempts.json` / `rate_limit.json` are runtime state. The repository's `data/` contains only `version.json`, so bulk-overwriting from a checkout also rolls the live `version.json` back.
> - The same applies to the five **fnthink tables** under `data/`, which are identity data rather than settings: `fnthink_devices.json` (address code → public key), `fnthink_pair_requests.json` (pending pairing requests), `fnthink_endpoints.json`, `fnthink_nonces.json`, and `fnthink_messages.json` (pending messages with encrypted bodies). Losing the device table means every device has to register again; losing the pairing table means every established grant is gone and devices must re-pair by QR code. They are written 0600 and atomically by `table.js`, are not tracked in git, and **must never be overwritten by a deployment upload**.
> - An upload must **never overwrite `server/.env`** (live keys; the repo ships only `.env.example`).
> - An upload must **never delete `node_modules/`** (unless you immediately run `npm ci`), and don't upload your local `node_modules/`.
> - **Ship the contract JSON together with the code**: it is the single source of truth for the protocol face (rate-limit tiers, status codes and the body-size cap are all read from it). Forgetting it shows up as every `/api/fnthink/*` call returning 503 while everything else works; the `[fnthink] 协议入口没有起来` line names the missing file or key.
> - Using a `--delete` sync = deleting `data/totp.json` = locking the admin out of the console. **Forbidden.**
> - A restart re-reads the persisted state under `data/` (sessions / blocks / counters); sessions logged in beforehand stay valid within their 24h TTL.
>
> After a restart, **check the startup banner**: it now prints, per endpoint, which rate-limit tier applies (per IP / per device address / derived from `presence`), plus the public face's request-body cap in bytes. Seeing `⚠ 请求体上限没挂上` (body cap not mounted) or `（协议面没有起来…）` means step 1b was skipped or the path is wrong.

### Option 1: PM2 Process Manager (Recommended for small/medium projects)

PM2 is a Node.js process manager that provides:

- Process guard (auto-restart on crash)
- Log management
- Boot auto-start
- Load balancing (**unusable for this service** — see "Deployment Boundary": state lives in one process's memory)

**Install PM2:**

```bash
npm install -g pm2
```

**Start the service:**

```bash
cd /opt/update-server   # the path where you actually placed the server directory
pm2 start server.js --name update-server
```

**Common commands:**

```bash
pm2 list                     # View all processes
pm2 logs update-server       # View logs
pm2 restart update-server    # Restart (after uploading new code)
pm2 stop update-server       # Stop
pm2 delete update-server     # Remove the process entry
```

**Configure boot auto-start:**

```bash
pm2 save
pm2 startup
```

After running `pm2 startup`, copy and run the output command.

***

### Option 2: Nginx Reverse Proxy + HTTPS (Recommended for production)

Benefits of using Nginx as a reverse proxy:

- HTTPS support
- Load balancing
- Static file acceleration
- More secure

**Nginx config example:**

```nginx
server {
    listen 80;
    # All three names belong here: notice.* serves the website/admin console; push.* is the
    # public face of fnthink push (the contract's transport.endpoints names these hosts,
    # and the app dials them directly — leaving them out makes that face unreachable).
    server_name notice.example.com push.example.com push-cn.example.com;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name notice.example.com push.example.com push-cn.example.com;

    ssl_certificate /path/to/cert.pem;
    ssl_certificate_key /path/to/private.key;

    # Security headers
    add_header X-Frame-Options DENY;
    add_header X-Content-Type-Options nosniff;

    # Static files served directly by Nginx (better performance).
    # APKs live under the web root at /apks/; the legacy /public/ prefix still works.
    location /apks/ {
        alias /opt/update-server/public/apks/;
        expires 7d;
    }

    location /public/ {
        alias /opt/update-server/public/;
        expires 7d;
    }

    # Forward other requests to Node.js
    location / {
        proxy_pass http://127.0.0.1:3456;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    # ⚠ Request-body cap: this layer must be **no smaller** than the largest body the server
    #   accepts, otherwise Nginx rejects first and the client gets Nginx's HTML 413 instead of the
    #   protocol/admin error shape. The server has two caps: admin (backup import) 1 MB, and the
    #   public face /api/fnthink/* 64 KiB (the app answers those with the protocol's own 413).
    #   The default 1m is exactly enough for admin; only ever raise it.
    client_max_body_size 2m;
}
```

> ⚠ **Redact the pairing-secret path in the access log**: the contract declares
> `transport.secretPlacement = path_segment`, so the pairing code travels as a path segment
> (`/api/fnthink/p/<code>`) — and the contract also declares the prefix to redact,
> `transport.accessLogRedactPathPattern = /api/fnthink/p/`. The default `combined` log would write that
> one-time credential into `access.log` verbatim, i.e. keep a recoverable copy of it. Simplest fix is a
> dedicated log_format for this site:
>
> ```nginx
> map $request_uri $safe_uri {
>     default            $request_uri;
>     ~^/api/fnthink/p/  "/api/fnthink/p/[redacted]";
> }
> log_format safe '$remote_addr - $remote_user [$time_local] "$request_method $safe_uri $server_protocol" '
>                 '$status $body_bytes_sent "$http_referer" "$http_user_agent"';
> access_log /var/log/nginx/notice.access.log safe;
> ```
>
> Moving the secret out of the path would mean changing the contract (`secretPlacement`) — not now:
> relocating the secret is a protocol change.

> ⚠️ **Reverse-proxy deployments must set `TRUST_PROXY`**: `app.set('trust proxy', Number(process.env.TRUST_PROXY ?? 0))` defaults to **0 = trust no proxy headers** (the fail-safe default for direct deployments). Behind Nginx without it, IP blocking and rate limiting see only `127.0.0.1` (the proxy IP) — one false block shuts the admin API for everyone. Conversely, setting it with no proxy lets attackers spoof `X-Forwarded-For` and evade blocks.
> Single Nginx layer: `TRUST_PROXY=1`; Nginx + CDN: one per hop (e.g. `2`). Requires a service restart to take effect.
> If a CDN sits in front, restrict the origin to the CDN's egress ranges at the Nginx layer and restore the real client IP from the CDN's header or module as documented by your CDN (the header name depends on the provider); keep `TRUST_PROXY` counting **your own** hops.
> ⚠️ **Leaving it unhandled costs more than log fidelity**: the origin sees every peer as a CDN egress IP, and CDNs return from **several** of their own
> addresses ⇒ **per-IP rate limiting and IP blocking get scattered or misapplied** — what should be throttled is not, and what should be blocked is not precise.
> Verify **bypassing the CDN**: on the server, hit the upstream directly more times than the per-IP quota and check whether it returns 429 (see the acceptance section).

> ⚠️ **Do not entangle the update hostname you already run in production** (written `notice.example.com` throughout below):
> `notice.example.com` = app update check / APK downloads / admin console;
> `push.example.com` (optional) = the fnthink push public face (declared in the contract's `transport.endpoints`; the app dials it directly).
> Both chains **share one Node process and one `data/`**, so three rules when touching this layer:
>
> 1. **Smallest change**: add a name to the existing `server_name`, or add a *new* server block — never rewrite the live one. Then `nginx -t` and `systemctl reload nginx` (**reload, not restart**).
> 2. **Verify the update channel right after** (that is the one with real users today):
>    `curl -s "https://notice.example.com/api/version/check?version=1.5.76&build=116&platform=android"` must still return `{"code":0,...}`; glance at `/health` too.
> 3. **Traffic does not bleed either way** (a deliberate #130 isolation): fnthink floods go into their own rate-limit bucket `api-fnthink`, and the global layer skips dedicated prefixes entirely — so hammering the public face leaves the update channel alone. There is a test pinning exactly that (`server/test/fnthink-ratelimit.test.js`, the case named "fnthink flooded, update channel still fine").
>
> Also: if you would rather not expose the admin console on a second hostname, put **only** `/api/fnthink/`,
> `/health` and `/apks/` in the `push.*` server block and `return 404;` for everything else — then the two
> domains are separated by configuration instead of by memory.

**Free HTTPS certificate:**
Recommended Let's Encrypt with certbot for auto-renewal. Certificate rotation and pinning policy: `../docs/cert_rotation_runbook.md`.

***

### Option 3: Docker Deployment

**Create Dockerfile:**

```dockerfile
FROM node:24-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci --omit=dev
COPY . .
EXPOSE 3456
CMD ["node", "server.js"]
```

> The base image must be **node:24** (`engines.node = ">=24"`). Keep `.env` and `data/` out of the build context (`.dockerignore`), inject secrets via `-e`/secrets, and provide the state/config directories as mounts so runtime data never gets baked into the image.

**Build and run:**

```bash
docker build -t update-server .
docker run -d \
  --name update-server \
  -p 3456:3456 \
  -v /path/to/data:/app/data \
  -v /path/to/public:/app/public \
  --restart unless-stopped \
  update-server
```

**Using docker-compose:**

Create `docker-compose.yml`:

```yaml
version: '3'
services:
  update-server:
    build: .
    ports:
      - "3456:3456"
    volumes:
      - ./data:/app/data
      - ./public:/app/public
    restart: unless-stopped
```

Start:

```bash
docker-compose up -d
```

***

### Option 4: Systemd Service (Linux)

Create `/etc/systemd/system/update-server.service`:

```ini
[Unit]
Description=Update Server
After=network.target

[Service]
Type=simple
User=www-data
WorkingDirectory=/opt/update-server
ExecStart=/usr/bin/node server.js
Restart=always
RestartSec=5
Environment=NODE_ENV=production
Environment=PORT=3456
# Behind a reverse proxy, add one line (hops per your real chain):
# Environment=TRUST_PROXY=1

[Install]
WantedBy=multi-user.target
```

`.env` in the `WorkingDirectory` is loaded automatically by `dotenv` (first line of `server.js`: `require('dotenv').config()`), so keys don't belong in the unit file.

**Start and enable auto-start:**

```bash
systemctl daemon-reload
systemctl start update-server
systemctl enable update-server
```

**Check status and logs:**

```bash
systemctl status update-server
journalctl -u update-server -f
```

***

### Option 5: BT Panel (宝塔面板)

> BT Panel is essentially "Nginx plus a pile of visual managers", so **everything in Option 2 (Nginx) and
> Option 1 (PM2) applies here**; this section only covers the panel-specific traps. **This project needs no
> PHP and no database** — choose the minimal install and ignore the recommended-app list.

**Step 1 — install the panel + Nginx.** Take the **current** install command from the BT Panel official site
(commands change between versions; don't copy them from third-party blog posts). Then confirm **Nginx** is
installed in the App Store. **Do not install PHP / MySQL / phpMyAdmin.**

**Step 2 — Node and a process manager.**
- App Store → search `Node` → install **Node.js Version Manager** (or **PM2 Manager**) → install **24 LTS**;
- Equivalent if the panel UI fights you: use the panel's Terminal, install Node 24 per the NodeSource
  instructions, then `npm i -g pm2`.

**Step 3 — upload the code.**
- Panel way: zip `server/` locally (**excluding `data/`, `.env`, `node_modules/`**) → upload via **Files** to the
  code directory → extract over it. The panel's extract overwrites same-named files and deletes nothing else
  (safer than `--delete`), but **never include your local `data/` or `.env` in the archive**.
- Terminal way: the same two `rsync` commands as Option 0 (code + manifest; the contract comes with `protocol/`).
- **The contract ships with the code**: `server/protocol/fnthink-v1.json` sits under the code directory's
  `protocol/` (the default location). Only non-standard layouts need `FNTHINK_CONTRACT` with an absolute path.

**Step 4 — site + reverse proxy.**
1. Websites → Add site: domain `notice.example.com` (**uncheck** FTP / database creation);
2. That site → Reverse Proxy → Add: target URL `http://127.0.0.1:3456`, sent domain `$host`;
3. Open the site's **config file** and verify these three lines — a missing `X-Forwarded-For` **must** be added,
   otherwise `.env`'s `TRUST_PROXY=1` cannot see real client IPs and rate limiting plus IP blocking will all
   count the proxy address:

   ```nginx
   proxy_set_header Host $host;
   proxy_set_header X-Real-IP $remote_addr;
   proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
   ```
4. In the same file set `client_max_body_size 2m;` (admin needs ≥1 MB; the public face enforces 64 KiB itself
   and answers in the protocol shape — too small here means Nginx rejects first with an HTML page);
5. SSL: site settings → SSL → Let's Encrypt (enable auto-renew). **Check those three lines again afterwards** —
   applying a certificate rewrites the 443 block and may reorder it.

**Give the push hostnames their own site** (`push.example.com`). This is the part where reverse-proxy details
matter most — three steps:

1. Websites → Add site: put the push hostname(s) in the domain field. **If you deploy only one, write only that
   one** (e.g. `push.example.com`); when a second hostname arrives, add it to `server_name` **and re-issue a
   certificate covering both** (SAN) before reloading.
   ⚠️ Never put a hostname into `server_name` that neither resolves here nor is covered by the certificate: that
   reads as a certificate mismatch the moment DNS starts resolving, and stays invisible until then — keep the
   config equal to reality. **Uncheck** FTP / database, leave the root directory at its default (no files).
2. Reverse Proxy → add **two entries** (the panel adds one at a time):

   | Name | Proxy directory | Target URL | Sent domain |
   | --- | --- | --- | --- |
   | `fnthink` | `/api/fnthink/` | `http://127.0.0.1:3456` | `$host` |
   | `health` | `/health` | `http://127.0.0.1:3456` | `$host` |

   ⚠️ **The proxy directory and the target URL must be a matching pair**: as soon as `proxy_pass` carries a URI
   (even just a single `/`), Nginx **replaces** the part of the path matched by the location with it. For a
   request to `/api/fnthink/poll`:

   | Proxy directory (location) | Target URL (proxy_pass) | Upstream actually receives | |
   | --- | --- | --- | --- |
   | `/api/fnthink/` | `http://127.0.0.1:3456` (**no URI**) | `/api/fnthink/poll` | ✅ recommended |
   | `/api/fnthink/` | `http://127.0.0.1:3456/api/fnthink/` (same length as the prefix) | `/api/fnthink/poll` | ✅ |
   | `/api/fnthink/` | `http://127.0.0.1:3456/` | `/poll` | ❌ prefix eaten |
   | `/api/fnthink` | `http://127.0.0.1:3456/` | `//poll` | ❌ extra slash |
   | `/api/fnthink` | `http://127.0.0.1:3456/api/fnthink/` | `/api/fnthink//poll` | ❌ sides not equal |

   ⇒ **Safest form**: proxy directory `/api/fnthink/` (trailing slash) with the target URL ending at the port
   (`http://127.0.0.1:3456`). ⚠️ What a panel shows is **not necessarily** what lands in the config file, and
   **editing that field in the panel may not stick** (BT Panel appends a `/` back to the target URL: depending on
   whether your proxy directory has a trailing slash, the *visible* symptom changes, but the root cause is always
   that one slash). After saving, open the site's **config file** and check the real `proxy_pass` line — the
   correct shape is `proxy_pass http://127.0.0.1:3456;` (nothing but a semicolon after the port). If the panel
   keeps putting the slash back, **delete those two proxy entries and write the locations by hand in the site
   config file** (Option 2 in this README shows the native form; the `proxy_pass` spelling is the same).

   > 🔧 **BT Panel's generated proxy block has two lines to fix** (it is a template — don't trust the panel UI alone):
   > ```nginx
   > proxy_pass http://127.0.0.1:3456/;        # ← drop the trailing `/`
   > proxy_set_header Host 127.0.0.1;          # ← make it $host (the panel calls this "sent domain")
   > ```
   > The first decides how the path is joined (table above); the second decides the Host the upstream sees — the
   > server does not depend on it today, but logs and any future per-hostname logic will, and `127.0.0.1` there
   > is a silent trap.
   >
   > 🔧 **And the location's trailing slash**: BT Panel normalises the "proxy directory" into a trailing-slash form —
   > you type `/health`, it generates `location ^~ /health/`. Harmless for `/api/fnthink/` (which already ends in a
   > slash), harmful for **single-word paths**: `^~ /health/` does **not** match a bare `/health`, so that request
   > falls through to the site's static logic and gets **301-redirected to `/health/`** (when a directory of that
   > name happens to exist under the site root) or just 404s. To make the bare path work directly, drop the slash on
   > that line: `location ^~ /health { … }`.

   > 🔎 **Read the response and you know which layer is wrong**:
   > - **Express's error page**, wrong path ⇒ **proxy misconfigured**: `Cannot POST /poll` (prefix eaten) or
   >   `Cannot POST //poll` (extra slash);
   > - **503 with `{"error":"fnthink_protocol_unavailable"}`** ⇒ **the proxy works**; the server simply has **no
   >   contract file** (default location: `server/protocol/fnthink-v1.json`, or point
   >   `FNTHINK_CONTRACT` at it);
   > - **403 with `{"receipt":"rejected_unsigned"}`** ⇒ the face is alive (this is the goal).
   > ```bash
   > curl -s -X POST https://<push-host>/api/fnthink/poll -H 'Content-Type: application/json' -d '{}'
   > # 404 <pre>Cannot POST /poll</pre> → proxy wrong; 503 {"error":"fnthink_protocol_unavailable"} → contract layer
   > unavailable (file missing, **or** present but from a previous batch and missing keys this code reads);
   > # 403 {"receipt":"rejected_unsigned"} → ✅
   > ```
3. In the site's config file, change two things and verify the proxy block:

   ```nginx
   location / { return 404; }      # ⚠ this line is **mandatory**, not optional hardening: BT Panel makes the
                                   # site's "website directory" the static root, and for the public-face site that
                                   # directory is the **code directory** ⇒ /server.js, /lib/**, /data/totp.json and
                                   # /data/sessions.json become **downloadable static files** (measured in this
                                   # repo). With this line everything else is refused, the admin console stays on
                                   # the update host, and a bare /health is no longer 301'd by directory logic.
   client_max_body_size 64k;       # match the server: the public face enforces 64 KiB itself,
                                   # smaller here means Nginx rejects first with HTML instead of the protocol shape
   ```

   > 🔴 **Why it is mandatory**: the public-face site's "website directory" usually points at the code directory,
   > which contains `server.js`, `lib/**` and `data/**`. Without `return 404`, Nginx serves those as static files —
   > measured as downloadable: `server.js`, `lib/store.js`, `lib/routes/auth.js`,
   > **`data/totp.json` (TOTP material) and `data/sessions.json` (the live session table)**.
   > Two commands tell you whether you are exposed:
   > ```bash
   > curl -s -o /dev/null -w '%{http_code}\n' https://<push-host>/server.js      # must be 404
   > curl -s -o /dev/null -w '%{http_code}\n' https://<push-host>/data/totp.json # must be 404
   > ```
   >
   > ⚠️ **Companion note**: with `error_page 404 /404.html;` still enabled, `return 404` still answers **404**
   > correctly (measured — `error_page` only rewrites that one response to fetch `/404.html`), but it costs a
   > pointless internal redirect and will serve that page the moment a real `/404.html` exists — so **comment it
   > out**. If you instead see **500** (`rewrite or internal redirection cycle`), this combination entered an
   > internal redirect loop on your Nginx; commenting out `error_page 404` fixes it.
   > Belt and braces (recommended): point that site's **website directory** at an empty directory instead of the
   > code directory — then even a missing `location /` cannot leak source or data.
   >
   > 💡 **Want something at the root path (a landing page or a redirect)? You still don't need to open a static
   > directory** — allow the root with an *exact* match and keep everything else at 404:
   > ```nginx
   > location = / { return 302 https://<your main site>/; }             # send curious visitors to the website
   > # or: location = / { default_type text/plain; return 200 "fnthink push endpoint\n"; }
   > location / { return 404; }                                         # everything else (incl. /index.html)
   > ```
   > `location = /` is an exact match with the highest priority, so `location /` cannot take it over, and
   > `^~ /api/fnthink/` / `^~ /health` keep working. For a real static landing page, point the site directory at a
   > **new empty directory** (never the code directory) and add `location = /index.html { root <new dir>; }` —
   > because `index index.html` inside `location = /` internally redirects to `/index.html`, that line must be
   > allowed explicitly or it falls back into `location /` and 404s.

   ```nginx
   # verify (the panel template sometimes ships only the first two lines; the third is required —
   # without it, .env's TRUST_PROXY=1 cannot see real client IPs)
   proxy_set_header Host $host;
   proxy_set_header X-Real-IP $remote_addr;
   proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
   ```

> 💡 **The push face only needs two timeouts and one buffering switch** (since T185 `/poll` holds the request and
> `/stream` is SSE):
>
> - **`/poll` long polling**: the server holds for up to 45 s (contract `presence.longPoll.maxWaitSeconds`, 25 s by
>   default). The proxy read timeout must be **greater than 45 s**; Nginx's default `proxy_read_timeout 60s` is
>   exactly enough, but a panel template that lowers it to 30 s makes the client receive a 504 on a held request.
>   Long polling is **opted into by the client** with the `x-fnthink-wait` request header, and the server replies
>   with `x-fnthink-long-poll` as the capability marker — an old server that ignores the header returns immediately
>   and the client simply runs at the normal polling cadence; a too-short proxy timeout makes long-poll requests
>   fail and retry with backoff (no messages are lost, it just waits for nothing).
> - **`/stream` SSE doorbell**: buffering must be off and the read timeout must exceed the 20 s heartbeat; otherwise
>   `wake` events are held back by the proxy, and a read timeout below 20 s cuts the connection:
>
>   ```nginx
>   location = /api/fnthink/stream {
>       proxy_pass http://127.0.0.1:3456;
>       proxy_http_version 1.1;
>       proxy_set_header Connection "";
>       proxy_set_header Host $host;
>       proxy_set_header X-Real-IP $remote_addr;
>       proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
>       proxy_buffering off;          # required: otherwise wake events wait for the connection to close
>       proxy_cache off;
>       proxy_read_timeout 3600s;     # must exceed the 20 s heartbeat; the heartbeat keeps it alive
>   }
>   ```
>
>   The server already sends `X-Accel-Buffering: no`, but writing `proxy_buffering off` explicitly is still
>   recommended. `/stream` without a ticket always answers 403; once connected it sends a `: ping` comment every
>   20 s. `event: wake` is only a doorbell — delivery still goes through `/poll`, persistence and ack.
> - **Still not needed**: WebSocket, any static directory, PHP.
>
> 💡 **What if you skip it**: when SSE cannot connect, the client keeps using long polling (delivery is unaffected);
> a too-short proxy read timeout makes long-poll requests fail and retry with backoff. With buffering left on and an
> edge that ignores `X-Accel-Buffering: no`, `wake` may be held until the connection closes and the doorbell degrades
> to the 300 s safety poll — neither case loses messages, but both cost latency, battery and requests.
> An old server that ignores the wait header simply runs at the normal cadence; no client change is needed.
>
> ⚠️ **The reverse proxy is the only HTTPS exit**: the server does not check the scheme itself (the contract's
> `transport.httpsOnly=true` is a declaration it never reads), and it listens on `0.0.0.0` — so if port 3456 is
> reachable publicly, plain HTTP delivery works too. That is why step 6 says "open 80 / 443 only".

**Pairing self-check (four calls that separate "which layer answered 404 / 502")**

```bash
# 1) straight to the upstream (bypassing Nginx): expect 403
curl -s -o /dev/null -w '%{http_code}\n' -X POST http://127.0.0.1:3456/api/fnthink/poll \
     -H 'Content-Type: application/json' -d '{}'
# 2) through Nginx: expect 403 as well
curl -sk -o /dev/null -w '%{http_code}\n' -X POST https://push.example.com/api/fnthink/poll \
     -H 'Content-Type: application/json' -d '{}'
# 3) the admin console must not be reachable here: expect 404
curl -sk -o /dev/null -w '%{http_code}\n' https://push.example.com/admin.html
# 4) SSE doorbell: 403 without a ticket is normal; 404 means the proxy never forwarded /stream
curl -sk -o /dev/null -w '%{http_code}\n' https://push.example.com/api/fnthink/stream
```

403 on ① but 404 on ② ⇒ the proxy is misconfigured (almost always the trailing slash on the target URL);
502 on ② ⇒ upstream not running / wrong port; 403 on both ① and ② ⇒ the proxy is working; 404 on ④ ⇒ add
`location = /api/fnthink/stream`.

**Step 5 — start the process.**
- Panel: Websites → **Node Project** → Add (startup file `server.js`, port `3456`, run directory = code
  directory, user `www`);
- Equivalent: terminal `cd <code dir> && pm2 start server.js --name update-server && pm2 save`;
- ⚠️ **The run directory must be the code directory**: `.env` is read by `dotenv` relative to the process
  working directory, so a wrong directory means `ADMIN_TOKEN_HASH` is missing and the process exits immediately;
- Autostart: tick it in the Node Project / PM2 Manager, or use `pm2 startup` from the terminal.

**Step 6 — panel-specific security (do not skip).**
- **Do not open port 3456**: the service listens on `0.0.0.0`, so opening it under Security bypasses Nginx's
  HTTPS and rate limiting entirely (`curl http://<your-ip>:3456/admin.html` would reach the admin console).
  Open **80 / 443** only.
- The panel itself: change its default entry path/port and enable two-factor authentication.
- Backups: use Scheduled Tasks to archive **`data/` under the code directory** daily (`totp.json` and the five
  fnthink tables live there). The panel's "site backup" covers the whole site directory — **when restoring,
  restore code only, never `data/`**, or the device table and pairing grants roll back to an old revision.

**Step 7 — acceptance**: the same five `curl`s as the previous section (with your domains), the update-channel
regression included.

**Troubleshooting (panel environments)**

| Symptom | Cause | Fix |
| --- | --- | --- |
| 502 Bad Gateway | Node not running / wrong port | Node Project logs; `pm2 logs update-server` |
| 404 from the site | no reverse proxy, or the domain is not bound to that site | Step 4 |
| Process keeps restarting, log says the key is unset | wrong run directory ⇒ `.env` not read | the ⚠ in Step 5 |
| Let's Encrypt fails | domain not resolving here / port 80 taken | check DNS and ports |
| Every device gets 429 | shared egress behind a proxy and `TRUST_PROXY` unset | set `TRUST_PROXY=1` and restart |

***

## 🧑‍💻 Account Module Deployment Tutorial (Generic)

This section uses a **single self-hosted instance** on one primary domain, `notice.example.com`. It works on any Linux server with Node.js 24 and does not assume a particular cloud provider, CDN or site setup. Replace every domain, secret and mail setting with your own values. Skip this section if you only run the update service without the optional account module.

### Step 1: Prerequisites

- **Node.js 24 LTS** (`node -v` should be `v24.x` or newer).
- A domain with DNS and HTTPS configured (written `notice.example.com` below; if a reverse proxy/CDN sits in front, allow the paths listed in Step 5).
- A working SMTP account: `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM`. Any missing value makes `mailConfigured=false`, disabling registration verification, password reset, login notices and other mail.
- One captcha provider — `cap`, `turnstile` or `hcaptcha` (`off` is not allowed in production):
  - `cap` (self-hosted): generate a random `CAPTCHA_SECRET` of at least 32 bytes (e.g. `openssl rand -hex 32`); `CAPTCHA_SITE_KEY` is not needed;
  - `turnstile` / `hcaptcha`: create a widget in the provider console and copy its site key (`CAPTCHA_SITE_KEY`) and secret (`CAPTCHA_SECRET`).
- PM2 must run **one fork-mode process**; do not use cluster mode.
- Keep the instance's existing `data/`, `.env` and `ENCRYPTION_KEY` — never overwrite them.

### Step 2: Back up and upload

For an existing instance, back up `data/` and `.env` first:

```bash
cp -a $ROOT/data <backup-dir>/data-$(date +%F-%H%M)
cp -a $ROOT/.env <backup-dir>/.env-$(date +%F-%H%M)
```

From the repository root, upload `server/` after a dry-run check (**never add `--delete`**):

```bash
rsync -av --dry-run \
  --exclude 'data/' --exclude '.env' --exclude 'node_modules/' \
  ./server/ user@your-server:$ROOT/
```

Verify the list contains `server-manifest.json`, `protocol/fnthink-v1.json`, `public/account.html`, `public/account.js`, `public/account.css`, `public/account-entry.js`, `public/captcha.html`, `public/captcha.js`, `public/cap-widget.js`, `public/cap-pako.js`, `public/cap-wasm/cap_wasm_bg.wasm`, and excludes `data/`, `.env`, `node_modules/`. Then rerun without `--dry-run`.

### Step 3: Install dependencies

```bash
ssh user@your-server 'cd $ROOT && npm ci --omit=dev'
```

### Step 4: Configure `.env`

Append or adjust only the account keys; keep existing `PORT`, `ADMIN_TOKEN_HASH`, `DATA_DIR`, etc. Reuse the instance's existing `ENCRYPTION_KEY` (or generate a 64-hex random value on first deploy and back it up offline). Account TOTP and archive encryption derive subkeys from it; losing or changing it makes existing encrypted data unrecoverable.

```dotenv
# Public site origin used in email links
ACCOUNT_SITE_URL=https://notice.example.com

# Registration mode: open / invite / closed (default invite)
ACCOUNT_REGISTRATION_MODE=invite
ACCOUNT_INVITE_CODE=<high-entropy random invite code>

# Account transactional email language: zh Chinese (default) / en English; site-level, restart to apply
ACCOUNT_MAIL_LOCALE=zh

# Generic SMTP
SMTP_HOST=<SMTP host>
SMTP_PORT=465
SMTP_SECURE=true
SMTP_USER=<SMTP username>
SMTP_PASSWORD=<SMTP password or app password>
SMTP_FROM=<sender address>
# Sender display name; leave empty to default by ACCOUNT_MAIL_LOCALE (zh -> 通知推送助手, en -> NoticeTransmit)
SMTP_FROM_NAME=

# Captcha: choose one; cap shown here, turnstile/hcaptcha also need CAPTCHA_SITE_KEY
CAPTCHA_PROVIDER=cap
CAPTCHA_SECRET=<32+ byte random string; or Turnstile/hCaptcha secret>
CAPTCHA_SITE_KEY=<Turnstile/hCaptcha site key; leave empty for cap>
# CAPTCHA_VERIFY_URL=          # optional override for testing/private proxy

# Read-only web archive (optional; defaults apply when omitted)
ACCOUNT_ARCHIVE_RETENTION_DAYS=7
ACCOUNT_ARCHIVE_MAX_RECORDS=200
```

Notes:

- The account database is created at `<DATA_DIR>/account/account.sqlite` (WAL mode) by default; no need to set `ACCOUNT_DATA_DIR` unless you want a custom path.
- Restart the process after editing `.env`.
- If a CDN/WAF sits in front, do not cache or challenge `/api/account/*`; see Step 5.

### Step 5: Reverse proxy / CDN pass-through

Make sure the reverse proxy and CDN forward these paths to Node and do not cache `/api/account/*`:

```text
/account.html
/captcha.html
/account.css
/account.js
/account-entry.js
/captcha.js
/cap-widget.js
/cap-pako.js
/cap-wasm/*
/api/account/*
```

Key points:

- `/api/account/*` responses carry `Cache-Control: no-store`; do not cache them at the CDN or proxy either.
- Serve `/cap-wasm/*.wasm` with `Content-Type: application/wasm` and do not rewrite/compress-replace them at the CDN.
- If using a CDN/WAF: do not enable bot challenges or attack-mode challenges on `/api/account/*`; disable HTML auto-inject / JS optimization for `account.html` (exact option names depend on your provider).
- Never expose `.env` or `data/` under a static directory.
- After editing Nginx: `nginx -t && systemctl reload nginx`.

### Step 6: Restart and confirm initialization

```bash
cd $ROOT
chmod 700 "$DATA_DIR/account" 2>/dev/null || true   # may not exist before first access
pm2 restart update-server
pm2 logs update-server --lines 60
```

Check the startup log:

- `[single-instance] 检查通过（pid=…，锁=…）` is present;
- no `[fnthink] 协议入口没有起来`, `契约文件在…缺…`, or `请求体上限没挂上`.

The account database is created on first account API access:

```text
$ROOT/data/account/account.sqlite
$ROOT/data/account/account.sqlite-wal
$ROOT/data/account/account.sqlite-shm
```

Recommended permissions: directory `700`, database file `600`. If `data/.single-instance.lock` is left behind by a `kill -9`, confirm no old process is alive before deleting the lock and restarting.

### Step 7: Acceptance checks

```bash
# 1) Basic health
curl -s https://notice.example.com/health

# 2) Account config: mailConfigured should be true; captcha.provider must match .env
curl -s https://notice.example.com/api/account/config

# 3) Unauthenticated 401, with no-store
curl -sI https://notice.example.com/api/account/me | grep -i cache-control

# 4) CSP / assets for account and captcha pages
curl -sI https://notice.example.com/account.html | grep -i -E 'content-security-policy|cache-control'
curl -sI https://notice.example.com/captcha.html | grep -i -E 'content-security-policy|cache-control'

# 5) Only when CAPTCHA_PROVIDER=cap: WASM should be 200 + application/wasm
curl -sI https://notice.example.com/cap-wasm/cap_wasm_bg.wasm | head -n 5
```

Then walk through the full flow manually:

1. Open `/account.html`; confirm account entry points appear in the site header/mobile menu/footer and the personal center opens after login.
2. Register: captcha widget loads → invite code accepted → verification email received → link verifies the account → login enters the personal center.
3. Enable TOTP and confirm both time-based codes and recovery codes work.
4. Bind a device; confirm the device status reporting switch, trusted-device switch and web archive switch behave correctly.
5. Confirm a login notice email arrives after login (unset SMTP or a send failure must not block login).
6. Negative checks: wrong invite code → `403 invite_invalid`; missing/wrong captcha → `400 captcha_required` / `captcha_invalid`; production with `CAPTCHA_PROVIDER` empty or `off` → `503 captcha_misconfigured`; unset SMTP → `mailConfigured=false`.

### Step 8: Rollback and troubleshooting

Roll back code and dependencies only; keep `data/` and `.env`:

```bash
rsync -av --exclude 'data/' --exclude '.env' --exclude 'node_modules/' \
  <previous server/> user@your-server:$ROOT/
ssh user@your-server 'cd $ROOT && npm ci --omit=dev && pm2 restart update-server && pm2 logs update-server --lines 20'
```

| Symptom | Cause | Fix |
| --- | --- | --- |
| `503 captcha_misconfigured` | Production `CAPTCHA_PROVIDER` unset/`off`, or invalid secret (Cap < 32 bytes, or Turnstile/hCaptcha missing key/secret) | Configure the chosen provider and restart |
| `mailConfigured:false` / `mail_not_configured` | One of `SMTP_HOST` / `SMTP_PORT` / `SMTP_USER` / `SMTP_PASSWORD` / `SMTP_FROM` is missing | Fill all `SMTP_*` values; use an app password, not the login password |
| `/account.html` 404 or assets missing | Static files not uploaded, or blocked by proxy/CDN | Check `public/account*`, `captcha*`, `cap-*` and pass-through rules |
| `/cap-wasm/*.wasm` fails | Wrong MIME or rewritten by CDN | Ensure `Content-Type: application/wasm` and disable rewriting |
| Process exits on startup | Wrong working directory, missing/invalid 64-hex `ENCRYPTION_KEY`, or invalid `UPDATE_REGION` | Check `pm2 logs` and `$ROOT/.env` |
| Account API 404 | Proxy does not route `/api/account/*`, or `lib/account/` / `lib/routes/account.js` missing from upload | Re-upload code and check proxy config |

For the complete deployment, acceptance and rollback guide see [Server Deployment & Update Guide](../docs/server_deploy_and_update_guide.md).

***

## 🧪 Local Development & Self-check

Scripts from `package.json` (run inside `server/`, Node 24 required):

| Command | Actually runs | Purpose |
| --- | --- | --- |
| `npm start` | `node server.js` | Start the service |
| `npm run dev` | `node server.js` | Same (no hot reload) |
| `npm test` | `jest --verbose` | HTTP contract tests: supertest drives real requests against `server/test/` covering security headers, login/logout/session expiry, the version save chain, the full TOTP flow, concurrent recovery-code replay, prototype-key forgery, the 5-failure IP block, the Fnthink surface, and the optional account module phases 1–3 (register/login + login notices, signed bindings/status, export/delete, archive upload + MFA unlock, same-account quick requests, trusted-device confirmation, audit noise reduction & 90-day retention, personal-center polling without wiping form drafts) |
| `npm run format` | `prettier --write "lib/**/*.js" server.js "test/**/*.js"` | Format |
| `npm run format:check` | `prettier --check …` | Check only (used by CI) |

Tests use a temporary `DATA_DIR` (`os.tmpdir()`), so the live `data/` is never touched. At the repo root there is an additional release gate: `bash .github/scripts/check_version_consistency.sh` (version/build consistency + `sha256` completeness + site i18n coverage + untranslated ARB keys + doc consistency).

CI mirrors it: `.github/workflows/analyze.yml` runs `npm ci --no-audit --no-fund` + `npm test` on Node 24 (step `Server HTTP contract tests`), and `bash .github/scripts/check_format.sh` gates dart format / ktlint / prettier.

***

## ⚠️ Deployment Boundary (Single Instance Only)

**Rate limiting, sessions and IP blocking are authoritative in a single process's memory; the JSON files are only persisted copies** (`sessions.json` / `failed_attempts.json` / `blocked_ips.json` / `rate_limit.json` under `data/`): they are loaded once at startup, every decision afterwards reads memory, and changes/timers write the files back. Consequences:

- The current implementation supports **single-instance deployment only** (one Node process). PM2 cluster mode, multiple Docker replicas or multi-machine load balancing make the instances diverge: independent rate-limit counters, sessions logged in on instance A invalid on instance B, and drifting IP block state.
- **Deleting `data/blocked_ips.json` by hand does not unblock immediately** — a service restart is required (`pm2 restart update-server`), see the IP blocking section. Same for `sessions.json`: deleting the file does not disconnect live sessions because memory still holds them.
- `blocked_ips.json` / `sessions.json` / `failed_attempts.json` are written **on each mutation** (write-behind); `rate_limit.json` is flushed by the 60-second timer in `server.js`.
- A `kill -9` may lose the state written since the last flush (re-login required, rate-limit/block counters reset); normal termination (SIGINT/SIGTERM/SIGHUP) saves rate limits, sessions and failure counters in `onShutdown`.
- To scale horizontally, first externalize state to Redis (or SQLite) and refactor `server/lib/store.js` to centralized storage.

***

## 🔒 Security Hardening

Already built into the server (no extra work needed):

- **Admin endpoint auth**: every `/api/admin/*` route runs `authMiddleware` — bcrypt over `x-admin-token`, or a validated `x-session-id` session; with 2FA enabled the session must additionally be OTP-verified (else `401 code -2`). The session table is `Object.create(null)` plus `isValidSession()`, so the `x-session-id: __proto__` prototype-chain forgery is closed.
- **One-time recovery codes**: consumption happens inside `store.withAuthLock()`'s auth critical section, re-reading the config under the lock, so concurrent replay of the same code can succeed only once.
- **Built-in rate limiting**: 60 requests per IP per 60 s (plus 5/min on `/api/admin`), counted per route bucket; over the limit → `429 {code:-4, retryAfter}`. A Nginx layer adds defence in depth but is not the only line.
- **IP blocking**: 5 consecutive 2FA failures in a 10-minute window block the IP for 1 hour; `/health` and `/api/version*` are exempt, so a false block cannot break client update checks.
- **Security headers**: site-wide `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy`, HSTS (`max-age=31536000; includeSubDomains`); a strict CSP on `/admin.html` (`default-src 'self'`, `frame-ancestors 'none'`, script externalized in `admin.js`); `Cache-Control: no-store` on `/api/admin/*`.
- **Request body size limit**: `express.json({limit:'1mb'})`.
- **CORS allow-list**: by default only requests without an Origin (native app / curl / same-origin) plus `ALLOWED_ORIGINS` entries pass.
- **No framework fingerprint**: `app.disable('x-powered-by')`.
- **Encryption key**: set `ENCRYPTION_KEY` (64 hex chars) to encrypt the TOTP secret. Generate with:
  ```bash
  node -e "console.log(require('crypto').randomBytes(32).toString('hex'));"
  ```

Still on the operator:

1. **Enable HTTPS**: production must use HTTPS to prevent tampering (the app requires `https://` in `downloads`).
2. **Defence in depth for the admin API**: if the admin entry point is fixed, add an IP allow-list or Basic Auth for `/api/admin/` in Nginx.
3. **Static directory permissions**: `public/` must be read-only static content with no execution; `data/` must never be reachable through any web path (the static mount only points at `public/`).
4. **Regular backups**: back up `data/` off-site (especially `totp.json` and `version.json`) together with `ENCRYPTION_KEY` from `.env` — in the same batch, otherwise the secret cannot be decrypted on a restored host.
5. **Use CDN**: large downloads belong on a CDN or object storage.
6. **Token transport**: headers only (`x-admin-token` / `x-session-id`), never URL parameters; the same applies to recovery codes (`POST /api/admin/totp/rebind`; `GET /totp/setup?recoveryCode=` is refused by the server).
7. **Correct proxy hop count**: `TRUST_PROXY` must match the real chain, otherwise blocks/limits land on the proxy IP.

***

## 📱 Client Configuration

The app's update server address is decided by the address table in `lib/services/update_server_regions.dart`; for self-hosting, put your own hostname(s) into that table and rebuild the app. More → Update server only switches between the addresses listed in the table (automatic probe or manual pin); it is not a free-text field. For every listed address, keep the scheme, paths, query parameters and APK file names consistent — **the APK CDN is served by whichever server was picked** (in `version.json`'s `downloads`), and the client never builds CDN URLs.

The app appends these paths automatically:

- Version check: `/api/version/check?version=…&build=…&platform=android` — **the only data path**
- Geo read-back: `/api/version/region` (returns `{country,source,edge}`; the automatic mode uses it on first run to pick a region — **the decision lives in the client**, the server never adjudicates)
- Relative download URLs: resolved as "server URL + relative path" (so `/apks/...` works, but the admin API only accepts absolute `https://`)
- Download fallbacks: after the primary CDN, the GitHub accelerator mirror and the official GitHub Release direct link are tried. The asset name on the mirror **is the one from the primary URL** (the release script builds once and archives to both places ⇒ same file), and the Release tag segment **must carry the `v` prefix** (`build-apk.yml` only creates a Release for `v*` tags)

> ⚠ **The "static fallback" is gone**: the client used to fire a second request at `/api/version.json` after a
> non-200 / `code≠0`, but **the server has no such route** (in practice it answers with Express's own
> `Cannot GET /api/version.json`; the maintainer confirmed on 2026-10-07 it was deliberately never built). That
> extra request only made the user wait out another 15 s timeout and then report the same error, so the whole
> path was deleted (commit `cbec666`). GitHub Pages **still publishes** `/api/version.json`, but its reader is
> the **website** (the first of its four-tier data fallback, see `public/index.html`) — not the app.
> What Pages can and cannot provide today is spelled out in [the deployment guide](GITHUB_PAGES-en.md).

**Note:** With HTTPS on the server side, ensure the certificate is valid. The app performs standard TLS validation by default; certificate pinning is off unless `CERT_PINS` is injected (see `../docs/cert_rotation_runbook.md`).

***

## ❓ FAQ

### Q: I modified version.json but the client didn't see the update?

A: The service reads the config file in real time on each request, so changes take effect immediately. If the client doesn't see the update, check:

1. The file is valid JSON (e.g. `node -e "JSON.parse(require('fs').readFileSync('data/version.json','utf8'))"`)
2. Client-side caching: the app checks at most once every 24 hours (force-stop and reopen it)
3. Whether the request even arrives: the server prints **no access log** (no morgan). Use Nginx `access.log`, or the PM2/systemd stdout of the process (the startup banner and the `[auth]` / `[version]` runtime warnings all go to stdout/stderr)

### Q: APK download is slow?

A: Recommendations:

1. Use a CDN to accelerate downloads
2. Let Nginx serve the static files directly (`location /apks/`)
3. Reduce APK size (per-arch packages instead of the universal one)

### Q: How to view access logs?

A: With PM2:

```bash
pm2 logs update-server
```

With systemd:

```bash
journalctl -u update-server -f
```

### Q: Port already in use?

A: Change the port via environment variable:

```bash
PORT=3457 npm start
```

Or find the process occupying the port:

```bash
# Linux
lsof -i :3456
# or
netstat -tlnp | grep 3456
```

***

## Two-Step Verification (TOTP)

### Feature Description

- 2FA is **off by default** (the admin Token alone logs you in); enabling it right after the first login is strongly recommended but not enforced by the service.
- Once enabled, every login needs "Token + 6-digit code", and `authMiddleware` rejects any session that has not been OTP-verified — including token-only sessions minted before 2FA was enabled.
- **A successful `POST /api/admin/totp/enable` calls `revokeAllSessions()`**, wiping both memory and `sessions.json`: everyone must log in again with Token + OTP.
- Compatible with Google Authenticator, Microsoft Authenticator and other standard TOTP apps (6 digits, 30-second step).
- **8 recovery codes** are issued (each 8 hex characters, stored as bcrypt hashes) for lost-device logins, and each is **one-time**: it is removed from the set on use, and the consumption runs inside the auth critical section, so concurrent replay of the same code succeeds at most once.
- The server's TOTP time tolerance is `epochTolerance: 30` seconds (`lib/otp.js`): clock drift on the phone or the server is the first thing to suspect when a correct code keeps failing.
- 5 wrong codes within a 10-minute window block that IP for 1 hour (next section).
- Session TTL is a fixed 24 hours and does not slide with use.

### First Login Flow (enabling 2FA)

1. Open the console: `https://your-domain/admin.html` (same origin as the site root)
2. Enter the admin Token
3. Click "First login — set up two-step verification" (also reachable from the "Security Settings" tab)
4. Scan the QR code with an authenticator app (or type the `manualCode` secret by hand)
5. Confirm with the 6-digit code the app generates
6. **Save the 8 recovery codes shown right there** (offline copy; plaintext is shown only at this moment — the server stores hashes)
7. Done — note that all pre-existing sessions are revoked at this point, so re-login with Token + OTP

### Subsequent Login Flow

1. Enter the admin Token
2. Enter the two-step verification code
3. Login successful (`sessionId` returned; send it as `x-session-id` afterwards)

### Using Recovery Codes

1. Enter the admin Token
2. Click "Use Recovery Code"
3. Enter a saved recovery code (8 hex chars; case-insensitive — the server normalizes with `trim().toUpperCase()`)
4. Login successful, and that code is consumed (8 → 7)

When the codes run out: while logged in, use "Regenerate recovery codes" in Security Settings (`POST /api/admin/totp/regenerate-recovery`, needs the current OTP or one still-valid recovery code) to get a brand-new set of 8; the old ones are all invalid afterwards.

### Changing Phones (re-binding the authenticator)

`POST /api/admin/totp/rebind` with a recovery code in the **body** (`GET /totp/setup?recoveryCode=` is rejected with `400`, because query strings land in access logs and browser history). It returns a new secret + QR code; then call `/totp/enable` with a code from the new authenticator to finish the swap. A wrong recovery code counts towards the 2FA failure counter and is subject to IP blocking.

### Disabling Two-Step Verification

In the console's "Security Settings" tab; requires the current TOTP code or a recovery code. Note: disabling only flips the `enabled` flag — it does **not** revoke sessions and does not clear the recovery-code set.

### Manually Resetting Two-Step Verification (device lost, no recovery codes)

Delete the TOTP config file on the server. The config is **read per request**, so this takes effect immediately — no restart needed to fall back to token-only login:

```bash
rm /opt/update-server/data/totp.json
```

If you also need to drop every live session (e.g. a suspected token leak), delete `sessions.json` **and restart** — sessions are memory-authoritative, so removing the file alone does nothing:

```bash
rm /opt/update-server/data/sessions.json
pm2 restart update-server
```

> ⚠️ Don't treat this as a backup strategy: the secret inside `totp.json` is encrypted with `ENCRYPTION_KEY`. Lose `.env` and the ciphertext cannot be decrypted (login returns 500 "服务端二步验证密钥配置错误", which is **not** counted as a failure and does not block the IP) — deleting `totp.json` and re-binding is the only way forward.

---

## 🛡️ IP Blocking

### Security Policy

| Rule | Config | Source |
| --- | --- | --- |
| Max failed attempts | 5 | `store.MAX_FAILED_ATTEMPTS` |
| Failure window | 10 minutes (from the first failure) | `store.FAILURE_WINDOW_MINUTES` |
| Block duration | 1 hour (re-triggering extends it) | `store.BLOCK_DURATION_HOURS` |
| Unblock | Automatic expiry (pruned and rewritten on the next visit) | `store.isIpBlocked()` |
| Emergency switch | `DISABLE_IP_BLOCKING=1` disables blocking (failures still counted, nothing rejected) | `.env` |

### Trigger Conditions

- 5 accumulated **two-step verification** failures inside a 10-minute window: a wrong OTP/recovery code on `POST /api/admin/login`, or a wrong recovery code on `POST /api/admin/totp/rebind`.
  **A wrong admin Token is not counted** (it returns `401 {code:-1, message:"Token 错误"}`) and never triggers a block; a server-side `ENCRYPTION_KEY` decryption failure returns 500 without counting.
- Once blocked, requests get `403 {code:-3, blocked:true, remainingHours}`. Blocking is per IP and applies to **every path except the public ones**: `/api/admin/*`, the console page `/admin.html`, and other static paths.
- Public endpoints are exempt (`middleware.ipBlockMiddleware` returns early): `/health` and `/api/version*` — a false block therefore cannot break update checks on existing devices.
- This all assumes the client IP is correct: reverse-proxy deployments must set `TRUST_PROXY`, otherwise every request is attributed to the proxy IP and a single false block locks everyone out.

### Manual Unblock

> ⚠️ **`blocked_ips` is memory-authoritative with write-behind to disk**: the file is loaded on the first lookup after startup and afterwards the decision only reads memory. **Deleting `data/blocked_ips.json` does not unblock anything until the service restarts.**

```bash
# View blocked IPs (observation only; the live truth is in the process's memory)
cat /opt/update-server/data/blocked_ips.json

# Unblock immediately: delete the file + restart (restart reloads the cache from the file = empty)
rm /opt/update-server/data/blocked_ips.json
pm2 restart update-server
```

If your own egress IP got blocked and a restart is inconvenient, set `DISABLE_IP_BLOCKING=1` and restart (emergency only — remember to remove it afterwards).

---

## 📁 Data File Reference

| File | Created when | Authoritative source | Description |
| --- | --- | --- | --- |
| `data/version.json` | **Shipped with the repo** (written by the release script or the admin API) | Disk (read per request) | Version config. Effective as soon as it is saved, no restart |
| `data/totp.json` | First `/api/admin/totp/enable` | Disk (read per request) | `enabled` flag + AES-256-GCM encrypted secret + recovery-code bcrypt hashes. **Irrecoverable if lost** |
| `data/sessions.json` | First login / on every session change | **Memory** (loaded at startup) | Admin sessions (24h TTL). Deleting the file needs a restart |
| `data/blocked_ips.json` | First IP block | **Memory** (loaded on first access, written back on change) | Blocked IP list. Deleting the file needs a restart |
| `data/failed_attempts.json` | First 2FA failure | **Memory** (loaded at startup) | Failure counters within the 10-minute window |
| `data/rate_limit.json` | Flushed by the 60-second timer | **Memory** (loaded at startup) | Rate-limit counters, only in-window entries; deleted once everything expired |
| `data/account/account.sqlite` (plus `-wal` / `-shm`) | First account API access / account data change | **SQLite on disk** (WAL, foreign keys on) | Optional account DB (`ACCOUNT_DATA_DIR` / `ACCOUNT_DB_FILE` override the path); holds accounts, sessions, device bindings, status snapshots, encrypted archive payloads, trusted confirmations, etc. **Never overwrite or copy across sites**; back it up together with `ENCRYPTION_KEY` |

`data/` is created automatically when missing (`DATA_DIR` relocates it). Everything except `version.json` is runtime state and is not tracked in git — **deployment uploads must avoid this directory entirely** (including `data/account/`).

---

## 📝 Changelog

### 2026-12-26: Optional account module (phases 1–3)

- ✅ Added `/api/account/*`: separate SQLite account DB, generic SMTP transactional mail (registration verification, password reset, email change, deletion notice, archive unlock codes, login notices), Cap / Turnstile / hCaptcha (fail closed in production), invite-mode registration, login risk control with escalating captcha, TOTP/recovery codes, email change, device-signed bindings and status snapshots, data export, and self-service deletion.
- ✅ Phase 3 adds read-only web archive receiving (AES-256-GCM at rest, default 7 days / 200 records per account, unlock via email code or TOTP), same-account quick message / quick L1 request queue (executed by the sender device), and trusted-device confirmation (428 approval for sensitive actions, 5-minute one-time confirmation).
- ✅ Website adds `account.html` / `account.js` / `account.css` personal center (archive, quick requests, trusted confirmation UI) and `captcha.html` / `captcha.js` native WebView captcha pages; zh/EN copy synchronized.
- ✅ Tests: `server/test/` all green (security headers, admin surface, fnthink surface and optional account phases 1–3); `server-manifest.json` 48 files consistent at v1.6.14.

### Server v1.1.1 (synchronized with app v1.5.33)

- ✅ TOTP secret stored with AES-256-GCM encryption
- ✅ Recovery codes stored with bcrypt hashing
- ✅ Session IDs generated with crypto.randomUUID()
- ✅ Token only accepted via Header, URL parameters disabled
- ✅ Global async error handler middleware added
- ✅ trust proxy configured, real IP via req.ip (defaults to 0 = trust no proxy header; set `TRUST_PROXY=1` explicitly behind a reverse proxy, see `.env.example`)
- ✅ Request body size limited to 1MB
- ✅ OkHttp auto-retry disabled to avoid double retries

### Server v1.1.0

- ✅ Added two-step verification (TOTP)
- ✅ Added IP blocking (**at the time** 3 failures / 10-minute window / 240-hour block; today it is 5 / 10 minutes / 1 hour — `server/lib/store.js` is the source of truth)
- ✅ Added admin panel page (`/admin.html`)
- ✅ Added login endpoint (`/api/admin/login`)
- ✅ Added TOTP-related API endpoints
- ✅ Added Token auth middleware
- ✅ Added dotenv environment variable support

### Server v1.0.0

- Initial release
- APK version check and download
- Force update support
- Admin API provided

---

## 🧱 Recent Server-Side Hardening (all active, consistent with the sections above)

- ✅ **Node 24 baseline**: `engines.node = ">=24"`, CI pinned to Node 24.
- ✅ **Layered code**: routes/storage/middleware split into `lib/` (`app.js` assembly, `store.js` persistence, `otp.js` TOTP, `middleware.js`, `routes/`); `server.js` only handles startup and lifecycle. Tests `require('./lib/app')` and issue real HTTP.
- ✅ **Session security**: `Object.create(null)` session table plus the three-part `isValidSession()` check closes the `x-session-id: __proto__` bypass; with 2FA on, non-OTP sessions get `401 code -2`; `/totp/enable` calls `revokeAllSessions()`.
- ✅ **Atomic recovery-code consumption**: read → bcrypt compare → consume → persist inside `store.withAuthLock()`, re-reading the config under the lock, so concurrent replay of the same code succeeds once.
- ✅ **Rate limiting per route bucket**: `api-admin` / `api` / `static` plus a 20 000-entry hard cap, so arbitrary paths can no longer inflate memory and `rate_limit.json`.
- ✅ **IP block state moved to memory with write-behind**: `blocked_ips` is loaded once instead of being read synchronously per request (that per-request file IO was a self-inflicted DoS); the trade-off is that deleting the file needs a restart.
- ✅ **Whitelist projection on version save**: `POST /api/admin/version` persists only the 12 known fields, unknown ones are ignored and never echoed back through the public endpoint; an omitted `sha256` keeps the existing value.
- ✅ **Proportionate blocking**: 5 failures / 10 minutes / 1 hour, with `/health` and `/api/version*` exempt so a false block never stops updates.
- ✅ **Diagnosable 2FA misconfiguration**: a decryption failure answers 500 with an explicit message, without counting failures or blocking; the startup banner prints the TOTP diagnostics and `DISABLE_IP_BLOCKING` state.
- ✅ **Recovery codes via POST only**: `/totp/rebind` replaced `GET /totp/setup?recoveryCode=` (query strings leak into access logs / history).
- ✅ Express 5 + otplib 13 (pluggable crypto/base32) and the fail-safe `trust proxy` default of 0.

## 🧪 Diagnosing CJK Mojibake: telling the device side from the transport side at a glance

> Companion to client task T86. The original premise of that bug report ("only the first
> message after switching devices is garbled") has been **refuted by measurement**. What is
> kept here is what was refuted, and how to localize the layer within a minute next time.

### Root cause: how the message was sent, not the device

Three probes on 2026-10-01, same device, same receiver:

| How it was sent | Reading |
|---|---|
| `curl -d '<inline CJK>'` | **mojibake** |
| `curl --data-binary @<file written as UTF-8>` | correct |
| request body with zero non-ASCII bytes, CJK via `\u` escapes | correct |

"First time only" has **nothing to do with the device being new** — it matches
"whoever sent it inlined CJK the first time, hit GBK, then switched to a file".
On Windows `curl.exe` receives argv encoded as ANSI/GBK while the server decodes as UTF-8,
producing replacement characters. (Sending conventions are fixed in the deployment guide,
`docs/server_deploy_and_update_guide.md` §5.5.)

### Per-candidate conclusions on the device side

Four device-side candidates were registered when the bug was filed. **None of them can
produce mojibake**; each gets a conclusion rather than a "we tried it":

1. **Notification title fallback** (`FnthinkInboxDisplay.specFor` uses the first non-blank
   body line when the title is empty) — changes **which string becomes the title**, not a
   single byte. It can explain "the first one looks different", never mojibake.
2. **Cold-start poll racing contract readiness** — affects whether fields are present
   (title/body may be missing), and still does not alter bytes. Missing fields and mojibake
   are trivially distinguishable on screen: one is blank, the other is replacement chars.
3. **First-time database creation and migration** (`sqflite_sqlcipher`) — no charset
   conversion anywhere on that path (the single match in the file is `json.decode`, which
   is JSON parsing, not encoding).
4. **First MethodChannel round-trip after isolate cold start** — `StandardMessageCodec`
   is UTF-8 on both ends with **no charset negotiation**, so there is no "first call uses a
   different encoding" state to get into.

### One-minute triage

- Seeing `�` / `??` ⇒ **transport side**: first inspect **the bytes being sent**.
  `xxd` the request body; re-sending with `--data-binary @file` fixes it ⇒ transport side
  confirmed, nothing to change on the device.
- Some section of the UI is **blank or missing fields**, with no replacement characters ⇒
  device-side timing or fallback; see candidates 1 and 2 above.
- Self-checking responses from the server: a **GBK terminal is not evidence**. Use
  `iconv -f UTF-8` or inspect the bytes.

### Acceptance criterion (fixing the symptom is not enough)

**On the same new device, push three CJK messages in a row; the first must be
character-for-character identical to the second and third.** If it is not, it is not fixed —
"push it once more and it goes through" is not accepted as a resolution.
