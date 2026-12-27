# 安全政策（SECURITY）

[English](SECURITY-en.md) / 中文

本文档说明通知推送助手（NoticeTransmit）的安全支持范围、漏洞报告方式与安全部署要求。

---

## 1. 支持版本

- **仅最新正式版本**接收安全修复。当前受支持版本：**v1.6.13（build 232）**（与 `pubspec.yaml` 同源，由 `doc_consistency_test` 守卫）。
- 更早版本（含已停止维护的版本）不再提供安全更新，请尽快升级到最新版。
- 服务端运行时的支持边界与客户端一致：`server/package.json` 的 `engines.node` 声明为
  **`>=24`**（Node.js 24 LTS）。在 EOL 的 Node 版本（18 / 20）上部署不在支持范围内——
  那意味着依赖链（Express、otplib 等）的CVE 补丁也不会再送达。

---

## 2. 如何报告漏洞

> ⚠️ **请勿在公开 Issue 中披露漏洞利用细节或 PoC**，以免被滥用。请通过以下**私密渠道**报告。

**报告渠道（任选其一）：**
- GitHub 仓库的 **Security → Report a vulnerability**（私密安全公告，推荐）；
- 或私信维护者：**j@fnthink.com**（本仓库唯一登记的联系邮箱，见 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) 的 Enforcement 一节）。

**报告中请尽量包含：**
- 漏洞类型与所在位置（文件路径 / 接口 / 模块）；
- 复现步骤（含环境、触发条件）；
- 影响范围与严重程度评估；
- 如有可能，附上修复建议。

**响应约定：**
- 目标在 **72 小时**内给出首次响应；
- 确认后协商合理的公开披露时间，遵循「负责任披露」原则；
- 未与我们约定时间前，请勿公开披露细节。

---

## 3. 安全设计概览（范围）

### 3.1 客户端（Flutter + Android）

- **通知内容默认仅本地处理与转发**：系统通知在设备本地完成规则匹配、关键词过滤与聚合，再按用户自行
  配置的 Webhook / 自建应用 / SMTP 地址由设备直连目标，**不经过项目方服务器**；幻念推送与远程控制经用户选定的
  中转服务器，可选账号默认不启用，网页只读收信归档须由用户显式开启且服务端可解密（非端到端加密），
  详见 §3.3。
- **通讯录/通话记录/定位/相机不默认采集**：这四类权限只用于远程执行（T124），必须由用户在本机逐项授权；未授权时对应指令直接拒绝，不会降级成读取别的数据。结果只回传给已配对设备，经用户选定的幻念服务器中转，服务端不保存明文正文（未送达期间正文加密暂存、最长保留 7 天，送达或到期立即删除）。
  短信仅在用户显式授权（`READ_SMS` / `RECEIVE_SMS`）后用于「短信验证码识别」与远程执行检索；普通转发链路不读取。
- **本地加密存储**：推送历史与统计走 SQLCipher（`sqflite_sqlcipher`，AES-256）；
  通道凭据与敏感配置走 `flutter_secure_storage` / 原生 `SecurePrefs`
  （AndroidKeyStore 支撑的 EncryptedSharedPreferences，两侧主密钥同源）。
- **崩溃上报（腾讯 Bugly）默认关闭**：仅当用户在「更多」页主动开启后才初始化 SDK，采集最小必要信息
  （崩溃堆栈、设备型号、系统版本、应用版本、CPU 架构），可随时关闭；未开启时 SDK 不初始化、数据不出网。
- **诊断日志默认关闭**：「更多」页连点版本号 **7 次**切换（原生 `DiagLog`，状态存于
  SharedPreferences）。红线：**只记录规则名/包名/计数等轻量信息，不含通知标题与正文**。
