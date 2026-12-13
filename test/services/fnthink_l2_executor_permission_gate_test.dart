import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// R49：五个 L2/L3 执行器的**权限面**守卫（判据 8.3 ①②③）。
///
/// 为什么需要它：`fnthink_l2_actions_test.dart` 钉的是**分发器**那一侧 —— 它用
/// `RecordingExecutor` 假执行器回一句 `reason`，断言「原样带上」。真正把
/// 「原生回 null（没给权限 / 被系统拒）」翻译成 `*-refused` 的那五个执行器是
/// `service_locator.dart` 里的私有顶层函数，**没有任何用例**。
///
/// 这一层退化时的表现不是崩，而是**对面把「你没给权限」读成「搜了、没有」** ——
/// 空表的含义是"搜了没有"，两件事对读的人完全不同（一个该去给权限，一个只是没命中）。
/// 同理还有次序：五个执行器都写着「先本机开关、后系统权限」，两格的失败理由分开
/// （来这台打开开关 / 去系统里给权限）；次序反了或开关那一格没拦住，就会出现
/// 「开关关着却去碰系统库」的那一发。
///
/// ⚠ 全部断言走 `stripComments` + `blockAfter`：这些函数头上的注释正好点了这些理由的名，
/// 不剥就会把注释当成代码（本仓在 Dart 侧为这个栽过几次）。
void main() {
  final root = projectRoot();
  final src = stripComments(
    File('$root/lib/di/service_locator.dart').readAsStringSync(),
  );

  String bodyOf(String fn) => blockAfter(src, '$fn(');

  const cases =
      <
        ({
          String fn,
          String channel,
          String disabled,
          String refused,
          String failed,
        })
      >[
        (
          fn: '_fnthinkSearchSmsOnce',
          channel: "'searchFnthinkSms'",
          disabled: 'sms-search-disabled',
          refused: 'sms-search-refused',
          failed: 'sms-search-failed',
        ),
        (
          fn: '_fnthinkSearchCallsOnce',
          channel: "'searchFnthinkCallLog'",
          disabled: 'calls-search-disabled',
          refused: 'calls-search-refused',
          failed: 'calls-search-failed',
        ),
        (
          fn: '_fnthinkGetLocationOnce',
          channel: "'getFnthinkLocation'",
          disabled: 'location-disabled',
          refused: 'location-refused',
          failed: 'location-failed',
        ),
        (
          fn: '_fnthinkSnapPhotoOnce',
          channel: "'snapFnthinkPhoto'",
          disabled: 'camera-snap-disabled',
          refused: 'camera-snap-refused',
          failed: 'camera-snap-failed',
        ),
        (
          fn: '_fnthinkSearchContactsOnce',
          channel: "'searchFnthinkContacts'",
          disabled: 'contacts-search-disabled',
          refused: 'contacts-search-refused',
          failed: 'contacts-search-failed',
        ),
      ];

  group('先本机开关、后系统权限（开关关着时连系统库都不碰）', () {
    for (final c in cases) {
      test('${c.fn}：${c.disabled} 排在 ${c.channel} 之前', () {
        final body = bodyOf(c.fn);
        final disabledAt = body.indexOf("'${c.disabled}'");
        final channelAt = body.indexOf(c.channel);
        expect(disabledAt, greaterThanOrEqualTo(0), reason: '找不到本机开关那一格的理由');
        expect(channelAt, greaterThanOrEqualTo(0), reason: '找不到系统权限那一发的通道方法');
        expect(
          channelAt,
          greaterThan(disabledAt),
          reason:
              '开关关着时必须先回 ${c.disabled}，不许走到 ${c.channel} —— '
              '那一发会碰系统库（国产 ROM 还会在首次枚举时弹自己的框）',
        );
      });
    }
  });

  group('原生回 null（没给权限 / 被系统拒）必须落到 *-refused，不得当成空表', () {
    for (final c in cases) {
      test('${c.fn}：null 分支的第一句理由是 ${c.refused}', () {
        final body = bodyOf(c.fn);
        final nullAt = body.indexOf('if (raw == null)');
        expect(
          nullAt,
          greaterThanOrEqualTo(0),
          reason: '找不到 null 判据 —— 没权限与空表就分不开了',
        );
        final firstReason = RegExp(r"reason: '([^']+)'")
            .firstMatch(body.substring(nullAt))
            ?.group(1);
        expect(
          firstReason,
          c.refused,
          reason:
              'null 分支必须回 ${c.refused}；回成别的（尤其是空表那句"搜了没有"）'
              '会让对面以为只是没命中，而它该做的是去给权限',
        );
      });
    }
  });

  group('兜底理由与各自的多态', () {
    test('五个执行器都有 *-failed 兜底（一次查询失败不该让整轮收货崩在半路）', () {
      for (final c in cases) {
        expect(
          bodyOf(c.fn),
          contains("'${c.failed}'"),
          reason: '${c.fn} 少了 ${c.failed}：异常会从执行器冒出去',
        );
      }
    });

    test('location：没权限 / 没有最近定位 / 读不出坐标三态各自到位', () {
      final body = bodyOf('_fnthinkGetLocationOnce');
      final refusedAt = body.indexOf("'location-refused'");
      final unavailableAt = body.indexOf("'location-unavailable'");
      final failedAt = body.indexOf("'location-failed'");
      expect(refusedAt, greaterThanOrEqualTo(0));
      expect(
        unavailableAt,
        greaterThan(refusedAt),
        reason: '「有权限但没有最近定位」必须是另一句理由，不能与没权限混成一档',
      );
      expect(
        failedAt,
        greaterThan(unavailableAt),
        reason: '读不出坐标归 failed，不拿一个空串冒充"读到了"',
      );
      expect(
        body,
        contains('if (raw.isEmpty)'),
        reason: '原生回空表 ⇒ location-unavailable（这台现在没有可读的定位）',
      );
    });

    test('camera：拍不成时区分 no-foreground 与 failed', () {
      final body = bodyOf('_fnthinkSnapPhotoOnce');
      expect(body, contains("snap['snap'] != true"));
      expect(
        body,
        contains("why == 'no-foreground'"),
        reason: '原生带回来的 why 是唯一判据，不能一律归 failed',
      );
      expect(body, contains("'camera-snap-no-foreground'"));
    });

    test('sms：留存开着时不拒（走 lead 说明），留存关着才 refused', () {
      final body = bodyOf('_fnthinkSearchSmsOnce');
      final nullAt = body.indexOf('if (raw == null)');
      final branch = body.substring(nullAt, body.indexOf('} else {', nullAt));
      expect(branch, contains('if (!includeRetention)'));
      expect(branch, contains("'sms-search-refused'"));
      expect(
        branch,
        contains('lead ='),
        reason: '留存开着时那一路没成也要把话说在正文里（不是静默少一半）',
      );
    });
  });
}
