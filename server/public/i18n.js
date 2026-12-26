// 官网首页中英字典：键为中文原文、值为英文译文（按最长 key 优先做子串替换）。
// 词条在 IIFE 顶部一次性登记，保证 DOMContentLoaded 触发前全部就绪。
(function () {
  var D = {};
  D['账号库保存用户名、邮箱、scrypt 密码哈希、会话 Cookie 与设备绑定等数据。网页只读收信归档由服务端持有解密子钥，默认保留 7 天、每账号最多 200 条（实例可配 1–90 天 / 1–1000 条）；事务邮件经站点 SMTP 发送，人机验证可能使用 Cap / Cloudflare Turnstile / hCaptcha，敏感操作支持可信设备确认，支持数据导出与自助注销。'] = 'The account database stores your username, email, scrypt password hash, session cookie and device bindings. Read-only web inbox archives use a server-held decryption subkey and are kept for 7 days / 200 records per account by default (configurable per instance to 1–90 days / 1–1000 records). Transactional emails go through the site SMTP service; human verification may use Cap / Cloudflare Turnstile / hCaptcha. Sensitive actions support trusted-device confirmation, with data export and self-service deletion in the personal center.';
  D['默认不会上传；以下边界需要说清：通知与短信默认在本机处理，常规转发经你配置的 Webhook / 自建应用 / 邮件直连目标。只有开启幻念推送或远程控制时消息才经你选定的服务器中转（加密暂存、最长保留 7 天、审计不含正文）；只有主动开启网页只读收信，通知才加密归档到可选账号库。具体见上方安全区的 ①–⑥ 场景说明。'] = 'Not by default; here are the boundaries that matter: notifications and SMS are processed on-device by default and forwarded straight to your destination via the Webhook, self-built app or email channels you configure. Only when Fnthink Push or remote control is enabled do messages pass through the server you choose (encrypted in temporary storage, kept at most 7 days, metadata-only audit). Only by explicitly enabling the read-only web inbox are notifications encrypted into your optional account archive. See scenarios (1)–(6) above for the full picture.';
  D['Webhook 覆盖 12 类格式（企业微信、钉钉、飞书、Telegram、Bark、Server酱、PushPlus、ntfy、Gotify、Slack、Discord 与自定义 Webhook）；另有企业微信 / 飞书自建应用、SMTP 邮件，以及设备间直投的幻念推送。'] = 'Webhook covers 12 formats (WeCom, DingTalk, Feishu, Telegram, Bark, ServerChan, PushPlus, ntfy, Gotify, Slack, Discord and custom Webhook), alongside WeCom / Feishu self-built apps, SMTP email and device-to-device Fnthink Push.';
  D['默认情况下，通知与短信内容只在你的设备本地处理，经你配置的 Webhook / 自建应用 / 邮件等通道直连发出，已安装应用列表也只用于本机筛选与规则匹配。只有开启幻念推送、远程控制或网页只读收信时，内容才经你选定的服务器中转。'] = 'By default, notifications and SMS are processed only on your device and sent directly through channels you configure — Webhook, self-built apps or email; your installed app list is also used only locally for filtering. Content passes through a server you choose only when Fnthink Push, remote control or the read-only web inbox is enabled.';
  D['请依次检查：① 通知访问权限与监听运行状态；② 是否忽略电池优化并已放行厂商自启动；③ Webhook / 自建应用 / 邮件 / 幻念推送对应通道地址与凭据是否正确（通道页可测试）；④ 是否被应用筛选、关键词或规则约束拦截。'] = 'Check in order: (1) notification access and listener status; (2) battery optimization exemption and OEM auto-start permission; (3) whether your Webhook, self-built app, email or Fnthink Push address and credentials are correct (test them on the channel page); (4) whether app filters, keywords or rule constraints blocked it.';
  D['L1 是只读基础状态查询，配对即有、无需凭据；L2 是应用动作，默认关闭、逐项勾选；L3 是系统设置，默认全关、逐项开启且必须携带高级密钥或 TOTP，并经过可撤销窗口。读取本机数据的动作还需额外打开对应的本机开关与系统权限。'] = 'L1 covers read-only status queries granted by pairing; L2 covers app actions, off by default and granted per item; L3 covers system settings, off by default, requiring an advanced key or TOTP and a cancellable window on every run. Actions reading local data also need their own on-device switches and system permissions.';
  D['读取通话、短信、通讯录、定位或拍照需在 L2 逐项授权，并开启对应的本机独立开关与系统权限（拍照需应用前台可见，短信直查需开启短信监听）。回传内容作为普通消息进入收件箱并附回执，照片超过 32 KiB 时仅回文字说明。'] = 'Reading call logs, SMS, contacts, location or camera requires per-item L2 grants plus its own local switch and system permission (camera needs the app visible in foreground; direct SMS lookup needs SMS listening on). Returned content arrives as an ordinary inbox message with receipts; photos over 32 KiB fall back to a text note.';
  D['官方实例 push.fnthink.top（中国大陆 push.fnthink.com）由项目方运营；自行部署由你掌控，项目方既不运营也不接触，但没有官方侧的限流与风控兜底。两种形态共用同一协议，服务器不落明文正文。'] = 'push.fnthink.top (mainland China: push.fnthink.com) is operated by us. Self-hosted instances are run by you — neither operated nor accessed by us, with no official rate limiting or risk-control fallback — and in both forms the server never stores plaintext bodies.';
  D['身份私钥证明设备身份，高级密钥或 TOTP 授权单条指令，两者不是同一把。L3 落法分 grant（跳系统设置页由你确认）、toggle（本机开关）与 execute（快捷回复通知）三种，没有静默改系统设置。'] = 'The identity private key proves device identity, while an advanced key or TOTP authorizes a single instruction — they are not the same key. L3 lands in one of three ways: grant (opens a system page for your confirmation), toggle (flips a local switch) or execute (quick-replies to a notification). There is no silent system-setting change.';
  D['Android 通知监听与推送工具。开源免费、默认本地处理，支持 Webhook / 自建应用 / SMTP 邮件 / 幻念推送多通道，另有默认不启用的可选账号。由 幻念团队 fnthinklevi 打造。'] = 'An Android notification listener and forwarder — free, open source and local-first, supporting Webhook, self-built app, SMTP email and Fnthink Push channels plus an optional account system off by default. Built by the Fnthink team (fnthinklevi).';
  D['旁路唤醒（默认关）只在本机比对关键词，命中后静默消除通知并叫醒取件，不转发、不写历史、不存正文。远程控制 L1 配对即有，L2/L3 与定位、拍照等读取默认关、逐项授权，L3 需过可撤销窗口并携带凭据。'] = 'Bypass Wake (off by default) matches keywords locally and silently dismisses alerts to trigger a fetch — never forwarded or stored. Remote L1 comes with pairing; L2/L3 and location or camera reads are granted per item; L3 adds a cancellable window and credentials.';
  D['把 Android 通知实时推到你常用的平台：支持 Webhook、企业微信 / 飞书自建应用、SMTP 邮件与幻念推送多通道，内置关键词过滤、可视化规则约束、远程控制与旁路唤醒。'] = 'Forward Android notifications to the platforms you use via Webhook, WeCom / Feishu self-built apps, SMTP email and Fnthink Push — with keyword filters, visual rule constraints, remote control and Bypass Wake.';
  D['三个示例共用同一接口，title 与 body 必填，tags、ttl、dedupe 可选。口令位于 URL 末段，请在自有反代中配置 access log 脱敏，避免口令落盘。'] = 'All three snippets call the same endpoint with required title and body plus optional tags, ttl and dedupe. Because the token is the last URL segment, configure access-log redaction in your own reverse proxy to keep it off disk.';
  D['消息经你选定的服务器中转，需你在应用内一次性显式同意。未送达正文在服务端加密暂存、最长保留 7 天，送达或到期即删；配对口令与身份私钥不上传，审计只保存元数据（不含正文）。'] = 'Relayed via the server you choose with your one-time explicit consent in the app. Undelivered bodies stay encrypted for up to 7 days, then are deleted; passcodes and private keys are never uploaded, and audits store metadata only.';
  D['注册绑定后，可通过可选账号与个人中心管理设备与查看网页只读收信。归档采用 AES-256-GCM 静态加密（服务端可解密、非端到端加密），卸载应用不等于注销账号。'] = 'Manage them in the personal center. Archives use AES-256-GCM at rest and a server-held key — not end-to-end encrypted — and uninstalling the app does not delete your account.';
  D['完全免费，且在 GitHub 开源（Apache-2.0 许可，供学习交流使用）。欢迎提交 Issue 与 Pull Request 参与共建。'] = 'Completely free and open source on GitHub under the Apache-2.0 license. Issues and pull requests are welcome.';
  D['Flutter（Dart）界面、原生 Kotlin 后台服务与 Node.js 更新服务，全链路开源可审计，当前提供 Android 版本。'] = 'Flutter (Dart) UI, native Kotlin background services and a Node.js update server — fully open source and auditable, shipping today on Android.';
  D['Token 采用 bcrypt 哈希校验，10 分钟内验证码错误 5 次自动封锁 IP 1 小时；APK 安装前比对 sha256。'] = 'Bcrypt token hashing, 1-hour IP lock after 5 wrong codes in 10 minutes, and APK sha256 verification.';
  D['一键将 Webhook / 自建应用 / 邮件 / 幻念推送的配置与规则加密导出为 .nbackup，口令保护，换机一键还原。'] = 'Export Webhook, self-built app, email and Fnthink Push settings into an encrypted .nbackup file for one-step restore.';
  D['L2（10 项应用动作）：开关通道、推设备状态、回传最近通知、响铃、搜短信、打开入口、搜通话记录、立刻定位、拍一张、搜通讯录。'] = 'L2 (10 app actions): toggle channel, push device status, return recent notifications, ring, search SMS, open entry, search call log, locate now, snap a photo, search contacts.';
  D['与幻念推送同一条加密链路，按 L1 只读状态、L2 应用动作、L3 系统设置三档授权；执行前有可撤销窗口，执行后有两段回执。'] = 'Built on the same encrypted Fnthink Push link and split into three levels: L1 read-only status, L2 app actions and L3 system settings. Every action gets a cancellable window and two-stage receipts.';
  D['在「推送引擎 → 幻念推送 → 接入端点」创建端点，再把示例中的 HOST、ID、KEY 换成你的域名、端点编号与口令。'] = 'Create an endpoint under Push Engine, Fnthink Push, Ingress Endpoints, then replace HOST, ID and KEY in the examples with your domain, endpoint ID and token.';
  D['TOTP 密钥与网页归档使用服务端派生子钥加密存储；配置备份同样以 AES-256-GCM 认证加密，口令错误无法解密。'] = 'TOTP secrets and web archives use server-derived subkeys; backups use AES-256-GCM authenticated encryption.';
  D['密码使用 scrypt 哈希存储，注册须完成邮箱验证；登录失败升级人机验证，会话 Cookie 为 HttpOnly。'] = 'Passwords hashed with scrypt and verified by email; repeated sign-in failures escalate to human verification.';
  D['无需 root。仅需授予通知监听权限，并按需开启短信 / 来电识别、忽略电池优化、开机自启等常规权限即可稳定运行。'] = 'No root needed. Only notification-listener access is required, plus optional SMS/call, battery-optimization exemption and auto-start permissions for reliable running.';
  D['执行前默认等待 10 秒（0–60 秒可调），状态栏通知与顶部横幅均可取消；L3 每次执行都必须经过此窗口。'] = 'Waits 10 seconds before running (0–60s configurable), cancellable from the status bar or top banner; every L3 execution passes this window.';
  D['L3（7 项系统设置）：通知监听授权、精确闹钟、电池优化豁免、自启动、转发监听开关、幻念收件开关、回复通知。'] = 'L3 (7 system settings): notification-listener access, exact alarms, battery optimization exemption, auto-start, forwarding listener switch, Fnthink inbox switch and reply to notification.';
  D['12 类 Webhook 平台格式（企微 / 钉钉 / 飞书等）加 SMTP 邮件，逐通道独立开关与模板。'] = '12 Webhook formats (WeCom, DingTalk, Feishu, Telegram, Bark and more) plus SMTP email with per-channel switches.';
  D['L1 配对即有、无需凭据；L2 凭据可选；L3 必须携带高级密钥或 6 位 TOTP，缺失或错误一律拒收。'] = 'L1 needs no credentials with pairing; L2 credentials are optional; L3 requires an advanced key or 6-digit TOTP — missing or wrong is rejected.';
  D['同样不经过项目方服务器，通知由你的设备直连接收端。我们不收集通知内容，应用列表与规则配置也仅留在本机。'] = 'No project server is involved either: your device connects straight to your destination. We do not collect notification content, and app lists and rules stay on-device.';
  D['与 Webhook、自建应用、邮件并列的第四类通道「幻念推送」：直投另一台手机，或由脚本经端点推入。'] = 'Like Webhook, self-built apps and email, Fnthink Push sends to another phone or accepts pushes via an endpoint.';
  D['管理后台与可选账号支持 TOTP 登录验证，另提供 8 个一次性恢复码，设备丢失时可安全找回账户。'] = 'TOTP sign-in for admin and optional accounts, plus 8 one-time recovery codes to regain access safely.';
  D['模拟通知实时预览「过滤 → 匹配 → 动作」链路；内置 5 套场景模板一键导入，支持加密导出分享。'] = 'Simulate notifications to trace filter, match and action live, with 5 presets and encrypted template export.';
  D['充电、断连与电量阈值自定义提醒，三维温度独立规则带 30 分钟冷却，息屏 Doze 下依然可靠。'] = 'Charging and battery threshold alerts plus independent temperature rules with cooldown, reliable in Doze.';
  D['前台服务、实时门铃与开机自启稳定常驻；失败自动重试、重启补扫驻留通知；小部件一键暂停与在线升级。'] = 'Foreground service, live doorbell and boot start keep it alive, with auto-retry, missed-notification rescan and OTA updates.';
  D['下载最新版 APK，几分钟完成配置，让通知经 Webhook、自建应用、邮件或幻念推送实时抵达。'] = 'Download the latest APK and get set up in minutes — notifications delivered live via Webhook, self-built apps, email or Fnthink Push.';
  D['L1（6 项只读查询）：电量、电池温度、信号、网络、设备信息、存储与内存；不接收参数、无需凭据。'] = 'L1 (6 read-only queries): battery level, battery temperature, signal, network, device info, storage and memory — no arguments and no credentials.';
  D['全部监听、过滤与转发逻辑都在本机完成，通知只经你自己配置的通道发出，不经过项目方或中转服务器。'] = 'Listening, filtering and forwarding all run locally. Notifications leave only through your own configured channels and never pass through project-operated or relay servers.';
  D['白名单与黑名单双模式关键词过滤，配合应用级「仅转发 / 屏蔽」双模式与搜索，精准拦截噪音。'] = 'Whitelist and blacklist keywords paired with per-app allow or block modes to filter out noise precisely.';
  D['崩溃统计（腾讯 Bugly）默认关闭，仅在你主动开启后采集崩溃堆栈与设备型号，可随时关闭。'] = 'Crash reporting (Tencent Bugly) is off by default and collects crash stacks and device model only if you enable it; you can turn it off anytime.';
  D['每分钟失败 5 次自动降级到 L1；每次执行均写留痕，审计只存元数据，不含指令正文与凭据。'] = 'Five failures per minute drop access back to L1; every execution is logged with metadata only, never bodies or credentials.';
  D['通知默认在本机处理、管理后台二步验证、敏感数据加密——隐私与安全，从设计之初就被认真对待。'] = 'On-device handling by default, two-factor admin verification and encrypted sensitive data — privacy designed in from the start.';
  D['企业微信与飞书自建应用独立通道，凭据换 token 定向投递，支持私有化地址与失败重试。'] = 'Dedicated WeCom and Feishu self-built app channels with token-based delivery, private endpoints and retry.';
  D['实时监听通知栏、短信与来电，自动识别 20 类来源，正文支持模板变量与多格式自定义。'] = 'Listens to notifications, SMS and calls with 20 source types, custom templates and flexible formats.';
  D['把通知送到另一台装了本应用的手机，或由 NAS、脚本与第三方平台经接入端点推进来。'] = 'Send notifications to another phone running this app, or let a NAS, script or third-party platform push them in through an ingress endpoint.';
  D['按格式封装，并行推送至 Webhook / 自建应用 / 邮件 / 幻念推送通道'] = 'Packaged per format and delivered in parallel to Webhook, self-built app, email and Fnthink Push channels';
  D['IF 条件加 THEN 动作按优先级处理：立即推送、定时延迟、合并或静默忽略。'] = 'IF conditions and THEN actions by priority: push now, schedule, merge or mute, ready out of the box.';
  D['本地完整保存推送历史并支持批量补推；成功率排行与失败原因统计让异常一眼可见。'] = 'Full local history with batch re-push, plus success rankings, top failure causes and scheduled channel probes.';
  D['液态玻璃视觉与深浅色主题自由切换，全应用中英双语一键切换，内置在线反馈入口。'] = 'Liquid Glass surfaces with light and dark themes, one-tap Chinese / English switch, and in-app feedback.';
  D['全部指令来自契约固定词表，不在表内一律拒收；第三方端点最高只到 L1。'] = 'Every command comes from a fixed contract vocabulary and anything else is rejected; third-party endpoints cap at L1.';
  D['从监听、过滤到投递，每个环节都清晰可控。按类别浏览十二项核心能力。'] = 'From capture and filtering to delivery — clear control at every step. Browse twelve core capabilities by category.';
  D['© 2026 幻念团队 fnthinklevi · 通知推送助手'] = '© 2026 fnthinklevi · NoticeTransmit';
  D['② Home Assistant 的 rest 通知'] = '2. Home Assistant rest notification';
  D['① 不使用「幻念推送」且未开启网页只读收信归档'] = '(1) No Fnthink Push and no read-only web inbox archive';
  D['⑥ 可选账号体系（默认不启用）与网页只读收信'] = '(6) Optional account system (off by default) and read-only web inbox';
  D['经规则约束 + 关键词 + 应用筛选层层判定'] = 'Rule constraints, keywords and app filter decide';
  D['解析来源应用与类型，标记微信、短信、来电等'] = 'Parse source app and type, tag WeChat, SMS, calls';
  D['通知推送助手 · 让每条通知，抵达每个平台'] = 'NoticeTransmit · Every Notification, Every Platform';
  D['与 138****6021 通话 3 分钟'] = 'Call with 138****6021, 3 min';
  D['① curl —— 脚本 / 任意终端'] = '1. curl — scripts / any terminal';
  D['app_id / receive_id'] = 'app_id / receive_id';
  D['电量 · 信号 · 网络（配对即有）'] = 'Battery, network (paired)';
  D['无广告 · 账号可选（不注册也能用）'] = 'Ad-free · Optional account (works without signing up)';
  D['系统通知栏产生消息，监听服务实时捕获'] = 'Listener service captures notifications in real time';
  D['【项目群】发布会 15:00 开始'] = '[Project] Launch at 15:00';
  D['推送结果记入历史，成功失败一目了然'] = 'Results saved to local history, success or failure clear';
  D['它会不会上传我的通知或短信内容？'] = 'Does it upload my notifications or SMS?';
  D['一条通知从产生到送达，只需五步。'] = 'Five steps from a notification arriving to it being delivered.';
  D['corpid / agentid'] = 'corpid / agentid';
  D['Incoming Webhook'] = 'Incoming Webhook';
  D['安装包完整性校验 sha256'] = 'APK Integrity Check (sha256)';
  D['电量已降至 20%，请及时充电'] = 'Battery at 20%, please charge';
  D['权限跳转 · 开关（默认全关）'] = 'Perms, switches (off)';
  D['推送可靠性 · 自动重试与补扫'] = 'Push Reliability & Auto-Retry';
  D['响铃 · 定位回传（逐项授权）'] = 'Ring, location (per item)';
  D['需要 root 或特殊权限吗？'] = 'Does it require root?';
  D['验证码 928311，优先推送'] = 'OTP 928311, priority push';
  D['远程控制：让另一台设备替你做事'] = 'Remote Control for Another Device';
  D['SSL/STARTTLS 加密'] = 'SSL/STARTTLS encryption';
  D['③ 群晖 / 路由器计划任务'] = '3. Synology / router scheduled task';
  D['首尾各一条回执，窗口内可取消'] = 'Cancelable 10s window';
  D['通知，默认留在你自己的设备上'] = 'Notifications stay on your device, by default';
  D['AES-256-GCM 加密'] = 'AES-256-GCM Encryption';
  D['查看三档指令清单与权限细节'] = 'View full command lists and permission details';
  D['大推送通道族（含幻念推送）'] = 'Channel Families (incl. Fnthink Push)';
  D['幻念推送：让通知跨设备抵达'] = 'Fnthink Push: Notifications Across Devices';
  D['开源免费 · 默认本地处理'] = 'Open Source · Local by Default';
  D['可选账号安全（默认不启用）'] = 'Optional Account Security (Off by Default)';
  D['通知，如何抵达你想要的地方'] = 'How Notifications Reach You';
  D['在 GitHub 查看源码'] = 'View on GitHub';
  D['Apache-2.0 开源'] = 'Apache-2.0 Open Source';
  D['Webhook 与邮件通道'] = 'Webhook & Email Channels';
  D['口令或扫码配对，逐条签名'] = 'Passcode or QR, signed';
  D['两段回执 · 可撤销窗口'] = 'Receipts & Window';
  D['群机器人 Webhook'] = 'Group Bot Webhook';
  D['同一协议，只是运营方不同'] = 'Same protocol either way';
  D['微信推送 SendKey'] = 'WeChat push via SendKey';
  D['为什么有时候收不到推送？'] = 'Why do I sometimes miss pushes?';
  D['Webhook 推送通道'] = 'Webhook Channel Types';
  D['② 只用本软件转发通知'] = '(2) Forwarding notifications with this app only';
  D['④ 旁路唤醒与远程控制'] = '(4) Bypass Wake and Remote Control';
  D['⑤ 官方实例与自行部署'] = '(5) Official instance vs self-hosting';
  D['设备互推 · 接入端点'] = 'Device-to-device · Endpoints';
  D['现在，就让通知流动起来'] = 'Let Your Notifications Flow';
  D['一把长期口令，脚本通用'] = 'One token for scripts';
  D['一个应用，管好所有通知'] = 'One App for All Notifications';
  D['已被夜间免打扰规则拦截'] = 'Blocked by night DND rule';
  D['自定义 Webhook'] = 'Custom Webhook';
  D['③ 使用「幻念推送」'] = '(3) Using Fnthink Push';
  D['二步验证（TOTP）'] = 'Two-Factor Auth (TOTP)';
  D['关键词过滤与应用筛选'] = 'Keyword & App Filtering';
  D['官方实例 / 自部署'] = 'Official or Self-hosted';
  D['设备端加密，到期即删'] = 'Encrypted on-device';
  D['是免费的吗？开源吗？'] = 'Is it free? Open source?';
  D['现代、可靠的工程底座'] = 'Modern, Reliable Engineering Foundation';
  D['Bot API 推送'] = 'Bot API push';
  D['Flutter 构建'] = 'Built with Flutter';
  D['Webhook 推送'] = 'Webhook push';
  D['把安全，做进每一层'] = 'Security at Every Layer';
  D['查看存储与注销边界'] = 'Storage, verification and deletion details';
  D['后台保活与在线更新'] = 'Background Persistence & Updates';
  D['可选账号与个人中心'] = 'Optional Account & Personal Center';
  D['类通知来源智能识别'] = 'Notification Source Types';
  D['送达健康与历史回溯'] = 'Delivery Health & History';
  D['下载 x86_64'] = 'Download x86_64';
  D['远程控制分哪几档？'] = 'What are the remote control levels?';
  D['支持哪些推送平台？'] = 'Which platforms are supported?';
  D['bcrypt 哈希'] = 'bcrypt Hashing';
  D['GitHub 仓库'] = 'GitHub Repository';
  D['L1 只读基础状态'] = 'L1 Read-Only Status';
  D['短信监听设置中心'] = 'SMS Monitoring Center';
  D['防护与完整性校验'] = 'Abuse & Integrity Guard';
  D['官方/自建服务器'] = 'Official or self-hosted';
  D['规则测试与模板库'] = 'Rule Tester & Templates';
  D['企业微信自建应用'] = 'WeCom App (self-built)';
  D['四道闸，缺一不可'] = 'Four Gates, All Required';
  D['微信/邮件多渠道'] = 'WeChat / Email channels';
  D['下载 arm32'] = 'Download arm32';
  D['下载 arm64'] = 'Download arm64';
  D['液态玻璃与多语言'] = 'Liquid Glass & Bilingual UI';
  D['远程控制授权边界'] = 'Remote Control Authorization';
  D['iOS 推送服务'] = 'iOS push service';
  D['电池优化白名单'] = 'Battery Optimization Whitelist';
  D['电量与温度守护'] = 'Battery & Temperature Guard';
  D['可视化规则约束'] = 'Visual Rule Constraints';
  D['款可选应用图标'] = 'App Icon Variants';
  D['配置备份与恢复'] = 'Config Backup & Restore';
  D['群自定义机器人'] = 'Group Custom Bot';
  D['三档各能做什么'] = 'What Each Level Can Do';
  D['三情形隐私边界'] = 'Privacy Boundaries';
  D['约 -- MB'] = 'Approx. -- MB';
  D['自定义电量提醒'] = 'Custom Battery Alerts';
  D['自建服务器推送'] = 'Self-hosted server push';
  D['IP 智能封锁'] = 'IP Rate Limiting';
  D['L2 应用动作'] = 'L2 App Actions';
  D['L3 系统设置'] = 'L3 System Settings';
  D['Server酱'] = 'ServerChan';
  D['SMTP 邮件'] = 'SMTP Email';
  D['抵达每个平台'] = 'on every platform.';
  D['多语言国际化'] = 'Multi-language i18n';
  D['飞书自建应用'] = 'Feishu App (self-built)';
  D['关键词白名单'] = 'Keyword Whitelist';
  D['关键词黑名单'] = 'Keyword Blacklist';
  D['幻念推送通道'] = 'Fnthink Push Channel';
  D['可靠性与体验'] = 'Reliability & UX';
  D['六种使用场景'] = 'Six Usage Scenarios';
  D['敏感数据加密'] = 'Encrypted Sensitive Data';
  D['默认本地处理'] = 'Local by Default';
  D['配置备份加密'] = 'Encrypted Config Backup';
  D['全部历史版本'] = 'All Releases';
  D['全量通知监听'] = 'Full Notification Listening';
  D['让每条通知，'] = 'Every notification,';
  D['任意兼容平台'] = 'Any compatible platform';
  D['三种接入方式'] = 'Three Ways to Push';
  D['送达健康统计'] = 'Delivery Health Stats';
  D['通道健康探测'] = 'Channel Health Probe';
  D['通知推送助手'] = 'NoticeTransmit';
  D['通知转发设置'] = 'Notification Forwarding Settings';
  D['推送模板引擎'] = 'Push Template Engine';
  D['下载 全平台'] = 'Download All';
  D['下载 APK'] = 'Download APK';
  D['液态玻璃视觉'] = 'Liquid Glass Visuals';
  D['一键暂停推送'] = 'One-Tap Pause';
  D['正文不落明文'] = 'No Plaintext Bodies';
  D['逐条签名投递'] = 'Signed Delivery';
  D['自定义机器人'] = 'Custom Bot';
  D['自建应用通道'] = 'Self-built App Channels';
  D['白名单模式'] = 'Whitelist Mode';
  D['版本 --'] = 'Version --';
  D['短信验证码'] = 'SMS Code';
  D['多通道推送'] = 'Push';
  D['关键词过滤'] = 'Keyword Filtering';
  D['规则测试器'] = 'Rule Tester';
  D['规则模板库'] = 'Rule Template Library';
  D['规则与过滤'] = 'Rules & Filters';
  D['黑名单模式'] = 'Blacklist Mode';
  D['恢复码机制'] = 'Recovery Codes';
  D['开机自启动'] = 'Auto-start on Boot';
  D['熔断与留痕'] = 'Circuit Breaker & Audit';
  D['通道与协同'] = 'Channels';
  D['验证码优先'] = 'OTP Priority';
  D['夜间免打扰'] = 'Night Do Not Disturb';
  D['应用白名单'] = 'App Whitelist';
  D['应用黑名单'] = 'App Blacklist';
  D['安全加固'] = 'Security';
  D['安全政策'] = 'Security Policy';
  D['版本检测'] = 'Version Check';
  D['捕获通知'] = 'Capture';
  D['常见问题'] = 'FAQ';
  D['打开菜单'] = 'Open menu';
  D['电量提醒'] = 'Battery Alert';
  D['定时推送'] = 'Scheduled Push';
  D['短信转发'] = 'SMS Forwarding';
  D['反馈问题'] = 'Report Issue';
  D['返回顶部'] = 'Back to top';
  D['封闭词表'] = 'Closed Vocabulary';
  D['个人中心'] = 'Account';
  D['工作原理'] = 'How It Works';
  D['功能特性'] = 'Features';
  D['贡献指南'] = 'Contributing Guide';
  D['关闭菜单'] = 'Close Menu';
  D['规则过滤'] = 'Filter';
  D['规则约束'] = 'Rule Constraints';
  D['合并推送'] = 'Merged Push';
  D['后台管理'] = 'Admin Console';
  D['幻念推送'] = 'Fnthink Push';
  D['加密备份'] = 'Encrypted Backup';
  D['接入端点'] = 'Ingress Endpoints';
  D['静默忽略'] = 'Silent Ignore';
  D['可信设备'] = 'Trusted Device';
  D['快捷回复'] = 'Quick Reply';
  D['来电结束'] = 'Call Ended';
  D['来电提醒'] = 'Incoming Call Alert';
  D['历史记录'] = 'History';
  D['立即下载'] = 'Download Now';
  D['模板变量'] = 'Template Variables';
  D['拍摄照片'] = 'Take Photo';
  D['旁路唤醒'] = 'Bypass Wake';
  D['配对口令'] = 'Pairing Passcode';
  D['批量补推'] = 'Batch Re-push';
  D['企业微信'] = 'WeCom';
  D['设备互推'] = 'Device to device';
  D['设备配对'] = 'Device Pairing';
  D['深色模式'] = 'Dark Mode';
  D['失败重试'] = 'Retry on Failure';
  D['识别分类'] = 'Identify';
  D['实时门铃'] = 'Live Doorbell';
  D['送达确认'] = 'Confirm';
  D['通知推送'] = 'Notification Push';
  D['推送成功'] = 'Sent';
  D['推送通知'] = 'Push Notifications';
  D['温度推送'] = 'Temperature Push';
  D['延迟推送'] = 'Delayed Push';
  D['延时窗口'] = 'Delay Window';
  D['应用筛选'] = 'App Filtering';
  D['营销广告'] = 'Marketing Ad';
  D['邮件通知'] = 'Email Notification';
  D['远程定位'] = 'Remote Location';
  D['远程控制'] = 'Remote Control';
  D['在线更新'] = 'Online Update';
  D['账号登录'] = 'Sign in';
  D['技术栈'] = 'Tech Stack';
  D['已拦截'] = 'Blocked';
  D['运行中'] = 'Running';
  D['支付宝'] = 'Alipay';
  D['安全'] = 'Security';
  D['产品'] = 'Product';
  D['钉钉'] = 'DingTalk';
  D['飞书'] = 'Feishu';
  D['功能'] = 'Features';
  D['凭据'] = 'Credentials';
  D['全部'] = 'All';
  D['微信'] = 'WeChat';
  D['下载'] = 'Download';
  D['资源'] = 'Resources';

  // ── 当前语言 ──
  // 默认语言按**域名**定（早先按 navigator.languages，浏览器 locale 说了算）：
  //   .top → 英文（面向国际访客）；.com → 中文；其余后缀与无 host → 中文（缺省）。
  // 两个域名都可用右上角按钮切换，选择记进 localStorage 且**优先于**域名规则 ——
  // 域名只决定"第一次来看到什么"，不该盖掉用户自己选过的语言。
  function domainLang(host) {
    var h = String(host == null ? '' : host).toLowerCase();
    if (!h) return 'zh';
    if (h.slice(-4) === '.top') return 'en';
    // .com 与缺省同值，但**显式写出**：日后改缺省值时不该顺手把 .com 一起带走
    if (h.slice(-4) === '.com') return 'zh';
    return 'zh';
  }
  function detectLang() {
    return domainLang(typeof location !== 'undefined' ? location.hostname : '');
  }
  // Node 下只导出这两个纯函数（site-language.test.js 读真实现，不在测试里另抄一份），
  // 然后停住：往下第一行就是 localStorage，浏览器才有。浏览器里 `module` 不存在，
  // 这一支永远不走，站点行为一字不变。
  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { domainLang: domainLang, detectLang: detectLang };
    return;
  }
  var lang = null;
  try { lang = localStorage.getItem('lang'); } catch (_) {}
  if (!lang) lang = detectLang();
  window._i18nDetect = detectLang;
  window._i18nDomainLang = domainLang;

  // ── 存储原始文本用于恢复中文 ──
  // 用 Map 而非普通对象：对象 key 会被 toString 强转（Text 节点都是 "[object Text]"），
  // 导致 originals[node] 互相覆盖，所有节点最终还原成同一个值
  var originals = new Map();
  // 属性原始值：Element → { attr: 原始文本 }（title / aria-label / alt / placeholder）
  var attrOriginals = new Map();

  // 中文 → 英文替换（按 key 长度降序，先长句后短词），文本节点与属性共用
  function zhToEn(text) {
    var keys = Object.keys(D).sort(function(a, b) { return b.length - a.length; });
    var replaced = text;
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      if (replaced.indexOf(k) !== -1) replaced = replaced.split(k).join(D[k]);
    }
    return replaced;
  }

  // 翻译/恢复元素的 title / aria-label / alt / placeholder 属性
  function applyAttrs(l) {
    var els = document.querySelectorAll('[title],[aria-label],[alt],[placeholder]');
    var attrs = ['title', 'aria-label', 'alt', 'placeholder'];
    for (var i = 0; i < els.length; i++) {
      var el = els[i];
      for (var j = 0; j < attrs.length; j++) {
        var a = attrs[j];
        if (!el.hasAttribute(a)) continue;
        var cur = el.getAttribute(a);
        if (!cur) continue;
        var rec = attrOriginals.get(el);
        if (!rec) { rec = {}; attrOriginals.set(el, rec); }
        if (!(a in rec)) rec[a] = cur; // 首次记录原始值
        if (l === 'en') {
          // 始终从原始值出发替换，重复执行幂等
          el.setAttribute(a, zhToEn(rec[a]));
        } else {
          el.setAttribute(a, rec[a]);
        }
      }
    }
  }

  function walkTextNodes(root, fn) {
    var walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null, false);
    var node;
    while (node = walker.nextNode()) {
      // 跳过 script/style 标签内的文本
      if (node.parentNode && (node.parentNode.tagName === 'SCRIPT' || node.parentNode.tagName === 'STYLE')) continue;
      fn(node);
    }
  }

  function applyLang(l) {
    lang = l;
    try { localStorage.setItem('lang', l); } catch (_) {}
    document.documentElement.lang = l === 'zh' ? 'zh-CN' : 'en';

    if (l === 'en') {
      // 切换到英文：遍历所有文本节点，用字典替换
      walkTextNodes(document.body, function(node) {
        var text = node.textContent;
        if (!text || !text.trim()) return;
        // 跳过纯数字/符号/空格
        if (!/[\u4e00-\u9fff]/.test(text)) return;
        // 保存原始文本
        if (!originals.has(node)) originals.set(node, text);
        // 按字符数降序排列键（先匹配长句，避免短字符串提前替换）
        var keys = Object.keys(D).sort(function(a,b){return b.length - a.length;});
        var replaced = text;
        for (var i = 0; i < keys.length; i++) {
          var k = keys[i];
          if (replaced.indexOf(k) !== -1) {
            replaced = replaced.split(k).join(D[k]);
          }
        }
        node.nodeValue = replaced;
      });
    } else {
      // 切换到中文：恢复原始文本
      walkTextNodes(document.body, function(node) {
        if (originals.has(node)) {
          node.nodeValue = originals.get(node);
        }
      });
    }

    // 翻译/恢复 title / aria-label / alt / placeholder 属性
    applyAttrs(l);

    // 更新语言切换按钮文字
    var btn = document.getElementById('langToggle');
    if (btn) btn.textContent = l === 'zh' ? 'English' : '中文';

    // 更新 <title> 和 <meta> description
    document.title = l === 'zh'
      ? '通知推送助手 · 让每条通知，抵达每个平台'
      : 'NoticeTransmit · Every Notification, Every Platform';
    var metaDesc = document.querySelector('meta[name="description"]');
    if (metaDesc) {
      metaDesc.content = l === 'zh'
        ? '通知推送助手 —— Android 通知监听、转发与设备协同工具。三条线：① 通知转发（12 类 Webhook 通道 / 企业微信·飞书自建应用通道 / SMTP 邮件，含应用筛选与权限引导、关键词过滤、可视化规则约束、规则测试器、桌面小部件一键启停、电量与温度提醒）；② 幻念推送（两台设备以设备地址码与 Ed25519 身份直投，不依赖第三方账号，逐条签名可验，服务端只存投递元数据不存正文，支持接入端点、自部署与旁路唤醒通知门铃）；③ 远程控制（L1 只读基础状态查询、L2 应用动作与 L3 系统设置三档，逐项授权、执行前有可撤销的延时窗口、两段回执，回传结果可读化展示）。另有默认不启用的可选账号体系与官网个人中心：账号仅作控制面，支持设备管理、状态快照、同账号快捷请求与网页只读收信归档（AES-256-GCM 静态加密，服务端可解密，非端到端加密，默认保留 7 天 / 每账号 200 条），可导出数据与自助注销；不注册不影响任何设备功能。开源、免费。崩溃上报默认关闭，经用户同意后才启用。'
        : 'NoticeTransmit — Android notification listening, forwarding and device collaboration. Three tracks: (1) forwarding via 12 Webhook channel types, WeCom / Feishu self-built app channels and SMTP email, with app filtering and permission guidance, keyword filtering, visual rule constraints, a rule tester, a one-tap home-screen widget and battery / temperature alerts; (2) Fnthink Push — direct signed device-to-device delivery keyed by device address code and Ed25519 identity with no third-party account required, the server storing delivery metadata only, with endpoints, self-hosting and Bypass Wake (notification doorbell); (3) Remote Control — L1 read-only basic status queries, L2 app actions and L3 system settings, granted per item, with a cancellable delay window before execution, two-stage receipts and readable result rendering. An optional account system and web personal center are off by default and act only as a control plane: device management, status snapshots, same-account quick requests and a read-only web inbox archive (AES-256-GCM at rest, decryptable by the server, not end-to-end encrypted; 7 days / 200 records per account by default), with data export and self-service deletion; skipping it does not affect any device feature. Open source, free. Crash reporting is off by default and only enabled with your consent.';
    }
  }

  function toggleLang() {
    applyLang(lang === 'zh' ? 'en' : 'zh');
  }

  function bindLangToggle() {
    var btn = document.getElementById('langToggle');
    if (btn && !btn.getAttribute('data-lang-bound')) {
      btn.setAttribute('data-lang-bound', '1');
      btn.addEventListener('click', function() { toggleLang(); });
    }
  }

  window._i18n = { applyLang: applyLang, toggleLang: toggleLang };
  // 语言切换按钮必须在这里显式绑 click（不依赖行内 onclick，不怕 CSP 禁内联脚本）。
  // 2026-12-27 踩坑：页面重构漏掉按钮上的 onclick 而 i18n.js 又没绑事件 ⇒ 点「English」毫无反应。
  bindLangToggle();
  document.addEventListener('DOMContentLoaded', function() { bindLangToggle(); applyLang(lang); });
})();
