// 通知推送助手 - 中文/English 国际化
// 遍历正文文本节点，用字典替换所有中文 → English，反之亦然
(function () {
  // ── 完整翻译字典：中文原文 → 英文译文 ──
  var D = {};
D['通知推送助手 · 让每条通知，抵达每个平台'] = 'NoticeTransmit';
D['通知推送助手'] = 'NoticeTransmit';
D['账号登录'] = 'Sign in';
D['个人中心'] = 'Account';
  D['让每条通知，<br><span class="grad">抵达每个平台</span>'] = 'Every Notification, Every Platform';
  D['让每条通知，'] = 'Every notification,';
  D['抵达每个平台'] = 'every platform.';
  D['开源免费 · 本地处理'] = 'Open Source · Local Processing';
  D['立即下载'] = 'Download Now';
  D['在 GitHub 查看源码'] = 'View on GitHub';
  D['Apache-2.0 开源'] = 'Apache-2.0 Open Source';
  D['Flutter 构建'] = 'Built with Flutter';
  D['无广告 · 无需注册账号'] = 'No Ads · No Account Required';
  D['通知推送'] = 'Notification Push';
  D['运行中'] = 'Running';
  D['推送成功'] = 'Sent';
  D['已拦截'] = 'Blocked';
  D['微信'] = 'WeChat';
  D['电量提醒'] = 'Battery Alert';
  D['短信验证码'] = 'SMS Code';
  D['来电结束'] = 'Call Ended';
  D['营销广告'] = 'Marketing Ad';
  D['【项目群】发布会 15:00 开始'] = '[Project] Event starts 15:00';
  D['电量已降至 20%，请及时充电'] = 'Battery at 20%, please charge';
  D['验证码 928311，优先推送'] = 'OTP 928311, push priority';
  D['与 138****6021 通话 3 分钟'] = 'Call with 138****6021, 3 min';
  D['已被夜间免打扰规则拦截'] = 'Blocked by DND rule';
  D['企业微信'] = 'WeCom';
  D['钉钉'] = 'DingTalk';
  D['飞书'] = 'Feishu';
  D['主流推送平台'] = 'Platforms Supported';
  D['类通知来源智能识别'] = 'Notification Source Types';
  D['款可选应用图标'] = 'App Icon Options';
  D['通知本地处理'] = 'Local Processing';
  D['一个应用，管好所有通知'] = 'One App for All Notifications';
  D['从监听、过滤到推送，每个环节都可精细掌控。为效率而生的完整功能矩阵。'] = 'From listening to filtering to delivery — full control at every stage. A complete toolkit built for efficiency.';
  D['功能'] = 'Features';
  D['工作原理'] = 'How It Works';
  D['安全'] = 'Security';
  D['技术栈'] = 'Tech Stack';
  D['常见问题'] = 'FAQ';
  D['全量通知监听'] = 'Full Notification Listening';
  D['监听系统所有应用的通知栏消息，自动识别微信、QQ、短信、来电、支付宝、微博、抖音、系统通知等 20 类通知来源，并以 %notifyType% 变量随推送下发。'] = 'Monitors notification-bar messages from every app and classifies the source into 20 buckets — WeChat, QQ, SMS, calls, Alipay, Weibo, Douyin, system, etc. — carried along as the %notifyType% push variable.';
  D['可视化规则约束'] = 'Visual Rule Constraints';
  D['IF 条件组合 + THEN 动作配置，按通知优先级（高/中/低）分级处理——静默忽略 / 仅记录 / 定时与延迟推送 / 立即推送 / 同应用合并推送（可设窗口期）；内置验证码优先、广告拦截、夜间免打扰等默认规则，开箱即用。'] = 'IF condition + THEN action, tiered by notification priority (high/medium/low) — silent ignore / record only / scheduled & delayed push / push now / same-app merged push (configurable window). Built-in rules for OTP priority, ad blocking, nighttime DND — ready out of the box.';
  D['关键词过滤'] = 'Keyword Filtering';
  D['白名单 + 黑名单双模式关键词过滤，精准控制哪些内容推送、哪些内容拦截。'] = 'Whitelist + blacklist dual-mode keyword filtering for precise push control.';
  D['应用筛选'] = 'App Filtering';
  D['自定义选择需要推送的应用，支持「通知 / 不通知」双模式与一键全选、反选。'] = 'Select apps to push, with Notify/Do Not Notify modes, Select All and Invert.';
  D['自定义电量提醒'] = 'Custom Battery Alerts';
  D['充电 / 断开 / 指定电量阈值全自定义规则，息屏 Doze 下依然可靠推送，可增删改。'] = 'Full custom rules for charging, disconnecting, and battery thresholds. Reliable push even in Doze mode.';
  D['温度推送'] = 'Temperature Push';
  D['电池温度 / 设备温度 / 屏幕温度三维度独立规则，自定义阈值触发推送；触发后 30 分钟冷却，防温度波动重复推送。'] = 'Battery / device / screen temperature — three independent rule dimensions with custom thresholds; a 30-minute cooldown after a trigger prevents fluctuation re-pushes.';
  D['历史记录'] = 'History';
  D['推送历史完整保存于本地（无条数上限），支持全量搜索与按日 / 时间段 / 应用 / 包名 / 送达状态筛选，详情查看与导出，随时回溯每一条通知去向。'] = 'Push history is fully saved locally with no cap — full-history search with day / time-range / app / package / delivery-status filters, detail view, and export. Track every notification.';
  D['深色模式'] = 'Dark Mode';
  D['浅色 / 深色 / 跟随系统三种主题，Material 3 视觉基底，弹窗与开关控件统一 iOS 风格，界面简洁优雅。'] = 'Light / Dark / System three themes on a Material 3 base, with iOS-style dialogs and switch controls. Clean, elegant interface.';
  D['浅色 / 深色 / 跟随系统三种主题；液态玻璃背景与弹层随深浅色同步适配，底部导航胶囊与 Cupertino 控件保持统一 iOS 观感。'] = 'Light / Dark / System three themes; the liquid-glass background and overlays adapt to both light and dark, while the bottom-navigation capsule and Cupertino controls keep a consistent iOS look.';
  D['液态玻璃视觉'] = 'Liquid Glass visuals';
  D['iOS 26 液态玻璃语言：全局背景层、底部导航胶囊与表单 / 输入 / 进度 / 选择 / 动作条弹层统一玻璃材质；底栏浮于内容之上，内容可从胶囊周围透出，椭圆外不再有大底面遮罩，滚到最后一行也不会被胶囊挡住。'] = 'iOS 26 liquid-glass language: a global background layer, a glass bottom-navigation capsule, and glass form / input / progress / picker / action-sheet overlays. The bottom bar floats above content, so content shows around the capsule; the old backing plate outside the capsule is gone, and the last row scrolls clear of it.';
  D['在线反馈 · 更新内容'] = "In-app Feedback & What's New";
  D['「更多 → 关于与更新」内置在线反馈，应用内直接打开飞书表单；每次升级后首启弹出「这次更新带来了什么」，「更多 → 更新内容」常驻，随时回看。'] = 'More → About & Update opens the Feishu form inside the app. The first launch after each upgrade shows what changed; More → What\'s New keeps it available anytime.';
  D['全应用中英双语支持（中英各 1812 词条，键集由 CI 强制对齐），设置页一键切换语言；桌面图标随界面语言提供 17 款 × 中/英两套 alias 入口。'] = 'Full-app Chinese/English bilingual support (1812 strings each, both key sets enforced equal by CI), one-tap language switch in settings; launcher icons come in 17 variants with separate Chinese/English aliases.';
  D['推送通道类型'] = 'Push Channel Types';
  D['款可选应用图标'] = 'App Icon Variants';
  D['通知本地处理'] = 'Local Processing';
  D['多语言国际化'] = 'Multi-language i18n';
  D['全应用中英双语支持（850+ 词条，中英键集由 CI 强制对齐），设置页一键切换语言；桌面图标随界面语言提供 17 款 × 中/英两套 alias 入口。'] = 'Full-app Chinese/English bilingual support (1643 strings each, both key sets enforced equal by CI), one-tap language switch in settings; launcher icons come in 17 variants with separate Chinese/English aliases.';
  D['通知推送助手是一款 Android 通知监听与推送工具。把手机上的任意通知，通过 Webhook（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord）或 SMTP 邮件实时转发——支持应用筛选、关键词过滤、可视化规则约束（通知优先级分级、定时/延迟推送）、桌面小部件一键启停与自定义电量提醒。'] = 'NoticeTransmit is an Android notification listener and forwarding tool. Forward any notification from your phone in real time via Webhooks (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord) or SMTP email — with app filtering, keyword filtering, a visual rule constraints (notification priority tiers, scheduled/delayed push), one-tap pause/resume via home-screen widget, and custom battery alerts.';
  D['Webhook（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord / 自定义，ntfy 与 Gotify 支持自建服务器）+ SMTP 邮件（SSL/STARTTLS），每个通道独立开关，主题/正文支持模板变量。'] = 'Webhooks (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord / custom — ntfy and Gotify support self-hosted servers) + SMTP email (SSL/STARTTLS). Independent switch per channel; subject/body support template variables.';
  // feature cards — updated v1.5.48
  D['Webhook + 邮件多通道'] = 'Webhook + Email Multi-channel';
  D['Webhook（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / 自定义）+ SMTP 邮件（SSL/STARTTLS），每个通道独立开关，主题/正文支持模板变量。'] = 'Webhook (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / Custom) + SMTP Email (SSL/STARTTLS), each channel independently toggleable, subject/body support template variables.';
  // how it works — updated v1.5.48
  D['SMTP 邮件'] = 'SMTP Email';
  D['SSL/STARTTLS 加密'] = 'SSL/STARTTLS Encryption';
  // download buttons
  D['下载 arm64'] = 'Download arm64';
  D['下载 arm32'] = 'Download arm32';
  D['下载 x86_64'] = 'Download x86_64';
  D['下载 全平台'] = 'Download All';
  // hero — updated v1.5.56
  D['通知推送助手是一款 Android 通知监听与推送工具。把手机上的任意通知，通过 Webhook（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus）或 SMTP 邮件实时转发——支持应用筛选、关键词过滤、可视化规则约束（通知优先级分级、定时/延迟推送）、桌面小部件一键启停与自定义电量提醒。'] = 'An Android notification listener & push tool. Forward any notification via Webhook (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus) or SMTP email in real time. App filtering, keyword filtering, visual rule constraints (priority levels, scheduled/delayed push), one-tap pause widget & custom battery alerts included.';
  // FAQ — updated v1.5.48
  D['它会不会上传我的通知或短信内容？'] = 'Does it upload my notifications or SMS?';
  // T56：旧的"通知绝不上传"绝对声明已撤（幻念推送中转时不成立），对应页面文案已改，故删掉这两条孤儿词条。
  D['支持哪些推送平台？'] = 'Which platforms are supported?';
  D['内置适配企业微信群机器人、钉钉自定义机器人、飞书群机器人、Telegram Bot、Bark 服务、Server酱、PushPlus 的消息格式；支持 SMTP 邮件推送（SSL/STARTTLS）；也支持任意自定义 Webhook 地址，可对接兼容的第三方平台或你自己的服务端。'] = 'Built-in support for WeCom group bots, DingTalk custom bots, Feishu group bots, Telegram Bot, Bark service, ServerChan, and PushPlus. Also supports SMTP email push (SSL/STARTTLS) and any custom Webhook URL for third-party services or your own backend.';
  // footer — updated v1.5.48
  D['后台保活 · 在线更新'] = 'Background Persistence & Updates';
  D['前台服务 + 长轮询 / 实时门铃（SSE）+ 电量白名单 + 开机自启，稳定常驻；被系统回收或划掉最近任务后 1 秒自动尝试重启；锁屏可持续保持唤醒以更及时收货；关闭监听后来电与短信不再转发，也可单独开启「仅转发电话与短信」；小米 / 红米 / POCO 保活专组覆盖省电策略、电池优化、自启动、任务锁定等 8 项，接收页提供一键自检；支持版本更新，无需重装。'] = 'Foreground service + long polling / real-time doorbell (SSE) + battery whitelist + boot auto-start for reliable persistence; automatically attempts a restart 1 second after the system reclaims the service or you swipe the task away; optionally keeps the CPU awake behind a locked screen for more timely delivery; turning monitoring off stops call and SMS forwarding, while a separate "forward calls and SMS only" switch is available; a Xiaomi / Redmi / POCO group covers 8 items (power policy, battery optimization, auto-start, task lock), and the receive page offers a one-tap self-check; OTA updates supported.';
  D['前台服务 + 长轮询 / 实时门铃（SSE）+ 电量白名单 + 开机自启，稳定常驻；被系统回收或划掉最近任务后 1 秒自动尝试重启；锁屏可持续保持唤醒以更及时收货；关闭监听后来电与短信不再转发，也可单独开启「仅转发电话与短信」；支持版本更新，无需重装。'] = 'Foreground service + long polling / real-time doorbell (SSE) + battery whitelist + auto-start for reliable persistence; automatically attempts a restart 1 second after the system reclaims the service or you swipe the task away; optionally keeps the CPU awake behind a locked screen for more timely delivery; turning monitoring off stops call and SMS forwarding, while a separate "forward calls and SMS only" switch is available; OTA updates supported.';
  D['通知，如何抵达你想要的地方'] = 'How Notifications Reach You';
  D['捕获通知'] = 'Capture';
  D['系统通知栏产生消息，监听服务实时捕获'] = 'System notification bar generates message, listener captures in real time';
  D['识别分类'] = 'Identify';
  D['解析来源应用与类型，标记微信、短信、来电等'] = 'Parse source app and type, tag WeChat, SMS, calls, etc.';
  D['规则过滤'] = 'Filter';
  D['经规则约束 + 关键词 + 应用筛选层层判定'] = 'Processed through rule constraints + keywords + app filter';
  D['多通道推送'] = 'Push';
  D['按格式封装，并行推送至各 Webhook 通道'] = 'Packaged per format, pushed in parallel to all Webhook channels';
  D['送达确认'] = 'Confirm';
  D['推送结果记入历史，成功失败一目了然'] = 'Push results logged to history, success/failure clearly shown';
  D['群机器人 Webhook'] = 'Group Bot Webhook';
  D['自定义机器人'] = 'Custom Bot';
  D['群自定义机器人'] = 'Group Custom Bot';
  D['自定义 Webhook'] = 'Custom Webhook';
  D['任意兼容平台'] = 'Any compatible platform';
  D['Bot API 推送'] = 'Bot API push';
  D['iOS 推送服务'] = 'iOS push service';
  D['微信推送 SendKey'] = 'WeChat push via SendKey';
  D['微信/邮件多渠道'] = 'WeChat / Email multi-channel';
  D['Server酱'] = 'ServerChan';
  D['把安全，做进每一层'] = 'Security at Every Layer';
  D['通知默认在本机处理、管理后台二步验证、敏感数据加密——隐私与安全，从设计之初就被认真对待。'] = 'Notifications are handled on-device by default, admin 2FA, sensitive data encrypted. Privacy and security taken seriously from day one. Minimal crash logs collected via Bugly for bugfixing.';
  D['二步验证（TOTP）'] = 'Two-Factor Auth (TOTP)';
  D['管理后台登录启用 2FA，兼容 Google Authenticator，防止凭据泄露。'] = 'Admin login with 2FA, compatible with Google Authenticator, prevents credential leaks.';
  D['bcrypt 哈希'] = 'bcrypt Hashing';
  D['Token 使用 bcrypt 哈希验证，抵御暴力破解与彩虹表攻击。'] = 'Tokens verified with bcrypt hashing, resistant to brute-force and rainbow table attacks.';
  D['IP 智能封锁'] = 'IP Intelligent Blocking';
  D['10 分钟内验证码错误 3 次自动封锁 IP，阻断自动化爆破。'] = 'Auto-block IP after 3 wrong code attempts in 10 minutes, stopping automated attacks.';
  D['恢复码机制'] = 'Recovery Codes';
  D['生成 8 个一次性恢复码，设备丢失时安全找回账户。'] = 'Generate 8 one-time recovery codes for safe account recovery if device is lost.';
  D['AES-256-GCM 加密'] = 'AES-256-GCM Encryption';
  D['TOTP secret 等敏感数据加密存储，密钥泄露也无法直接读取。'] = 'Sensitive data like TOTP secrets are encrypted. Even with a leaked key, data remains unreadable.';
  D['通知，默认留在你自己的设备上'] = 'Notifications stay on your device, by default';
  D['现代、可靠的工程底座'] = 'Modern, Reliable Engineering Foundation';
  D['Flutter（Dart）UI + 原生 Kotlin 后台服务 + Node.js 更新服务，全链路开源可审计；当前仅提供 Android 版本。'] = 'Flutter (Dart) UI + native Kotlin background service + Node.js update server — the full stack is open source and auditable. Only Android builds are shipped today.';
  D['现在，就让通知流动起来'] = 'Let Notifications Flow';
  D['下载最新版 APK，几分钟完成配置，再也不错过任何一条重要消息。'] = 'Download the latest APK, configure in minutes, never miss an important message again.';
  D['下载 Android APK'] = 'Download Android APK';
  D['下载 APK'] = 'Download APK';
  D['全部历史版本'] = 'All Releases';
  D['产品'] = 'Product';
  D['功能特性'] = 'Features';
  D['安全加固'] = 'Security';
  D['下载'] = 'Download';
  D['资源'] = 'Resources';
  D['GitHub 仓库'] = 'GitHub Repository';
  D['贡献指南'] = 'Contributing Guide';
  D['安全政策'] = 'Security Policy';
  D['反馈问题'] = 'Report Issue';
  D['© 2026 幻念团队 fnthinklevi · 通知推送助手'] = '© 2026 fnthinklevi · NoticeTransmit';
  D['打开菜单'] = 'Open Menu';
  D['关闭菜单'] = 'Close Menu';
  D['返回顶部'] = 'Back to Top';
  // FAQ
  D['为什么有时候收不到推送？'] = 'Why do I sometimes miss pushes?';
  D['请依次检查：① 通知访问权限是否开启；② 是否已忽略电池优化（应用会在首次启用时引导）；③ 前台服务是否运行；④ 厂商自启动 / 后台权限是否放行；⑤ Webhook 地址是否正确（设置页可测试）；⑥ 是否被应用筛选或关键词过滤拦截。'] = 'Check: ① Notification access granted; ② Battery optimization ignored; ③ Foreground service running; ④ OEM auto-start / background permissions allowed; ⑤ Webhook URL correct (test in settings); ⑥ Not filtered by app selection or keywords.';
  D['需要 root 或特殊权限吗？'] = 'Does it require root?';
  D['无需 root。仅需授予通知监听权限，并按需开启短信 / 来电识别、忽略电池优化、开机自启等常规权限即可稳定运行。'] = 'No root needed. Only notification listener permission is required, plus optional SMS/call permissions, battery optimization ignore, and auto-start for stable operation.';
  D['是免费的吗？开源吗？'] = 'Is it free? Open source?';
  D['完全免费，且在 GitHub 开源（Apache-2.0 许可，供学习交流使用）。欢迎提交 Issue 与 Pull Request 参与共建。'] = 'Completely free and open source on GitHub (Apache-2.0 License). Issues and Pull Requests welcome!';

  // lang toggle 按钮文字（在 applyLang 中直接处理，无需入字典）
  // D['English'] = '中文';  // 移除：避免长句翻译后再次被此 key 替换
  // 版本号与文件大小由 index.html 内联脚本动态获取（同源静态 version.json → 同源 API → 另一个 notice 域 → GitHub Releases），
  // 文本语言感知生成，不再依赖本字典按发版更新；此处仅覆盖「三源全部失败」时的中性占位。
  D['版本 --'] = 'Version --';
  D['约 -- MB'] = '~-- MB';
  // feature cards — updated v1.5.50
  D['推送模板引擎'] = 'Push Template Engine';
  D['text / markdown / json / xml 四种格式自定义，%appName% 等变量占位符自动替换，每个通道独立配置。'] = 'Custom text / markdown / json / xml formats, %appName% placeholder auto-replacement, configurable per channel.';
  D['一键暂停推送'] = 'One-Tap Pause Push';
  D['前台通知栏按钮或桌面小部件一键暂停 / 恢复推送，监听继续、仅停 Webhook，状态重启后恢复。小部件适配国内外主流品牌手动添加。'] = 'Pause / resume push via the foreground notification button or home-screen widget. Listening continues, only Webhook sending pauses. State persists across restart. Widgets must be added manually on major brands.';
  // feature cards & security — v1.5.64 backup & restore
  D['配置备份与恢复'] = 'Config Backup & Restore';
  D['一键将通道 / 规则 / 关键词等全部配置加密导出为 .nbackup 文件（AES-256-GCM + PBKDF2 口令派生），换机重装输入口令即可还原，覆盖或仅补空缺由你决定。'] = 'Export all configs (channels / rules / keywords) encrypted as a .nbackup file (AES-256-GCM + PBKDF2 key derivation). Restore with your passphrase after switching or reinstalling — overwrite or fill gaps, your choice.';
  // ── v1.5.69 官网内容 ──
  D['IF 条件组合（包名 / 标题与正文的含或不含关键词 / 优先级 / 时间段 / 正则，共 8 类条件）+ THEN 动作配置，按通知优先级（高/中/低）分级处理——静默忽略 / 仅记录 / 定时与延迟推送 / 立即推送 / 同应用合并推送（可设窗口期，支持满 N 条提前触发与按会话分组）；内置验证码优先、广告拦截、夜间免打扰等默认规则，开箱即用。'] = 'IF conditions (package name, title/body containing or not containing keywords, priority, time range, regex — 8 condition types) + THEN actions, tiered by notification priority (high/medium/low) — silent ignore / record only / scheduled & delayed push / push now / same-app merged push (configurable window, early flush at N items, group by conversation). Built-in rules for OTP priority, ad blocking, nighttime DND — ready out of the box.';
  D['推送历史完整保存于本地（无条数上限），支持全量搜索与按日 / 时间段 / 应用 / 包名 / 送达状态筛选，详情查看与导出，随时回溯每一条通知去向；失败记录支持多选批量补推。'] = 'Push history is fully saved locally with no cap — full-history search with day / time-range / app / package / delivery-status filters, detail view, and export. Track every notification; failed records support multi-select batch re-push.';
  D['text / markdown / json / xml 四种消息格式（另有平台默认封装）自定义，%appName% 等变量占位符自动替换，聚合推送额外提供 %count%（条数）与 %titles%（成员标题摘要）变量，每个通道独立配置。'] = 'Custom text / markdown / json / xml message formats (plus the platform default wrapper), %appName% placeholder auto-replacement, plus %count% (item count) and %titles% (member title digest) for merged pushes — configurable per channel.';
  D['规则测试器'] = 'Rule Tester';
  D['输入模拟通知（应用 + 标题 / 内容 / 优先级），实时展示「过滤 → 规则匹配 → 最终动作」完整命中链路，规则为什么不生效一眼看清。'] = 'Enter a simulated notification (app + title / content / priority) and see the full trace in real time — filter → rule matching → final action. See at a glance why a rule did or did not fire.';
  D['推送可靠性 · 自动重试与补扫'] = 'Push Reliability · Auto-retry & Re-scan';
  D['推送失败自动入队重试（服务启动 / 网络恢复时重放最近失败项，15 分钟冷却、最多 3 次、24 小时内有效）；服务被系统回收后启动时自动补扫通知栏中未处理的驻留通知（最长回溯 6 小时）；幻念推送另有实时唤醒通道，长时间锁屏后台也少漏通知。'] = 'Failed pushes are queued and replayed automatically (on service start / network recovery; 15-minute cooldown, up to 3 attempts, valid within 24 hours); after the OS reclaims the service, startup re-scans still-visible notifications against a persisted watermark (up to 6 hours back); Fnthink Push also has a real-time wake-up channel, so fewer messages are missed during long screen-off periods.';
  D['安装包完整性校验 sha256'] = 'APK Integrity Check (sha256)';
  D['应用内更新下载完成后、安装前先比对 version.json 下发的 sha256，不一致即删除并阻止安装——防 CDN 传输损坏或途中篡改，与签名校验（可信根）双层互补。'] = 'After an in-app update is downloaded, the APK sha256 from version.json is verified before installation — mismatches are deleted and blocked, protecting against CDN corruption or in-transit tampering. Complements the signature check (root of trust).';

  D['配置备份加密'] = 'Encrypted Config Backup';
  D['备份文件以 AES-256-GCM 认证加密、PBKDF2（210k 迭代）派生密钥，口令错误或密文被篡改均无法解密。'] = 'Backups are AES-256-GCM authenticated-encrypted with PBKDF2 (210k iterations) key derivation; wrong passphrase or tampered ciphertext cannot be decrypted.';
  D['一键暂停推送'] = 'One-Tap Pause';
  D['前台通知栏按钮或桌面小部件一键暂停 / 恢复推送，监听继续、仅停 Webhook，状态重启后恢复。小部件 2×2/4×2 视觉焕新，支持系统添加弹窗预览；不支持一键添加的桌面自动弹出分品牌分步引导（小米/华为/OPPO/vivo/三星等）。'] = 'One-tap pause/resume from the foreground notification button or home-screen widget — listening continues, only Webhooks pause; state survives restarts. Widgets redesigned (2×2/4×2) with system add-dialog preview; launchers without one-tap pinning get a per-brand step-by-step guide (Xiaomi/Huawei/OPPO/vivo/Samsung, etc.).';
  D['短信监听设置中心'] = 'SMS Monitoring Center';
  D['监听短信 / 验证码监听 / 监听卡选择三大开关集中管理，单卡设备自动灰化选卡；卡槽过滤同时作用于短信与来电，推送正文可附「卡1，运营商」双语信息行。'] = 'Centralized switches for SMS listening / OTP listening / SIM selection; SIM choice is greyed out on single-SIM devices. SIM filtering applies to both SMS and calls, and pushed messages can carry a bilingual SIM line (e.g., SIM 1, Carrier).';
  D['默认情况下，通知与短信内容只在你的设备本地处理，推送只经你自己配置的 Webhook / 自建应用 / SMTP 邮件通道发出；已安装应用列表也只用于本机的应用筛选与规则匹配。三种情形分开说清：① 不使用「幻念推送」——全部逻辑在本机完成，通知内容不经过任何服务器；② 只用本软件转发通知——同样不经过服务器，服务器不收集任何通知内容；③ 使用「幻念推送」（设备互推，或第三方经接入端点推给手机）——消息需经服务器中转才能送达，且必须先由你在应用内一次性显式同意；未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除，配对口令与身份私钥不上传，审计只保存元数据（不含正文）。崩溃统计（腾讯 Bugly）默认关闭，仅在你在应用内主动开启后采集必要的崩溃堆栈、设备型号、系统版本用于修复问题，可随时关闭。'] = 'By default, notification and SMS content is processed on-device only, and pushes go exclusively through the Webhook / self-built app / SMTP channels you configure yourself; the installed-app list is used only for local app filtering and rule matching. Three cases, stated plainly: (1) Not using Fnthink Push — all logic runs on-device and notification content never touches a server; (2) Only forwarding notifications with this app — same, the server collects no notification content; (3) Using Fnthink Push (device-to-device, or a third party pushing to your phone through an endpoint) — messages are relayed through a server to reach the target and require a one-time, explicit in-app consent; while undelivered the body is encrypted and stored on the server for at most 7 days and deleted immediately on delivery or expiry, pairing codes and the identity private key are never uploaded, and audits keep metadata only (no bodies). (4) Official instance vs self-hosting — Fnthink Push has two server options: the **official instance** (push.fnthink.top, or push.fnthink.com in mainland China) is operated by the project maintainers and is bound by its terms of service and operational discipline; a **self-hosted instance** is run and controlled entirely by you — the maintainers neither operate nor have any access to it — which also means you do not get the official side’s rate limiting and abuse controls, so the level of protection depends on your own deployment and operations. Both forms share the same protocol: the body is encrypted on your device before it is sent and the server never stores plaintext bodies; the difference is who operates that machine, not who can read the body. Crash reporting (Tencent Bugly) is off by default; only if you enable it in-app does it collect crash stack traces, device model and OS version for troubleshooting, and you can turn it off anytime.';
  D['不会——除非你启用「幻念推送」并显式同意。默认情况下，通知与短信内容只在设备本地监听、处理与推送，不经过任何服务器；已安装应用列表也只用于本机的应用筛选与规则条件，推送只通过你自行配置的 Webhook / 自建应用 / SMTP 邮件通道发出，开发者不存储经这些通道推送的内容。当你使用「幻念推送」（设备互推，或第三方经接入端点推给手机）时，消息需经服务器中转才能送达，且必须先由你在应用内一次性显式同意；未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除，配对口令与身份私钥不上传，审计只保存元数据（不含正文）。崩溃统计（腾讯 Bugly）默认关闭，仅在你主动开启后采集崩溃堆栈用于修复问题，可随时关闭。'] = 'No — unless you turn on Fnthink Push and explicitly consent. By default, notification and SMS content is monitored, processed and pushed on-device only and never touches a server; the installed-app list is used only for local app filtering and rule conditions, and pushes go exclusively through the Webhook / self-built app / SMTP channels you configure, with no pushed content stored by the developer. When you use Fnthink Push (device-to-device, or a third party pushing to your phone through an endpoint), messages are relayed through a server to reach the target and require a one-time, explicit in-app consent; while undelivered the body is encrypted and stored on the server for at most 7 days and deleted immediately on delivery or expiry, pairing codes and the identity private key are never uploaded, and audits keep metadata only (no bodies). (4) Official instance vs self-hosting — Fnthink Push has two server options: the **official instance** (push.fnthink.top, or push.fnthink.com in mainland China) is operated by the project maintainers and is bound by its terms of service and operational discipline; a **self-hosted instance** is run and controlled entirely by you — the maintainers neither operate nor have any access to it — which also means you do not get the official side’s rate limiting and abuse controls, so the level of protection depends on your own deployment and operations. Both forms share the same protocol: the body is encrypted on your device before it is sent and the server never stores plaintext bodies; the difference is who operates that machine, not who can read the body. Crash reporting (Tencent Bugly) is off by default; only if you enable it does it collect crash stack traces for troubleshooting, and you can turn it off anytime.';
  D['打开菜单'] = 'Open menu';
  D['下载 APK'] = 'Download APK';
  D['返回顶部'] = 'Back to top';

  // ── v1.5.73 官网内容（通道扩展收尾 + 模板库 + 送达健康 + 健康探测）──
  D['Webhook 推送通道'] = 'Webhook Channels';
  D['12 种 Webhook 通道类型（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord / 自定义，ntfy 与 Gotify 支持自建服务器）+ SMTP 邮件（465 SSL / 587 STARTTLS），每个通道独立开关，主题与正文支持模板变量。'] = '12 Webhook channel types (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord / custom — ntfy and Gotify support self-hosted servers) + SMTP email (465 SSL / 587 STARTTLS). Independent switch per channel; subject and body support template variables.';
  D['规则模板库'] = 'Rule Template Library';
  D['内置验证码优先、营销拦截、夜间免打扰、社交消息聚合等 5 套预设模板一键导入；自定义规则可「存为模板」复用，支持导出分享（可选口令 AES-256 加密）与文件导入。'] = 'Five built-in presets (OTP priority, marketing block, night DND, social aggregation) import in one tap; save custom rules as reusable templates; export for sharing with optional AES-256 password protection, or import from file.';
  D['送达健康统计'] = 'Delivery Health Stats';
  D['通道成功率排行、失败原因 TOP（HTTP 状态码聚类）、24 小时高峰时段分布，近 7 天 / 30 天自由切换，哪个通道出问题一眼看清。'] = 'Channel success-rate ranking, top failure reasons (clustered by HTTP status), and a 24-hour peak-hours chart — switch freely between 7 and 30 days to spot a failing channel at a glance.';
  D['通道健康探测'] = 'Channel Health Probe';
  D['启用通道超过 6 小时未探测即在 Webhook 设置页后台逐个补测（轻量连通探测并持久化），通道卡片实时显示「连通 · 延迟 · 探测时间」徽标，通道挂了第一时间发现。'] = 'Any enabled channel not probed for over 6 hours is re-checked in the background when the Webhook settings page opens (lightweight reachability probe, results persisted); channel cards show a "reachable · latency · probe time" badge, so a broken channel is caught immediately.';
  D['企业微信自建应用'] = 'WeCom App (self-built)';
  D['corpid/agentid 定向推送'] = 'Targeted push via corpid/agentid';
  D['官方/自建服务器'] = 'Official or self-hosted';
  D['自建服务器推送'] = 'Self-hosted server push';
  D['Webhook 推送'] = 'Webhook push';
  D['全应用中英双语支持（700+ 词条全量覆盖），设置页一键切换语言。'] = 'Full-app Chinese/English bilingual (700+ dictionary entries), switch language in settings.';
  D['10 分钟内验证码错误 5 次自动封锁 IP 1 小时，阻断自动化爆破。'] = 'Auto-block IP for 1 hour after 5 wrong code attempts in 10 minutes, stopping automated attacks.';

  // ── v1.5.74 官网内容校准（通道口径与事实修正）──
  D['自建应用通道'] = 'Self-built App Channels';
  D['与 Webhook 并行的独立通道体系：企业微信自建应用 / 飞书自建应用，走「凭据换 token → 调用消息端点」两阶段 API，按 corpid/agentid 或 app_id/receive_id 定向推送；官方端点可替换为你自己的私有化部署地址，凭据加密存储，送达回传与失败重试同 Webhook 通道。'] = 'A channel system that runs in parallel with Webhooks: WeCom App and Feishu App self-built channels use a two-phase API (credentials to token, then the message endpoint) and deliver by corpid/agentid or app_id/receive_id. The official endpoint can be replaced with your own privately deployed base URL; credentials are stored encrypted, and delivery reports plus failure retry work the same as for Webhook channels.';
  D['飞书自建应用'] = 'Feishu App (self-built)';
  D['app_id/receive_id 定向'] = 'Targeted push via app_id/receive_id';

  // ── 补漏：check_site_i18n.py 现报的 5 处未覆盖（导航/统计/国际化卡/两段隐私声明）──
  D['远程控制'] = 'Remote Control';
  D['条转发通道族（含幻念推送）'] = 'forwarding channel families (incl. Fnthink Push)';
  D['全应用中英双语支持（中英各 1643 词条，键集由 CI 强制对齐），设置页一键切换语言；桌面图标随界面语言提供 17 款 × 中/英两套 alias 入口。'] = 'Chinese and English throughout (1643 entries per language, key sets aligned by CI), one-tap switching in Settings; 17 launcher icons with Chinese and English alias entries that follow the UI language.';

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
  var lang = localStorage.getItem('lang');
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
    localStorage.setItem('lang', l);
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
        ? '通知推送助手 —— Android 通知监听、转发与设备协同工具。三条线：① 通知转发（12 类 Webhook 通道 / 企业微信·飞书自建应用通道 / SMTP 邮件，含应用筛选与权限引导、关键词过滤、可视化规则约束、规则测试器、桌面小部件一键启停、电量与温度提醒）；② 幻念推送（两台设备无账号直投，逐条签名可验，服务端只存投递元数据不存正文，支持接入端点、自部署与旁路唤醒通知门铃）；③ 远程控制（L1 只读基础状态查询、L2 应用动作与 L3 系统设置三档，逐项授权、执行前有可撤销的延时窗口、两段回执，回传结果可读化展示）。开源、免费。崩溃上报默认关闭，经用户同意后才启用。'
        : 'NoticeTransmit — Android notification listening, forwarding and device collaboration. Three tracks: (1) forwarding via 12 Webhook channel types, WeCom / Feishu self-built app channels and SMTP email, with app filtering and permission guidance, keyword filtering, visual rule constraints, a rule tester, a one-tap home-screen widget and battery / temperature alerts; (2) Fnthink Push — direct signed device-to-device delivery with no account, the server storing delivery metadata only, with endpoints, self-hosting and Bypass Wake (notification doorbell); (3) Remote Control — L1 read-only basic status queries, L2 app actions and L3 system settings, granted per item, with a cancellable delay window before execution, two-stage receipts and readable result rendering. Open source, free. Crash reporting is off by default and only enabled with your consent.';
    }
  }

  function toggleLang() {
    applyLang(lang === 'zh' ? 'en' : 'zh');
  }

  window._i18n = { applyLang: applyLang, toggleLang: toggleLang };
  document.addEventListener('DOMContentLoaded', function() { applyLang(lang); });
  D['幻念推送：让通知跨设备、跨服务抵达'] = 'Fnthink Push: Notifications Across Devices and Services';
  D['除了把通知发到聊天软件和邮箱，'] = 'Besides chat apps and email, Fnthink Push can deliver them to ';
  D['另一台手机'] = 'another phone';
  D['，或者由 NAS、脚本、第三方平台经接入端点推进来。'] = ', or let a NAS, a script, or a third-party platform push them in through an endpoint.';
  D['设备互推'] = 'Device to device';
  D['两台设备配对后逐条签名投递'] = 'Signed delivery once two devices are paired';
  D['接入端点'] = 'Endpoints';
  D['一把长期口令，脚本与平台推给你'] = 'One long-lived token; scripts and platforms push to you';
  D['官方实例 / 自部署'] = 'Official instance / self-hosted';
  D['同一套协议，差别在谁运营那台机器'] = 'The same protocol; the difference is who operates that machine';
  D['正文不落明文'] = 'No plaintext bodies';
  D['设备上加密后才发出，送达或到期即删'] = 'Encrypted on your device before sending, deleted on delivery or expiry';
  D['三种接入方式'] = 'Three ways in';
  D['① curl —— 脚本 / 任意终端'] = '1. curl — scripts / any terminal';
  D['② Home Assistant 的 rest 通知'] = '2. Home Assistant rest notification';
  D['③ 群晖 / 路由器计划任务'] = '3. Synology / router scheduled task';
  D['三个入口是同一个：'] = 'All three are the same call:';
  D[' 与 '] = ' and ';
  // ── 远程控制整节：键**逐字等于**文本节点原文（含前导/行尾空格），照 outputs/_remote_nodes.txt 生成 ──
  D['远程控制：让另一台设备替你做那件事'] = 'Remote Control: Let Another Device Handle It';
  D['与幻念推送同一条链路，接收端把'] = 'Over the same link as Fnthink Push, the receiver splits';
  D['应用动作'] = 'app actions';
  D['与'] = 'and';
  D['系统设置'] = 'system settings';
  D['分成两档、逐条授权。 每一条执行前都有一次看得见的撤销机会，执行完回执告诉你做到哪一步。'] = 'into two tiers, granted item by item. Every instruction gets a visible chance to be revoked before it runs, and a receipt tells you how far it got.';
  D['L2 应用动作'] = 'L2 App Actions';
  D['启停监听 · 开关通道 · 回传数据 · 打开入口'] = 'Start / stop listening · toggle a channel · send data back · open an entry';
  D['L3 系统设置'] = 'L3 System Settings';
  D['默认全关，逐条单独开'] = 'Off by default, enabled one at a time';
  D['可撤销的延时窗口'] = 'Cancellable Delay Window';
  D['状态栏与横幅两处都能取消'] = 'Cancellable from the status bar or the banner';
  D['两段回执'] = 'Two-stage Receipts';
  D['开始 / 结束各一条，带结果'] = 'Started / finished, one each, with the result';
  D['四道闸，缺一不可'] = 'Four Gates, All Required';
  D['凭据'] = 'Credentials';
  D['L2 可带可不带；'] = 'L2 may carry either or neither; ';
  D['L3 必须带'] = 'L3 must carry';
  D['其中之一 —— 一把接收端生成、只存哈希的高级密钥，或一份 6 位 / 30 秒的 TOTP（TOTP 由接收端生成、'] = 'one of them — an advanced key generated by the receiver and stored only as a hash, or a 6-digit / 30-second TOTP (generated by the receiver,';
  D['不经服务器'] = 'never passing through the server';
  D['，当面扫码交给发送端）。缺失或错误一律拒收。'] = ', handed over in person by QR code). Missing or wrong is rejected.';
  D['延时窗口'] = 'Delay Window';
  D['执行前默认 10 秒（0–60 可调），窗口内可经状态栏通知与界面顶端横幅取消，超时默认执行。你在不在设备前'] = 'Ten seconds before execution by default (0–60 configurable); cancellable from the status-bar notification or the in-app banner, executing on timeout. Whether you are at the device';
  D['不影响计时'] = 'does not affect the timing';
  D[' —— 这是给你的一次可见撤销机会，不是再弹一次确认框；它'] = ' — this is a visible chance to revoke, not a second confirmation dialog, and it';
  D['不许被绕过'] = 'cannot be bypassed';
  D['封闭词表'] = 'Closed Vocabulary';
  D['L2 的每个应用动作与 L3 的每项设置都在契约里逐条列全，'] = 'Every L2 action and L3 setting is enumerated in the contract,';
  D['不在表内的一律拒收'] = 'and anything outside is rejected';
  D['，不做「认不出就先跳过」—— 那等于让对端拿编出来的名字试探这台设备的边界。第三方平台接入端点最高只到 L1。'] = ' — never “skip what we do not recognize”, which would let a peer probe this device’s boundaries with invented names. Third-party platform endpoints cap at L1.';
  D['熔断与留痕'] = 'Circuit Breaker & Audit';
  D['每分钟失败 5 次自动降级到 L1；每次执行都写留痕。服务端只保存元数据，指令正文与凭据都不进审计。'] = 'Five failures per minute downgrade to L1; every execution is recorded. The server stores metadata only; neither instruction bodies nor credentials enter the audit log.';
  D['每分钟失败 5 次自动降级到 L1；每次执行都写留痕。服务端只保存元数据，'] = 'Five failures per minute downgrade to L1; every execution is recorded. The server stores metadata only,';
  D['指令正文与凭据都不进审计'] = 'neither instruction bodies nor credentials enter the audit log';
  D['两件事要分清：'] = 'Two different keys:';
  D['设备身份私钥'] = 'the device identity private key';
  D['证明「我是这台设备」，'] = 'proves “I am this device”, while';
  D['远程执行的高级密钥 / TOTP'] = 'the remote-control advanced key / TOTP';
  D['授权「这条远程指令」—— 不是同一把。 另外 L3 的每项设置分两种落法：'] = 'authorizes “this remote instruction”. They are not the same key. Each L3 setting also lands in one of two ways:';
  D[' 是跳系统设置页请你自己点（不可逆动作必须由你完成）， '] = ' jumps to the system settings page for you to tap it yourself (irreversible actions must be done by you), while ';
  D[' 是翻这台设备自己的一项开关。'] = ' flips one of this device’s own switches.';
  D['没有「静默改系统设置」这一档'] = 'There is no “silently change system settings” mode';

  D['幻念推送'] = 'Fnthink Push';
  D['除了把通知发到聊天软件和邮箱，幻念推送还能把它们送到'] = 'Besides chat apps and email, Fnthink Push can deliver them to another phone';
  // ── 通道口径补幻念推送 ＋ 精简两处（本次改动后的节点原文，逐字照抄，值里不许有裸单引号）──
  D['通知推送助手是一款 Android 通知监听与推送工具。把手机上的任意通知，通过 Webhook（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord）、自建应用通道（企业微信 / 飞书）、幻念推送（另一台手机，或由第三方经接入端点推给这台设备）或 SMTP 邮件实时转发——支持应用筛选、关键词过滤、可视化规则约束（通知优先级分级、定时/延迟推送）、桌面小部件一键启停与电量/温度提醒。'] = 'NoticeTransmit is an Android notification listener and forwarding tool. Forward any notification from your phone in real time via Webhooks (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord), self-built app channels (WeCom / Feishu), Fnthink Push (another phone, or third parties pushing to this device through an ingress endpoint) or SMTP email — with app filtering, keyword filtering, visual rule constraints (notification priority tiers, scheduled / delayed push), one-tap pause and resume from a home-screen widget, and battery / temperature alerts.';
  D['幻念推送通道'] = 'Fnthink Push Channel';
  D['一键将 Webhook / 自建应用 / 邮件 / 幻念推送四类的通道与接收设置、通知规则、短信设置、应用筛选、黑白名单关键词、电量 / 温度 / 设备状态规则、设备名、主题与语言等 14 类配置加密导出为 .nbackup 文件（AES-256-GCM + PBKDF2 210k 迭代口令派生），换机重装输入口令即可还原，覆盖或仅补空缺由你决定；备份格式 v2 向后兼容 v1，通知历史不在备份范围内。幻念推送的身份私钥、配对名单与各类口令不进备份，换机后需重建端点、重新配对。'] = 'Export 14 categories of configuration encrypted into a .nbackup file — channel and receive settings for Webhook / self-built app / email / Fnthink Push, notification rules, SMS settings, app filtering, whitelist and blacklist keywords, battery / temperature / device-state rules, device name, theme and language (AES-256-GCM with PBKDF2 key derivation, 210k iterations). Restore with your passphrase after switching or reinstalling — overwrite or fill gaps, your call. Backup format v2 stays backward compatible with v1; push history is not part of the backup. The Fnthink Push identity key, the trusted-device list and every kind of token are deliberately left out, so after a device change you re-create the endpoint and pair again.';
  D['一条通知从产生到送达，只需五步。'] = 'Five steps from a notification arriving to it being delivered.';
  D['按格式封装，并行推送至 Webhook / 自建应用 / 邮件 / 幻念推送通道'] = 'Packaged per format, then pushed in parallel to Webhook / self-built app / email / Fnthink Push channels';
  D['默认情况下，通知与短信内容只在你的设备本地处理，推送只经你自己配置的通道发出——Webhook、自建应用、SMTP 邮件，以及幻念推送；已安装应用列表也只用于本机的应用筛选与规则匹配。'] = 'By default, notification and SMS content is processed only on your own device, and pushes leave only through channels you configured yourself — Webhook, self-built apps, SMTP email, and Fnthink Push; the list of installed apps is used only for local app filtering and rule matching.';
  D['① 不使用「幻念推送」——全部逻辑在本机完成，通知内容不经过任何服务器。'] = '(1) Fnthink Push not used — all logic runs on the device and no notification content passes through any server.';
  D['② 只用本软件转发通知——同样不经过服务器，我们不收集通知内容。'] = '(2) forwarding only through this app itself — still no server in between, and we collect no notification content.';
  D['③ 使用「幻念推送」（设备互推，或第三方经接入端点推给手机）——需经服务器中转才能送达，且要先由你在应用内一次性显式同意；未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除，配对口令与身份私钥不上传，审计只保存元数据（不含正文）。'] = '(3) Fnthink Push used (device-to-device, or a third party pushing to your phone through an ingress endpoint) — messages have to be relayed by the server to arrive, and only after you give a one-time explicit consent inside the app; while undelivered the body is held encrypted server-side for at most 7 days and deleted on delivery or on expiry, pairing codes and the identity key are never uploaded, and the audit log keeps metadata only (no body).';
  D['④ 官方实例与自行部署——官方实例（push.fnthink.top／中国大陆 push.fnthink.com）由本项目方运营；自行部署由你自己运行与掌控，本项目方既不运营也不接触，也因此没有官方侧的限流与风控兜底，保护强度取决于你自己的运维。两种形态共用同一套协议：正文在你的设备上加密后才发出，服务器不落明文正文，差别只在谁在运营那台机器，不在谁能看到正文。'] = '(4) Official instance vs self-hosting — the official instances (push.fnthink.top, or push.fnthink.com for mainland China) are operated by this project; a self-hosted instance is run and controlled by you, this project neither operates nor touches it, and for the same reason there is no official rate-limiting or abuse-control backstop, so how well you are protected depends on your own deployment and operations. Both forms share one protocol: bodies are encrypted on your device before they are sent and the server never stores plaintext bodies — the difference is who runs that machine, not who can read the content.';
  D['崩溃统计（腾讯 Bugly）默认关闭，仅在你主动开启后采集崩溃堆栈与设备型号，可随时关闭。'] = 'Crash reporting (Tencent Bugly) is off by default; it collects crash stacks and device models only after you turn it on, and it can be turned off at any time.';
  D['在应用里「推送引擎 → 幻念推送 → 接入端点」建一个端点，拿到它的地址与口令。口令只能往这台设备推 —— 拿到口令也发不到别的设备去。下面三段的占位符换成你自己的。'] = 'Create an endpoint in the app under Push Engine, Fnthink Push, Ingress Endpoints, then note its address and token. That token can only push to this device — holding it does not let anyone reach another device. Replace the placeholders in the three snippets below with your own values.';
  D[' 就够，'] = ' are enough; ';
  D[' 按需加。口令在 URL 的最后一段，可能被反代写进 access log —— 服务端启动时会核对脱敏前缀盖得住这条收单路径，但那段配置仍要你在自己的反代里做，没配之前口令确实会落盘。'] = ' as needed. The token is the last path segment of the URL, so a reverse proxy may write it into its access log — the service checks at startup that the redaction prefix covers this ingress path, but that part is still yours to configure in your own reverse proxy, and until you do, the token is being written to disk.';
  D['不会——除非你启用「幻念推送」并显式同意。默认的监听、过滤与转发全在本机完成，Webhook / 自建应用 / SMTP 邮件三条通道都是你的设备直连对方，我们不存储经这些通道推送的内容。只有幻念推送需要中转：未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除，配对口令与身份私钥不上传，审计只保存元数据（不含正文）；服务可用官方实例也可自行部署，两种形态都不落明文正文。逐条边界写在上面「把安全，做进每一层」那一节。'] = 'No — unless you enable Fnthink Push and consent explicitly. Listening, filtering and forwarding all happen on the device by default, and the Webhook / self-built app / SMTP email channels connect from your phone straight to the other side, so we store nothing pushed through them. Only Fnthink Push needs a relay: while undelivered the body is held encrypted server-side for at most 7 days and deleted on delivery or on expiry, pairing codes and the identity key are never uploaded, and the audit log keeps metadata only (no body); you can use the official instance or host your own, and neither stores plaintext bodies. Every boundary is laid out in the Security section above.';
  D['Webhook 通道内置适配 11 类平台消息格式（企业微信群机器人、钉钉、飞书、Telegram、Bark、Server酱、PushPlus、ntfy（官方/自建）、Gotify（自建）、Slack、Discord），加上通用自定义 Webhook 共 12 种通道类型；另有独立的企业微信自建应用 / 飞书自建应用通道（凭据换 token → 消息端点的两阶段 API，可配置私有化部署地址）；同时支持 SMTP 邮件推送（SSL/STARTTLS）。此外还有一条自有通道「幻念推送」：把通知送到另一台装了本应用的手机，或由第三方经接入端点推给你（见上方「幻念推送」那一节）。自定义 Webhook 可对接兼容的第三方平台或你自己的服务端。'] = 'Webhook channels ship with 11 built-in platform message formats (WeCom group robot, DingTalk, Feishu, Telegram, Bark, ServerChan, PushPlus, ntfy (official / self-hosted), Gotify (self-hosted), Slack, Discord), plus a generic custom Webhook, for 12 channel types in total; there are separate WeCom self-built app and Feishu self-built app channels (a two-phase API — credentials to token, then the message endpoint — with a configurable private deployment URL); SMTP email is supported as well (SSL / STARTTLS). There is also a fourth, first-party channel: Fnthink Push, which delivers notifications to another phone running this app, or lets a third party push to you through an ingress endpoint (see the Fnthink Push section above). A custom Webhook can target any compatible third-party platform or your own server.';
  // ── 通道口径补幻念推送 ＋ 精简两处（本次改动后的节点原文，逐字照抄，值里不许有裸单引号）──
  D['与 Webhook、自建应用、邮件并列的第四类通道「幻念推送」：把通知送到另一台装了本应用的手机（两台设备配对、逐条签名投递），或由 NAS、脚本、第三方平台经接入端点（一把长期口令）推给这台设备。正文在你的设备上加密后才发出；收取节奏由长轮询 / 实时门铃自动决定，无需手动设置间隔；可用官方实例，也可自行部署。'] = 'The fourth channel family, alongside Webhook, self-built apps and email — Fnthink Push: deliver notifications to another phone running this app (two devices paired, every message signed), or let a NAS, a script or a third-party platform push to this device through an ingress endpoint with one long-lived token. Bodies are encrypted on your device before they leave it; the receiving cadence is decided automatically by long polling / the real-time doorbell, with no manual interval to set; use the official instance or host your own.';
  D['Android 通知监听与推送工具。开源、免费、本地处理，支持 Webhook / 自建应用 / SMTP 邮件 / 幻念推送多通道。让每条通知抵达每个平台。由 幻念团队 fnthinklevi 打造。'] = 'An Android notification listener and forwarder — open source, free, processed on your device, with four channel families: Webhook / self-built apps / SMTP email / Fnthink Push. Let every notification reach every platform. Built by the Fnthink team, fnthinklevi.';
  D['需要读本机数据的动作（如「按关键词搜通话记录」「读最近一次定位」「拍一张」「搜通讯录」「按关键词搜本机短信」）另有本机开关，默认关、单独开：打开时才向系统要那一条权限，关掉立即生效；其中「按关键词搜本机短信」还能再开一枚同样默认关的开关，把这台已经监听的短信留存一起搜进去（那一格本来就存在本机数据库里，不需要额外系统权限）；读到的内容只当一条普通消息回传（有回执、进收件箱），不是把设备的读取权交出去。其中「拍一张」的照片会随回传消息把图像一起带回发起的那台（经你选定的服务器中转）。'] = 'Actions that read this device’s data (e.g. “search the call log by keyword” or “read the last known location” or “take a photo” or “search the contacts” or “search this device’s SMS by keyword”) have an extra on-device switch, off by default and enabled one at a time: only when you turn it on does the app ask the system for that permission, and turning it off takes effect immediately. For the SMS search a second switch — also off by default — additionally searches the SMS this device already retained in its own database, and that store needs no extra system permission. What comes back is an ordinary message (with receipts, landing in the inbox) — not read access to the device. For “take a photo”, the image travels back with the reply message (relayed through the server you choose).';
  // ── L1/L2/L3 远程控制、旁路唤醒与最新隐私口径同步（2026-12-19）──
  D['通知推送助手是一款 Android 通知监听、转发与设备协同工具。把手机上的任意通知，通过 Webhook（企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord）、自建应用通道（企业微信 / 飞书）、幻念推送（另一台手机，或由第三方经接入端点推给这台设备）或 SMTP 邮件实时转发——支持应用筛选、关键词过滤、可视化规则约束（通知优先级分级、定时/延迟推送）、桌面小部件一键启停与电量/温度提醒；还能在已配对设备间做 L1/L2/L3 远程控制，并用旁路唤醒（通知门铃）在锁屏时即时叫醒接收。'] = 'NoticeTransmit is an Android notification listener, forwarder and device-collaboration tool. Send any notification on your phone in real time through Webhook (WeCom / DingTalk / Feishu / Telegram / Bark / ServerChan / PushPlus / ntfy / Gotify / Slack / Discord), self-built app channels (WeCom / Feishu), Fnthink Push (another phone, or a third party pushing to this device through an ingress endpoint) or SMTP email — with app filtering, keyword filtering, visual rule constraints (priority levels, scheduled / delayed pushes), a one-tap home-screen widget and battery / temperature alerts; it also offers L1/L2/L3 remote control between paired devices and Bypass Wake (notification doorbell) to wake the receiver instantly on the lock screen.';
  D['与 Webhook、自建应用、邮件并列的第四类通道「幻念推送」：把通知送到另一台装了本应用的手机（两台设备配对、逐条签名投递），或由 NAS、脚本、第三方平台经接入端点（一把长期口令）推给这台设备。正文在你的设备上加密后才发出；收取节奏由长轮询 / 实时门铃自动决定，无需手动设置间隔；可用官方实例，也可自行部署。配对支持手动输入地址码 / 口令或扫码（二维码使用加密封套，不直接暴露协议与配对码明文），也可重置本机身份。'] = 'The fourth channel family alongside Webhook, self-built apps and email — Fnthink Push: deliver notifications to another phone running this app (two devices paired, every message signed), or let a NAS, a script or a third-party platform push to this device through an ingress endpoint with one long-lived token. Bodies are encrypted on your device before they leave it; the receiving cadence is decided automatically by long polling / the real-time doorbell, with no manual interval to set; use the official instance or host your own. Pairing supports entering an address code / passcode manually or scanning a QR code (the QR uses an encrypted envelope and does not expose the protocol or pairing code as plaintext), and the local identity can be reset.';
  D['旁路唤醒（通知门铃）'] = 'Bypass Wake (Notification Doorbell)';
  D['默认关闭的本地唤醒通道，独立设置页位于「幻念推送 → 接收」页「锁屏持续接收」按钮下方：选择一个能稳定弹通知的门铃应用并填写关键词，只在本机比对来源应用与标题 / 正文；命中后静默消除该通知并唤醒幻念去服务器取真消息，不转发该通知、不写入消息历史、不保存正文。设置页内置可选应用类型说明与举例（即时通讯 / 群机器人、邮箱、Bark / ntfy 等），并提示避免私人聊天、短信 / 电话与聚合通知应用。'] = 'An off-by-default local wake channel, with its own settings page below the “Keep receiving while locked” button on the Fnthink → Receive page: pick a doorbell app that reliably posts notifications and enter a keyword; matching happens only on-device against the source app and title / body. On a hit the notification is silently dismissed and Fnthink is woken to fetch the real message — the notification itself is not forwarded, not written to message history and its body is not stored. The page includes notes and examples of suitable app types (messaging apps / group bots, email, Bark / ntfy) and warns against private chats, SMS / phone and grouped-summary notifications.';
  D['自定义选择需要推送的应用，支持「仅转发选中应用 / 屏蔽选中应用」双模式、一键全选 / 反选、搜索、显示系统应用与刷新；缺少「读取已安装应用列表」权限时给出独立引导并跳转系统设置，权限只在本机使用、不上传。'] = 'Customize which apps to forward, with “only selected apps / block selected apps” modes, select all / invert, search, show system apps and refresh; when the “read installed apps” permission is missing, a dedicated guide jumps to system settings. The permission is used only on-device and never uploaded.';
  D['全应用中英双语支持（中英各 2115 词条，键集由 CI 强制对齐），设置页一键切换语言；桌面图标随界面语言提供 17 款 × 中/英两套 alias 入口。'] = 'Full-app Chinese/English bilingual support (2,115 strings each, both key sets enforced equal by CI), one-tap language switch in settings; launcher icons come in 17 variants × Chinese / English alias entries.';
  D['远程控制授权边界'] = 'Remote Control Authorization Boundaries';
  D['L1 只读基础状态查询配对即有；L2 应用动作与 L3 系统设置默认关闭、逐项授权，L3 每次执行前有不可绕过的可撤销窗口并要求高级密钥或 TOTP；最近通知原文、短信、通话记录、通讯录、立刻定位、拍照等远程读取默认关闭，逐项授权后才执行（其中通话记录、通讯录、立刻定位、拍照还需在「可被远程读取的内容」单独开启并授予系统权限），回传内容与回执保存在双方消息历史。'] = 'L1 read-only basic status queries are granted by pairing; L2 app actions and L3 system settings are off by default and granted item by item, with every L3 execution passing a non-bypassable cancellable window and requiring the advanced key or TOTP; remote reads such as recent notification text, SMS, call log, contacts, immediate location and camera snap are off by default and run only after per-item grants (call log, contacts, immediate location and camera snap also need their own switches under “content readable by a paired device” plus system permissions) — returned content and receipts are stored in both sides’ message history.';
  D['默认情况下，通知与短信内容只在你的设备本地处理，推送只经你自己配置的通道发出——Webhook、自建应用、SMTP 邮件，以及幻念推送；已安装应用列表也只用于本机的应用筛选、规则匹配、远程触发应用清单与旁路唤醒门铃应用选择，不上传。'] = 'By default, notification and SMS content are processed only on your device, and pushes leave only through channels you configure — Webhook, self-built apps, SMTP email and Fnthink Push; the installed app list is used only on-device for app filtering, rule matching, the remote-trigger app list and choosing the bypass-wake doorbell app, never uploaded.';
  D['③ 使用「幻念推送」（设备互推，或第三方经接入端点推给手机）或已配对设备的远程控制——消息、回传内容与回执需经你选定的服务器中转才能送达，且使用幻念推送前要先由你在应用内一次性显式同意；未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除，配对口令与身份私钥不上传，审计只保存元数据（不含正文）。'] = '③ Using Fnthink Push (device-to-device, or a third party pushing to the phone through an ingress endpoint) or remote control between paired devices — messages, returned content and receipts must be relayed through the server you choose, and Fnthink Push requires your one-time explicit consent in the app first; while undelivered, bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry; pairing passcodes and the identity private key are never uploaded, and the audit log keeps metadata only (no body).';
  D['⑤ 旁路唤醒与远程控制——旁路唤醒（默认关闭）只在本机比对通知来源应用与关键词，命中后静默消除该通知并唤醒幻念取件，不转发该通知、不写入消息历史、不保存正文；已配对设备的远程控制中，L1 六项只读基础状态查询（电量、电池温度、信号、网络、设备信息、存储与内存）配对即有但不接收参数，L2 应用动作与 L3 系统设置默认关闭、逐项授权，L3 每次执行前有不可绕过的可撤销窗口且必须携带高级密钥或 TOTP；最近通知原文、短信、通话记录、通讯录、立刻定位（经纬度、高度、精度与地址）与拍照等远程读取项默认关闭，逐项授权后才执行（其中通话记录、通讯录、立刻定位、拍照还需本机独立开关与系统权限），读取结果与回执经你选定的服务器中转并存入双方消息历史。'] = '⑤ Bypass Wake and Remote Control — Bypass Wake (off by default) matches the notification’s source app and keyword only on-device; on a hit it silently dismisses the notification and wakes Fnthink to fetch, without forwarding that notification, writing message history or storing its body. For remote control between paired devices, the six L1 read-only basic status queries (battery, battery temperature, signal, network, device info, storage and memory) are granted by pairing and take no arguments; L2 app actions and L3 system settings are off by default and granted item by item, and every L3 execution passes a non-bypassable cancellable window and must carry the advanced key or TOTP; remote reads such as recent notification text, SMS, call log, contacts, immediate location (latitude, longitude, altitude, accuracy and address) and camera snap are off by default and run only after per-item grants (call log, contacts, immediate location and camera snap also need their own local switches and system permissions) — results and receipts are relayed through the server you choose and stored in both sides’ message history.';
  D['手动口令或扫码配对，逐条签名投递'] = 'Pair manually with passcode or QR scan; every message is signed';
  D['与幻念推送同一条链路，按 L1（只读基础状态查询，配对即有）、L2（应用动作，逐项授权）、L3（系统设置，默认全关、逐项授权）三档管理。L2/L3 每次执行前都有一次看得见的撤销机会，执行完回执告诉你做到哪一步；回传结果在发送端分项可读展示。'] = 'Riding the same Fnthink Push link, managed in three levels: L1 read-only basic status queries (granted by pairing), L2 app actions (granted item by item) and L3 system settings (off by default, granted item by item). Every L2/L3 execution gets a visible chance to revoke before it runs and a receipt tells you how far it got afterwards; results are shown as readable fields on the sender side.';
  D['L1 只读基础状态'] = 'L1 Read-Only Basic Status';
  D['电量 · 温度 · 信号 · 网络 · 设备信息 · 存储与内存（配对即有）'] = 'Battery · temperature · signal · network · device info · storage & memory (granted by pairing)';
  D['L2 应用动作'] = 'L2 App Actions';
  D['响铃 · 启停通道 · 回传通知 / 短信 / 通话 / 通讯录 · 立刻定位 · 拍照 · 打开入口'] = 'Ring · toggle channels · return notifications / SMS / calls / contacts · locate now · snap a photo · open entry';
  D['L3 系统设置'] = 'L3 System Settings';
  D['权限跳转 · 监听 / 收件开关 · 回复通知（默认全关）'] = 'Permission jumps · listener / inbox switches · reply to notification (off by default)';
  D['两段回执 · 可撤销窗口'] = 'Two-Stage Receipts · Cancellable Window';
  D['开始 / 结束各一条；状态栏与横幅都能取消'] = 'One at start and one at finish; cancel from status bar or banner';
  D['三档各能做什么'] = 'What Each Level Can Do';
  D['L1 仅支持电量、电池温度、信号、网络、设备信息、存储与内存六项只读查询，不接收参数、无需凭据；L2 对用户开放 10 项应用动作：开关通道、推设备状态、回传最近通知原文、响铃提醒、按关键词搜短信、打开入口、按关键词搜通话记录、立刻定位、拍一张、按关键词搜通讯录；L3 对用户开放 7 项系统设置：通知监听授权、精确闹钟、电池优化豁免、厂商自启动、通知转发监听开关、幻念收件开关、回复通知。旧动作 listener:start / listener:stop 与 L3 监听开关重叠，已隐藏仅作兼容。所有档位共用封闭词表，不在表内一律拒收。'] = 'L1 supports only six read-only queries — battery, battery temperature, signal, network, device info, storage and memory — with no arguments and no credentials. L2 exposes 10 app actions: toggle a channel, push device state, return recent notification text, ring an alert, search SMS by keyword, open an entry, search the call log by keyword, locate immediately, snap a photo, search contacts by keyword. L3 exposes 7 system settings: notification-listener access, exact alarms, battery optimization exemption, OEM auto-start, notification-forwarding listener switch, Fnthink inbox switch and reply to notification. The legacy listener:start / listener:stop actions overlap the L3 listener switch and are hidden for compatibility only. Every level shares one closed vocabulary — anything outside it is rejected.';
  D['L1 只读状态查询配对即有、无需凭据；L2 可带可不带；L3 必须携带其一 —— 一把接收端生成、只存哈希的高级密钥，或一份 6 位 / 30 秒的 TOTP（TOTP 由接收端生成、不经服务器，当面扫码交给发送端）。缺失或错误一律拒收。'] = 'L1 read-only status queries are granted by pairing and need no credentials; L2 credentials are optional; L3 must carry one of them — an advanced key generated by the receiver and stored only as a hash, or a 6-digit / 30-second TOTP (generated on the receiver, never passing through the server, handed over in person via QR scan). Missing or wrong credentials are rejected.';
  D['执行前默认 10 秒（0–60 可调），窗口内可经状态栏通知与界面顶端横幅取消，超时默认执行。你在不在设备前不影响计时 —— 这是给你的一次可见撤销机会，不是再弹一次确认框；它不许被绕过，L3 每次执行同样必须经过这道窗口。'] = 'Execution waits 10 seconds by default (0–60 configurable), cancellable from the status-bar notification or the in-app top banner during the window, and proceeds on timeout. Whether you are at the device does not affect timing — this is a visible chance to revoke, not another confirmation dialog; it cannot be bypassed, and every L3 execution must also pass through this window.';
  D['L1 的 6 项只读查询、L2 的 10 项应用动作与 L3 的 7 项设置都在契约里逐条列全，不在表内的一律拒收，不做「认不出就先跳过」—— 那等于让对端拿编出来的名字试探这台设备的边界。第三方平台接入端点最高只到 L1。'] = 'The 6 L1 read-only queries, 10 L2 app actions and 7 L3 settings are all enumerated in the contract; anything outside the table is rejected rather than “skipped when unrecognized” — skipping would let a peer probe this device’s boundary with made-up names. Third-party ingress endpoints cap at L1.';
  D['两件事要分清：设备身份私钥证明「我是这台设备」，远程执行的高级密钥 / TOTP 授权「这条远程指令」—— 不是同一把。另外 L3 的每项设置分三种落法：grant 是跳系统设置页请你自己点（不可逆动作必须由你完成），toggle 是翻这台设备自己的一项开关，execute 是回复一条通知（由通知监听服务把回复文字填入对应通知的快捷回复框，需携带该通知的 sbnKey 与回复文字）。没有「静默改系统设置」这一档。'] = 'Two different keys: the device identity private key proves “I am this device”, while the remote-control advanced key / TOTP authorizes “this remote instruction” — not the same key. L3 settings land in one of three ways: grant jumps to a system settings page for you to tap (irreversible actions must be done by you), toggle flips one of this device’s own switches, and execute replies to a notification (the notification listener fills the reply text into that notification’s quick-reply box, needing the notification’s sbnKey and the reply text). There is no “silently change system settings” mode.';
  D['需要读本机数据的动作（按关键词搜通话记录、按关键词搜本机短信、按关键词搜通讯录、收到指令立刻定位并回传经纬度 / 高度 / 精度与地址、拍一张、回传最近的通知原文）都要先在 L2 里逐项授权（默认关闭）；其中通话记录、通讯录、立刻定位、拍照还在「可被远程读取的内容」页各有独立本机开关（默认关），打开时才向系统申请对应权限，关掉立即生效；拍照需应用处于前台可见。短信搜索要求本机已开启短信监听（直查系统短信库需短信权限），另有默认关闭的「已监听的短信留存」开关可一并搜索已留存的短信（无需额外系统权限）。读到的内容只当一条普通消息回传（有回执、进收件箱），不是把设备的读取权交出去；发送端收到回传后分项可读展示（其中「拍一张」的图像随回传消息带回，超过 32 KiB 时只回文字事实并标注照片未随本条回传）。'] = 'Actions that read local data (searching the call log by keyword, searching this device’s SMS by keyword, searching contacts by keyword, locating immediately on a command and returning latitude / longitude / altitude / accuracy and address, taking a photo, returning recent notification text) must first be granted item by item as L2 actions (off by default); among them, call log, contacts, immediate location and camera snap also have independent local switches under “content readable by a paired device” (off by default), and only when one is turned on does the app request the matching system permission — turning it off takes effect immediately; camera snap requires the app to be visible in the foreground. SMS search requires SMS monitoring to be on (direct queries against the system SMS store need the SMS permission), and a separate SMS-retention switch (off by default) additionally searches SMS already retained on this device with no extra system permission. What comes back is an ordinary message (with receipts, landing in the inbox) — not read access to the device. On the sender side, results are shown as readable fields (for “snap a photo”, the image travels back with the reply message; over 32 KiB, only the factual text is returned with a photo-omitted note).';
  D['不会——默认不收集：通知与短信内容在设备本地监听、处理与推送，旁路唤醒只在本机比对来源应用与关键词，命中后静默消除通知、不转发、不写消息历史也不保存正文；已安装应用列表也只在本机用于应用筛选、规则匹配、远程触发应用清单与旁路唤醒应用选择。Webhook / 自建应用 / SMTP 邮件三条通道由你的设备直连目标，开发者不存储经这些通道推送的内容。只有启用「幻念推送」或使用已配对设备的远程控制时，消息、回传内容与回执才经你选定的服务器中转：未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除，配对口令与身份私钥不上传，审计只保存元数据（不含正文）；L1 六项只读状态查询配对即有，L2/L3 与短信、通话记录、通讯录、最近通知原文、定位、拍照等远程读取默认关闭、逐项授权，L3 每次执行前需经过不可跳过的可撤销窗口并携带凭据。逐条边界写在上面「把安全，做进每一层」那一节。'] = 'No — and nothing is collected by default: notification and SMS content are monitored, processed and pushed on-device; Bypass Wake only matches the source app and keyword locally, then silently dismisses the notification without forwarding it, writing message history or storing its body; the installed app list is also used only on-device for app filtering, rule matching, the remote-trigger app list and bypass-wake app selection. Webhook / self-built app / SMTP email channels connect from your device straight to the target, and the developer stores nothing pushed through them. Only when Fnthink Push is enabled or paired devices use remote control are messages, returned content and receipts relayed through the server you choose: while undelivered, bodies are held encrypted server-side for at most 7 days and deleted on delivery or expiry; pairing passcodes and the identity private key are never uploaded, and the audit log keeps metadata only (no body). L1 six read-only status queries are granted by pairing; L2/L3 and remote reads of SMS, call log, contacts, recent notification text, location and camera are off by default and granted item by item, and every L3 execution passes a non-bypassable cancellable window and requires credentials. Every boundary is laid out in the Security section above.';
  D['远程控制分哪几档？'] = 'What are the remote control levels?';
  D['L1 是消息与只读基础状态查询（电量、电池温度、信号、网络、设备信息、存储与内存），配对即有、无需凭据、不接收参数；L2 是应用动作，默认关闭、逐项勾选，凭据可带可不带；L3 是系统设置，默认全关、逐项开启、每次执行前都要经过可撤销窗口且必须携带高级密钥或 TOTP。L2/L3 动作与 L3 设置都在契约封闭词表内，不在表内一律拒收；读取本机数据的动作也要先在 L2 逐项授权，其中通话记录 / 通讯录 / 定位 / 拍照另有默认关闭的本机开关和系统权限，短信搜索还需开启短信监听。'] = 'L1 covers messages and read-only basic status queries (battery, battery temperature, signal, network, device info, storage and memory), granted by pairing with no credentials and no arguments; L2 covers app actions, off by default and granted item by item, with optional credentials; L3 covers system settings, off by default and granted item by item, with every execution passing a cancellable window and carrying the advanced key or TOTP. L2/L3 actions and all L3 settings live in the closed contract vocabulary — anything outside is rejected; actions that read local data must also be granted item by item as L2 actions, with call log / contacts / location / camera additionally needing their own off-by-default local switches and system permissions, and SMS search requiring SMS monitoring to be on.';
})();


