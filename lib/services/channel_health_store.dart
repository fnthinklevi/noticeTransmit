import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 一条通道最近一次探测的结果。
class ChannelHealth {
  const ChannelHealth({
    required this.reachable,
    required this.latencyMs,
    required this.probedAt,
    this.httpCode,
    this.okSuccesses = 0,
    this.failureKind,
  });

  final bool reachable;
  final int latencyMs;

  /// 毫秒时间戳（epoch ms）
  final int probedAt;

  /// webhook 探测有 HTTP 码；应用通道（换 token）与邮件（SMTP 认证）没有
  final int? httpCode;

  /// 探测失败的原因分类（原生 `ChannelHealthProbe.FailureKind` 的 wire 值，
  /// 如 `cleartext_blocked` / `timeout` / `dns` / `connect_refused` / `tls` /
  /// `invalid_url` / `other`）。可达时为 null。
  ///
  /// 为什么留着而不是只留一个 bool：原来原生把异常整个吞掉，界面只能说「不可达」；
  /// 而「明文 HTTP 被系统拒绝」与「网络抖动」完全是两回事，用户得能分辨（见 2.1 / R9）。
  final String? failureKind;

  /// 这是这条通道**连续第几次能当发送侧证据**的探测（不成立的那一次记 0）。
  ///
  /// ⚠ 「成功」不是"探通"：webhook 那一族只认 2xx/3xx（B15），401/405 是"端点活着、
  /// 这一发过不去"；没有 HTTP 码的族（应用通道换 token / SMTP 认证）已经走完一次认证，
  /// 可达即证据。
  ///
  /// 为什么由写记录这一侧算，而不是让原生自己数（原生确实数失败次数，见
  /// `ChannelAvailability.noteResult`）：探测结果只有写的那一次同时看得见旧值与新值，
  /// 而原生只在**有人来路由**时才读到这份记录 —— 在原生数"我见到几次成功"就等于把
  /// "通知来得勤不勤"混进证据里（同一串探测结果，通知多的设备切回快、通知少的永远切不回）。
  /// 唯一的消费者是自动切回判据（`ChannelRouting.RECOVERY_SUCCESS_COUNT`），
  /// 阈值住在那一侧，这里只报事实。
  final int okSuccesses;

  factory ChannelHealth.fromMap(Map<dynamic, dynamic> map) => ChannelHealth(
    reachable: map['reachable'] == true,
    latencyMs: (map['latencyMs'] as num?)?.toInt() ?? 0,
    probedAt: (map['probedAt'] as num?)?.toInt() ?? 0,
    httpCode: (map['httpCode'] as num?)?.toInt(),
    // 旧记录没这个字段 ⇒ 0（= 说不出连着几次，切回那一侧就当没证据）
    okSuccesses: (map['okSuccesses'] as num?)?.toInt() ?? 0,
    // 旧记录没这个字段 ⇒ null（= 说不出为什么不可达，界面按「只是不可达」处理）
    failureKind: map['failureKind'] is String
        ? map['failureKind'] as String
        : null,
  );

  Map<String, Object?> toMap() => {
    'reachable': reachable,
    'latencyMs': latencyMs,
    'httpCode': httpCode,
    'probedAt': probedAt,
    'okSuccesses': okSuccesses,
    'failureKind': failureKind,
  };
}

/// 通道健康度的**唯一**读写处（第 6 步）。
///
/// 之前是三份：webhook 页自己读 + 自己写 + 自己判 6h 时效；应用通道页自己读 + 自己写
/// （6h 判定根本没有，进页不探，见 ㉝ 的注释）；email 另用
/// `email_test_results` 一个 JSON Map（没有时间戳，所以永远说不出"多久以前"）。
/// 同一件事三份实现，表现就是三族通道的徽标行为互不相同、且没人说得清哪族是"对的"。
///
/// 键格式 `channel_health_<family>:<id>`：带 family 是因为三族通道各自有 id 序列，
/// 不带 family 时一旦 id 撞上（历史上有过 `wh_`/`app_` 前缀不一致的时期）徽标就会串台。
/// 旧格式 `channel_health_<id>`（不带 family，第 6 步之前的写法）**不迁移、只读穿**：
/// 键里的 id 就是那条通道自己的 id，所以按调用方的族解释即可，不需要猜 family
/// （靠 id 前缀猜会把 `app-h2` 这类命名判成 webhook）。下次探测自然写成新键。
class ChannelHealthStore {
  ChannelHealthStore();

  static const keyPrefix = 'channel_health_';
  static const legacyEmailMapKey = 'email_test_results';

  /// 超过这个时长就算过期：进页/回前台/每 30 分钟那一轮里，只有过了这个时长的会被重探。
  ///
  /// #183 按维护者口径从 6h 缩到 30min：徽标上挂着六小时前的"成功"不是状态，是历史。
  /// ⚠ 这一个数同时是**时效与主动周期**两件事（`main_page` 的定时器读的就是它）——
  ///    别再长出第二个「30 分钟」字面量，那会让"过期了但还没到下一轮"的空档回来。
  /// ⚠ 原生另有一把**更长**的尺（`ChannelAvailability.STALENESS_MS` = 6 小时，管"一条旧的
  ///    成功还能不能让这条通道继续参选"），它**不是**这一把 —— 两把尺的关系（原生不得更短、
  ///    两数不等时不许谎称一致）由 `test/architecture/channel_health_staleness_pair_test.dart` 钉住。
  static const staleness = Duration(minutes: 30);

  final Map<String, ChannelHealth> _entries = {};
  bool _loaded = false;

  static String keyOf(String family, String id) => '$keyPrefix$family:$id';

