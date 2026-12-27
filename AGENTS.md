# AGENTS.md — 本仓库的 Agent 工作约定

> 说明：本文件是仓库级 Agent 约定，文件名用业界通行的 **`AGENTS.md`**（复数、全大写）。`agent.md` / `Agent.md` 这类写法多数工具不会自动读取，请不要另建同名变体。
> 适用对象：任何在本仓工作的 agent（Claude Code / Codex / Cursor / 豆包 等）以及接手维护的人。
> 本文件只写「怎么干活」，项目技术事实以 `docs/base/base.md` 为准。

---

## 0. 开工前先读什么

1. 本文件（`AGENTS.md`）。
2. `docs/base/base.md` —— 技术底座**主册**：技术栈、架构、MethodChannel 清单、数据库 schema、开发与构建规范、标准发版流程（§10.2）、测试基线（§12.3）、部署（§14）。
3. 需要知道「这件事以前怎么处理的、踩过什么坑」时，读 `docs/base/base_audit.md` —— 批次**审计分册**：编号自 51 起（最新编号以册头为准）的批次条目 + 13 条版本校准说明，开头有「编号索引」（编号 → 日期 → 主题），先查索引再翻正文。
4. 待办与路线图三件套（都在 `docs/todo/`，规则见 §1 第 7 条与 §4）：
   - `docs/todo/todo.md` —— **唯一待办入口**（只留未完成：现在能做 / 等拍板 / 等真机），开工先看它；
   - `docs/todo/roadmap.md` —— 路线图**当前态**（近期决策与归档指针 / §1 定稿架构决策 / §2 少量遗留活跃项 / §3 以 `todo.md` 为准的推进顺序指针）；旧 T 大表、原 §2.1 设备复验盘点与历史过程在 `roadmap_history.md`；
   - `docs/todo/roadmap_history.md` —— **历史归档**（原 §6 执行记录、原 §7 版本记录、旧版整份快照、原 §2 全文、原 §2.1 设备复验盘点、已完成任务索引、2026-12-19 瘦身前 roadmap 快照）；日常不追加流水，只查历史或归档当前态快照时进这份。
5. 专项手册：`docs/server_deploy_and_update_guide.md`（服务端部署/更新）、`docs/cert_rotation_runbook.md`（证书轮换）、`docs/release_regression_matrix.md`（发版回归矩阵）。
6. 专题方案 / 清单（都在 `docs/` 同级，按任务查）：`docs/core_paths_verification.md`（核心链路验证清单）、`docs/fnthink_bypass_wake_guide.md`（旁路唤醒实施指导）、`docs/liquid_glass_implementation.md`、`docs/fnthink_delay_fix_plan.md`、`docs/fnthink_message_loss_audit.md`、`docs/prd/` 等。

**冲突优先级**：代码 / 配置 / 测试的现读结果 **>** 本文件 **>** `base.md` 的陈述。文档与代码不一致时以代码为准，并在同一批里把文档改对（别只留一句"文档过时了"）。

> 两册 base 文档与 `docs/todo/` 三件套都在 `.gitignore` 的 `docs/*` 范围内，**不入 git、禁止上传 GitHub**，但仍必须在本机维护 —— 看不到它们在 `git status` 里，不等于可以不更新。

---

## 1. 七条硬规矩（每次都适用）

1. **完成重大任务或发版前，必须更新两个文件**：`docs/base/base.md`（主册）**和** `docs/base/base_audit.md`（审计分册）。缺任何一个都不算完成。
   - 主册：只改技术事实 / 流程 / 结构 / 版本号 / 元信息，**不追加批次条目**。
   - 审计分册：本次工作的审计条目**只追加**到末尾，编号在原最大编号上 +1（以 `base_audit.md` 册头/末尾现读为准），首行格式沿用 `（N）**标题（日期）= 主题**`；同时在文首「编号索引」表末尾补一行。
