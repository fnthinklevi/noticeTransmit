import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// R377（todo 1.11）：聚合推送结果汇总的跨端静态守卫。
///
/// 历史缺陷：路由只选中自建应用时 webhook 族 targets 为空，`sendWebhooksOnly`
/// 仍回调 `noChannelResult()`（err.noWebhook），聚合成员所有通道格被写成
/// 「未配置 Webhook 通道」。这里从 Dart 侧锁住：
/// 1) 无目标不得伪造失败回调；
/// 2) 聚合结果必须收四族实际目标并逐通道类型回写；
/// 3) Dart 侧必须认识未路由终态且不把它们写成失败/送达日志。
void main() {
  final root = projectRoot();

  String kotlin(String name) => stripComments(
    File('$root/android/app/src/main/kotlin/com/fnthink/notice/$name')
        .readAsStringSync(),
  );

  String bodyAfter(String source, String signature) {
    final start = source.indexOf(signature);
    expect(start, greaterThanOrEqualTo(0), reason: '源码里找不到 $signature');
    final brace = source.indexOf('{', start);
    expect(brace, greaterThanOrEqualTo(0), reason: '$signature 无函数体');
    var depth = 0;
    for (var i = brace; i < source.length; i++) {
      final ch = source[i];
      if (ch == '{') depth++;
      if (ch == '}') {
        depth--;
        if (depth == 0) return source.substring(brace, i + 1);
      }
    }
    fail('$signature 大括号不配对');
  }

  group('R377（1.11）聚合推送误报 noWebhook 静态守卫', () {
    test('WebhookSender 无目标时直接返回，不得回调 noChannelResult/noAllComplete', () {
      final sender = kotlin('WebhookSender.kt');
      final body = bodyAfter(sender, 'fun sendWebhooksOnly(');
      final match = RegExp(r'if \(targets\.isEmpty\(\)\)\s*\{[\s\S]*?\n\s*\}')
          .firstMatch(body);
      expect(match, isNotNull, reason: '缺少 targets.isEmpty() 早退分支');
      final emptyBranch = match!.group(0)!;
      expect(emptyBranch, contains('return'));
      expect(
        emptyBranch.contains('noChannelResult') ||
            emptyBranch.contains('onAllComplete'),
        isFalse,
        reason: '无目标分支回调 noChannelResult/onAllComplete 会伪造 err.noWebhook 失败',
      );
      expect(
        RegExp(
          r'if \(targets\.isEmpty\(\)\)\s*\{\s*onAllComplete\?\.invoke\(noChannelResult\(\)\)',
        ).hasMatch(body),
        isFalse,
      );
      expect(
        body,
        contains('onTargetComplete?.invoke(cfg, result)'),
        reason: '每个实际目标都必须把真实结果交给聚合汇总',
      );
    });

    test('ChannelFanout 聚合结果必须收齐四族目标并禁用 webhook 单独回调', () {
      final fanout = kotlin('ChannelFanout.kt');
      final dispatch = bodyAfter(fanout, 'private fun dispatchToChannels(');
      expect(
        dispatch,
        contains(
          'ChannelDispatchCollector(expectedWireTypes, routed.unrouted)',
        ),
      );
      expect(
        RegExp(r'onTargetComplete = collector\?\.let')
            .allMatches(dispatch)
            .length,
        4,
        reason: 'webhook / 自建应用 / 邮件 / 幻念四族都必须接进 collector',
      );
      expect(dispatch, contains('onAllComplete = null'));
      expect(
        dispatch,
        contains('notifyUnroutedChannels(info.id, routed.unrouted)'),
      );
    });

    test('聚合成员按真实通道类型回写并补未路由终态，不再用 MERGE 一条铺满', () {
      final service = kotlin('NotificationMonitorService.kt');
      expect(service, contains('onReportComplete = { result, viaBackup ->'));
      expect(
        service,
        contains(
          'mergePushManager.markMembersDelivered(group, result, viaBackup)',
        ),
      );

      final merge = kotlin('MergePushManager.kt');
      final mark = bodyAfter(merge, 'fun markMembersDelivered(');
      expect(mark, contains('report.outcomesByWireType()'));
      expect(mark, contains('report.unrouted'));
      expect(mark, contains('DeliveryNotifier.STATUS_BACKUP_DISABLED'));
      expect(mark, contains('DeliveryNotifier.STATUS_NOT_ROUTED'));
      expect(
        mark.contains('"MERGE"'),
        isFalse,
        reason: '新聚合回写若仍用 MERGE 伪通道会把一条失败铺满所有成员通道格',
      );
    });

    test('Dart 侧认识未路由终态且不把它们写进送达日志/失败原因', () {
      final service = stripComments(
        File('$root/lib/services/notification_service.dart').readAsStringSync(),
      );
      expect(service, contains("'BACKUP_DISABLED' => backupDisabledStatus"));
      expect(service, contains("'NOT_ROUTED' => notRoutedStatus"));
      expect(service, contains('routingSkippedStatuses.contains(normalized)'));
      expect(
        service,
        contains('channelDeliveryKey(kotlinType)'),
        reason: '逐通道回传必须按线值落到各自 chan:<slug> 格',
      );
      final deliveryStatus = stripComments(
        File('$root/lib/models/delivery_status.dart').readAsStringSync(),
      );
      expect(deliveryStatus, contains('backupDisabledStatus ='));
      expect(deliveryStatus, contains('notRoutedStatus ='));
    });
  });
}
