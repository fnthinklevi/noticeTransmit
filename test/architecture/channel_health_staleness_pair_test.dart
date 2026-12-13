import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// R17：原生「路由记忆时效」与 Dart「徽标 / 重探时效」是**两把尺**，谁也不许冒充谁。
///
/// 病灶是一句写旧了的注释：`ChannelAvailability.STALENESS_MS` 上面写着
/// 「与 Dart `ChannelHealthStore.staleness` 同口径：超过 6 小时的成功不能证明现在通」，
/// 而 Dart 那一把早在 #183 就从 6h 缩到了 **30 分钟**。两把尺今天量的是两件事：
///
/// - Dart 那一把（30min）：徽标多久算过期、进页 / 回前台 / 定时器要不要重探；
/// - 原生那一把（6h）：一条旧的成功还能不能让这条通道继续参选（`reasonOf` 与
///   `ChannelRouting.Recovery.fresh`）。
///
/// 原生那一把**刻意更长**：重探只有 Dart 侧在跑，进程退到后台探针就停了；把它也缩到
/// 30 分钟，后台里每一条通道都会在半小时后判成 `STALE_SUCCESS`（不可用）⇒ 每一发都落进
/// `ChannelRouting` 规则 4 的兜底「拿不准就照推全部候选」：不会丢通知（那条兜底有独立用例
/// `新装后谁都没探测过时照推，一条都不能少`），但同一条通知会同时投给所有通道、送达历史还会
/// 标「走了备用」—— 比真实情况更吵也更含糊。**这里写的不是「一条都不发」**：规则 4 把
/// 「不静默丢失」排在「严格照判据」前面，B17 的原始措辞漏了这条兜底。
/// 所以本轮**不改行为**，只做两件事：① 两侧注释各自说真话；② 把"不得更短 + 不许谎称一致"
/// 钉成闸门，免得下一个人再把两把尺当成一把。
///
/// ⚠ 提取式守卫先自证认得合成样本（见最后一组用例）：本仓两次栽在
/// 「尺收窄 ⇒ 差集恒空 ⇒ 恒绿」。
void main() {
  final root = projectRoot();
  final kotlin = File(
    '$root/android/app/src/main/kotlin/com/fnthink/notice/ChannelAvailability.kt',
  ).readAsStringSync();
  final dart = File('$root/lib/services/channel_health_store.dart')
      .readAsStringSync();

  test('两把尺都解析得出来（防整组空转）', () {
    expect(
      parseNativeStalenessMs(kotlin),
      isNotNull,
      reason:
          '原生那一把必须还写成 `const val STALENESS_MS = <n>L * 60L * 60L * 1000L` —'
          '换了写法这条守卫就成了瞎子（解析不出 ⇒ 后面三条全部恒绿）。'
          '真要换写法，先把这里的解析器一起改掉。',
    );
    expect(
      parseDartStalenessMs(dart),
      isNotNull,
      reason:
          'Dart 那一把必须还写成 `static const staleness = Duration(minutes: 30);` '
          '这一种形状，否则这条守卫同样变瞎。',
    );
  });

  test('原生路由记忆不得短于 Dart 徽标时效', () {
    final nativeMs = parseNativeStalenessMs(kotlin)!;
    final dartMs = parseDartStalenessMs(dart)!;
    expect(
      nativeMs >= dartMs,
      isTrue,
      reason:
          '原生那把尺（$nativeMs ms）短于 Dart 那一把（$dartMs ms）⇒ 后台不重探时，'
          '通道会在徽标还显示「正常」的时候被路由判成 STALE_SUCCESS（不可用），'
          '每一发都退到 `ChannelRouting` 规则 4 的兜底「照推全部候选」（同一条通知同时投给'
          '所有通道、历史标「走了备用」）—— 这正是 2.5 判据② 要防的那种读数与事实打架。'
          '（不是「一条都不发」：规则 4 把「不静默丢失」排在「严格照判据」前面。）'
          '要缩这把尺，先把「后台谁来重探」这件事解决掉。',
    );
  });

  test('原生注释不许在两数不等时声称两把尺一致', () {
    final nativeMs = parseNativeStalenessMs(kotlin)!;
    final dartMs = parseDartStalenessMs(dart)!;
    final kdoc = kdocBefore(kotlin, 'const val STALENESS_MS');
    expect(
      stalenessPairViolations(nativeMs: nativeMs, dartMs: dartMs, kdoc: kdoc),
      isEmpty,
      reason: '原生 `STALENESS_MS` 的 KDoc 有问题（见返回的违规说明）。',
    );
  });

  test('两侧注释互相点名（跨语言指路不被顺手删掉）', () {
    expect(
      kdocBefore(kotlin, 'const val STALENESS_MS'),
      contains('ChannelHealthStore.staleness'),
      reason:
          '原生那把尺的注释必须点名 Dart 那一把 —— 删掉这句指路，'
          '下一个人就只看得见「6 小时」，又会把两把尺当成一把。',
    );
    expect(
      dartDocBefore(dart, 'static const staleness'),
      contains('ChannelAvailability.STALENESS_MS'),
      reason:
          'Dart 那把尺的注释必须点名原生那一把 —— #183 那句「从 6h 缩到 30min」'
          '单看会让人以为原生也跟着缩了。',
    );
  });

  test('反证自检：四种合成样本判据都点得着', () {
    const sixHours = 6 * 60 * 60 * 1000;
    const thirtyMinutes = 30 * 60 * 1000;
    const tenMinutes = 10 * 60 * 1000;

    // ① 本轮修掉的那句谎：两数不等却写「同口径」。
    final lying = stalenessPairViolations(
      nativeMs: sixHours,
      dartMs: thirtyMinutes,
      kdoc:
          '/** 与 Dart `ChannelHealthStore.staleness` 同口径：超过 6 小时的成功不能证明现在通 */',
    );
    expect(lying, isNotEmpty, reason: '「两数不等 + 声称一致」必须被判违规');

    // ② 原生那把尺被缩得比 Dart 还短。
    final shorter = stalenessPairViolations(
      nativeMs: tenMinutes,
      dartMs: thirtyMinutes,
      kdoc: '/** 与 Dart `ChannelHealthStore.staleness` 同口径 */',
    );
    expect(
      shorter.any((v) => v.contains('短于')),
      isTrue,
      reason: '「原生更短」必须被判违规（后台掉线那一条）',
    );

    // ③ 注释里的跨语言指路被删掉。
    final noCrossRef = stalenessPairViolations(
      nativeMs: sixHours,
      dartMs: thirtyMinutes,
      kdoc: '/** 路由记忆的时效：6 小时。 */',
    );
    expect(
      noCrossRef.any((v) => v.contains('点名')),
      isTrue,
      reason: '「没有点名 Dart 那一把」必须被判违规',
    );

    // ④ 真的相等时，写「同口径」是**允许**的（否则这条守卫会逼人说谎）。
    expect(
      stalenessPairViolations(
        nativeMs: thirtyMinutes,
        dartMs: thirtyMinutes,
        kdoc: '/** 与 Dart `ChannelHealthStore.staleness` 同口径 */',
      ),
      isEmpty,
      reason: '两数相等时声称一致不算违规 —— 判据只拦「不等却说一致」',
    );
  });
}