- **Webhook 签名防伪造**（v1.5.49+）：企微/钉钉在 URL 追加 `timestamp` + `sign`，飞书在 payload 内加
  `timestamp` + `sign`（均为各平台原生 HMAC-SHA256 规则），通用 Webhook 走
  `X-Signature: sha256=<hex>` + `X-Timestamp` 头，防止推送内容被篡改或伪造。
  - **防重放（2026-12-13）**：V1 的 `X-Signature` **只签 body**，`X-Timestamp` 不在签名里 ⇒
    截获一个合法请求后任意改时间戳重放，签名照样有效。新增并存的
    `X-Signature-V2: sha256=<hex(HMAC-SHA256("<时间戳毫秒>.<body>", secret))>` ——
    时间戳进签名，服务端据此拒掉过期/重复的请求。**V1 照旧发出，存量自建服务端一条都不会坏**；
    新服务端建议验 V2（同时核对 `X-Timestamp` 与 `X-Signature-V2`）。
  - **签名失败不再静默降级（2026-12-13）**：配了 secret 却签不出签名时，原先会**不签名继续推**
    （对端验签失败；不验签就是 secret 白配，而没有任何一方知道这条没签名）。现在推送主链
    **fail-closed**：不发这一条、判为失败写进送达记录、不重试也不入队。
- **Webhook 送达校验**（v1.5.49+）：解析平台返回码（企微 errcode=0、钉钉 errcode=0、飞书
  StatusCode=0、Bark code=200 等）判断真实送达结果，HTTP 2xx 但业务失败不再误报为「已发送」。
  （v1.5.69 修复：Bark 业务失败原先因响应无 `ok` 字段被恒判成功）
- **推送启停状态隔离**（v1.5.50+）：前台通知一键暂停推送时，监听继续但 webhook 发送被跳过，状态持久化到 SharedPreferences，重启后恢复。
- **证书固定框架（默认关闭，仅原生侧）**：`CERT_PINS` + `ENABLE_CERT_PINNING`（原生 OkHttp
  CertificatePinner，SPKI pin）。Debug 变体恒关闭。启用与轮换流程见 `docs/cert_rotation_runbook.md`。
  **Dart 侧不做证书固定**（B11，2026-12-13）：`pinned_http_client.dart` 原先挂在
  `badCertificateCallback` 上的指纹比对机制是反的 —— 该钩子只在标准 TLS 校验**失败**时才会被调用，
  合法 CA 签发的证书从不比对指纹，而指纹匹配时返回 `true` 等于「放行一个本来会被拒的证书」。
  该段已删除；更新链路的可信根是安装前的 **APK 签名校验**（可信根 = 本机已装应用的签名证书，
  独立于任何分发服务器），`pinned_http_client.dart` 现在只负责浏览器 UA（防 Cloudflare 403）。

### 3.2 管理端（`server/`，Node.js 24 + Express 5）

- **登录鉴权**：管理 Token 以 bcrypt 哈希比对（`ADMIN_TOKEN_HASH`），仓库与日志中都不出现明文口令；
  支持 TOTP 二步验证（otplib v13，兼容 Google Authenticator）。
- **TOTP secret 加密存储**：AES-256-GCM，密钥来自 `ENCRYPTION_KEY`；密钥缺失或格式非法时
  明确降级为明文存储并告警（见 4.2）。
- **一次性恢复码**：启用 2FA 时生成 **8 个**恢复码（bcrypt 哈希存储），仅用于设备丢失找回；
  核销在临界区内重读配置后**一次性消费**，同一码并发重放只能成功一次；
  可通过 `POST /api/admin/totp/regenerate-recovery` 重新签发（旧码全部作废）。
- **凭据仅经 Header / POST 传输**：Token 与会话只接受 HTTP Header
  （`x-admin-token` / `x-session-id`），**禁止 URL 参数携带**；恢复码同样只走 POST body
  （`GET /api/admin/totp/setup` 检出 `recoveryCode` 查询参数会直接 400 并指引改用
  `POST /api/admin/totp/rebind`），避免留在访问日志与浏览器历史里。