2. **每完成一个任务或一处修复，当场 `git commit`，不留未提交改动。** 一项工作一次提交，不要把多件事攒在一起。
3. **结论必须来自现读证据**（跑测试 / 读源码 / grep / 实跑命令），不接受"应该没问题"。
4. **提交只带本任务的路径**：`git add -- <paths>` 或 `git commit -- <paths>`。工作区可能同时有别的队列/会话的在途改动，**不裹进自己的提交、不 checkout/restore 别人的文件**；`git status --short` 里出现的无关改动在交付说明里点明即可。**不 push**，除非用户当次显式授权（授权是按次、按分支的，不是常驻）。
5. **临时文件不落仓库、不入暂存区**：脚本 / 日志 / 中间稿只写 `.tmp_local/`（已被 `.gitignore` 忽略）或系统临时目录，禁止放在受跟踪的目录或仓库根；禁止 `git add` 任何临时文件。用完即删，确需留档的就在交付说明里写明路径。
6. **冒烟 / 集成测试只准用模拟器，禁止真机**：`flutter test integration_test/...`、`release_emulator.sh` 等会在设备上安装 debug/test 包。**即使 `flutter devices` 看到真机在线，也必须显式走模拟器**（先 `flutter emulators --launch <id>`，再用 `-d emulator-...`）；只有用户当次明确说「可以用真机」才例外，不能把「真机连着」当成许可。原因：真机上的生产包是 release 签名，同包名 debug/test 包签名不同，Android 会先卸载生产包 ⇒ `/data/user/0/com.fnthink.notice` 连同通知历史、配置一起被清空（2026-12-13 已发生过一次，5224 条历史丢失）。本地要装测试包时，优先用仓库已有的 `-PnoticeTestAppIdSuffix=.devtest` 隔离包名。
7. **每次会话按需维护六份治理文档**：开工读 `AGENTS.md`、`docs/base/base.md` / `base_audit.md` 与待办三件套；收尾前按 §4「六份治理文档的职责边界」逐项检查并更新受影响者 —— 规则/流程变了改 `AGENTS.md`；技术事实/版本/结构变了改 `base.md`；完成任务或修复写 `base_audit.md`；待办增删改只动 `todo.md`；影响定稿架构决策 / 封存遗留活跃行才同步 `roadmap.md`；只有 `roadmap.md` 当前态大改/瘦身归档旧版快照或归档指针失效时才动 `roadmap_history.md`（原有历史原文不改、日常流水不追加）。只改 `todo.md` 不算完成检查；事实不复制，只互相引用。

---

## 2. 项目是什么

Android 端「通知推送助手」：监听通知栏消息 → 规则引擎过滤/聚合 → 推送到企业微信、钉钉、飞书、邮件、Telegram、Bark、幻念推送等通道；配套一个 Node.js 更新/分发服务端与官网。Flutter 负责 UI 与服务层，Kotlin 负责通知监听、通道发送、保活与原生能力，MethodChannel 双向通信。

关键目录：

| 路径 | 内容 |
|---|---|
| `lib/` | Dart：`pages/`（页面）、`services/`（服务层，业务主体）、`models/`、`widgets/`、`database/`、`l10n/` |
| `android/app/src/main/kotlin/com/fnthink/notice/` | Kotlin：`channels/`（9 Handler + `ChannelDispatcher`，另含 worker/engine 独立通道，共 154 个方法）、服务、保活、通道发送 |
| `android/app/src/test/` | Kotlin 单测（含大量**读源码文本**的静态契约守卫） |
| `server/` | Express 5 服务端 + `public/`（官网/后台静态页）+ `protocol/fnthink-v1.json`（跨端契约单一真值）+ `tools/`（头块 stamp / manifest） |
| `packages/fnthink_push/` | 幻念推送协议的共享 Dart 包 |
| `test/`、`integration_test/` | Dart 单测 / 模拟器全功能闸门 |
| `.github/workflows/`、`.github/scripts/` | CI 与本地发版脚本（`release_local.sh` / `release_emulator.sh` / `check_format.sh` / `check_version_consistency.sh`） |
| `docs/base/` | 主册 `base.md` + 审计分册 `base_audit.md`（本地维护，不入库） |
| `docs/todo/` | `todo.md`（唯一待办入口 / 行动队列）/ `roadmap.md`（路线图·当前态）/ `roadmap_history.md`（历史归档）（本地维护，不入库） |