/// 解析原生 `const val STALENESS_MS = <n>L * 60L * 60L * 1000L` 的毫秒数；解析不出返回 null。
int? parseNativeStalenessMs(String kotlin) {
  final m = RegExp(
    r'const val STALENESS_MS\s*=\s*(\d+)L\s*\*\s*60L\s*\*\s*60L\s*\*\s*1000L',
  ).firstMatch(kotlin);
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 * 60 * 1000;
}

/// 解析 Dart `static const staleness = Duration(<unit>: <n>);` 的毫秒数；解析不出返回 null。
int? parseDartStalenessMs(String dart) {
  final m = RegExp(
    r'static const staleness\s*=\s*Duration\((hours|minutes|seconds):\s*(\d+)\);',
  ).firstMatch(dart);
  if (m == null) return null;
  final n = int.parse(m.group(2)!);
  switch (m.group(1)) {
    case 'hours':
      return n * 60 * 60 * 1000;
    case 'minutes':
      return n * 60 * 1000;
    default:
      return n * 1000;
  }
}

/// 取 [anchor] 前面那段 KDoc（`/** … */`）；没有就返回空串。
String kdocBefore(String source, String anchor) {
  final at = source.indexOf(anchor);
  if (at < 0) return '';
  final open = source.lastIndexOf('/**', at);
  if (open < 0) return '';
  final close = source.indexOf('*/', open);
  if (close < 0 || close > at) return '';
  return source.substring(open, close + 2);
}

/// 取 [anchor] 前面那段 `///` 文档注释；没有就返回空串。
String dartDocBefore(String source, String anchor) {
  final at = source.indexOf(anchor);
  if (at < 0) return '';
  final lines = source.substring(0, at).split('\n');
  // 锚点在一行中间 ⇒ 最后一段只是那一行的缩进空白，先丢掉，否则第一眼就断链。
  if (lines.isNotEmpty && lines.last.trim().isEmpty) lines.removeLast();
  final out = <String>[];
  for (var i = lines.length - 1; i >= 0; i--) {
    if (!lines[i].trimLeft().startsWith('///')) break;
    out.insert(0, lines[i]);
  }
  return out.join('\n');
}

/// 判据（纯函数，反证自检喂合成样本用）：返回违规说明，全通过返回空列表。
List<String> stalenessPairViolations({
  required int nativeMs,
  required int dartMs,
  required String kdoc,
}) {
  final out = <String>[];
  if (nativeMs < dartMs) {
    out.add('原生那把尺（$nativeMs ms）短于 Dart 那一把（$dartMs ms）');
  }
  const claimsSame = ['同口径', '口径一致', '同一口径'];
  if (nativeMs != dartMs && claimsSame.any(kdoc.contains)) {
    out.add('两数不等（原生 $nativeMs ms / Dart $dartMs ms）却在注释里声称一致');
  }
  if (!kdoc.contains('ChannelHealthStore.staleness')) {
    out.add('原生注释没有点名 Dart 那一把尺');
  }
  return out;
}