- **会话安全**：会话 ID 由 `crypto.randomUUID()` 生成；固定 24 小时 TTL 且**不随使用续期**；
  `POST /api/admin/logout` 主动吊销当前会话；**启用 2FA 会吊销全部会话**
  （`revokeAllSessions`），并且 `authMiddleware` 会拒绝 2FA 开启前铸造的「仅凭 Token」会话，
  防止「事后开启 2FA」被旧会话绕过。
- **限流按路由桶计数**：每个 IP 在每类路由桶上按 60 秒窗口记账
  （`RATE_LIMIT_GENERAL_MAX` 默认 60、认证类 `RATE_LIMIT_AUTH_MAX` 默认 5），
  而不是按精确路径——否则任意 404/随机 query 都能撑大内存与落盘文件。
  表条目另有硬上限，超限先清过期。
- **IP 封锁**：**10 分钟窗口内二步验证连续失败 5 次 → 封锁该 IP 1 小时**；
  封锁状态以**内存为准**并变更即落盘（避免逐请求同步读文件把 IO 压在事件循环上）；
  公开接口（`/health`、`/api/version/*`）豁免封锁与限流，NAT 共享出口下误封不会殃及全体用户的版本检查。
  应急可用 `DISABLE_IP_BLOCKING=1` 临时只计数不封锁。
- **安全响应头**：`X-Content-Type-Options: nosniff`、`X-Frame-Options: DENY`、
  `Referrer-Policy`、`X-Permitted-Cross-Domain-Policies: none`、HSTS；管理页
  （`admin.html`）叠加严格 CSP（`script-src 'self'`、`object-src 'none'`、
  `frame-ancestors 'none'`、`form-action 'self'`），`/api/admin/*` 响应禁缓存。
- **版本配置写入是白名单投影**：`POST /api/admin/version` 只落盘 `VERSION_CONFIG_FIELDS` 中登记的键
  （`latestVersion`、`latestBuild`、`forceUpdate*`、`changelog`、`downloads`、`fileSizes`、
  `sha256`、`minSupportedVersion`，以及旧客户端兼容的 `downloadUrl` / `fileSize`），
  未登记的键一律忽略；字段级类型校验通过才写文件，各架构下载地址强制 `https://`。

### 3.3 可选账号体系（`server/lib/account/` + 官网个人中心 + Android）

