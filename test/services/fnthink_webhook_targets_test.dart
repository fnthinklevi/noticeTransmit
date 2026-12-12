import 'package:fnthink_push/fnthink_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/models/fnthink_channel.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/services/fnthink_channel_service.dart';
import 'package:notice_transmit/services/fnthink_webhook_targets.dart';

/// 组 5.5 判据③：「目标列表与已登记端点一致」——**客户端这一半**。
///
/// 这一格以前**零专用用例**（`fnthink_webhook_targets.dart` 只被 `fnthink_endpoint_page_test.dart`
/// 顺带路过）。而它正是"这台设备会把通知转发到哪儿"的那份名单：多给一条 = 往一个用户已经
/// 停掉的目标继续发；少给一条 = 用户配了却永远不发。两边都不会报错，只会静默地错。
///
/// 三件事：
///  ① 名单只给 **`targetKind == webhook` 且启用着** 的那几条（停用 = "这一族别再用它往外发"）；
///  ② **读失败与空名单分开**（`null` = 读不出来，空表 = 真的没有）—— 糊成一句的话，
///     界面会把"库读坏了"显示成"你还没有 webhook 目标"；
///  ③ 发送前先认地址：认不出（不是我们的端点 / 属于另一台服务器）就**不硬发** ——
///     猜出来的那一发会把长期口令送到别人主机上。
class _FakeStore implements FnthinkChannelStore {
  _FakeStore(this.rows, {this.throws = false});

  final List<FnthinkChannel> rows;
  final bool throws;
  int listCalls = 0;

  @override
  Future<List<FnthinkChannel>> list() async {
    listCalls++;
    if (throws) throw StateError('db down');
    return rows;
  }

  @override
  Future<void> setForward(String peerAddress, bool forwards) async =>
      throw UnimplementedError();

  @override
  Future<FnthinkChannel> create({
    required String id,
    required String name,
    required String target,
    required FnthinkChannelTarget targetKind,
    String role = 'primary',
  }) async => throw UnimplementedError();

  @override
  Future<FnthinkChannel> save(FnthinkChannel channel) async =>
      throw UnimplementedError();

  @override
  Future<void> delete(String id) async => throw UnimplementedError();

  @override
  Future<List<FnthinkPeer>> listForwardTargets() async =>
      throw UnimplementedError();
}

FnthinkChannel channel({
  required String id,
  required String name,
  required String target,
  FnthinkChannelTarget kind = FnthinkChannelTarget.webhook,
  bool enabled = true,
}) => FnthinkChannel(
  id: id,
  name: name,
  target: target,
  targetKind: kind,
  enabled: enabled,
  createdAt: 1,
  updatedAt: 1,
);