版本基线（以现读为准，别照抄）：Flutter 3.50.4 / Dart 3.14.4、AGP 9.5.3 / Gradle 9.9.4 / Kotlin 2.5.0、JDK 21、Node 24 LTS、minSdk 24 / targetSdk 37、DB schema v32 / 12 表。

---

## 3. 常用命令（Windows / PowerShell；bash 脚本走 Git Bash）

```powershell
# Dart 单测（改 lib/ test/ 后）
flutter test
flutter test test/xxx_test.dart   # 单文件

# 改了 ARB 必须重生成 gen-l10n 产物（lib/l10n/app_localizations*.dart）
flutter gen-l10n

# 集成/冒烟：必须模拟器（见 §1 第 6 条），禁止 -d 真机序列号
# CI（integration_test.yml）两个 job 都跑 API 34 基线 + API 37（targetSdk 37）；
# 注意 API 37 的 SDK 包名是 android-37.0（没有 android-37），CI 矩阵里写 '37.0'
flutter emulators --launch ci_api34_pixel6
flutter test integration_test/smoke_test.dart -d emulator-5554
# CI 的模拟器带 -camera-back none：扫码只覆盖降级分支；真实相机预览/解码仍用带模拟摄像头的本地 AVD 验

# Kotlin 单测（改 android/ 后；gradlew 在 android/ 下）
cd android; .\gradlew.bat :app:testDebugUnitTest; cd ..

# 静态分析（判据：No issues found!；CI 是 --fatal-infos，error/warning/info 全红）
flutter analyze --fatal-infos

# 三路格式闸门：dart format(lib,test) + ktlint + prettier；--fix 就地修
& "d:\Program Files\Git\bin\bash.exe" .github/scripts/check_format.sh

# 版本号/构建号一致性（pubspec / update_manager.dart / MainActivity.kt / 两站清单；
# 开发期构建号允许比清单大，发版闸门才要求回齐）
& "d:\Program Files\Git\bin\bash.exe" .github/scripts/check_version_consistency.sh

# 服务端 HTTP 契约测试（仓库根没有 package.json，必须在 server/ 下跑）
cd server; npm test; cd ..

# 改了 server/ 或手工发版前：头块 stamp → 清单 → 复核，并与代码同批提交
# 版本来源：SERVER_VERSION → --version → 根 pubspec.yaml 版本（去 +N）→ 清单兜底，不取 git tag；
# release_local.sh 阶段 0.5 每次发版自动统一盖章
cd server; npm run server:stamp; npm run server:manifest; npm run server:verify; cd ..

# 本地半自动发版（构建 4 包 + 纯净度/版本号/模拟器闸门 + 回填两站清单）
& "d:\Program Files\Git\bin\bash.exe" .github/scripts/release_local.sh A.B.C

# 失败续跑：生产代码与版本未变时复用已有四包（仍跑阶段 4/5 全量自检与纯净度/版本验证）
# 只修失败阶段/AVD、不整轮重跑；分层与单项补跑命令见 docs/base/base.md §10.2「失败分类、断点续跑与并行执行」
# （Git Bash 写法：RELEASE_REUSE_BUILD=1 bash .github/scripts/release_local.sh A.B.C）
$env:RELEASE_REUSE_BUILD="1"; & "d:\Program Files\Git\bin\bash.exe" .github/scripts/release_local.sh A.B.C; Remove-Item Env:RELEASE_REUSE_BUILD
```

