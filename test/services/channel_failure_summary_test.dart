import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/channel_failure_summary.dart';

/// T220 片2b：`deliveryFailureKindOf` 与 `summarizeChannelFailures` 的判据。
///
/// 这两枚决定通道状态页那一行「最近一次失败」说的是哪一类、连续几次。写偏了的后果
/// 都是**界面替用户编一个事实**：
///  - 429 归成"服务器错误" ⇒ 用户去改地址，而真答案只是"慢一点"；
///  - 平台业务拒绝（HTTP 200 + errcode 非 0）归成"服务器错误" ⇒ 用户去查网络；
///  - 连续次数把中间一次成功也算进去 ⇒ 恢复过的通道仍显示"连续 9 次失败"。
void main() {
  group('deliveryFailureKindOf', () {
    test('429 是限流，不是 4xx 那一档', () {
      expect(
        deliveryFailureKindOf(httpCode: 429, message: '限流 HTTP 429: too many'),
        DeliveryFailureKind.rateLimited,
      );
    });

    test('4xx 是"请求被对端拒绝"，5xx 是"对端服务器出错"（B13 拆开）', () {
      for (final code in [400, 401, 403, 404]) {
        expect(
          deliveryFailureKindOf(httpCode: code, message: 'HTTP $code'),
          DeliveryFailureKind.httpClient,
          reason: 'code=$code',
        );
      }
      for (final code in [500, 502, 503]) {
        expect(
          deliveryFailureKindOf(httpCode: code, message: 'HTTP $code'),
          DeliveryFailureKind.httpServer,
          reason: 'code=$code',
        );
      }
    });

    test('HTTP 通了但平台业务拒绝（errcode 非 0）归"业务拒绝"', () {
      // 平台常常回 200 + errcode：按码归就会说成"服务器出错"，而重试根本没用（T202）。
      for (final message in [
        '业务错误: {"errcode":40001}',
        'Business error: invalid token',
      ]) {
        expect(
          deliveryFailureKindOf(httpCode: 200, message: message),
          DeliveryFailureKind.business,
          reason: message,
        );
      }
    });

    test('没有 HTTP 码、请求没到对面 ⇒ 网络', () {
      for (final message in [
        'Network error: timeout',
        'SMTP connect timeout',
        'Unknown failure after 3 attempts',
      ]) {
        expect(
          deliveryFailureKindOf(httpCode: 0, message: message),
          DeliveryFailureKind.network,
          reason: message,
        );
      }
    });

    test('本机自己停下的那一档（引擎不在 / 推送暂停）单列', () {
      for (final message in [
        'NetworkClient inactive',
        'Push paused (skipped)',
        '推送已暂停',
      ]) {
        expect(
          deliveryFailureKindOf(httpCode: 0, message: message),
          DeliveryFailureKind.interrupted,
          reason: message,
        );
      }
    });

    test('有 2xx 码、又没有业务拒绝的痕迹 ⇒ 不猜', () {
      expect(
        deliveryFailureKindOf(httpCode: 200, message: 'OK'),
        DeliveryFailureKind.unknown,
      );
    });

    // ── B13（2026-12-13，方案 A）：原生打在 message 头部的分类标记 ──────────

    test('原生分类标记：五种「该做的事完全不同」的网络失败各归各位', () {
      // 原来这五种全部落在 network（"网络没连上"）那一格，用户看不出该查域名、
      // 该等、该起对端、该查证书、还是该改 https。
      const cases = <String, DeliveryFailureKind>{
        'timeout': DeliveryFailureKind.timeout,
        'dns': DeliveryFailureKind.dns,
        'connect_refused': DeliveryFailureKind.connectRefused,
        'tls': DeliveryFailureKind.tls,
        'cleartext_blocked': DeliveryFailureKind.cleartextBlocked,
      };
      cases.forEach((wire, expected) {
        expect(
          deliveryFailureKindOf(
            httpCode: 0,
            message: 'Network error [$wire]: java.net.SomethingException[idle]',
          ),
          expected,
          reason: wire,
        );
      });
    });

    test('标记锚在「Network error [」上，异常原文里的方括号不被误认', () {
      // 电源态取证位（[idle]/[light]/[no-exempt]）本身就是方括号，跟着异常原文走；
      // 认不出的 wire 一律回 null 退回文本猜法，不猜。
      expect(
        deliveryFailureKindOf(
          httpCode: 0,
          message: 'Network error: boom [dns]',
        ),
        DeliveryFailureKind.network,
        reason: '标记必须紧跟 Network error，不能在异常原文里乱认',
      );
      expect(
        deliveryFailureKindOf(
          httpCode: 0,
          message: 'Network error [what_is_this]: x',
        ),
        DeliveryFailureKind.network,
        reason: '认不出的 wire 值不猜',
      );
    });

    test('标记排在 HTTP 码后面：有码的失败一定是对端回过话', () {
      // 原生只在 NETWORK_FAIL（http_code = 0）上打标记；带码的失败不该被标记抢走结论。
      expect(
        deliveryFailureKindOf(
          httpCode: 502,
          message: 'Network error [dns]: 不会发生，但判据必须稳',
        ),
        DeliveryFailureKind.httpServer,
      );
    });

    test('存量行（没有标记）照旧回退到文本猜法', () {
      // B13 不新开存储：老行里只有 "Network error: ..." 原文，分类必须仍读得出来。
      expect(
        deliveryFailureKindOf(httpCode: 0, message: 'Network error: timeout'),
        DeliveryFailureKind.network,
      );
      expect(
        deliveryFailureKindOf(httpCode: 0, message: 'NetworkClient inactive'),
        DeliveryFailureKind.interrupted,
      );
    });
  });

  group('summarizeChannelFailures', () {
    Map<String, dynamic> row({
      required String tag,
      required String status,
      int timestamp = 0,
      int httpCode = 0,
      String message = '',
      String channelId = '',
    }) => {
      'tag': tag,
      'channel_id': channelId,
      'status': status,
      'http_code': httpCode,
      'message': message,
      'timestamp': timestamp,
    };

    test('最近一次失败取最新那条，连续次数只数挨着的失败', () {
      final rows = [
        row(tag: 'chan:a', status: 'failed', timestamp: 500, httpCode: 502),
        row(tag: 'chan:a', status: 'failed', timestamp: 400, httpCode: 502),
        row(tag: 'chan:a', status: 'failed', timestamp: 300, httpCode: 0),
        row(tag: 'chan:a', status: 'success', timestamp: 200),
      ];
      final out = summarizeChannelFailures(rows);
      final a = out['chan:a']!;
      expect(a.lastFailedAt, 500);
      expect(a.httpCode, 502);
      expect(a.kind, DeliveryFailureKind.httpServer);
      expect(a.consecutiveFailures, 3);
    });

    test('失败之后又成功了：那一次失败仍然读得出来（取证不是判决）', () {
      final rows = [
        row(tag: 'chan:a', status: 'success', timestamp: 600),
        row(tag: 'chan:a', status: 'failed', timestamp: 500, httpCode: 429),
      ];
      final out = summarizeChannelFailures(rows);
      expect(out['chan:a']!.lastFailedAt, 500);
      expect(out['chan:a']!.kind, DeliveryFailureKind.rateLimited);
      expect(out['chan:a']!.consecutiveFailures, 1);
    });

    test('中间夹了一条 queued ⇒ 连续链断开，不把两段算成一段', () {
      final rows = [
        row(tag: 'chan:a', status: 'failed', timestamp: 400),
        row(tag: 'chan:a', status: 'queued', timestamp: 300),
        row(tag: 'chan:a', status: 'failed', timestamp: 200),
      ];
      final out = summarizeChannelFailures(rows);
      expect(out['chan:a']!.consecutiveFailures, 1);
    });

    test('窗口内没有失败的通道不出现（"从未失败"不许画占位）', () {
      final out = summarizeChannelFailures([
        row(tag: 'chan:a', status: 'success', timestamp: 500),
        row(tag: 'chan:b', status: 'queued', timestamp: 400),
      ]);
      expect(out, isEmpty);
    });

    test('每个 tag 各自算，不串到邻通道', () {
      final out = summarizeChannelFailures([
        row(tag: 'chan:a', status: 'failed', timestamp: 500),
        row(tag: 'chan:b', status: 'failed', timestamp: 400),
        row(tag: 'chan:a', status: 'success', timestamp: 300),
      ]);
      expect(out['chan:a']!.lastFailedAt, 500);
      expect(out['chan:b']!.lastFailedAt, 400);
    });

    test('同族两条通用 Webhook 各自记账：一条失败不连坐健康的兄弟通道', () {
      final out = summarizeChannelFailures([
        row(
          tag: 'chan:generic',
          channelId: 'wh-main',
          status: 'failed',
          timestamp: 500,
          httpCode: 500,
        ),
        row(
          tag: 'chan:generic',
          channelId: 'wh-backup',
          status: 'success',
          timestamp: 600,
        ),
      ]);
      final mainKey = channelFailureKey('chan:generic', 'wh-main');
      final backupKey = channelFailureKey('chan:generic', 'wh-backup');
      expect(out[mainKey]!.lastFailedAt, 500);
      expect(out[backupKey], isNull, reason: '健康备用通道不能读到主通道的失败');
      expect(out['chan:generic'], isNull, reason: '带 channel_id 的行不再落进旧族级桶');
    });

    test('同族两条通道的连续失败链各自独立，兄弟通道的成功不打断本通道连败', () {
      final out = summarizeChannelFailures([
        row(
          tag: 'chan:generic',
          channelId: 'wh-main',
          status: 'failed',
          timestamp: 500,
          httpCode: 500,
        ),
        row(
          tag: 'chan:generic',
          channelId: 'wh-backup',
          status: 'success',
          timestamp: 450,
        ),
        row(
          tag: 'chan:generic',
          channelId: 'wh-main',
          status: 'failed',
          timestamp: 400,
          httpCode: 500,
        ),
      ]);
      final mainKey = channelFailureKey('chan:generic', 'wh-main');
      expect(out[mainKey]!.consecutiveFailures, 2);
    });

    test('无 channel_id 的存量日志仍按族键汇总，供单通道场景兼容读取', () {
      final out = summarizeChannelFailures([
        row(tag: 'chan:generic', status: 'failed', timestamp: 500),
      ]);
      expect(out['chan:generic']!.lastFailedAt, 500);
    });

    test('拦截伪通道 chan:blocked 的旧 failed 行不算任何通道失败', () {
      final out = summarizeChannelFailures([
        row(
          tag: 'chan:blocked',
          status: 'failed',
          timestamp: 900,
          message: '黑名单（命中: 验证码）',
        ),
        row(tag: 'chan:a', status: 'success', timestamp: 800),
      ]);
      expect(out, isEmpty);
    });
  });
}
