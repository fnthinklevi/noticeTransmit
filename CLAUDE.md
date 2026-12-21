# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

@AGENTS.md

<!-- 上面的 @AGENTS.md 是仓库级硬约定（七条硬规矩、常用命令、发版闸门、文档职责），必须遵守。本文只补充跨文件才能看清的整体架构。 -->

## 系统全貌

同一个 App + 服务端承载三条产品线：

1. **通知转发** —— Android `NotificationListenerService` 捕获通知 → 过滤/规则 → Webhook / 企业微信·飞书自建应用 / SMTP 邮件 / 幻念推送通道。
2. **幻念推送（Fnthink push）** —— 两台配对设备之间的签名端到端投递；`server/` 只中转投递元数据、不存正文；跨端协议共享在 `packages/fnthink_push`。
3. **远程控制** —— 已配对设备下发指令，分 L1（只读状态）/ L2（应用动作）/ L3（系统设置）三档，逐项授权、可撤销、带两段回执。

### 代码分布

| 位置 | 职责 |
|---|---|
| `lib/`（Dart） | 页面（`pages/`）、应用侧服务（`services/`）、模型、SQLite 访问（`database/`，`DatabaseHelper`）、国际化（`l10n/arb` → `flutter gen-l10n`）、更新器（`update_manager.dart` / `update_service.dart`）、幻念收件循环与远程执行的 Dart 半边。依赖注入统一走 `get_it`（`lib/di/service_locator.dart`）。 |
| `android/app/src/main/kotlin/com/fnthink/notice/` | 真正的后台引擎：`NotificationMonitorService`（监听前台服务 + 保活）、提取/过滤/规则求值（`NotificationProcessor` / `FilterEngine` / `RuleEngine` / `NotificationEngine`）、所有出站发送器与失败重试队列、短信/电话/电量/温度监听、桌面部件与开机广播、幻念原生 Worker 与常驻引擎（`Fnthink*Worker` / `FnthinkServiceEngine`）、`channels/` 下的 MethodChannel Handler。 |
| `packages/fnthink_push/` | 幻念协议的共享 Dart 包（send/receive kernel、contract、crypto），根包通过 path 依赖；它是独立 CI 闸门（`dart analyze --fatal-infos` + `dart test`）。 |
| `server/` | Express 5：版本更新分发 + 幻念中继 + 管理后台/官网静态页。`server.js` 只管进程生命周期；`lib/app.js` 挂路由；业务在 `lib/routes/*` 与 `lib/fnthink/*`；状态是进程内 Map + `server/data/*.json` 落盘，有单实例锁（多副本会让长轮询/SSE 分散、消息到设备不醒）。 |
| `third_party/` | vendored `sqflite_sqlcipher` 补丁；被 `analysis_options.yaml` 排除，形状由架构守卫钉住。 |

### 通知转发主链路（原生侧是权威，Dart 侧是 UI 与历史）

`NotificationMonitorService.dispatchPosted` 的顺序是契约，不要随手调换：

1. `FnthinkDoorbell.handle` —— 旁路唤醒（通知门铃），最先执行，命中即静默消除该通知并早退，不进入转发/历史。
2. `monitoringEnabled` 开关闸门。
3. `NotificationScreenGate` —— 亮屏且解锁时跳过，除非 `NotificationSourceClassifier` 判定为来电/短信来源。
4. 提取内容 + 厂商推送解析（小米/华为/OPPO/vivo/魅族推送包名还原真实应用）→ `DedupGate` 去重（只对常驻/低干扰静默通知，键为 `包名:tag:id` + 标题/正文/副标题指纹，内容变化才放行）。
5. `FilterEngine`（应用/关键词）+ `RuleEngine`（IF/THEN 规则，存于 `engine_rules` 表，语义与 Dart 规则测试器双端对照）。
6. `ChannelFanout` / `ChannelRouting` → 发送器由 `ChannelRegistry` 驱动：`WebhookSender`（`WebhookPayloadBuilder` + `TemplateEngine`）、`AppChannelSender`（企微/飞书自建应用）、`EmailSender` / `EmailRetryQueue`、幻念队列（`FnthinkFanoutQueue` / `FnthinkFanoutWorker`）、`SmsDispatcher`。
7. 发送结果经 MethodChannel 回传 Dart，由 Dart 写入 SQLite 历史与送达状态（`history_page*` / `main_page*` 展示）。失败按通道族进入原生重试队列（`RetryQueue` / `EmailRetryQueue`，由 `RetryQueueWake` 唤醒）。

短信有两条捕获链路（`SMS_RECEIVED` 广播为主 + `SmsObserver` ContentObserver 兜底，按内容指纹去重）；来电走 `PhoneCallReceiver`；电量（`BatteryMonitor`）与温度是独立规则族。保活栈：前台服务 + WakeLock（无 WifiLock）+ `BootReceiver` + 精确闹钟/WorkManager + 幻念常驻引擎/SSE 长轮询。