- **定位与隔离**：可选功能（默认不启用）。设备间主键仍是设备地址，账号只是控制面；不允许网页会话替代设备 Ed25519 签名去调用 `/api/fnthink/*`。每个部署实例使用独立的账号库、`.env`、`ENCRYPTION_KEY` 与会话，不跨实例共享。
- **口令与登录风控**：账号密码使用 scrypt 哈希；登录标识桶 10 分钟内 5 次失败锁 15 分钟（第 5 次 401、第 6 次 429 `too_many_attempts` + `retryAfterSeconds`），IP 桶 30 次失败锁 15 分钟；只要发生一次失败，后续登录强制人机验证并返回 `captchaRequired` / `resetCaptcha`；路由级限流（auth 30/min/IP、captcha 60/min/IP、device 120/min/IP）。
- **会话与同源校验**：会话 Cookie `fn_account_sid` 为 HttpOnly / SameSite=Lax / Path=/，反代声明 `X-Forwarded-Proto: https` 时加 Secure，7 天有效；写请求校验同源 `Origin`（无 Origin 的 App / curl 放行）；凭据比较使用常量时间实现；`/api/account/*` 统一 `Cache-Control: no-store`。
- **人机验证**：`CAPTCHA_PROVIDER` 支持 `cap`（内嵌 `capjs-core`）、`turnstile`、`hcaptcha`；生产环境 `off` 或缺省一律 `503 captcha_misconfigured`（fail closed），兑换 token 一次性存库防重放。
- **邮箱验证与账号变更**：注册必须完成邮箱验证（一次性 token，重发有冷却）；找回密码与重发验证统一 200 防枚举，重置 token 一次性并吊销全部旧会话；改密保留当前会话、吊销其他会话；邮箱换绑需校验当前密码，启用 TOTP 时还需动态码/恢复码，确认后吊销全部会话并通知旧邮箱。
- **TOTP 与恢复码**：`otplib` 校验；TOTP 密钥经 `ENCRYPTION_KEY` HKDF 域分隔派生子钥后 AES-256-GCM 加密；启用需确认，恢复码仅存 scrypt 哈希且一次性核销；2FA 挑战限时且限制尝试次数。
- **设备绑定与状态上报**：`/api/account/devices/bind` 需账号会话 + 设备 Ed25519 签名（时间戳窗口 + nonce 防重放）；一台设备同时只能绑定一个账号；状态上报只接受设备签名（无 Cookie），`statusVisible=false` 不落快照；设备地址码仍由客户端本地密钥生成。
- **可选头像**：默认使用本机生成的首字母头像，不上传任何数据；仅用户主动更换头像时，原图先在设备或当前浏览器本机压缩（不超过 256×256、64KB，PNG/JPEG），再上传到当前所选站点的独立账号库 `account_avatars` 表。服务端校验 base64 长度（≤98304 字符）、解码后 1–65536 字节与 PNG/JPEG 魔数一致（拒绝 SVG/HTML），随后用 sharp 完整解码：PNG 逐块核对长度与 CRC 至 IEND、JPEG 须含 SOI/EOI，拒绝截断/损坏及单边 >1024px 或总像素 >1,048,576 的图片；统一按 EXIF 方向纠正、居中裁剪为 256×256 并以多档质量重编码为 JPEG（≤64KB，丢弃 EXIF/ICC 与尾随拼接数据）。仅本人登录会话可读写、不提供公开 URL；响应固定为 image/jpeg 并保持 `Cache-Control: no-store` 与 `nosniff`，`ETag`/`avatarVersion` 随变更递增，写路径每 IP 10 次/10 分钟限流（超限 `too_many_attempts`）。新头像按规范化 JPEG 静态保存（非端到端加密），不跨站点共享；旧数据中已存的 PNG/JPEG 仍原样兼容读取；恢复默认与注销事务清理服务端图片，退出登录清理当前账号本机缓存；导出若已设置头像则包含规范化后的图片。
- **网页只读归档与快捷请求**：归档载荷用 HKDF 派生归档子钥 AES-256-GCM 加密（非端到端加密，服务端可解密供解锁后只读展示）；网页解锁需邮箱验证码或 TOTP / 恢复码，验证码失败有限次锁定；快捷请求只建待执行请求，由发送端设备签名拉取并实际调用 `/api/fnthink/*` 发送给目标（`message` 与 `l1` 均要求目标在 `grantsBy` 中授权发送端，`l1` 还须目标 `sameAccountL1` 开启）；敏感操作（改密 / 换绑 / 关闭 TOTP / 导出 / 注销）经可信设备确认闸门，确认一次性且限时、绑定目标与动作且不可自批；可信身份不可本机自签提权，首台授予与末台取消须网页密码（及 TOTP/恢复码）。
- **数据导出与注销**：导出需当前密码（启用 TOTP 时加动态码 / 恢复码；配置可信设备时加可信设备确认），写审计后返回账号基本信息、有效设备绑定、解密后的归档记录（已设置头像时包含原始头像图片）与最近 100 条安全审计（不含 IP / UA 与高频状态/归档事件）；注销需密码 + TOTP / 恢复码（启用时）+ 输入当前用户名确认（必要时经可信设备确认），事务清理账号、会话、邮件令牌、二步验证密钥/恢复码、登录风控/挑战、设备绑定、状态快照、归档与解锁状态、头像、快捷请求与可信确认后清 Cookie 并 best-effort 发送注销通知；仅保留安全审计日志最多 90 天（含事件、时间、IP、UA 与摘要，不含密码、令牌或恢复码明文）。
- **数据边界与第三方处理者**：账号数据保存在所选站点的独立账号库，不跨实例共享；官方实例由项目方运营，自部署或第三方实例由部署者运营。事务邮件经该实例配置的 SMTP 服务发送；人机验证使用 Cap（站点自托管）、Cloudflare Turnstile 或 hCaptcha，第三方组件可能处理 IP、浏览器环境与交互数据；账号数据不用于广告，网页归档仅解锁后只读展示。
- **部署要求**：生产必须配置 `ENCRYPTION_KEY`、SMTP 七变量与有效人机验证；反代 / CDN 放行 `/captcha.html`、`/captcha.js` 与 Cap 静态资源，并在 TLS 终止侧传 `X-Forwarded-Proto: https`；详细变量与验收见部署手册。

