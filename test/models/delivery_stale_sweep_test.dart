import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/models/delivery_status.dart';

/// T175 ②：超时清扫的纯函数。
///
/// 四条边界：
///  ① 不到时限的 pending/queued **不动**（在途不是失败）；
///  ② 到了时限的只动 pending/queued，`success`/`delivered`/`failed`/`paused`/`intercepted`
///     一格都不碰（终态不许被清扫改写）；
///  ③ 一条记录里没有任何要改的格子 ⇒ 返回 null（调用方据此跳过写库）；
///  ④ `queued` + `httpCode: 202` 是**终态**（服务端已受理、没有回执可等），再久也不许
///     改成 `failed` —— 旧版就是在这里把一整批已受理的通知写成了「推送失败」。
void main() {
  const olderThan = Duration(minutes: 30);
  const now = 10 * 60 * 60 * 1000;
  const oldEnough = now - 30 * 60 * 1000 - 1;

  test('不到时限：原样返回 null', () {
    final delivery = <String, dynamic>{
      'chan:webhook': {'status': 'pending', 'message': ''},
      'chan:fnthink': {'status': 'queued', 'message': ''},
    };
    expect(
      sweepStaleDelivery(
        delivery,
        postTimeMs: now - 1000,
        nowMs: now,
        olderThan: olderThan,
      ),
      isNull,
    );
  });

  test('到时限：pending 与 queued 改成 failed(no-receipt)', () {
    final next = sweepStaleDelivery(
      <String, dynamic>{
        'chan:webhook': {'status': 'pending', 'message': '旧'},
        'chan:fnthink': {'status': 'queued', 'message': 'fanout: 1/1'},
      },
      postTimeMs: oldEnough,
      nowMs: now,
      olderThan: olderThan,
    );
    expect(next, isNotNull);
    expect(next!['chan:webhook']['status'], 'failed');
    expect(next['chan:webhook']['message'], deliveryNoReceiptReason);
    expect(next['chan:fnthink']['status'], 'failed');
    expect(next['chan:fnthink']['message'], deliveryNoReceiptReason);
  });

  test('终态一格都不碰；只有一格里是 pending 也只改那一格', () {
    final next = sweepStaleDelivery(
      <String, dynamic>{
        'chan:webhook': {'status': 'success', 'message': 'ok'},
        'chan:email': {'status': 'failed', 'message': '超时'},
        'chan:fnthink': {'status': 'queued', 'message': 'fanout: 1/1'},
        'chan:app': {'status': 'paused', 'message': ''},
      },
      postTimeMs: oldEnough,
      nowMs: now,
      olderThan: olderThan,
    );
    expect(next, isNotNull);
    expect(next!['chan:webhook'], {'status': 'success', 'message': 'ok'});
    expect(next['chan:email'], {'status': 'failed', 'message': '超时'});
    expect(next['chan:app'], {'status': 'paused', 'message': ''});
    expect(next['chan:fnthink']['status'], 'failed');
  });

  test('没有未终态格子 ⇒ null（不白写一次库）', () {
    expect(
      sweepStaleDelivery(
        <String, dynamic>{
          'chan:webhook': {'status': 'success', 'message': 'ok'},
          'chan:email': {'status': 'intercepted', 'message': ''},
        },
        postTimeMs: oldEnough,
        nowMs: now,
        olderThan: olderThan,
      ),
      isNull,
    );
  });

  test('postTime 未知（0）不猜：不去动它', () {
    expect(
      sweepStaleDelivery(
        <String, dynamic>{
          'chan:webhook': {'status': 'pending', 'message': ''},
        },
        postTimeMs: 0,
        nowMs: now,
        olderThan: olderThan,
      ),
      isNull,
    );
  });

  test('202 已受理的 queued 是终态：再久也不改成 failed', () {
    expect(
      sweepStaleDelivery(
        <String, dynamic>{
          'chan:fnthink': {
            'status': 'queued',
            'message': '已受理',
            'httpCode': 202,
          },
        },
        postTimeMs: oldEnough,
        nowMs: now,
        olderThan: olderThan,
      ),
      isNull,
    );
  });

  test('同一条里 202 那格不动、没有码的 queued 照旧清扫', () {
    final next = sweepStaleDelivery(
      <String, dynamic>{
        'chan:fnthink': {'status': 'queued', 'message': '', 'httpCode': 202},
        'chan:webhook': {'status': 'queued', 'message': 'queued: 1 target(s)'},
        'chan:email': {'status': 'pending', 'message': ''},
      },
      postTimeMs: oldEnough,
      nowMs: now,
      olderThan: olderThan,
    );
    expect(next, isNotNull);
    expect(next!['chan:fnthink'], {
      'status': 'queued',
      'message': '',
      'httpCode': 202,
    });
    expect(next['chan:webhook']['status'], 'failed');
    expect(next['chan:email']['status'], 'failed');
  });

  group('restoreAcceptedNoReceiptDelivery（存量修复）', () {
    test('failed(no-receipt) + 202 ⇒ queued，其余字段原样保留', () {
      final next = restoreAcceptedNoReceiptDelivery(<String, dynamic>{
        'chan:fnthink': {
          'status': 'failed',
          'message': deliveryNoReceiptReason,
          'httpCode': 202,
          'attempts': 2,
        },
      });
      expect(next, isNotNull);
      expect(next!['chan:fnthink'], {
        'status': 'queued',
        'message': '',
        'httpCode': 202,
        'attempts': 2,
      });
    });

    test('没有 202 的 no-receipt 不动（真失败不许被翻案）', () {
      expect(
        restoreAcceptedNoReceiptDelivery(<String, dynamic>{
          'chan:fnthink': {
            'status': 'failed',
            'message': deliveryNoReceiptReason,
          },
        }),
        isNull,
      );
    });

    test('别的失败原因不动；同一张表里只修该修的那格', () {
      final next = restoreAcceptedNoReceiptDelivery(<String, dynamic>{
        'chan:fnthink': {
          'status': 'failed',
          'message': deliveryNoReceiptReason,
          'httpCode': 202,
        },
        'chan:webhook': {
          'status': 'failed',
          'message': 'HTTP 502',
          'httpCode': 502,
        },
      });
      expect(next, isNotNull);
      expect(next!['chan:fnthink']['status'], 'queued');
      expect(next['chan:webhook'], {
        'status': 'failed',
        'message': 'HTTP 502',
        'httpCode': 502,
      });
    });
  });

  group('R5：仍在延迟队列里排队的行豁免清扫', () {
    test('到时限的 pending 也不动：它还没到发的时候', () {
      expect(
        sweepStaleDelivery(
          <String, dynamic>{
            'chan:webhook': {'status': 'pending', 'message': ''},
          },
          postTimeMs: oldEnough,
          nowMs: now,
          olderThan: olderThan,
          awaitingDelayedPush: true,
        ),
        isNull,
      );
    });

    test('到时限的 queued（没有 202）同样不动', () {
      expect(
        sweepStaleDelivery(
          <String, dynamic>{
            'chan:fnthink': {
              'status': 'queued',
              'message': 'queued: 1 target(s)',
            },
          },
          postTimeMs: oldEnough,
          nowMs: now,
          olderThan: olderThan,
          awaitingDelayedPush: true,
        ),
        isNull,
      );
    });

    test('默认不豁免：旧行为逐字保持（不传参数＝false）', () {
      final next = sweepStaleDelivery(
        <String, dynamic>{
          'chan:webhook': {'status': 'pending', 'message': ''},
        },
        postTimeMs: oldEnough,
        nowMs: now,
        olderThan: olderThan,
      );
      expect(next, isNotNull);
      expect(next!['chan:webhook']['status'], 'failed');
    });
  });
}