### MethodChannel 边界

- 主通道 `com.fnthink.notice/notification`，由 `MainActivity.configureFlutterEngine` 装配，`channels/ChannelDispatcher.kt` 按方法名依序分发给各域 Handler。继承 `ChannelScope(context)` 的 Handler 不依赖 Activity，也会注册进后台 `FnthinkServiceEngine`；继承 `ChannelHandler(activity)` 的才可跳系统页/申请权限。
- 另有不走分发器的独立通道：`FnthinkPresenceWorker`、`FnthinkFanoutWorker`、`FnthinkServiceEngine` 自己注册的回调。
- 方法总数与按域分布由 `test/services/channel_method_parity_test.dart` 锁定（现读期望 **154**，含 worker/engine 的 5 枚；`AGENTS.md` 里写的 153 已过时）。同一测试还断言「Dart 调用的方法名 ⊆ Kotlin 已定义」——新增/改名必须双端同步并更新该测试。

### 单一真值（改这里，不要改调用点）

- **Webhook 平台** —— `ChannelRegistry.kt` 的枚举 + 描述符行（host 识别、载荷、签名方案、发送方式、响应契约、正文上限、字段 schema）。原生管线已表驱动；表导出到 `android/app/src/test/resources/channel_descriptors.json` 供 Dart 表单与架构测试消费。
- **幻念协议** —— 单一真值 `server/protocol/fnthink-v1.json`，在客户端共享包 `packages/fnthink_push`、服务端 `server/lib/fnthink/`、跨端向量表 `protocol/fnthink-vectors-v1.json` 三处各断言一遍；不要只改一端字段名。
- **送达键** —— 原生线值（Webhook 枚举名 / 应用通道 `cfg.type` / `EMAIL` / `fnthink`）由 Dart `channelDeliveryKey` 归一；`routedDeliveryTypes()` 决定哪些通道建 `pending` 快照，避免备用通道永远停在「在途」。
- **数据库** —— `lib/database/database_helper.dart`（SQLite/SQLCipher，schema v31，12 张表）。`onUpgrade` 必须走增量 `_addColumnIfMissing()`、幂等、可重入；只改写存量数据的值也要升 `dbVersion`；`onUpgrade` 抛错会触发「备份原库 + 重建空库」。`_onCreate` 必须始终等于当前全量 schema。
- **密钥** —— `SecurePrefs` / `secure_storage_service.dart` / `fnthink_credential_store.dart`（AndroidKeyStore 背书）；Dart prefs 与原生配置的镜像由 `ConfigManager` 读取。
- **版本 / 构建号** —— `lib/update_manager.dart` 的 `_fallbackBuild` 与 `MainActivity.kt` 的 `FALLBACK_BUILD` 必须同批更新；站点清单是 `server/data/version.cn.json` / `version.global.json`；`server/` 文件头块的 `@version`/`@fileVersion` 只能由 `server:stamp` 生成。

### 读源码文本的静态守卫

`test/architecture/`（Dart）与 `android/app/src/test/`（Kotlin）里有大量直接 grep 源码文本的契约守卫（ import 顺序、单点定义、禁止重复实现、双端快照一致等；Dart 侧辅助在 `test/support/source_guards.dart`）。重构、改签名、挪调用点时这些测试可能以「语义假象」变红——先确认它守的是什么契约，再决定改代码还是改守卫，不要为过测试随意重排受守卫的调用点。

### 没写进 AGENTS.md §3 的常用命令

```powershell
# 单个 Dart 测试文件 / 单个用例
flutter test test/services/channel_method_parity_test.dart
flutter test test/xxx_test.dart --plain-name "用例名"

# 共享包 fnthink_push（独立门禁）
cd packages/fnthink_push; dart pub get; dart analyze --fatal-infos; dart test; cd ..

# 单个 Kotlin 测试类
cd android; .\gradlew.bat :app:testDebugUnitTest --tests "com.fnthink.notice.RuleEngineTest"; cd ..

# 单个服务端 Jest 文件
cd server; npx jest test/fnthink-contract.test.js; cd ..

# 解析根包 + 每个嵌套包（全仓 flutter analyze 前必须；见 .github/scripts/pub_get_all_packages.sh）
& "d:\Program Files\Git\bin\bash.exe" .github/scripts/pub_get_all_packages.sh
```

### 本地文档

`docs/base/base.md`（技术事实主册）、`docs/base/base_audit.md`（交付审计账本）、`docs/todo/*`（待办/路线图）都在 `.gitignore` 里、不入库，但按 AGENTS.md 必须在本机维护。深改前查 `base.md` 往往能省去重新踩坑；其陈述与代码/测试冲突时以代码/测试为准，并在同一批把文档改对。