---

## 4. 安全部署与运维要求

### 4.1 密钥管理（重要）

`server/.env` 存放真实密钥（`ADMIN_TOKEN_HASH` 与 `ENCRYPTION_KEY`），**请勿将其提交到仓库**（已在 `.gitignore` 中忽略，仓库仅保留 `.env.example` 占位模板）。

部署规范：

1. 真实 `.env` **不纳入版本控制**，仅本地/部署机存在，切勿提交；
2. 通过环境变量注入密钥，**切勿硬编码**到代码或配置中；`ADMIN_TOKEN_HASH` 缺失时服务直接退出，
   不会以空凭据启动（fail-closed）；
3. `ADMIN_TOKEN_HASH` 可定期轮换；`ENCRYPTION_KEY` 一旦用于管理端 TOTP 或可选账号（TOTP 密钥 / 网页归档）就**不可更换**——更换后旧密文无法解密，请随账号库一起备份并离线保管。APK 签名密钥的轮换另见 4.5；
4. 可选账号的 SMTP 密码、人机验证 secret、`ACCOUNT_INVITE_CODE` 同样只写 `.env`，不要提交到仓库、不要打进日志或导出包；
5. Android 发布签名材料同理：本地走被忽略的 `android/key.properties`，CI 只在
   `build-apk.yml` 里从 GitHub Secrets 注入，PR 门禁工作流不持有任何签名材料。

### 4.2 加密与传输

- `ENCRYPTION_KEY` 必须为 **64 位十六进制**（AES-256-GCM 需要 32 字节）。格式不合法时会被忽略，管理端 TOTP secret 将以**明文**存储，请提交前自检；可选账号体系在缺少或非法时直接 fail-closed（返回 `503 encryption_key_missing`，不降级明文）。
- 可选账号的会话 Cookie 在 HTTPS 终止反代后需依赖 `X-Forwarded-Proto: https` 才会带 `Secure`；`TRUST_PROXY` 只按自己的代理跳数设置，否则登录风控与限流会记错客户端 IP。
- CORS 默认**仅放行无 `Origin` 的请求**（原生 App / curl）；浏览器跨域访问 Web 后台需显式配置 `ALLOWED_ORIGINS` 白名单，**不要设为 `*`**。
- 经反向代理（如 Nginx）部署时，通过 `TRUST_PROXY` 配置代理跳数（默认 `0` = 不信任任何
  `X-Forwarded-For`）；不设则 IP 封锁与限流全部记在代理 IP 上（误伤全体用户），乱设则攻击者可伪造头绕过封锁。
- 管理接口（`/api/admin/*`）务必置于可信网络，或叠加额外访问控制（如只监听内网、加 WAF / 口令网关）。
- 服务端**仅支持单实例部署**：限流计数、会话与 IP 封锁都在进程内存里，PM2 cluster / Docker 多副本 /
  多机负载均衡会造成状态不一致（A 实例的会话到 B 实例无效、封锁漂移）。