void main() {
  final contract = FnthinkContract.readFile();
  const host = 'push.example.com';
  // 32 位、只用契约字母表里的字符（避开 I L O U）。
  const secret = 'AB12CD34EF56GH78JK90MN23PQ45RS67';

  /// 按**契约那条模式**拼一条推送地址（不在测试里重打路径形状）。
  String ingress({String h = host, String id = 'e_1', String sec = secret}) {
    final pattern = contract.endpointIngressPath('pathPattern');
    final filled = pattern.split('/').map((s) {
      if (s == ':endpointId') return id;
      if (s == ':secret') return sec;
      return s;
    }).toList();
    return 'https://$h${filled.join('/')}';
  }

  group('目标名单：只给 webhook 且启用着的那几条', () {
    test('设备目标与停用的都不给（停用 = 这一族别再用它往外发）', () async {
      final store = _FakeStore([
        channel(id: 'c1', name: 'NAS', target: ingress()),
        channel(
          id: 'c2',
          name: '那台手机',
          target: '8K3FJ6QPTM9WZ4VHNS',
          kind: FnthinkChannelTarget.device,
        ),
        channel(
          id: 'c3',
          name: '停掉的',
          target: ingress(id: 'e_2'),
          enabled: false,
        ),
      ]);
      final got = await loadFnthinkWebhookTargets(store: store);
      expect(got, isNotNull);
      expect(got!.map((t) => t.channelId), ['c1']);
      expect(got.single.name, 'NAS');
      expect(got.single.target, ingress());
    });

    test('名字为空 ⇒ 用地址顶上（界面那一列不能空着）', () async {
      final store = _FakeStore([
        channel(id: 'c1', name: '', target: ingress()),
      ]);
      final got = await loadFnthinkWebhookTargets(store: store);
      expect(got!.single.name, ingress());
    });

    test('读失败 ⇒ null（与"真的没有"分开）', () async {
      final store = _FakeStore(const [], throws: true);
      expect(
        await loadFnthinkWebhookTargets(store: store),
        isNull,
        reason: '读不出来与空名单糊成一句 ⇒ 界面会把"库读坏了"说成"你还没有目标"',
      );
    });

    test('真的没有 ⇒ 空表（不是 null）', () async {
      final store = _FakeStore(const []);
      final got = await loadFnthinkWebhookTargets(store: store);
      expect(got, isNotNull);
      expect(got, isEmpty);
    });
  });

  group('发一条：先认地址，认不出就不硬发', () {
    test('认得出 ⇒ 打 postBearerPath，口令只在 Bearer 里、不在 URL 里', () async {
      Uri? seenUrl;
      String? seenSecret;
      String? seenTitle;
      String? seenBody;
      final r = await sendFnthinkWebhookMessage(
        target: FnthinkWebhookTarget(
          channelId: 'c1',
          name: 'NAS',
          target: ingress(),
        ),
        title: '机箱',
        body: '温度 63 度',
        contract: contract,
        host: host,
        post:
            ({
              required messageUrl,
              required secret,
              required title,
              required body,
            }) async {
              seenUrl = messageUrl;
              seenSecret = secret;
              seenTitle = title;
              seenBody = body;
              return const FnthinkSendResult(
                status: FnthinkSendStatus.accepted,
                messageId: 'm_1',
              );
            },
      );
      expect(r.status, FnthinkSendStatus.accepted);
      expect(r.messageId, 'm_1');
      expect(
        seenUrl!.path,
        contract
            .endpointIngressPath('postBearerPath')
            .replaceAll(':endpointId', 'e_1'),
        reason: '口令只许进 Bearer —— 路径走的是 postBearerPath 那一条',
      );
      expect(seenUrl.toString(), isNot(contains(secret)));
      expect(seenSecret, secret);
      expect(seenTitle, '机箱');
      expect(seenBody, '温度 63 度');
    });

    test('不是我们的端点 / 属于另一台服务器 ⇒ preconditionFailed，且**一通电话都不打**', () async {
      var called = 0;
      for (final target in [
        'https://slack.com/services/T000/B000',
        'https://other.example.com/api/fnthink/p/e_1/$secret',
        'http://$host/api/fnthink/p/e_1/$secret',
        'https://$host/api/fnthink/p/e_1/$secret?x=1',
        'https://$host/somewhere/else',
      ]) {
        final r = await sendFnthinkWebhookMessage(
          target: FnthinkWebhookTarget(
            channelId: 'c1',
            name: 'x',
            target: target,
          ),
          title: 'a',
          body: 'b',
          contract: contract,
          host: host,
          post:
              ({
                required messageUrl,
                required secret,
                required title,
                required body,
              }) async {
                called++;
                return const FnthinkSendResult(
                  status: FnthinkSendStatus.accepted,
                );
              },
        );
        expect(
          r.status,
          FnthinkSendStatus.preconditionFailed,
          reason: '$target 认不出 ⇒ 不许硬发（猜出来的那一发会把长期口令送到别人主机上）',
        );
        expect(r.reason, 'not-an-endpoint-target');
      }
      expect(called, 0, reason: '认不出就一通电话都不许打');
    });

    test('那一发的结论原样透传（不折档、不替它编）', () async {
      for (final want in const [
        FnthinkSendStatus.badInput,
        FnthinkSendStatus.rejectedCapability,
        FnthinkSendStatus.rateLimited,
        FnthinkSendStatus.transportError,
        FnthinkSendStatus.unparseable,
      ]) {
        final r = await sendFnthinkWebhookMessage(
          target: FnthinkWebhookTarget(
            channelId: 'c1',
            name: 'x',
            target: ingress(),
          ),
          title: 'a',
          body: 'b',
          contract: contract,
          host: host,
          post: ({
            required messageUrl,
            required secret,
            required title,
            required body,
          }) async => FnthinkSendResult(status: want),
        );
        expect(r.status, want);
      }
    });
  });
}