口径要点：
- **构建号是「第几次构建」，每次构建都 +1**：`pubspec.yaml` 的 `+N` 不跟版本号走 —— 不论构建原因（本地调试、真机验证、CI、发版包、`flutter run` 装机包），**每次构建前把 `+N` 加 1**，构建出的包就带这个号；只增不减，不因版本号重置（`1.6.10` 之下可以是 `+190`、`+191`……）。**但同一轮出包只加一次**：一次发版要打 4 个架构包，四个包必须带同一个 `versionCode`（`latestBuild` 只有一个数，四个包号不同会让装不同架构的用户互相「永远差一版」）；调试 / 真机装机包每构建一次各 +1。同批改两处回退常量 `lib/update_manager.dart` 的 `_fallbackBuild`、`MainActivity.kt` 的 `FALLBACK_BUILD`（`getAppVersion` 失败时界面读它们）。发版就发最后一轮构建出的那个号，**不再单独「为发版 +1」**。
- **构建号与站点清单允许暂时脱节**：`server/data/version.cn.json` / `version.global.json` 的 `latestBuild` 是「已上架的最新包」，不随本地构建走，由 `release_local.sh` 发版阶段 3 按 pubspec 现值自动回填（旧 `version.json` 同理）。所以开发期 pubspec 比清单大若干是**正常状态**；CI `analyze` 的 Version consistency check 传 `--allow-build-ahead` 放行「pubspec build > 清单 build」但仍拦截版本/回退常量不一致，**只有发版闸门要求完全回齐**（`release_local.sh` 调脚本时不带此参数），别为了让检查变绿去手改清单。
- `server/` 头块里的 `@version` / `@fileVersion` **禁止手改**，由 `server:stamp` 生成；`@version` 取 `SERVER_VERSION` 环境变量 → `--version` 参数 → 根 `pubspec.yaml` 版本（去 `+N` 并补 `v`）→ 现有清单兜底，**不取 git tag**；`server:verify` 只判红、不自动改；`release_local.sh` 阶段 0.5 每次发版自动跑三连（42 个清单文件按当前发版版本统一 `@version`）。
- 服务端只能在本地/CI 跑 stamp / manifest；服务器上没有 `server/tools/` 与 `.git`。
- 公开文档不写死用例数 / 文件数 / LOC 等易漂移统计数字；需要时以测试或 CI 实际输出为准（原读数校平脚本已移除）。
- 单架构 APK 必须纯净：`FLUTTER_TARGET_PLATFORM` 与 `--target-platform` 同时给；融合包要先置空变量 + `gradlew --stop` 再显式传三平台。
- **本地发版模拟器五版本全覆盖**：`release_local.sh` 阶段 6 / 6.2 / 6.5 固定覆盖 `api24_pixel6`、`api31_pixel6`、`ci_api34_pixel6`、`flutter_emulator`（API 36）、`api37_pixel6`（能并行时必须并行分批跑，见下条）；单跑 `release_emulator.sh` / `release_matrix.sh` / `release_androidtest.sh` 默认 `ci_api34_pixel6`，指定 AVD 不存在直接报错、不回落第一个 AVD。`tools/t22_overlay_upgrade.sh` 启动模拟器后按 `adb emu avd name` 对齐 serial（不再写死 `emulator-5554`）；涉及迁移/配置/密钥改动的发版五台 AVD 全跑，纯业务改动按原约定只在默认 AVD 留档；`tools/t09_stamp.dart` 真实盖章固定 `ci_api34_pixel6` 一次。
- **能并行的必须并行跑**：发版/测试/检查中互不依赖、不共享可写状态的任务（如五台 AVD 的阶段 6 / 6.2 / 6.5、独立的测试/检查）不再逐台逐项串行；并行时用独立 worktree/构建目录、独立日志与独立模拟器 serial，避免共用构建缓存或产物；受本机 CPU/Gradle 构建能力限制并发度控制在 2–3 路（4 路同时 Gradle 构建易争抢导致单用例 1020s 超时，改为 2 路并行分批）；必须等待并汇总每路退出码/日志，任一失败按失败分类只补失败项/失败 AVD，已绿项不重跑、闸门不可省略；完整口径见 `docs/base/base.md` §10.2「失败分类、断点续跑与并行执行」第 6 条。

---

## 4. 代码与文案规范（最容易被判红的几条）

