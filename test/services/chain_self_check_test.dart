import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/active_channels.dart';
import 'package:notice_transmit/services/chain_self_check.dart';
import 'package:notice_transmit/services/channel_health_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// T220 片2c：四族一键自检的编排判据。
///
/// 这里钉的是"一次自检给出每条已启用通道一份结论"这件事，而不是某一族的发送实现（那三种原语各有
/// 自己的用例，且真的会发消息，用例里一律注入替身）。四个判据各对应一种会静默失真的写法：
///  - 同族多条也**全部要测**（Webhook 族里配了企微 + 幻念时不能只测第一条）；
///  - 没配置的族也占一行：少一行会被读成漏测，而真相是"这一族没得测"；
///  - 串行且单条失败不拦后面：一处失败让整轮停摆，等于把结论收回成一份；
///  - 超时/抛异常各有结论：把"没问到"糊成"对面说不行"是拿一个新谎换旧谎。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ActiveChannel channel({
    required String family,
    required String id,
    String name = '',
    String role = 'primary',
  }) => ActiveChannel(
    family: family,
    slug: id,
    id: id,
    displayName: id,
    configName: name,
    target: '',
    role: role,
  );

  group('chainCheckTargets', () {
    test('同族全部通道都测，顺序跟着 channelFamilies、族内保持传入顺序', () {
      final targets = chainCheckTargets([
        channel(family: 'webhook', id: 'wh-backup', role: 'backup'),
        channel(family: 'webhook', id: 'wh-primary', name: '告警群'),
        channel(family: 'email', id: 'mail-none', role: 'none'),
        channel(family: 'webhook', id: 'wh-fnthink', name: '幻念推送'),
      ]);
      expect(targets.map((c) => c.id), [
        'wh-backup',
        'wh-primary',
        'wh-fnthink',
        'mail-none',
      ]);
    });

    test('顺序跟着 channelFamilies 走（不是按输入顺序）', () {
      final targets = chainCheckTargets([
        channel(family: 'fnthink', id: 'f1'),
        channel(family: 'webhook', id: 'w1'),
      ]);
      expect(targets.map((c) => c.family), ['webhook', 'fnthink']);
    });
  });

  group('runChainSelfCheck', () {
    test('四族各一行：成功的 ok、失败的 failed、没配置的 noChannel', () async {
      final channels = [
        channel(family: 'webhook', id: 'w1', name: '告警群'),
        channel(family: 'app', id: 'a1', name: '办公'),
      ];
      final sent = <String>[];
      final entries = await runChainSelfCheck(
        channels: channels,
        send: (c) async {
          sent.add(c.family);
          return (ok: c.family == 'webhook', message: '原生原话');
        },
      );
      expect(entries.length, 4);
      expect(entries.map((e) => e.family), [
        'webhook',
        'email',
        'app',
        'fnthink',
      ]);
      expect(entries[0].state, ChainCheckState.ok);
      expect(entries[0].channelName, '告警群');
      expect(entries[0].message, '原生原话');
      expect(entries[1].state, ChainCheckState.noChannel);
      expect(entries[2].state, ChainCheckState.failed);
      expect(entries[3].state, ChainCheckState.noChannel);
      // 只打了两族：没配置的族不许为了"凑四行"也发一条。
      expect(sent, ['webhook', 'app']);
    });

    test('一族抛异常不拦后面的族（四份结论照样齐）', () async {
      final channels = [
        channel(family: 'webhook', id: 'w1'),
        channel(family: 'email', id: 'e1'),
      ];
      final entries = await runChainSelfCheck(
        channels: channels,
        send: (c) async {
          if (c.family == 'webhook') throw StateError('装配缺失');
          return (ok: true, message: '');
        },
      );
      expect(entries[0].state, ChainCheckState.failed);
      expect(entries[0].message, contains('装配缺失'));
      expect(entries[1].state, ChainCheckState.ok);
    });

    test('超时也是"未通过"，并说出那一档（不是永远挂着）', () async {
      final channels = [channel(family: 'app', id: 'a1')];
      final entries = await runChainSelfCheck(
        channels: channels,
        send: (_) async => throw TimeoutException('slow'),
      );
      expect(entries[2].state, ChainCheckState.failed);
      expect(entries[2].message, 'timeout');
    });

    test('同族两条都测：企微与幻念各一行、串行发完', () async {
      final channels = [
        channel(family: 'webhook', id: 'w-wecom', name: '企业微信'),
        channel(family: 'webhook', id: 'w-fnthink', name: '幻念推送'),
      ];
      final sent = <String>[];
      final entries = await runChainSelfCheck(
        channels: channels,
        send: (c) async {
          sent.add(c.id);
          return (ok: c.id == 'w-wecom', message: c.id);
        },
      );
      // webhook 两条 + email/app/fnthink 三行 noChannel
      expect(entries.length, 5);
      expect(entries.map((e) => e.family), [
        'webhook',
        'webhook',
        'email',
        'app',
        'fnthink',
      ]);
      expect(entries[0].channelName, '企业微信');
      expect(entries[0].state, ChainCheckState.ok);
      expect(entries[1].channelName, '幻念推送');
      expect(entries[1].state, ChainCheckState.failed);
      expect(entries[1].message, 'w-fnthink');
      expect(sent, ['w-wecom', 'w-fnthink']);
      expect(entries[2].state, ChainCheckState.noChannel);
    });

    test('空通道表 ⇒ 四行都是 noChannel（一次也不发）', () async {
      final entries = await runChainSelfCheck(
        channels: const [],
        send: (_) async => (ok: true, message: ''),
      );
      expect(entries.length, 4);
      expect(
        entries.every((e) => e.state == ChainCheckState.noChannel),
        isTrue,
      );
    });

    test('只对通过的目标回调 onSuccess；失败/超时不回调，回调抛错不改判结论', () async {
      final channels = [
        channel(family: 'webhook', id: 'w1'),
        channel(family: 'app', id: 'a1'),
        channel(family: 'email', id: 'e1'),
        channel(family: 'fnthink', id: 'f1'),
      ];
      final seen = <String>[];
      final entries = await runChainSelfCheck(
        channels: channels,
        send: (c) async {
          if (c.id == 'a1') return (ok: false, message: 'no');
          if (c.id == 'e1') throw TimeoutException('slow');
          return (ok: true, message: 'ok');
        },
        onSuccess: (c, latencyMs) async {
          expect(latencyMs, greaterThanOrEqualTo(0));
          seen.add(c.id);
          if (c.id == 'f1') throw StateError('health write failed');
        },
      );
      expect(seen, ['w1', 'f1']);
      expect(
        entries
            .where((e) => e.state == ChainCheckState.ok)
            .map((e) => e.channelName),
        ['w1', 'f1'],
      );
      expect(
        entries.firstWhere((e) => e.channelName == 'f1').state,
        ChainCheckState.ok,
        reason: '健康记录写失败不能把已通过的自检改判失败',
      );
    });
  });

  group('recordChainCheckSuccess（R374 验证补漏）', () {
    test('webhook/app/email 写新鲜成功记录，fnthink 不重写、空 id 不写', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChannelHealthStore();
      await store.load();

      for (final family in ['webhook', 'app', 'email']) {
        final id = '$family-1';
        await recordChainCheckSuccess(
          channel(family: family, id: id),
          23,
          health: store,
        );
        final health = store.of(family, id);
        expect(health, isNotNull);
        expect(health!.reachable, isTrue);
        expect(health.latencyMs, 23);
        expect(health.okSuccesses, 1);
        expect(ChannelHealthStore.needsProbe(health), isFalse);
      }

      await recordChainCheckSuccess(
        channel(family: 'fnthink', id: 'f1'),
        5,
        health: store,
      );
      expect(store.of('fnthink', 'f1'), isNull);
      await recordChainCheckSuccess(
        channel(family: 'webhook', id: ''),
        5,
        health: store,
      );
    });

    test('健康单点写失败不抛出（不改判已通过的自检）', () async {
      await recordChainCheckSuccess(
        channel(family: 'webhook', id: 'w1'),
        1,
        health: _ThrowingHealthStore(),
      );
    });
  });
}

class _ThrowingHealthStore extends ChannelHealthStore {
  @override
  Future<void> record(
    String family,
    String id, {
    required bool reachable,
    required int latencyMs,
    int? httpCode,
    bool? countsAsSendEvidence,
    String? failureKind,
  }) async {
    throw StateError('boom');
  }
}
