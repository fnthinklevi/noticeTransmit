<div align="center">

<img src="assets/app_icon.png" width="128" alt="通知推送助手">

# 通知推送助手

**[English](README-en.md) / 中文**

为 Android 设备提供**隐私优先**的通知转发与设备协同工具。三条主线：

- **通知转发** —— 监听通知栏，经 12 类 Webhook 通道 / 企业微信·飞书自建应用 / SMTP 邮件实时送达
- **幻念推送** —— 两台设备之间直接投递，无第三方账号、无平台转发，签名可验、送达可查
- **远程控制** —— 由另一台已配对设备下发，分 L1（只读基础状态查询，配对即有）/ L2（应用动作）/ L3（系统设置）三档；逐项授权、可撤销、有回执

[![Flutter](https://badgen.net/badge/Flutter/3.50.4/02569B?icon=flutter)](https://flutter.dev/)
[![AGP](https://badgen.net/badge/AGP/9.5.3/3DDC84?icon=android)](https://developer.android.com/build/releases/gradle-plugin)
[![Gradle](https://badgen.net/badge/Gradle/9.9.4/02303A?icon=gradle)](https://gradle.org/)
[![Platform](https://badgen.net/badge/Platform/Android/3DDC84?icon=android)](#)
[![Version](https://badgen.net/badge/Version/1.6.14/007AFF?icon=android)](https://github.com/fnthinklevi/noticeTransmit/releases)
[![License](https://badgen.net/badge/License/Apache--2.0/green)](#许可证)

🌐 **官方网站**：[notice.fnthink.top](https://notice.fnthink.top) · [notice.fnthink.com](https://notice.fnthink.com) — 软件介绍、客户端下载与后台管理入口

🌐 **GitHub Pages**：[fnthinklevi.github.io/noticeTransmit](https://fnthinklevi.github.io/noticeTransmit/) — 零运维静态部署（自动同步版本配置）

</div>

## 目录

- [简介](#简介)
- [功能特性](#功能特性)
- [幻念推送](#幻念推送)
- [远程控制](#远程控制)
- [技术栈](#技术栈)
- [权限说明](#权限说明)
- [项目结构](#项目结构)
- [快速开始](#快速开始)
- [质量保障与 CI](#质量保障与-ci)
- [隐私说明](#隐私说明)
- [常见问题与排错](#常见问题与排错)
- [贡献](#贡献)
- [许可证](#许可证)

---

## 简介

通知推送助手是一款隐私优先的 Android 通知转发与设备协同工具（Flutter + Kotlin）。

**第一条线：通知转发。** 监听通知栏消息，通过 12 类 Webhook 通道（通用 / 企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord）、企业微信与飞书**自建应用**通道、或 SMTP 邮件实时推送至目标平台；桌面小部件一键启停推送。转发内容全部由用户自己配置的通道承接，开发者不经手。

**第二条线：幻念推送。** 两台设备两两配对后直接投递消息，不依赖第三方账号或平台转发；每条消息由发送方私钥签名、接收方验签，服务端不保存明文正文（未送达期间正文加密暂存、最长保留 7 天，送达或到期立即删除）；送达状态机与投递回执让"发出去了"和"收到了"可区分。另有默认不启用的可选账号体系，仅作设备管理、状态查看与网页只读收信的控制面，设备间主键仍是设备地址码与 Ed25519 设备身份。

**第三条线：远程控制。** 由已配对的另一台设备下发指令，按 L1（只读基础状态查询，配对即有）/ L2（应用动作，逐项授权）/ L3（系统设置，默认全关、逐项授权）三档管理。L2/L3 每次执行前有可撤销的延时窗口（默认 10 秒，0–60 可调），执行结果两段回执；L1 六项查询不接收参数、无需凭据。

全应用支持中英双语（`app_zh.arb` / `app_en.arb` 键集合由 CI 锁定一致）。Apache License 2.0 开源，免费无广告。

---

## 功能特性

### 通知监听与识别

- 🔔 **通知监听** —— 监听系统所有应用的通知栏消息
- 📱 **多类型识别** —— 智能识别微信、QQ、短信、来电、系统通知等类型
- 📩 **短信双链路** —— `SMS_RECEIVED` 广播为主链路，短信库 ContentObserver 兜底捕获广播漏掉的短信；两条链路按内容指纹去重不会重复推送；支持自动提取验证码并以独立字段下发
- 📞 **来电识别** —— 监听来电状态并推送，正文可带"卡 1，运营商"双语信息行
- 🎛️ **监听与电话短信独立开关** —— 关闭监听后来电与短信不再转发；另有一枚「仅转发电话与短信」开关（默认关），可只保留这两条链
- 🎚️ **卡槽过滤** —— 短信与电话链路共用卡槽过滤，单卡设备自动灰化
- 🛡️ **监听可靠性增强** —— 会话类通知正文仅存在于 MessagingStyle 时自动兜底读取；去重键含通知 tag 防误判漏读；通知使用权被系统回收时前台显示"监听已断开 · 可能漏读通知"并自动重连；**服务被回收后重启时按持久化水位自动补扫**未处理的驻留通知（最长回溯 6 小时）
- 🧷 **常驻通知去重** —— 常驻 / 低干扰静默通知按「包名 + tag + id」追踪并比对标题 / 正文 / 副标题指纹；同一通知内容未变化时不再重复转发，内容变化（如耳机电量变化）才更新指纹并放行，避免常驻通知栏定时刷新刷屏
- 🔋 **自定义电量提醒** —— 充电/断开/指定电量阈值等规则完全自定义，支持增删改与左滑删除
- 🌡️ **手机温度推送** —— 电池温度 / 设备整体温度 / 屏幕温度三维度独立规则，自定义阈值；30 分钟冷却防温度波动重复推送；与电量推送同源同轮询

### 转发通道族

- 🔗 **Webhook 12 类** —— 通用 / 企业微信 / 钉钉 / 飞书 / Telegram / Bark / Server酱 / PushPlus / ntfy / Gotify / Slack / Discord；可同时配置多条、每条独立开关；官方托管地址按 URL host 自动识别类型，自建 ntfy/Gotify 手动选定类型后保存/发送/测试全链路生效
- 🏢 **自建应用通道（企业微信 / 飞书）** —— 独立于 Webhook 的应用通道体系：填 corpsecret / app_secret 等凭据即可让应用自身发消息（企微可定向 touser/@all，飞书可指定 chat_id/open_id）；API 地址可改私有化部署地址；密钥加密存储，送达结果与失败重试同 Webhook 通道；**内置分步接入引导**（右上角「?」查看 corpid/AgentId/Secret 或 App ID/App Secret 的获取步骤）；**分层列表页**总览通道名称、类型与连接状态
- 📧 **SMTP 邮件推送** —— SSL / STARTTLS，可自定义主题模板与正文模板
- 📨 **幻念推送通道** —— 第四个转发族：可建多条通道，目标是一台已勾选的绑定设备或一个 webhook 地址；收到通知后自动转发。配对支持手动输入地址码 / 一次性口令或扫码（配对二维码以加密封套展示，不直接暴露协议和配对码明文）；可随时重置本机身份（删除系统密钥库中的身份密钥并重新生成地址码，所有对端需重新配对）（见 [幻念推送](#幻念推送)）
- 📤 **多平台适配** —— 自动适配各平台消息格式（ntfy/Gotify 支持自建服务器）
- 💚 **通道健康探测** —— 对启用通道做轻量连通探测（任何 HTTP 响应即视为连通，仅超时 / DNS 失败 / 连接拒绝判为不可达）；超过 6 小时未探测自动后台补探并持久化；通道卡片显示「✓ 连通 · 延迟 · 探测时间」徽标
- 🧯 **失败重放与通道分诊** —— 发送失败按通道类型进入各自的重放队列（Webhook / 邮件 / 自建应用），到期自动重排；通道状态页新增「最近一次失败」读数，送达格补上 httpCode、尝试次数与耗时
- 🔎 **一键全链路自检** —— 通道页右上角一键向每族挑一条通道发最小测试消息（幻念只走探针，不投递、不占额度；自检不写历史）

### 规则与自动化

- 🧠 **规则约束** —— 可视化配置条件组合（IF）与动作（THEN），条件支持应用 / 关键词 / 通知优先级 / 时段等；动作原生真实执行：静默忽略 / 仅记录 / 延迟推送 / 立即推送
- 🧪 **规则测试器** —— 输入模拟通知，实时展示「过滤 → 规则匹配 → 最终动作」完整命中链路
- 📚 **规则模板库** —— 内置 5 套预设（验证码优先推送 / 营销广告拦截 / 夜间免打扰 / 社交消息聚合 / 白名单关键词直通）一键导入；自定义规则可存为模板；模板可导出 `.json` 分享，导出时可设口令加密（PBKDF2 210k + AES-256-GCM）
- 📦 **应用通知聚合** —— 同一应用的通知在窗口期内（默认 5 秒，最小 5 秒）合并为一条；支持「满 N 条提前推送」与「按会话分组」；模板支持 `%count%`/`%titles%` 变量；聚合期间前台实时展示待合并列表；无论成败成员内容都先完整入历史并逐条标注真实送达状态
- 🏷️ **通知优先级分级** —— 原生链路提取系统通知优先级（高/中/低），可作为规则匹配条件
- ⏰ **定时 / 延迟推送** —— 延迟秒数或定时时间 HH:mm，到点自动补推 webhook 与邮件；进程被杀或重启后任务自动恢复
- 📝 **推送模板引擎** —— 自定义消息格式（text/markdown/json/xml），变量占位符（`%appName%`/`%title%`/`%content%`/`%battery%`/`%network%`），按平台自动包裹 payload 与转义，每条通道独立配置
- 🔋 **设备状态条件** —— 电量与网络类型可作为规则条件，在「通知到达那一刻」与原生同口径求值
- 📱 **应用筛选** —— 「仅转发选中应用 / 屏蔽选中应用」双模式，支持搜索、全选 / 反选、显示系统应用与刷新；缺少「读取已安装应用列表」权限时给出独立引导并跳转系统设置页（不同机型可能位于「权限」「其他权限」或「应用权限」中）。该权限只在本机用于应用筛选、远程触发应用清单与旁路唤醒门铃应用选择，不上传
- 🏷️ **关键词过滤** —— 白名单与黑名单，精准控制推送内容

### 历史、统计与健康

- 📋 **历史记录** —— 本地保存推送历史，支持搜索、详情查看与导出；长按快捷屏蔽（该应用 / 含此内容的通知）
- ✅ **送达状态标注** —— 首页推送记录逐条标注各通道送达状态（成功/失败/发送中/用户暂停推送），按各平台官方返回码判定；失败原因（如 HTTP 502 / 限流提示）直接内联显示
- 📈 **送达健康仪表盘** —— 各通道成功率排行（绿/橙/红分级）、失败原因 TOP（按 HTTP 状态码聚类）、24 小时高峰分布；支持近 7 天 / 30 天切换
- 📤 **失败记录批量补推** —— 筛选失败记录后多选一键重推；推送失败自动重试（网络恢复 / 服务重启时重发最近失败项）
- 🗂️ **每日自动归档** —— WorkManager 每日把前一日历史导出为 JSON（历史全量保留在库里，归档只备份不删源）；支持自定义归档目录（SAF），自定义目录场景由前台启动兜底

### 体验与界面

- 🔔 **旁路唤醒（通知门铃）** —— 入口位于「幻念推送 → 接收」页「锁屏持续接收」按钮下方的独立设置页：选择一个能稳定弹通知的「门铃应用」并填写关键词，只在本机比对来源应用与标题 / 正文；命中后静默消除该通知并唤醒幻念去服务器取真消息，不转发该通知、不写入消息历史、不保存正文。默认关闭；设置页提供可选应用类型说明与举例（即时通讯 / 群机器人、邮箱、Bark / ntfy 等，并提示避免私人聊天、短信 / 电话与聚合通知应用）
- 🧊 **液态玻璃视觉** —— 采用 iOS 26 液态玻璃语言：全局背景层、底部导航胶囊、表单 / 输入 / 进度 / 选择 / 动作条弹层统一玻璃材质；底栏浮于内容之上，内容可从胶囊周围透出，椭圆外不再有大底面遮罩，滚到最后一行也不会被胶囊挡住
- 📲 **Cupertino 设计语言** —— 全应用采用 iOS 设计语言，页面背景与子页路由统一走 `AppBackground` / `AppPageRoute`，根组件统一走 `AppRoot` 一个装配点
- 🎨 **弹层统一** —— 表单 / 输入 / 进度 / 选择 / 动作条等弹层统一为玻璃外壳，删除类确认框保持 Cupertino 分割线按钮布局（取消=次要色 / 确认=蓝色 / 删除=红色），深浅色自适应
- 💬 **在线反馈** —— 「更多 → 关于与更新」内置在线反馈，应用内直接打开飞书表单，不跳外部浏览器
- 🆕 **更新内容弹窗** —— 每次升级后的第一次打开会弹出「这次更新带来了什么」；「更多 → 更新内容」常驻，随时回看
- 📟 **桌面小部件** —— 2×2 / 4×2 双规格，自适应宽度布局，点击一键启停推送；显示当日推送计数（跨天自动重置）；「推送开关」页一键添加到桌面
- 📱 **桌面小组件升级** —— 布局与视觉全面美化（状态圆环 / 提示胶囊 / 当日计数），系统添加弹窗带预览与说明，不支持一键添加的桌面自动弹出分品牌分步引导；短信监听设置中心（监听开关 / 验证码开关 / 监听卡选择）
- 🖼️ **桌面图标切换** —— 内置 17 款图标 × 中英双语标签 = 34 个 launcher 图标别名，应用内一键切换
- 🌙 **深色模式** —— 浅色 / 深色 / 跟随系统三种
- 🌐 **多语言支持** —— 中英双语（`app_zh.arb` / `app_en.arb`，gen-l10n 生成，CI 锁定两侧键集合一致），设置页自由切换；语言标签同步下发原生侧，常驻通知与推送文案随之切换
- 📄 **文本选择菜单多机型适配** —— 全部文本组件的选择菜单按钮文案（复制/剪切/粘贴/全选/分享）统一为应用内词条，消除厂商 ROM 上按钮显示英文或空白的问题
- 📊 **推送统计统一** —— 首页 / 更多页 / 状态栏三处统计共用同一数据源，当日计数实时同步
- ⏸️ **一键暂停推送** —— 常驻通知 Action 按钮暂停/恢复（监听继续，仅停止发送），状态持久化；暂停期间的消息在历史中标为"用户暂停推送"，可一键"现在推送"补推
- 🔄 **常驻通知状态机** —— 开始/停止/进程终止/自启动保活/权限缺失 5 场景统一显隐逻辑
- 🩺 **诊断日志运行时开关** —— 「更多」页连点版本号 7 次开关诊断日志（输出规则/聚合链路，不含通知标题与正文），排查无需重装
- 🔄 **在线更新** —— 系统下载器（DownloadManager）后台下载，免存储权限、锁屏不中断；多下载源自动回退（CDN / GitHub 加速镜像 / 直链，按设备架构匹配）；安装包带 sha256 完整性校验；部署模式灵活（Node.js 服务器 / GitHub Pages 静态，客户端自动兼容）

### 可选账号与个人中心

- 👤 **可选账号体系（默认不启用）** —— 设备间仍以设备地址为主键；不注册账号不影响通知转发、幻念推送与远程控制。注册/登录后可在所选服务器（官方实例或自部署）查看与管理已绑定设备；账号资料、设备绑定与状态快照保存在该站点的独立账号库，不跨站点共享
- 🌐 **官网个人中心** —— 官网顶栏、移动菜单与页脚提供「账号登录 ↔ 个人中心」入口：邮箱注册（`open` / `invite` / `closed` 模式可配）与邮箱验证、一次登录失败后升级人机验证（Cap / Turnstile / hCaptcha）、找回/重置密码、TOTP 二步验证与一次性恢复码（可用当前动态码找回并重发 8 枚新恢复码，旧码同时作废）、修改密码、邮箱换绑、个人头像（选择图片后先在当前浏览器本机压缩再上传，可随时恢复默认）
- 📱 **Android 账号与设备** —— 「更多」页顶部账号主卡（头像在上、账号名在下，未登录时显示登录引导）整卡进入「账号与设备」，支持登录 / 2FA / 找回 / 退出、更换或恢复默认头像（原图先在本机压缩再上传）、绑定或解绑设备、查看账号信息；登录并绑定后按开关上报设备状态快照（电量 / 网络等），会话按站点安全存储
- 🗂️ **设备管理** —— 设备列表、别名修改、解绑、最近在线与状态快照；一台设备同一时间只归属一个账号；解绑清空对应设备快照与归档
- 🔐 **网页只读收信归档（第三期）** —— 设备绑定后可选择开启归档，把通知标题 / 正文 / 应用 / 包名 / 时间加密上传到所选服务器账号库（AES-256-GCM 静态加密，服务端持派生解密子钥，**非端到端加密**）；网页个人中心用邮箱验证码或 TOTP / 恢复码解锁后只读查看（解锁有效期 5 分钟–24 小时可调，默认 15 分钟，显示剩余有效期与到期时间并支持立即刷新），默认保留 7 天、每账号最多 200 条（实例可配 1–90 天 / 1–1000 条），网页端不支持直接发送通知或执行远程控制
- ⚡ **同账号快捷请求与可信设备确认（第三期）** —— 网页可创建 `message` / `L1` 只读请求，由**发送端设备**签名拉取、经幻念数据面发给目标设备并签名回传结果（两者均要求目标已在幻念配对中授权发送端，`L1` 另须目标开启同账号快捷 L1 附加开关）；敏感操作（改密 / 换绑 / 关闭 TOTP / 导出 / 注销）可要求「可信设备」确认后才放行；可信身份不可仅凭本机签名自提权（首台授予与末台取消须官网验证密码及 TOTP/恢复码，其余授予须他机签批）
- 🛡️ **账号安全** —— scrypt 密码哈希、邮箱验证与防枚举响应、登录失败递增人机验证与短时锁定、HttpOnly + SameSite 会话 Cookie（HTTPS 下加 Secure）与同源写请求校验、TOTP 密钥与归档内容由服务端 `ENCRYPTION_KEY` 派生子钥 AES-256-GCM 加密、敏感操作二次确认、支持数据导出与账号注销

### 配置与备份

- 💾 **配置备份与恢复** —— 一键将 14 类配置（Webhook / 邮件 / 自建应用通道（均含凭据）、通知规则、短信设置、应用筛选、黑名单关键词、白名单关键词、电量 / 温度 / 设备状态规则及开关、设备名、主题与语言、幻念推送意图设置）加密导出为 `.nbackup`（AES-256-GCM + PBKDF2 210k 迭代口令派生，文件头自描述 KDF 参数）；换机后选文件 + 输入口令即可还原；冲突策略「覆盖全部 / 仅导入空缺项」；备份格式 v2 向后兼容 v1。幻念推送的身份私钥、配对名单与各类口令不进备份，换机后需重建端点、重新配对；通知历史不在备份范围内
- 🔐 **崩溃上报合规开关** —— 默认关闭、同意后才初始化，设置页可随时关闭；release 构建通过 R8 移除全部调试级日志

### 后台保活

- 🛡️ **后台保活** —— 前台服务 + 长轮询 / 实时门铃 + 电量优化白名单 + 开机自启动；门铃健康时不再常驻持锁，长锁屏也由服务器唤醒即时收取；内置国产 ROM 保活引导（省电无限制 / 自启动 / 关联启动 / 任务锁定，一键跳转厂商设置）；小米 / 红米 / POCO 专组覆盖省电策略、电池优化、自启动、任务锁定等 8 项，接收页提供一键自检（收取 / 闹钟 / 后台 / 协议面读数一次复制）
- 🔋 **兜底唤醒** —— 精确闹钟 + WorkManager 双保险，被杀后仍能按时醒来取件；重启后闹钟自动补排

### 安全加固

- 🔐 **二步验证（TOTP）** —— 管理后台登录启用，兼容 Google Authenticator
- 🔑 **bcrypt 哈希** —— Token 使用 bcrypt 哈希验证，防暴力破解
- 🛡️ **IP 封锁** —— 10 分钟内输错 5 次验证码自动封锁 IP 1 小时
- 🔢 **恢复码** —— 生成 8 个恢复码，设备丢失时可找回账户
- 🔒 **敏感数据加密** —— TOTP secret 使用 AES-256-GCM 加密存储
- 🎭 **混淆规则就绪** —— 已配置 ProGuard/R8 规则（`proguard-rules.pro`），release 启用代码混淆与资源压缩
- 📡 **Token 安全传输** —— 仅接受 Header 传递，禁止 URL 参数
- 🎲 **安全随机数** —— 使用 `crypto.randomUUID()` 生成会话 ID
- 🗄️ **SQLite 加密** —— 通知记录、通道配置与送达日志（schema v32，12 张表）全部经 SQLCipher AES-256 加密，密钥由 flutter_secure_storage 托管于 AndroidKeyStore
- 🔑 **Webhook 密钥安全** —— Webhook URL（含钉钉/企微/飞书认证 key）使用 AndroidKeyStore 加密存储
- 🔐 **SSL 证书固定（仅原生侧）** —— Kotlin `NetworkClient` 的 OkHttp `CertificatePinner` 已就位，**默认未启用**（须注入 `CERT_PINS` + `ENABLE_CERT_PINNING`，Debug 构建恒关闭），当前通过 CDN 间接保护；轮换与启用流程见 [docs/cert_rotation_runbook.md](docs/cert_rotation_runbook.md)。**Dart 侧不做证书固定**（B11，2026-12-13）：原先挂在 `badCertificateCallback` 上的那段只在标准 TLS 校验**失败**时才被调用 —— 合法证书从不比对指纹，指纹匹配反而是「放行一个本来会被拒的证书」，等于开后门；已删除。更新链路的可信根是安装前的 **APK 签名校验**（可信根 = 本机已装应用的签名，独立于任何分发服务器）
- 🧩 **小部件广播防护** —— 桌面小部件的启停广播受签名级自定义权限 `com.fnthink.notice.permission.WIDGET_CONTROL` 保护，第三方应用因签名不匹配无法伪造 `TOGGLE_PUSH`
- 🔒 **HTTPS 强制** —— `network_security_config.xml` 禁止明文传输
- 🔒 **完整隐私政策** —— 应用内置 12 章节隐私政策，最近更新于 2026-12-27（已覆盖 L1/L2/L3 远程控制、旁路唤醒本地比对、最近通知原文回传、应用列表权限、定位/拍照/短信/通讯录/通话记录逐项授权、默认不收集口径，以及可选账号体系、用户头像（默认本地首字母头像、主动更换时先本机压缩再上传）、网页只读收信归档（非端到端加密）、数据导出与自助注销）；首次启动的弹窗里《隐私政策》可直接点开读全文（**同意之前就能读**），之后随时可在「更多」页再看

---

## 幻念推送

> 完整接入与部署口径见 [docs/server_deploy_and_update_guide.md](docs/server_deploy_and_update_guide.md)；协议契约见 `server/protocol/fnthink-v1.json`。

### 它解决什么

通知类工具的惯例是"你把内容交给第三方平台，它替你转发"。幻念推送换一条路：**两台设备直接说话**，中间的服务端只做暂存与转发，不持有任何正文，也不依赖任何第三方账号体系（另有默认不启用的可选账号体系，仅作控制面）。

- 🔑 **账号可选、不依赖第三方账号** —— 手动输入地址码 / 一次性口令，或扫对端配对二维码即可发起配对（二维码以 `fnp1:` 加密封套展示，不直接暴露协议和配对码明文，仅本应用扫码页可解；旧版明文二维码与配对链接仍兼容）；每台设备有自己的地址码，不依赖任何平台账号体系，不注册可选账号也能完整使用
- ✍️ **签名可验** —— 每条消息由发送方 Ed25519 私钥签名，接收方验签后才投递；密钥在 AndroidKeyStore 内生成，私钥不上传
- 🗄️ **服务端不保存明文正文** —— 未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除；其余只保存投递所需的元数据（发件人、类型、时间、状态）（契约 `privacy.serverStoresBodyPlaintext = false`）
- 🔁 **投递状态机** —— `queued → delivering → delivered → acked`，设备渲染成功后回 ack，**ack 是唯一送达依据**；失败与补发都有明确状态，不靠猜
- ↩️ **可撤销** —— 接收端撤销授权后，配对关系即刻失效，不需要等待对端下线
- 🌐 **双地域** —— 成都 `*.fnthink.com` 与洛杉矶 `*.fnthink.top` 两套服务，用户可在「更多」页选用哪一套；也支持完全自行部署
- 📨 **转发到别处** —— 收到一条幻念推送后，可按配置的**幻念通道**转发给绑定设备或一个 webhook 地址
- ⚡ **锁屏也在收** —— 空闲时走 25 秒长轮询；SSE 门铃健康时由服务器即时唤醒，门铃断了自动退回长轮询；门铃健康时不常驻持锁，耗电比 5 秒短轮询低一个量级
- ⚙️ **节奏自动** —— 「收取间隔」滑杆已移除，空闲节奏由长轮询 / SSE 门铃自动决定；旧版本备份里的这一档仍可恢复，但不再影响收取
- 🚀 **常驻引擎** —— 应用进程在跑时，通知一到达即转发，不再等下一轮轮询；服务引擎起链失败按 60 秒退避，心跳跟随界面收货循环起停
- 🔔 **旁路唤醒（通知门铃）** —— 在接收页「锁屏持续接收」下方进入独立设置页：选择一个门铃应用和关键词，只在本机比对，命中后静默消除该通知并唤醒幻念取件；不转发该通知、不写消息历史、不保存正文（详见「功能特性 → 体验与界面」）

### 能力分级

| 档位 | 含义 | 获取方式 |
|------|------|----------|
| **L1** | 消息与只读基础状态查询（电量 / 电池温度 / 信号 / 网络 / 设备信息 / 存储与内存） | 配对即有，无需逐项勾选、无需凭据；六项查询均为无参数只读 |
| **L2** | 应用动作（默认关闭） | 逐项勾选；凭据可带可不带 |
| **L3** | 系统设置（默认全关） | 逐项单独开；每次执行前有可撤销窗口且必须携带高级密钥或 TOTP |

**授权存在被投的那台设备上**（配对时由接收端确认并写入），发送方自己的记录里没有授权可读 —— 这条不是设计偏好：收单读的就是接收端那一份。

---

## 远程控制

> 权威口径是契约 `capabilities.l1` / `capabilities.remoteExecution` / `.l2` / `.l3`；下面是它们的散文版。权限设置页按 **L1 / L2 / L3 分组**展示，发送端只列当前档位可用的内容。

### 三档能做什么（**封闭词表**，不在表内的一律拒）

**L1 只读基础状态查询（6 项，配对即有，无参数、无需凭据）**

| item | 查询内容 |
|------|----------|
| `battery:get` | 本机电量状态 |
| `temperature:get` | 本机温度（电池温度等） |
| `signal:get` | 蜂窝 / Wi-Fi 信号状态 |
| `network:get` | 网络连接与连通性状态 |
| `device:info` | 设备信息（型号 / 系统 / 运行状态等） |
| `storage:get` | 存储与内存 |

L1 只做上述六项只读查询，不改设置，也不读通知原文 / 短信 / 通讯录 / 位置 / 照片；认不出的 L1 查询一律拒绝。

**L2 应用动作（对用户开放 10 项）**

| item | 动作 | 参数 |
|------|------|------|
| `channel:toggle` | 开关某一条转发通道 | 通道标识（**必填**，不填不执行） |
| `device_state:push` | 立刻回传整份设备状态 | — |
| `notifications:report` | 回传最近的通知原文 | 回传条数 1–20（必填） |
| `alert:ring` | 响铃 + 震动提醒 | — |
| `sms:search` | 按关键词搜本机短信 | 关键词 1–32 字（必填） |
| `app:launch` | 打开一个已登记的入口 | 入口关键词 1–32 字（必填） |
| `calls:search` | 按关键词搜通话记录 | 关键词 1–32 字（必填） |
| `location:get` | 收到指令立刻定位并回传当前位置（经纬度、高度、精度、地址、定位来源与时间；实时定位未取得时才回落最近一次已知定位） | — |
| `camera:snap` | 拍一张照片并随回传带回（JPEG 上限 32 KiB，超限则只回文字事实并标注照片未随本条回传；应用界面需处于前台可见） | — |
| `contacts:search` | 按关键词搜通讯录（仅回传姓名与号码） | 关键词 1–32 字（必填） |

> 契约中还保留 `listener:start` / `listener:stop` 两个历史动作，因其与 L3 `monitoring` 能力重叠，已从用户可选列表隐藏，仅作旧对端兼容。

**L3 系统设置（7 项，默认全关、逐项开启）**

| item | 动作 | 模式 | 落在哪 |
|------|------|------|----------|
| `notification` | 通知监听授权 | `grant` | 跳系统设置页请用户自己点 |
| `exact_alarm` | 精确闹钟 | `grant` | 跳系统设置页 |
| `battery_optimization` | 电池优化豁免 | `grant` | 跳系统设置页 |
| `autostart` | 厂商自启动 | `grant` | 按厂商分流跳各家页面（小米 / 魅族 / 华为 / OPPO / vivo 各不相同） |
| `monitoring` | 通知转发监听开关 | `toggle` | 本机 prefs |
| `collect_inbox` | 幻念收件开关 | `toggle` | 本机 prefs |
| `notification:reply` | 回复一条通知 | `execute` | 通过通知监听服务把回复文字填入对应通知的快捷回复框（需通知标识 `sbnKey` 与回复文字） |

⚠ **模式只有三种**：`grant` 是「把一项授权交给这台设备」（不可逆动作在系统那边，必须用户点），`toggle` 是「翻这台设备自己的一项开关」，`execute` 是「回复一条通知」。**没有「静默改系统设置」这一档** —— 原生侧至今没有这个能力，写成有就是对外承诺一件做不到的事。认不出的 item / action 一律 `reject`，绝不「认不出就先跳过」。

### 安全模型（每一格都不是装饰）

- 🔑 **凭据**：高级密钥（远程执行专用，≥ 8 字符，接收端生成、只存哈希）或 TOTP（6 位 / 30 秒，接收端生成、**不经服务器**，当面扫码交给发送端）。L1 查询无需凭据；L2 可带可不带；**L3 必须带其一**，缺失或错误一律拒
- ⏱️ **延时窗口**：执行前默认 10 秒（0–60 可调），窗口内可经**状态栏通知**与**界面顶端横幅**两个入口取消，超时默认执行。用户在不在设备前**不影响计时** —— 这是「给用户的一次可见撤销机会」，不是「再确认一次」；L3 的 `confirmEveryTime: true` / `allowSkipConfirm: false` 就落在这道不可跳过的窗口上
- 🚫 **不许绕过**：`allowSkipConfirm: false` —— 这道窗口不能被关掉或跳过
- 🧯 **熔断**：每分钟失败 5 次自动降级到 L1
- 🔄 **幂等**：投递是 at-least-once，所以 L3 的 `toggle` 可以带目标值（`on` / `off`）—— 重投一次不会翻回去；不带的老写法仍按「读当前再翻」接收，**老对端不必升级**
- 📜 **状态机**：`pending → executing → done / failed / cancelled`，五个状态封闭；`cancelled`（你在窗口内撤销）与 `failed`（执行了没成）**刻意分开**
- 🧾 **两段回执**：收到即回 `started`、执行完回 `finished` 带结果，走**回发给发送方的消息**而不是 ack —— ack 只回答「我收到了这条投递」，回执回答「我把这件事做到哪了」，混在一起会被重投污染
- 📖 **回传可读化**：发送端收到 L1 状态查询与 L2 回传结果后，按类别分项可读展示（如位置显示纬度、经度、高度、精度、地址、定位来源与时间；状态查询分别展示电量、温度、信号、网络、设备信息、存储与内存），不是裸 JSON
- 🚫 **接入端点只到 L1**：第三方平台转发进来的消息**最高只能到 L1**；webhook 只认「幻念推送自己的 webhook」当指令源，别人的 webhook 一律不当（载荷字段是第三方随手写的，把「能发指令」挂在它身上等于把指令格式的解释权交给别人）
- 📍 **本机触发默认关且不回执**：本机白名单应用的通知可作可选指令源（默认关闭，仅能触发 L2 应用动作、不能执行 L3 系统设置）；本机触发没有远端发送方可回，只进本地远程执行历史

### 远程读取的本机开关

需要读本机数据的 L2 动作（`notifications:report`、`sms:search`、`calls:search`、`contacts:search`、`location:get`、`camera:snap`）首先都要在 L2 里逐项授权（**默认关闭**）。此外：

- `calls:search` / `contacts:search` / `location:get` / `camera:snap` 在「可被远程读取的内容」页各有独立本机开关（默认关闭），打开时才向系统申请对应权限，关闭立即生效；`camera:snap` 还要求应用界面处于前台可见
- `sms:search` 要求本机已开启短信监听；直查系统短信库需 `READ_SMS` 权限；另有默认关闭的「已监听的短信留存」开关，打开后会一并搜索本机已留存的短信（无需额外系统权限）
- `notifications:report` 只回传本机通知历史中最近 1–20 条原文，受 L2 该项授权约束

读到的内容只当一条普通消息回传（有回执、进双方消息历史），不是把设备的读取权交出去；未授权、开关关闭或条件不满足时指令失败并回传可读原因，不降级成读别的数据。

### 凭据授权的两把钥匙不是同一把

- **设备身份私钥** —— 证明「我是这台设备」
- **远程执行高级密钥 / TOTP** —— 授权「这条远程指令」

⚠ 不再设「开启 L3 要过本机锁屏 / 生物认证」那一道：它在代码里**从来没接过**（全仓唯一实现永远回「这台没有认证器」），留着等于让契约宣称一个不存在的动作。L3 的安全度**只**由「对面在指令里带对凭据」承担。

---

## 技术栈

| 模块 | 技术 |
|------|------|
| 前端 | Flutter 3.50.4（Dart 3.14.4） |
| 状态管理 / 依赖注入 | get_it (^9.3.0) + Service 类 |
| 本地数据库 | sqflite_sqlcipher (^3.4.1) · SQLCipher AES-256 · schema v32 / 12 张表 |
| 键值存储 | shared_preferences (^2.5.6) · flutter_secure_storage (^11.2.0，v11 移除 AndroidX EncryptedSharedPreferences 后端，沿用自定义 cipher 与默认键前缀，可读取 v10 已落盘数据) · 原生 SecurePrefs 走 androidx.security 1.1.0 |
| 原生服务 | Kotlin 2.5.0（Android） |
| 网络请求 | http（Dart） / OkHttp 5.5.1（Kotlin） |
| 邮件发送 | com.sun.mail:android-mail 1.6.8（SMTP） |
| 通知监听 | NotificationListenerService |
| 后台保活 | Foreground Service + 长轮询 / SSE 门铃（空闲 `/poll` hold 25s；`/stream` 健康时轮询空闲退到 300s；屏幕灭且「锁屏持续接收」开启时由服务持 `PARTIAL_WAKE_LOCK`）；电量白名单 + 开机自启 |
| 后台任务 | workmanager ^0.10.11（每日归档 + 兜底唤醒） |
| 协程 | kotlinx.coroutines（SupervisorJob + Dispatchers.IO） |
| 跨端通信 | MethodChannel `com.fnthink.notice/notification`（ChannelHandler + Worker + 常驻服务引擎回报口） |
| **协议契约** | `server/protocol/fnthink-v1.json`（单一真值，随服务端一起部署）＋ `protocol/fnthink-vectors-v1.json`（跨端向量表） |
| **共享协议包** | `packages/fnthink_push`（契约校验与向量断言，两端与 CLI 共读同一份契约与向量） |
| **身份与签名** | Ed25519（AndroidKeyStore 硬件背书，API 33+；30–32 走 KeyStore 包裹软件密钥） |
| 多语言 | gen-l10n + ARB（zh / en 键集合由 CI 锁定一致） |
| 崩溃统计 | 腾讯 Bugly 4.1.9.7（默认关闭） |
| 服务端 | Node.js 24 LTS（`engines: >=24`）+ Express 5.x（Token 鉴权 + 二步验证 + 可选账号体系 + 幻念协议面）/ GitHub Pages 静态部署 |
| 服务端依赖 | bcryptjs · capjs-core · cors · dotenv · express · nodemailer · otplib · qrcode |
| TOTP / 密码哈希 | otplib (^13.6.0) / bcryptjs (^3.0.3) · scrypt（可选账号密码） |
| 数据加密 | Node.js crypto（AES-256-GCM，可选账号 TOTP 与网页归档使用 HKDF 派生子钥）/ AndroidKeyStore + flutter_secure_storage |
| 构建工具 | Gradle 9.9.4 + AGP 9.5.3 + JDK 21 · minSdk 24 / compileSdk 37 / targetSdk 37 · Kotlin 由 AGP 内置编译（Kotlin 2.5.0 走 classpath 钉版） |
| 代码质量 | flutter_lints ^6.0.0 · dart format · ktlint 1.8.0 · prettier 3.10.3 · Android lint（含 baseline） |
| 测试 | flutter test（Dart 单测）· JUnit（Kotlin JVM 单测）· jest + supertest（服务端契约测试）· integration_test（设备侧冒烟与发版闸门） |
| CI/CD | GitHub Actions（analyze / build-apk / integration_test / deploy-pages） |
| APK 签名 | Gradle signingConfig：V1+V2+V3 全开，密钥仅由环境变量或 `android/key.properties` 注入 |

---

## 权限说明

| 权限 | 用途 |
|------|------|
| `BIND_NOTIFICATION_LISTENER_SERVICE`（服务权限） | 监听系统通知 |
| `INTERNET` / `ACCESS_NETWORK_STATE` / `ACCESS_WIFI_STATE` | 发送推送请求、网络恢复判定、网络 / 信号状态查询 |
| `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_DATA_SYNC` / `FOREGROUND_SERVICE_SPECIAL_USE` | 前台服务保活（Android 14+ 按类型细分） |
| `WAKE_LOCK` | 监听/推送期间的 PARTIAL_WAKE_LOCK |
| `VIBRATE` | 通知振动反馈 |
| `RECEIVE_BOOT_COMPLETED` | 开机自启动 |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | 电量优化白名单 |
| `POST_NOTIFICATIONS` / `POST_PROMOTED_NOTIFICATIONS` | Android 13+ 常驻通知；Android 16+ 提升型通知（幻念收件 / 远程执行等本地通知，未授权时降级普通通知） |
| `SCHEDULE_EXACT_ALARM` | 延迟/定时推送、兜底唤醒准时触发（未授予时降级为非精确闹钟） |
| `RECEIVE_SMS` / `READ_SMS` | 短信广播 + 短信库双链路监听、验证码提取；远程按关键词搜短信需先开启短信监听并逐项授权 |
| `READ_PHONE_STATE` | 来电状态识别与推送 |
| `READ_CALL_LOG` | 远程执行「按关键词搜通话记录」（需用户在本机授权） |
| `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` | 远程执行「立刻定位并回传当前位置」（经纬度、高度、精度与地址；需用户在本机授权） |
| `CAMERA` | 扫码配对 + 远程执行「让这台拍一张」（需用户在本机授权） |
| `READ_CONTACTS` | 远程执行「按关键词搜通讯录」（需用户在本机授权） |
| `QUERY_ALL_PACKAGES` | 已安装应用列表（本机应用筛选 / 规则适用应用 / 远程触发应用清单 / 旁路唤醒门铃应用选择；仅本机使用，不上传） |
| `REQUEST_INSTALL_PACKAGES` | 应用内更新的安装确认 |
| `READ_EXTERNAL_STORAGE`（≤ API 32）/ `WRITE_EXTERNAL_STORAGE`（≤ API 28） | 旧机型的归档/导出目录读写 |
| `com.fnthink.notice.permission.WIDGET_CONTROL`（signature，自定义） | 小部件启停广播防护，防第三方伪造 |

> 远程执行涉及的通话记录 / 定位 / 相机 / 通讯录 / 短信 / 最近通知原文等读取项，只在你于本机逐项授权并满足对应的开关与系统权限条件后才可用；普通通知转发链路不会读取它们。未授权、开关关闭或条件不满足时对应指令直接失败并回传可读原因，不会降级成"读别的"。

---

## 项目结构

```
noticeTransmit/
├── lib/                                  # Flutter 端（含 gen-l10n 生成产物）
│   ├── main.dart                         # 主入口（初始化顺序 + WorkManager 注册）
│   ├── update_manager.dart               # 应用内更新（多源回退 + sha256 校验）
│   ├── database/database_helper.dart     # SQLCipher schema v32
│   ├── di/service_locator.dart           # get_it 服务注册
│   ├── l10n/arb/                         # app_zh.arb · app_en.arb（中英 ARB + 生成代码）
│   ├── models/                           # 数据模型
│   ├── pages/                            # 页面
│   │   ├── main_page*.dart               # 首页（actions / dialogs / update 同前缀拆分）
│   │   ├── fnthink_push_page.dart · fnthink_channel_list_page.dart · fnthink_receive_page.dart
│   │   │                                 # 幻念推送：开关 / 通道 / 收货（远程控制指令从这一档进）
│   │   ├── fnthink_bypass_wake_page.dart # 旁路唤醒（通知门铃）独立设置页
│   │   ├── history_page.dart             # 历史记录（搜索 / 导出 / 批量补推 / 方向筛选）
│   │   ├── stats_page.dart               # 统计 + 送达健康仪表盘
│   │   ├── webhook_settings_page.dart · email_settings_page.dart · app_channel_*_page.dart
│   │   ├── rule_list_page.dart · rule_edit_page.dart · rule_tester_page.dart
│   │   ├── battery_page.dart · temperature_page.dart · device_state_page.dart
│   │   ├── account_page.dart · fnthink_account_captcha_page.dart · fnthink_account_scan_page.dart
│   │   │                                 # 可选账号：登录/2FA/绑定/个人中心、人机验证、扫码
│   │   ├── notification_forwarding_settings_page.dart · app_filter_page.dart · keywords_page.dart
│   │   └── backup_restore_page.dart · permission_settings_page.dart · privacy_policy_page.dart · more_page.dart
│   ├── services/                         # 服务层
│   │   ├── platform_channel.dart         # MethodChannel 统一声明
│   │   ├── fnthink_receive_coordinator.dart  # 幻念协调者（发货 / 收货 / 轮询 / 记录）
│   │   ├── fnthink_stream_service.dart   # SSE 门铃（一次性票 / 心跳 / 断线退避 / 重连换票）
│   │   ├── fnthink_channel_mirror.dart   # 幻念通道配置的跨端镜像（原生读它参与主备路由）
│   │   ├── fnthink_fanout_entrypoint.dart# 收到通知后转发的后台入口
│   │   ├── fnthink_l2_actions.dart · fnthink_l3_executor.dart  # 远程控制执行器
│   │   ├── fnthink_account_service.dart · fnthink_account_phase3.dart # 可选账号：会话/绑定/上报、归档/快捷请求/可信确认
│   │   ├── notification_service.dart · webhook_service.dart · app_channel_service.dart
│   │   ├── filter_service.dart · rule_template_service.dart · rule_trace.dart
│   │   └── archive_worker.dart · pinned_http_client.dart · secure_storage_service.dart · icon_service.dart …
│   ├── theme/                            # 主题（app_colors.dart / app_theme.dart）
│   └── widgets/                          # 可复用组件（AppRoot 装配点 + iOS 弹层族 + 选择菜单 + 配对二维码）
├── packages/fnthink_push/                # 共享协议包
│   └── lib/src/                          # 契约读取 / 校验 / 向量，两端与 CLI 共读
├── protocol/                             # 跨端协议向量表
│   └── fnthink-vectors-v1.json           # 跨端向量表（两端各断言一遍；契约真值在 server/protocol/fnthink-v1.json）
├── android/app/src/
│   ├── main/kotlin/com/fnthink/notice/   # 原生主源码
│   │   ├── MainActivity.kt               # MethodChannel 分发入口
│   │   ├── NotificationMonitorService.kt  # 通知监听服务（含幻念族的主备路由与转发）
│   │   ├── NotificationProcessor.kt · BatteryMonitor.kt
│   │   ├── FnthinkIdentityCodec.kt       # 身份策略（原生 / KeyStore 包裹两条路径）
│   │   ├── FnthinkFanoutQueue.kt · FnthinkFanoutWorker.kt   # 收到通知后的转发队列 + 后台引擎
│   │   ├── FnthinkPresenceAlarm.kt · FnthinkPresenceWorker.kt # 兜底唤醒（闹钟 + 一次性任务）
│   │   ├── RuleEngine.kt · FilterEngine.kt · TemplateEngine.kt
│   │   ├── RetryQueue.kt · DelayedPushManager.kt · MergePushManager.kt
│   │   ├── ConfigManager.kt · SecurePrefs.kt · NetworkClient.kt
│   │   └── channels/                     # ChannelHandler：配置 / 权限 / 设备 / 文件 / 统计 / 远程动作
│   │                                     #   / 幻念 / 远程执行 / 镜像失效；另有 Worker 与常驻服务引擎回报口
│   ├── test/                             # Kotlin JVM 单测
│   └── androidTest/                      # 仪器测试
├── server/                               # 服务端（更新服务 + TOTP 后台 + 可选账号体系 + 幻念协议面）
│   ├── server.js · lib/                  # 入口 + 模块化分层（含 lib/account/ 与 lib/fnthink/）
│   ├── lib/account/                     # 可选账号模块（config / db[node:sqlite] / security / mailer[nodemailer] / captcha）
│   ├── lib/routes/account.js            # /api/account/* 账号路由（注册登录/设备/归档/快捷请求/可信确认）
│   ├── lib/fnthink/                     # 幻念协议面（配对 / 投递 / 能力 / 端点 / 运维 …）
│   ├── test/                            # jest + supertest 契约测试
│   ├── public/                          # 官网静态资源（含账号页、个人中心、人机验证页；GitHub Pages 复用）
│   ├── github-pages/account.html        # GitHub Pages 专用账号站点选择页（部署时覆盖 _pages/account.html）
│   ├── data/version.json                # 版本信息（版本/构建号/sha256/多架构下载地址）
│   └── README.md · GITHUB_PAGES.md       # 部署文档（中英各一份）
├── test/                                # Dart 测试
├── integration_test/                    # 设备侧冒烟（含发版闸门）
├── docs/                                # server_deploy_and_update_guide.md · cert_rotation_runbook.md · release_regression_matrix.md（路线图等内部流水不入库）
├── .github/                             # workflows/（CI）与 scripts/（格式、版本一致性、本地发版）
├── assets/                              # 图标资源
├── pubspec.yaml                         # version: 1.6.14+234
└── README.md
```

---

## 快速开始

### 环境要求

> **重要提示**：本项目使用 **AGP 9.5.3** + **Gradle 9.9.4**，对 Flutter / Dart / Android Studio 版本有最低要求。

| 工具 | 最低版本 | 推荐版本 | 说明 |
|------|----------|----------|------|
| **Flutter SDK** | 3.50.4 | 3.50.x stable | 三份 CI workflow 与本地同钉 3.50.4 |
| **Dart SDK** | 3.14.0 | 3.14.4 | `pubspec.yaml` 声明 `sdk: ^3.14.0`，随 Flutter 3.50.4 自带 |
| **Android Gradle Plugin (AGP)** | 9.5.3 | 9.5.3 | 项目已配置 |
| **Gradle** | 9.9.4 | 9.9.4 | 项目已配置（gradle-wrapper.properties） |
| **Kotlin** | 2.5.0 | 2.5.0 | AGP 内置 Kotlin 编译；`settings.gradle.kts` 的 KGP 声明带 `apply false`，只做编译器版本钉 |
| **Android Studio** | Koala (2024.1.1) | 最新稳定版 | 需支持 AGP 9.x |
| **JDK** | 21 | 21+ | AGP 9.x 要求 JDK 21 及以上（`compileOptions` / `jvmTarget` 均为 21） |
| **Android SDK** | 24 (minSdk) | 37 (compileSdk / targetSdk) | minSdk 24，compileSdk 与 targetSdk 均为 37 |
| **Node.js**（仅服务端） | 24 | 24 LTS | `server/package.json` 声明 `engines.node >= 24`，CI 与生产同版本 |

#### 版本兼容性说明

- **Flutter 3.50 以下版本**：`pubspec.yaml` 的 `sdk: ^3.14.0` 会在 `pub get` 阶段直接拒绝。请先执行 `flutter upgrade`。
- **AGP 8.x 及以下**：本项目已迁移到 AGP 9.x，无法降级使用。
- **Kotlin**：编译由 **AGP 9 的内置 Kotlin** 承担，项目侧不 apply KGP。`settings.gradle.kts` 仍声明 `org.jetbrains.kotlin.android` 2.5.0 但带 `apply false`，只做 classpath 版本钉（AGP 9.5.3 自带的是 2.2.10）。
- **`android.newDsl=false` 兼容开关已移除**：Flutter 3.50 的 Gradle 插件已改用 Variant API，`file_picker 13.6.3` 带入的 `android_file_picker 2.4.1` 也已改用新 `LibraryExtension`，因此项目改用 AGP 新 DSL。`android.builtInKotlin=true` 仍必须显式写 —— Flutter migrator 只看这个 key 在不在，缺了就回写 `false`。

### 构建 APK

```bash
flutter pub get        # 安装依赖
flutter analyze       # 代码检查
flutter build apk --release --target-platform android-arm64
```

### 运行测试与质量校验

```bash
# Dart 单元测试
flutter test

# 嵌套协议包单测（在包目录里跑）
cd packages/fnthink_push && dart test && cd ../..

# Kotlin JVM 单元测试
cd android && ./gradlew :app:testDebugUnitTest

# Android lint（error 即失败，已知误报由 android/app/lint-baseline.xml 兜住）
cd android && ./gradlew :app:lintDebug

# 服务端契约测试（需 Node.js 24 LTS）
cd server && npm ci && npm test

# 三路格式校验（dart format + ktlint 1.8.0 + prettier 3.10.3；加 --fix 就地格式化）
bash .github/scripts/check_format.sh

# 版本与文档一致性闸门
bash .github/scripts/check_version_consistency.sh

# 设备侧冒烟测试（需连接真机或模拟器；CI 见 integration_test.yml）
flutter test integration_test/smoke_test.dart
```

### 部署服务端

支持两种部署模式，客户端自动兼容、无需改代码：

- **Node.js 服务器**（完整功能）—— [server/README.md](server/README.md) · [English](server/README-en.md)
- **GitHub Pages**（零运维静态部署）—— [server/GITHUB_PAGES.md](server/GITHUB_PAGES.md) · [English](server/GITHUB_PAGES-en.md)

幻念推送的部署口径（契约文件上传位置、反代与 `TRUST_PROXY`、账号体系等）见 [docs/server_deploy_and_update_guide.md](docs/server_deploy_and_update_guide.md)。

---

## 质量保障与 CI

**测试规模**（均为可执行用例；除设备侧测试外，其余**全部纳入 CI 门禁，无豁免**；任何 `[E]` 或非零退出都会判红）：

- **Dart 单元测试**（`test/`）：架构契约（启动顺序、launcher manifest、跨端通道方法齐平、幻念镜像键名守卫）、数据库 schema 与迁移、备份/送达/过滤黄金用例、页面 widget 测试
- **共享协议包测试** —— `packages/fnthink_push`：契约校验与向量断言，两端各跑一遍
- **Kotlin JVM 单元测试**（`android/app/src/test/`）：双端规则匹配一致性由 `rule_engine_golden.json` 黄金用例锁定，通道行为由 `channel_behavior_golden.json` 逐字节快照锁定
- **服务端契约测试**（`server/test/`，jest + supertest）：管理端登录 / TOTP 启用与恢复码消费 / 会话失效 / IP 封锁、可选账号体系（注册登录与风控、人机验证、邮件令牌、TOTP、设备绑定与状态上报、头像上传下载与恢复默认、导出注销、网页归档、同账号快捷请求、可信设备确认），以及幻念协议面路由
- **设备侧测试** —— `integration_test/smoke_test.dart` 主链路冒烟（启动 → 注入 → 通知页 → 送达状态 → 历史 → 服务启停 → 导出），加 `android/app/src/androidTest` 仪器测试，由 `integration_test.yml` 在 API 34 与 API 37.0 / x86_64 / Pixel 6 模拟器上触发

**CI 工作流**（`.github/workflows/`，均运行于 `ubuntu-24.04`）：

- **`analyze.yml`（PR 门禁）** —— `flutter analyze --fatal-infos`（按退出码判红）→ 版本一致性 → 发版闸门行为测试 → Dart 单测 → 嵌套包单测 → Android JVM 单测 → Android lint → 服务端契约测试 → 三路格式校验 → 覆盖率产物
- **`build-apk.yml`（`v*` tag 或手动触发）** —— 前置 analyze → **4 架构 APK 构建**（arm64 ≈ 29MB / arm32 ≈ 25MB / x86_64 ≈ 31MB / all ≈ 80MB）→ 签名 → ABI 纯净度双闸 → **自动创建 GitHub Release**（中英双语 changelog + 4 个 APK assets）
- **`integration_test.yml`（发版后必跑 + 每周二 03:00 UTC）** —— 双 job：① device-basic（smoke 硬闸门 + connectedAndroidTest 软警告）；② walkthrough（release_walkthrough_test.dart **全功能点击闸门**，覆盖历史页/三族通道 CRUD/规则约束/备份往返）。
- **`deploy-pages.yml`（`server/public/**` 或 `server/data/version.json` 变更 / 手动触发）** —— 零运维静态版本源发布
- **格式统一** —— `.github/scripts/check_format.sh` 本地与 CI 跑同一支：`dart format` + ktlint 1.8.0 + prettier 3.10.3
- **版本一致性闸门** —— `.github/scripts/check_version_consistency.sh` 比对 `pubspec.yaml` / `update_manager.dart` / `MainActivity.kt` / `server/data/version.json` 四处版本与 build 号，并校验 `version.json` 的 sha256 字段完备性、官网 i18n 覆盖、README 依赖标注与 zh/en ARB 键集合一致
- **本地发版预检** —— `.github/scripts/release_local.sh <A.B.C>`：版本一致性 → format/analyze → 4 个架构 APK 构建与纯净度验证 → version.json 的 fileSize/sha256 回填 → 徽章与 update.md 缺项检查

---

## 隐私说明

### 各功能的数据边界

| 主线 | 内容去哪 | 服务端是否落正文 |
|------|----------|------------------|
| **通知转发**（Webhook / 自建应用 / SMTP 邮件） | 用户自己配置的通道，直连目标 | 不经本项目任何服务器 |
| **幻念推送**（含转发到设备或 webhook） | 用户选定的那台幻念服务器（官方实例或自部署） | **否（不保存明文正文）** —— 未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除；其余只存投递元数据（契约 `privacy.serverStoresBodyPlaintext = false`） |
| **远程控制**（已配对设备之间） | 同幻念推送；指令、回传内容与回执经选定服务器中转，回传内容与回执保存在双方消息历史 | **否** —— 指令正文加密传输，凭据与指令正文均不进审计 |
| **可选账号体系**（默认不启用） | 仅在用户主动注册、登录并绑定设备后，账号资料、设备绑定与状态快照保存在所选服务器（官方实例或自部署）的独立账号库；仅用户主动更换头像时上传压缩后的头像图片（服务端完整解码校验并统一重编码为 JPEG 后入库）；开启网页归档的设备会另行上传归档内容 | **仅网页归档（服务端加密落库）** —— 归档用 `ENCRYPTION_KEY` 派生子钥 AES-256-GCM 加密（非端到端加密，服务端可解密供解锁后只读展示）；头像在服务端完整解码校验并重编码为 256×256 JPEG（≤64KB，丢弃 EXIF 与尾随数据）后静态保存，不做端到端加密；其余通知正文不落账号库 |
| **旁路唤醒（通知门铃）** | 仅本机比对来源应用与关键词，命中后静默消除该通知并唤醒幻念取件 | **不经服务器** —— 不转发该通知、不写消息历史、不保存正文 |

⚠ **必须说清的两句**：幻念推送与远程控制会把内容发往**你选择的那台服务器**（官方实例或你自部署的那台）。这不是「数据零上传」—— 通知转发那条线才是零上传。区别在于**那台服务器由谁运行**：官方实例由我们运行，自部署则完全在你自己的基础设施内，两种形态下服务端都不保存明文正文。可选账号的**网页只读收信归档**则是用户显式开启的单独功能：内容加密存到所选服务器的账号库、服务端持有解密子钥（便于解锁后展示），不属于端到端加密。

### 数据采集声明

默认不收集：除按你配置的通道转发通知内容、经你选定的幻念服务器中转已配对设备消息，以及你主动注册 / 登录可选账号或开启网页只读收信归档外，应用不会自行收集或上传个人隐私信息。下列数据仅在对应功能中逐项开启并授予系统权限后，才会按已配对设备的指令读取并回传，或仅用于本地功能：

| 数据类型 | 是否采集 / 外发 | 说明 |
|----------|------------------|------|
| **通知内容** | ⚠️ 取决于你启用的功能 | 默认在本机监听、过滤与转发，经你配置的通道发往你指定的目标；旁路唤醒只在本机比对，不转发该通知、不写入消息历史、不保存正文；幻念链路服务端不保存明文正文，未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除 |
| **最近通知原文** | ⚠️ 仅 L2 远程读取 | 仅逐项授权 `notifications:report` 后，才按已配对设备指令回传最近 1–20 条通知；回传内容与回执经中转服务器送达发起设备并存入双方消息历史，服务端不落明文正文 |
| **通讯录 / 通话记录** | ⚠️ 仅远程执行时 | 普通转发链路不读取；只有在「可被远程读取的内容」中逐项开启并授权、且收到已配对设备的远程指令时，才按关键词检索并把结果（仅姓名与号码 / 时间、方向、对方、时长）回传给发送方；服务端不落正文 |
| **短信** | ⚠️ 取决于你开启的功能 | 开启短信监听时用于通知转发 / 验证码识别；远程按关键词搜索短信仅在开启短信监听、逐项授权且收到已配对设备指令时发生；服务端不落正文 |
| **相机 / 定位** | ⚠️ 仅远程执行（扫码配对也会用相机） | 定位只在「位置」开关开启并授权后，收到指令时立刻获取当前经纬度、高度、精度与地址并回传（实时定位失败才回落最近一次已知定位）；相机用于扫码配对，以及逐项授权后收到「拍一张」指令时拍照回传（需应用处于前台可见）；结果回传给已配对设备，服务端不落明文正文 |
| **已安装应用列表** | ❌ 不上传 | 仅在本机用于应用筛选、规则适用应用、远程触发应用清单与旁路唤醒门铃应用选择；无权限时给出系统设置引导 |
| **设备标识** | ⚠️ 仅崩溃上报开启时 | Bugly SDK 用于设备去重统计；崩溃上报默认关闭 |
| **崩溃信息** | ⚠️ 仅崩溃上报开启时 | 用户主动开启后才通过 Bugly 收集崩溃堆栈 |
| **幻念投递元数据** | ✅ 是 | 发件人地址码、消息类型、时间、投递状态；**不含明文正文**（未送达期间正文在服务端加密暂存、最长保留 7 天，送达或到期立即删除）；配对关系与授权清单存在被投的那台设备上，不在服务端 |
| **可选账号信息** | ⚠️ 仅主动注册 / 登录后 | 仅在用户主动注册、登录或绑定设备时发送到所选站点独立账号库：用户名、邮箱、密码哈希（scrypt）、会话 Cookie（`fn_account_sid`，HttpOnly，7 天有效）、TOTP 密文与恢复码哈希（启用时）、登录风控与安全审计（事件、时间、IP、UA，最多保留 90 天，不含密码/令牌明文）、设备绑定与状态快照；不注册不使用、不上传 |
| **可选账号头像** | ⚠️ 仅主动更换头像后 | 头像属于可选功能；默认使用本地生成的首字母头像，不上传任何数据；只有用户主动选择图片更换头像时，图片才会先在设备或当前浏览器本地压缩（不超过 256×256、64KB），随后上传；服务端完整解码校验（单边 ≤1024px、≤100 万像素）并统一居中裁剪重编码为 256×256 JPEG（≤64KB，丢弃 EXIF 与尾随数据）后静态保存在当前所选站点的服务端账号数据库中（非端到端加密），用于本人在该站点账号下多端展示；不同站点之间不互通；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像 |
| **网页归档通知内容** | ⚠️ 仅设备开启归档且账号绑定后 | 开启归档的设备把通知标题 / 正文 / 应用 / 包名 / 时间加密上传到所选站点账号库（AES-256-GCM，服务端派生子钥，非端到端加密，服务端可解密）；默认保留 7 天、每账号最多 200 条（实例可配 1–90 天 / 1–1000 条）；网页个人中心需邮箱验证码或 TOTP / 恢复码解锁后只读查看；不开启归档不上传 |

> ⚠️ **可选账号与卸载**：可选账号数据保存在所选账号站点的独立账号库，各站点/实例互不共享。卸载应用只清除本机数据和本地登录状态（含本机头像缓存），不会注销账号或删除服务端设备绑定、状态快照、头像与归档；请在官网个人中心解绑设备或自助注销。退出登录会清理当前账号在本机的头像缓存；更换头像、恢复默认头像与注销账号时，服务端图片与本机缓存按对应规则删除。注销会清理账号、会话、绑定、状态快照、头像与归档，仅按隐私政策保留最多 90 天的安全审计记录（含事件、时间、IP、UA 与摘要，不含密码/令牌明文）。

### Bugly 崩溃上报（默认关闭，需用户同意）

- **默认状态**：关闭。应用冷启动**不会初始化** Bugly SDK，不出网；仅在「更多 → 崩溃上报」开关开启（视为用户同意）后才初始化
- **用途**：仅用于收集崩溃信息，帮助开发者快速定位与修复
- **采集内容**：崩溃堆栈、应用版本号、系统版本、设备型号、CPU 架构
- **日志保护**：release 构建通过 R8 移除全部调试/信息级日志；日志输出不含通知标题、短信正文、验证码、号码等敏感内容
- **数据去向**：上传至腾讯 Bugly 服务器（[https://bugly.qq.com](https://bugly.qq.com)），仅开发者可访问
- **Bugly 不采集**：通讯录、短信内容、通知内容、位置信息等任何个人隐私数据
- **如何关闭**：关闭「更多 → 崩溃上报」开关即可；因 SDK 无反初始化能力，关闭在下次冷启动后完全生效
- **合规依据**：上述范围按《个人信息保护法》(PIPL) 最小必要原则披露；未开启开关前不发生任何数据出网

### 分发渠道说明

本应用包含 `RECEIVE_SMS` / `READ_SMS` / `REQUEST_INSTALL_PACKAGES` 等敏感权限（短信通知识别转发与应用内更新为其核心功能），不符合 Google Play 政策对短消息类权限的发行要求，因此**不通过 Google Play 分发**，采用官网与 GitHub Releases 等自有渠道分发 APK。安装前请从可信渠道获取安装包。

---

## 常见问题与排错

### 通知收不到？

1. 通知访问权限是否开启
2. 电池优化是否忽略
3. 前台服务是否运行
4. 厂商自启动 / 后台权限是否开启
5. Webhook URL 是否正确（可在设置页测试）
6. 应用筛选 / 关键词过滤是否把通知过滤了

### 幻念推送连不上？

1. 「更多」页选的服务地址是否是当前网络可达的那一套（中国 / 全球两套）
2. 设备自登记是否成功（幻念推送页能看到自己的身份）
3. 对端是否在你的**配对名单**里、且已勾选"允许转发"
4. 证书与系统时间是否正确（签名对时间敏感）

### 幻念推送消息延迟？

1. **先确认服务端是单进程**：`pm2 ls` 里 `update-server` 只能有一条；启动日志出现 `[single-instance] 检查通过`。误开 `pm2 start ... -i N` 时新版本会拒绝启动并点名，按日志里的命令改回 fork 模式
2. 手机是否已加入**电池优化白名单**、并允许**自启动**（小米 / 华为 / OPPO 等需要在厂商管家里单独开；收件页顶部会显示豁免状态）
3. 门铃健康时，服务端会在建流时补一次唤醒、客户端在连接状态变化时重排定时器，兜底轮询是 **60 秒**；正常端到端应在数秒内
4. 仍可能变慢的两类：网络切换 / NAT 超时后的重连窗口（最多约 60 秒）；系统把进程**真正冻结**（此时连闹钟也不会执行，只有厂商白名单能缓解）
5. 调试版可抓 `adb logcat | grep -E "fnthink|SSE"`，看延迟前是否出现 `SSE 流断了` / `SSE 超过`

### 远程控制指令没反应？

1. 接收端是否授予了对应档位（L1 只读基础状态查询配对即有；L2 逐条勾选；L3 默认全关）
2. L3 是否带了高级密钥或 TOTP —— **L3 必须带其一**；L1 查询无需凭据，但只接受六项封闭词表内、不带参数的查询
3. 延时窗口内是否被取消（状态栏或顶端横幅都可撤销）
4. 指令里的 item / action 是否在封闭词表内（L1 六项 / L2 十项可见动作 / L3 七项设置；不在表内一律拒，回执里会写明）
5. 涉及读取本机数据的动作（短信 / 通话记录 / 通讯录 / 最近通知原文 / 立刻定位 / 拍照）是否已在接收端逐项开启并授予系统权限；短信搜索还需已开启短信监听，拍照需应用处于前台可见

---

## 贡献

欢迎提交 Issue 和 Pull Request！

- 贡献指南：[CONTRIBUTING.md](CONTRIBUTING.md) · [English](CONTRIBUTING-en.md)
- 安全政策：[SECURITY.md](SECURITY.md) · [English](SECURITY-en.md)
- 行为准则：[CODE_OF_CONDUCT-zh.md](CODE_OF_CONDUCT-zh.md) · [English](CODE_OF_CONDUCT.md)

## 许可证

本项目基于 [Apache License 2.0](LICENSE) 开源，并附带 [NOTICE](NOTICE)（第三方组件声明）。由 MIT 改为 Apache-2.0 的生效日期与范围见 [LICENSE_CHANGE.md](LICENSE_CHANGE.md)。