- **中英双语必须同批**：任何新增 UI 文案都要在 `lib/l10n/arb/` 的中英两套 ARB 里同时加 key（逐 key 同步，漏翻由一致性脚本拦截）；官网新增中文文案必须在 `server/public/i18n.js` 登记英文词条（`tools/check_site_i18n.py` 守卫）。
- **区域称谓统一「中国 / 全球」**：中英文界面文案、注释、官网与公开文档统一用「中国 / 全球」（English: China / Global），不要使用其他地域替代说法。
- **升级不得改用户设置**：新版本只允许在配置项不存在时写默认值；改键名必须带旧值迁移；结构化配置新增字段要向后兼容。发版前做一次真机覆盖升级自检（见 §10.2「升级设置保留要求」）。
- **静态守卫读源码文本**：Kotlin 侧大量测试断言源码里的精确子串。不要为了"格式好看"重排这些调用点，否则测试红的是语义假象。
- **数据库迁移只向前兼容**：schema 变更走 `onUpgrade` 增量迁移，不许重建空库、不许丢历史记录；迁移脚本要有测试。
- **契约单真值**：跨端字段以 `server/protocol/fnthink-v1.json` 为准，客户端/服务端/向量表三处断言；不要在一端"顺手"改名。
- **公开文档不许引用不入库的 `docs/*`**：README / README-en / CONTRIBUTING / server/README 里别写 `docs/...` 链接（`deploy_hygiene_guard_test.dart` 守卫，写了就是死链）；内部文档只在本地文档之间互引。
- **MethodChannel 双端契约**：新增 / 删除方法要同时改 Kotlin Handler 与 Dart 调用方，并同步 `test/services/channel_method_parity_test.dart` 的总数（154）与按域分布；漏登记必红（方向 1：Dart 调用了 Kotlin 没定义 = 运行时 `MissingPluginException`）。
- **注释与文档写事实**：写明「为什么」和踩过的坑；不确定的数字先跑命令再写。
- **六份治理文档的职责边界（每次会话开工读、收尾按需更新）**：
  - `AGENTS.md`（入库）：**工作规则与入口**。只写怎么干活、常用命令、硬规矩与文档职责；流程/规则变化时更新；不写技术细节、任务清单与历史流水。
  - `docs/base/base.md`：**技术事实主册**。只写技术栈、架构、契约、DB schema、构建/发版/部署、测试基线；技术事实或版本变化时更新；不写待办与过程流水。
  - `docs/base/base_audit.md`：**交付审计账本**。每次完成任务/修复后追加一条并补索引行（纯问答/讨论无交付不写）；不写未来计划与待办。
  - `docs/todo/todo.md`：**唯一行动队列**。新需求/缺陷/待办只进这里（现在能做 / 等拍板 / 等真机授权），完成即删；结论进 `base_audit.md`；不写技术事实和历史过程。
  - `docs/todo/roadmap.md`：**当前态路线图**。只留仍生效的定稿架构决策、少量封存遗留长期项（§2，≤20 行，不接收新任务，新事项只进 `todo.md`）与归档指针；§3 只保留「推进顺序以 `todo.md` 为准」，不复制行动队列；原 §2.1 设备复验盘点已归档 `roadmap_history.md`，当前等真机/授权行动只登记 `todo.md` §3。仅在定稿架构决策或封存遗留活跃行变化时同步。
  - `docs/todo/roadmap_history.md`：**历史归档**。保存原 §6/§7、旧版快照、原 §2 全文、原 §2.1 设备复验盘点、已完成索引、瘦身前快照；原有历史原文不改，日常流水不追加；仅当前态大改/瘦身时归档被替换的旧版 `roadmap.md` 快照并更新顶部目录，或归档指针失效时只修正指针。
- **待办 / 路线图三件套的写法**（`docs/todo/`，2026-12-19 整理并瘦身）：
  - `todo.md` 是**唯一待办入口**，只留未完成项（`[ ]`）。做完一条**就从 todo 删掉**，结论写进 `docs/base/base_audit.md` —— 不要在 todo 里留 `[x]` 已完成区。
  - `roadmap.md` 只留**当前态**（§0 指针与近期决策 · §1 定稿架构决策 · §2 少量遗留活跃行 · §3 以 `todo.md` 为准的推进顺序指针 · §4–§8 归档占位）；正文写「→ §6」「§7」指 `roadmap_history.md` 同名小节。
  - **不再往顶部贴「上一版（第 8.xxx 版：…）」累积链**；一次更新要记过程就写 `docs/base/base_audit.md`。
  - `roadmap.md` 的 §2 若保留任务表：只列当前仍活跃的少量行（任务行 ≤ 20），每行 **4 格 + 行尾收尾竖线 + 一条任务不折行**（`test/architecture/roadmap_table_shape_guard_test.dart` 读的就是 `docs/todo/roadmap.md` 的 §2；格内竖线写 `\|`）；单行控制在 ~1500 字符内，别把整段过程塞进状态格。