- 运行时版本固定为 Node.js 24 LTS（`engines.node >= 24`）；CI 与生产保持一致，避免用 EOL 运行时承载鉴权链路。

### 4.3 客户端

- 发布构建已启用 R8 混淆与资源压缩（`isMinifyEnabled` / `isShrinkResources` + `proguard-rules.pro`）；请同步保管反混淆映射文件以确保崩溃日志可读。
- 通知监听、电池白名单、自启动等系统权限由用户授予；权限缺失属于功能受限，不视为安全漏洞。
- 可选账号的站点会话与 Cookie 只存安全存储，请求走 `PinnedHttpClient`；人机验证在应用内同源 WebView 完成；账号密码不写入诊断日志，也不进入配置备份。头像原图仅在设备本机压缩后上传，本机缓存按站点与账号隔离存放并在退出登录/恢复默认/注销时清理，不进入配置备份与诊断日志。
- 应用只申请功能所需权限。通讯录、定位、通话记录、相机、短信及最近通知原文仅用于已配对设备逐项授权后的远程读取（另相机也用于扫码配对），默认关闭；旁路唤醒默认关闭，只在本机比对来源应用与关键词，不转发该通知、不写入消息历史、不保存正文；`QUERY_ALL_PACKAGES` 仅在本机用于应用筛选、规则适用应用、远程触发应用清单与旁路唤醒门铃应用选择，不上传。

### 4.4 安装包完整性校验 sha256（v1.5.69+）

- **传输层附加校验**：`server/data/version.json` 携带各架构安装包的 sha256（64 位小写十六进制），
  App 下载完成后、签名校验前用原生通道计算实际值比对。
- **行为约定**：不一致 → 删除安装包并阻止安装（fail-closed）；服务端数据无该字段 → 跳过
  （旧服务端兼容，签名校验可信根兜底）；校验通道异常 → 跳过。
- **定位**：签名校验是可信根（独立于分发服务器），sha256 防的是 CDN 传输损坏/途中篡改，两层互补。
- 发版工具的 `sha256` 回填由 `bash .github/scripts/release_local.sh` 自动完成，
  `bash .github/scripts/check_version_consistency.sh` 会校验四架构字段完备且格式合法。

### 4.5 APK 签名密钥与应用内更新（重要）

应用内更新以下载包的**签名证书是否与当前已安装应用一致**作为可信根
（`ApkSignatureVerifier`，fail-closed：任何解析/读取异常一律判不通过），并额外禁止版本降级
（`versionCode` 低于当前版本一律拒绝）。该可信根独立于分发服务器，可抵御服务器被入侵、镜像被投毒、CDN 被劫持等场景。

> ⚠️ **运维风险**：正因为可信根是本机签名，**更换签名密钥会导致存量用户永远无法通过
> 应用内更新升级**（新包签名必然不匹配，只能卸载重装）。
> 轮换前务必阅读 `docs/cert_rotation_runbook.md` 第 7 节，采用**多签名过渡**方案。

若因密钥泄露等原因必须立即换密钥且无法过渡，请在发布说明中明确告知用户需卸载重装。

---

## 5. 不在范围内（Out of Scope）

- 用户自行配置的第三方 Webhook / SMTP 目标的服务端安全性。
- 设备已被 root / 提权后的本地数据保护。
- 因未授予必要系统权限导致的功能失效（非安全漏洞）。
- 自部署实例的配置缺陷（把管理员 Token 设成可猜值、把 `.env` 或恢复码贴进公开渠道等）：仍欢迎报告，
  但按配置问题而非本项目漏洞评估（配置要求见 4.1）。
- 依赖项上游漏洞：请通过对应上游渠道报告，并在本项目同步升级。

---

## 6. 致谢

感谢每一位以「负责任披露」方式报告问题的安全研究者。
