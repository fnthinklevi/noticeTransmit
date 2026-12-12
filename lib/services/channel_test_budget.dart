/// 「测试这一发」的 Dart 侧上限（三族测试按钮共用一个值，R15-C）。
///
/// 为什么必须有（T112 ①）：原生那一发可能**永不回话** —— Activity 被系统回收 / 重建时
/// 协程连同 `MethodChannel.Result` 一起消失，引擎 detach 时回包还会被 `FlutterJNI`
/// 就地丢弃并只写一条日志。Dart 的 `await` 既不完成也不抛，界面就永远停在「发送中」。
/// 上限只负责**收场**：失败也要复位、也要有话。
///
/// 取 90 秒是**宽过**原生那一发的预算（webhook 单次 15s × 3 次 + 退避 ≈ 50s；应用通道
/// 换 token + 发消息 ≈ 30s；SMTP 连接 / 读 / 写各 15s ≈ 45s）：掐太紧会把"其实还在发"
/// 的通道判成失败，那是拿一个新谎换掉旧谎。
///
/// 探测那一发另有上限（`ChannelProbeService.kProbeBudget`）：它不挂界面状态，60 秒足够。
const Duration kChannelTestBudget = Duration(seconds: 90);