---

## 5. Git 提交规范

- 提交信息用**中文**，一行说清「改了什么、为什么」，必要时带审计编号前缀。
  常见样式：`R107：B17 —— 两把尺的取舍改成「留两把」，并把缺的那条兜底写进注释`、`发版脚本：接上服务端版本清单闸门`、`格式收口：xxx 按 Prettier 整理（零逻辑变化）`。
- **一次提交一件事**；"格式化全仓"与"逻辑修改"分开提交，保证 diff 可审。
- 只提交本任务文件（见 §1 第 4 条）；提交前 `git status --short` 自查。
- 禁止：`git reset --hard`、`git checkout -- .`、强推、改写已推送历史、未经授权 push、提交密钥/`.env`/恢复码/内部文档。
- 若某文件被 `.gitignore` 忽略（如 `docs/base/*`、`docs/todo/*`、`update.md`），改动只在本机生效 —— 仍要改，并在交付说明里写清"未入库"。

---

## 6. 发版（详见 `docs/base/base.md` §10.2，这里只列不可跳的闸门）

发版、重打 APK 等关键动作**先向维护者确认再执行**。发版前**必须**完成，任何一项红都不许发：

1. 版本号/构建号同步（`pubspec.yaml` / `lib/update_manager.dart` / `MainActivity.kt` / 两站清单 `server/data/version.cn.json` + `version.global.json`；构建号取发版前最后一次构建的号，由发版阶段 3 自动回填，旧 `version.json` 只剩兜底身份），README 徽章同批。
2. 服务端版本统一：`release_local.sh` 阶段 0.5 自动执行 `server:stamp` + `server:manifest` + `server:verify`（版本取根 `pubspec.yaml`，42 个清单文件头块与清单统一为本次发版版本）；手工发版或改了 `server/` 仍跑三连并与代码同批提交。
3. `check_format.sh` 三路绿、`flutter analyze --fatal-infos` 零问题。
4. 六套测试/闸门：`flutter test`、`gradlew :app:testDebugUnitTest`、`check_version_consistency.sh`、`npm test`、`server:verify`、模拟器全功能闸门（`release_local.sh` 阶段 6/6.2/6.5 在 5 台 AVD 上覆盖，能并行的按 2–3 路并行分批跑，不逐台串行）。
5. APK 纯净度 + `aapt` 版本号逐个核对；两站清单回填真实 fileSize / sha256（旧 `version.json` 同步兜底）。
6. `update.md` 中英条目（中文在前、`---` 分隔、英文逐条对应）；「更新内容」弹窗的发版前确认（§10.2 步骤 8.1）。
7. **更新 `docs/base/base.md` 与 `docs/base/base_audit.md`**（§10.2 步骤 12）：主册改版本号/文档版本/技术栈新增项；审计分册追加本批条目 + 索引一行。
8. 检查所有对外 markdown 是否过时；本地 `release_local.sh` 机械步骤全部通过后，**必须先 push 本版本所有提交到远端分支**（`git push origin <当前分支>`，确认远端已包含本版本全部提交），**再** `git tag vA.B.C && git push origin vA.B.C` 触发 GitHub `Build Release APK` CI（手动 `workflow_dispatch` 同样必须先 push 本版本提交；禁止只推送 tag 而本版本提交代码尚未 push）。本地 `release_local.sh` 不推 tag、不触 CI。

---

## 7. 重大任务 / 发版的"完成"定义

一项工作只有在同时满足下面全部条件时才算完成，否则如实说明未完成的部分：

- [ ] 代码/文档改动已落盘，且**只含本任务文件**；
- [ ] 相关闸门实跑过（至少覆盖改动面：Dart / Kotlin / server / 文档），并贴出关键读数；
- [ ] `docs/base/base.md` 与 `docs/base/base_audit.md` **都已更新**（重大任务或发版场景；审计条目编号续接、索引补行）；
- [ ] 已 `git commit`，工作区无本任务遗留改动；
- [ ] 交付说明里写清：改了什么、验证证据、未做什么、哪些文件因 gitignore 未入库。