  /// 装载（幂等）。页面进页前由 splash 调一次，写过的条目会被同步进内存。
  Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().where((k) => k.startsWith(keyPrefix))) {
        final raw = prefs.getString(key);
        if (raw == null) continue;
        final health = _decode(raw);
        if (health == null) continue;
        _entries[key] = health;
      }
      _migrateEmailResults(prefs);
      _loaded = true;
    } catch (e) {
      debugPrint('ChannelHealthStore: 装载失败（徽标会暂时不显示）: $e');
    }
  }

  /// 读某条通道的最近结果；没有记录返回 null（页面据此"不显示徽标"）。
  ChannelHealth? of(String family, String id) {
    if (id.isEmpty) return null;
    // 旧键（不带 family）按键面原样读：id 本身就是那条通道的标识，
    // 归到哪个族由**调用方**决定，不靠 id 前缀猜。
    return _entries[keyOf(family, id)] ?? _entries['$keyPrefix$id'];
  }

  /// 是否该重新探测（没有记录，或记录超过 [staleness]）。
  static bool needsProbe(ChannelHealth? health, {DateTime? now}) {
    if (health == null) return true;
    final probedAt = DateTime.fromMillisecondsSinceEpoch(health.probedAt);
    return now == null
        ? DateTime.now().difference(probedAt) > staleness
        : now.difference(probedAt) > staleness;
  }

  /// 记一次探测结果（内存 + prefs）。失败只记日志：健康度是派生缓存，
  /// 写不进去下次再探就是，不该把保存/测试流程带崩。
  ///
  /// 顺手把 [ChannelHealth.okSuccesses] 算出来：连着的**发送侧证据**往上加、一次不算就归零
  /// —— 这一句必须在这里，因为"上一次是什么"只有写这一次的这里同时握得到两份值。
  ///
  /// [countsAsSendEvidence] 由原生探测回包交过来（webhook 那一族是
  /// `ProbeResult.countsAsSendEvidence()`：只认 2xx/3xx，401/405 不算）。**B15 的第二出口**：
  /// 切回判据（`ChannelRouting.RECOVERY_SUCCESS_COUNT`）读的就是这份计数 —— 这里若按
  /// [reachable] 记，凭据填错的主通道只要连着"探通"三次就会被自动切回来，而 `release()`
  /// 还会顺带清空发送侧的失败计数。调用点没交这个布尔时（手动测试那一发、其它族的探测）
  /// 按 [reachable] 记：那些要么是真请求成功、要么已经走完一次认证，可达本身就是证据。
  Future<void> record(
    String family,
    String id, {
    required bool reachable,
    required int latencyMs,
    int? httpCode,
    bool? countsAsSendEvidence,
    String? failureKind,
  }) async {
    if (id.isEmpty) return;
    final prev = of(family, id);
    // B15：数的是「连续第几次能当发送侧证据」，不是「探通了几次」。
    final hasSendEvidence = reachable && (countsAsSendEvidence ?? true);
    final health = ChannelHealth(
      reachable: reachable,
      latencyMs: latencyMs,
      httpCode: httpCode,
      probedAt: DateTime.now().millisecondsSinceEpoch,
      failureKind: reachable ? null : failureKind,
      okSuccesses: !hasSendEvidence
          ? 0
          // 失败那一次已经把计数写成 0 了 ⇒ 这里只需要问"有没有前一份记录"，
          // 再判一次 `prev.reachable` 是同一件事写两遍（还会让人以为 0 不是从失败来的）。
          : (prev == null ? 1 : prev.okSuccesses + 1),
    );
    final key = keyOf(family, id);
    _entries[key] = health;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(health.toMap()));
    } catch (e) {
      debugPrint('ChannelHealthStore: 写入 $key 失败: $e');
    }
  }

  /// 通道被删除后清掉它的缓存条目（否则 id 复用时徽标会复活成上一条的状态）。
  ///
  /// 两个键都要清：新格式 `channel_health_<family>:<id>`，以及第 6 步之前留下的
  /// 旧格式 `channel_health_<id>`（[of] 会读穿它 ⇒ 只清新键的话，删掉的通道在界面上
  /// 仍然带着上一次的徽标，这条是 webhook 删除用例实测出来的）。
  Future<void> remove(String family, String id) async {
    if (id.isEmpty) return;
    final keys = [keyOf(family, id), '$keyPrefix$id'];
    for (final key in keys) {
      _entries.remove(key);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (e) {
      debugPrint('ChannelHealthStore: 删除 $keys 失败: $e');
    }
  }

  /// email 族旧存储：`email_test_results` 是一个 `id → bool` 的 JSON Map，
  /// 没有耗时与时间戳。搬进来时 probedAt 记 0 ⇒ 一定算过期，下次进页自然重探。
  void _migrateEmailResults(SharedPreferences prefs) {
    final raw = prefs.getString(legacyEmailMapKey);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((id, ok) {
        final key = keyOf('email', id);
        if (_entries.containsKey(key)) return;
        _entries[key] = ChannelHealth(
          reachable: ok == true,
          latencyMs: 0,
          probedAt: 0,
        );
      });
      unawaited(
        prefs.remove(legacyEmailMapKey).catchError((Object e) {
          debugPrint('ChannelHealthStore: 清理 email 旧缓存失败: $e');
          return false;
        }),
      );
    } catch (e) {
      debugPrint('ChannelHealthStore: email 旧缓存解析失败: $e');
    }
  }

  static ChannelHealth? _decode(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is Map) return ChannelHealth.fromMap(map);
    } catch (_) {
      // 坏数据按「没有记录」处理：一个坏条目不该让整份缓存读不出来
    }
    return null;
  }
}
