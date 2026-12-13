import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:notice_transmit/models/fnthink_inbox_message.dart';
import 'package:notice_transmit/services/fnthink_receive_loop.dart';
import 'package:notice_transmit/services/fnthink_receiver_service.dart';

/// 收货循环（#126 第三片）。这里盯的是**顺序与后果**，不是节奏的数字（那些在契约与内核里，
/// 由 `packages/fnthink_push/test/receive_kernel_test.dart` 钉）。四件事每件一个"写反了会怎样"：
///  ① 落库失败还去 ack ⇒ 服务端按 ack 删正文，用户两头都没有；
///  ② 重发的那条因为"表里已经有了"就跳过 ack ⇒ 它在服务端队列里一直占着 pending 额度，
///     表现是"这条永远在投递中"；
///  ③ ack 撞 429 还继续发 ⇒ 拿积压去敲闸门，剩下的每条都白耗一发额度；
///  ④ 一轮没结束就起下一轮 ⇒ 同一条被 ack 两次、未读数上下跳。
/// 顺带钉一条隐私：一轮的账（`summary`）里不许出现标题与正文。
/// 假排期返回的定时器都记在这里，逐个取消 —— flutter_test 在用例结束时会对
/// "还挂着的 Timer" 报错，而这里故意不真的按间隔回调（间隔的取值由 `scheduled` 那份账判）。
final _timers = <Timer>[];

void main() {
  tearDown(() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  });

  _t105cReceipts();
  _t154ReceiptDelivery();
  _roundStuckWatchdog();

  // ── T185：长轮询只该在**定时器那一轮**发生 ──────────────────────────────
  group('长轮询与手动收取', () {
    test('手动那一轮走 pollNow（不 hold），定时器那一轮仍走 poll', () async {
      final h = _Harness();
      final loop = h.loop();
      await loop.runOnce(manual: true);
      expect(h.pollNowCalls, 1);
      expect(h.pollCalls, 0, reason: '手动点了「立即收取」却被服务端 hold 25 秒，界面上就是按钮坏了');
      await loop.runOnce();
      expect(h.pollCalls, 1);
      expect(h.pollNowCalls, 1);
    });

    test('手动撞上在途的 hold ⇒ 先叫停，再跑真正的手动轮（不返回 skipped）', () async {
      var cancelCalls = 0;
      final hold = Completer<FnthinkReceiveOutcome>();
      final loop = FnthinkReceiveLoop(
        poll: () => hold.future,
        pollNow: () async => _ok(const []),
        cancelPoll: () async {
          cancelCalls++;
          if (!hold.isCompleted) {
            hold.complete(
              const FnthinkReceiveOutcome(
                status: FnthinkPollStatus.transportError,
                nextDelay: Duration(seconds: 20),
              ),
            );
          }
        },
        ack: (messageId, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        nowMs: () => 1700000000000,
        schedule: (_, _) => Timer(Duration.zero, () {}),
      );
      final held = loop.runOnce();
      await Future<void>.delayed(Duration.zero);
      final manual = await loop.runOnce(manual: true);
      expect(cancelCalls, 1, reason: '不叫停的话这一发要等整个 hold（25 秒）');
      expect(manual.skipped, isFalse);
      await held;
    });

    test('pollNow 没接 ⇒ 退回同一条路（老装配不因少这一格而崩）', () async {
      var pollCalls = 0;
      final loop = FnthinkReceiveLoop(
        poll: () async {
          pollCalls++;
          return _ok(const []);
        },
        ack: (messageId, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        nowMs: () => 1700000000000,
        schedule: (_, _) => Timer(Duration.zero, () {}),
      );
      await loop.runOnce(manual: true);
      expect(pollCalls, 1);
    });
  });

  group('顺序：取货 → 落库 → ack', () {
    test('三条取到就三条落库、三条各 ack 一次 delivered', () async {
      final h = _Harness();
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2'), _msg('m_3')]),
            ],
          )
          .runOnce();
      expect(report.taken, 3);
      expect(report.inserted, 3);
      expect(report.acked, 3);
      expect(h.persisted.map((m) => m.messageId), ['m_1', 'm_2', 'm_3']);
      expect(h.ackOrder, ['m_1', 'm_2', 'm_3']);
      expect(h.ackResults, ['delivered', 'delivered', 'delivered']);
    });

    test('落库的字段与 poll 那条逐一对得上（sender 不许在中途掉）', () async {
      final h = _Harness();
      await h
          .loop(
            pollScript: [
              _ok([_msg('m_1', sender: 'endpoint:ep_7')]),
            ],
            nowMs: () => 1780000000000,
          )
          .runOnce();
      final one = h.persisted.single;
      expect(one.messageId, 'm_1');
      expect(one.sender, 'endpoint:ep_7');
      expect(one.type, 'notice');
      expect(one.title, '机箱温度');
      expect(one.body, '温度 63 度（m_1）');
      expect(one.receivedAt, 1780000000000);
      expect(one.read, isFalse);
      expect(one.ackResult, '');
    });

    test('① 落库失败的那条绝不 ack（ack 会让服务端立刻删正文）', () async {
      final h = _Harness(failPersistFor: ['m_2']);
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2'), _msg('m_3')]),
            ],
          )
          .runOnce();
      expect(report.persistedFailed, 1);
      expect(h.persisted.map((m) => m.messageId), ['m_1', 'm_3']);
      expect(h.ackOrder, ['m_1', 'm_3'], reason: '没落到盘上的那条不许报成功');
      expect(report.acked, 2);
    });

    test('② 表里已有的那条（服务端在重发）仍然再 ack 一次', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          _ok([_msg('m_1')]),
        ],
      );
      await loop.runOnce();
      final report = await loop.runOnce();
      expect(report.duplicate, 1);
      expect(report.inserted, 0);
      expect(h.ackOrder, ['m_1', 'm_1'], reason: '跳过它就是让它永远挂在服务端队列里');
    });

    test('B55：表里已有那条**不再显示一次**（仍然再 ack，但报 delivered）', () async {
      final shown = <String>[];
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          _ok([_msg('m_1')]),
        ],
        display: (message) async {
          shown.add(message.messageId);
          return true;
        },
      );

      await loop.runOnce();
      expect(shown, ['m_1'], reason: '第一次当然要显示');
      expect(h.ackResults, ['displayed']);

      final report = await loop.runOnce();
      expect(report.duplicate, 1);
      expect(report.displayed, 0);
      expect(
        shown,
        ['m_1'],
        reason:
            'B55：已在表里 = 这一条早就弹过，重投再弹一次就是同一条通知响两遍'
            '（渠道 IMPORTANCE_HIGH + 声音震动，且原生没有 setOnlyAlertOnce）',
      );
      expect(
        h.ackResults,
        ['displayed', 'delivered'],
        reason:
            '必须再 ack（否则永远挂在服务端队列里），但这一轮没把新东西放到用户眼前 '
            '⇒ 报 delivered，不替服务端宣布"用户刚看过了"',
      );
      expect(report.acked, 1);
    });

    test('B70：表里有但从没弹过（P1-1 补库那条）⇒ 补弹一次并报 displayed', () async {
      final h = _Harness();
      // 先让表里有一行：等价于 `FnthinkPersistRetryQueue.drain()` 补库成功
      // —— 它只写表、不显示，于是留下"表里有、从没弹过"。
      await h.persist(_inbox('m_1'));
      final shown = <String>[];
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1')]),
            ],
            display: (message) async {
              shown.add(message.messageId);
              return true;
            },
            displayedAtOf: h.displayedAt,
            markDisplayed: h.markDisplayed,
          )
          .runOnce();
      expect(report.duplicate, 1);
      expect(report.displayed, 1, reason: '从没弹过的那条必须补弹一次；只 ack 会让它永远只在收件列表里');
      expect(shown, ['m_1']);
      expect(h.ackResults, ['displayed']);
      expect(
        h.displayedMarkers['m_1'],
        isNotNull,
        reason: '弹过之后要落账，下一次服务端重投才不会再弹一遍',
      );
    });

    test('B70：表里已有且弹过的 ⇒ 仍然只再 ack，不再弹（B55 的判据不变）', () async {
      final h = _Harness();
      await h.persist(_inbox('m_1'));
      h.displayedMarkers['m_1'] = 1700000000000;
      final shown = <String>[];
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1')]),
            ],
            display: (message) async {
              shown.add(message.messageId);
              return true;
            },
            displayedAtOf: h.displayedAt,
            markDisplayed: h.markDisplayed,
          )
          .runOnce();
      expect(report.duplicate, 1);
      expect(report.displayed, 0);
      expect(shown, isEmpty);
      expect(h.ackResults, ['delivered']);
    });

    test('B70：从没呈现过的 known 行是远程指令 ⇒ 不弹、按指令处理并落呈现账', () async {
      final h = _Harness();
      await h.persist(_inbox('m_1'));
      var commanded = 0;
      final shown = <String>[];
      await h
          .loop(
            pollScript: [
              _ok([_msg('m_1')]),
            ],
            display: (message) async {
              shown.add(message.messageId);
              return true;
            },
            displayedAtOf: h.displayedAt,
            markDisplayed: h.markDisplayed,
            onCommand: (message) async {
              commanded++;
              return true;
            },
          )
          .runOnce();
      expect(commanded, 1);
      expect(shown, isEmpty, reason: '指令不许以通知的形状弹出来');
      expect(h.ackResults, ['delivered']);
      expect(
        h.displayedMarkers['m_1'],
        isNotNull,
        reason: '指令也消费了这一条 —— 重投时不能再当通知弹',
      );
    });
  });

  /// P1-1：落库失败扣队列 + 开跑前重试队列。
  ///
  /// 这两个钩子不改任何既有判据 —— 它们只是给"落库失败"那一格加一条本机自己的后路。
  /// 所以这里钉的重点是**不许改变原有语义**：不 ack、不显示、不挡取货。
  group('P1-1 落库失败扣队列与开跑前重试', () {
    test('落库失败的那条被扣进队列，且仍然不 ack 也不显示', () async {
      final h = _Harness(failPersistFor: ['m_2']);
      final queued = <String>[];
      var shown = 0;
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2')]),
            ],
            onPersistFailed: (message) async => queued.add(message.messageId),
          )
          .runOnce();
      expect(queued, ['m_2']);
      expect(report.persistedFailed, 1);
      // 扣下不等于 ack：① 那条不变量原封不动。
      expect(h.ackOrder, ['m_1']);
      expect(shown, 0);
    });

    test('入队钩子自己抛异常也不许把这一轮带走（其余条照常 ack）', () async {
      final h = _Harness(failPersistFor: ['m_2']);
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2'), _msg('m_3')]),
            ],
            onPersistFailed: (_) async => throw StateError('队列也写不进去'),
          )
          .runOnce();
      expect(report.persistedFailed, 1);
      expect(h.ackOrder, ['m_1', 'm_3']);
      expect(report.acked, 2);
    });

    test('开跑之前先重试一次队列，且排在取货之前', () async {
      final h = _Harness();
      final order = <String>[];
      await h
          .loop(
            pollScript: [_ok(const [])],
            beforeRound: () async => order.add('drain'),
          )
          .runOnce();
      order.add('after');
      expect(order, ['drain', 'after']);
      expect(h.pollCalls, 1);
    });

    test('重试钩子抛异常也不挡取货（这一轮照常落库与 ack）', () async {
      final h = _Harness();
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1')]),
            ],
            beforeRound: () async => throw StateError('队列读不出来'),
          )
          .runOnce();
      expect(report.taken, 1);
      expect(report.inserted, 1);
      expect(h.ackOrder, ['m_1']);
    });

    test('两个钩子都不接（旧装配）时行为与过去完全一致', () async {
      final h = _Harness(failPersistFor: ['m_2']);
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2')]),
            ],
          )
          .runOnce();
      expect(report.persistedFailed, 1);
      expect(h.ackOrder, ['m_1']);
      expect(report.acked, 1);
    });
  });

  group('失败与闸门', () {
    test('取货没成功 ⇒ 不落库不 ack，也不产生"这条没了"的判断', () async {
      final h = _Harness();
      final report = await h
          .loop(
            pollScript: [
              const FnthinkReceiveOutcome(
                status: FnthinkPollStatus.rateLimited,
                nextDelay: Duration(seconds: 11),
                reason: 'rate-limited:11',
              ),
            ],
          )
          .runOnce();
      expect(report.status, FnthinkPollStatus.rateLimited);
      expect(report.nextDelay, const Duration(seconds: 11));
      expect(h.persisted, isEmpty);
      expect(h.ackOrder, isEmpty);
    });

    test('③ ack 撞 429 ⇒ 本轮剩下的不发，等待时间用服务端给的那个', () async {
      final h = _Harness();
      h.ackByMessage['m_2'] = [
        const FnthinkAckResult(
          status: FnthinkPollStatus.rateLimited,
          nextDelay: Duration(seconds: 30),
          serverReceipt: 'queued',
        ),
      ];
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2'), _msg('m_3')]),
            ],
          )
          .runOnce();
      expect(h.ackOrder, ['m_1', 'm_2'], reason: '第三条不许再发');
      expect(report.acked, 1);
      expect(report.ackSkipped, 1);
      expect(report.ackFailed, 0, reason: '429 不是"这一条没送达"的意思');
      expect(report.nextDelay, const Duration(seconds: 30));
    });

    test('ack 的一般性失败计入 ackFailed，剩下的照发、下一轮照常排', () async {
      final h = _Harness();
      h.ackByMessage['m_1'] = [
        const FnthinkAckResult(
          status: FnthinkPollStatus.rejectedUnsigned,
          nextDelay: Duration(seconds: 20),
          reason: 'rejected-unsigned',
        ),
      ];
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1'), _msg('m_2')]),
            ],
          )
          .runOnce();
      expect(report.ackFailed, 1);
      expect(report.acked, 1);
      expect(h.ackOrder, ['m_1', 'm_2']);
      expect(report.nextDelay, const Duration(seconds: 20));
    });
  });

  group('一轮只跑一轮', () {
    test('④ 上一轮还在途 ⇒ 整轮跳过，第二次连 poll 都不发', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          _ok([_msg('m_1')]),
        ],
      );
      final slow = loop.runOnce();
      // async 函数体在第一个 await 之前是同步跑的：这里 _inRound 已经立起来了。
      final second = await loop.runOnce();
      expect(second.skipped, isTrue);
      expect(second.reason, 'round-in-progress');
      // 跳过之后必须**等一会儿**再排：拿 zero 排等于把"跳过"变成一台空转的马达。
      expect(second.nextDelay, greaterThan(Duration.zero));
      await slow;
      expect(h.pollCalls, 1, reason: '被跳过的那一轮不该产生任何 IO');
    });

    test('跳过不算失败：在途时连点两次，排期仍停在保守值', () async {
      final h = _Harness();
      var calls = 0;
      final hold = Completer<FnthinkReceiveOutcome>();
      final loop = FnthinkReceiveLoop(
        poll: () {
          calls++;
          return calls == 1 ? Future.value(_ok(const [])) : hold.future;
        },
        ack: h.ack,
        persist: h.persist,
        nowMs: () => 1700000000000,
        schedule: h.schedule,
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled, isNotEmpty);
      // 第二轮进入在途
      h.callbacks.last();
      await Future<void>.delayed(Duration.zero);
      // 在途时连点两次：两次都 skipped
      h.callbacks.last();
      await Future<void>.delayed(Duration.zero);
      h.callbacks.last();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled.length, greaterThanOrEqualTo(3));
      for (final d in h.scheduled.skip(1)) {
        expect(
          d,
          const Duration(seconds: 60),
          reason: '跳过用保守间隔（60s），不许按 failureBackoff 缩到 5/15/30s',
        );
      }
      hold.complete(_ok(const []));
      await Future<void>.delayed(Duration.zero);
      loop.stop();
    });

    test('start 立刻跑一轮并按 nextDelay 排下一轮；stop 之后不再排', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          _ok([_msg('m_1')]),
        ],
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.persisted.map((m) => m.messageId), ['m_1']);
      expect(h.scheduled, [const Duration(seconds: 20)]);

      loop.stop();
      expect(loop.isRunning, isFalse);
      expect(h.scheduled, hasLength(1), reason: '停了还排下一轮 = 关不掉的收货');
    });

    test('门铃叫醒接管定时器：健康档 300s 的旧排期换成这一轮的 20s', () async {
      final h = _Harness();
      final scheduled = <Duration>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => const FnthinkReceiveOutcome(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 300),
        ),
        pollNow: () async => _ok([_msg('m_1')]),
        ack: h.ack,
        persist: h.persist,
        nowMs: () => 1700000000000,
        schedule: (delay, callback) {
          scheduled.add(delay);
          final t = Timer(Duration.zero, () {});
          _timers.add(t);
          return t;
        },
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(scheduled, [const Duration(seconds: 300)]);
      loop.wakeNow();
      await Future<void>.delayed(Duration.zero);
      expect(h.persisted.map((m) => m.messageId), ['m_1']);
      expect(
        scheduled.last,
        const Duration(seconds: 20),
        reason: '叫醒轮不接管定时器 ⇒ 下一次轮询仍停在 300s；丢一次唤醒就是实测那条「第二条晚 6 分 37 秒」',
      );
      loop.stop();
    });

    test('叫醒轮空手而归也只排 20s：不许再回到 300s 兜底', () async {
      final scheduled = <Duration>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => const FnthinkReceiveOutcome(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 300),
        ),
        pollNow: () async => const FnthinkReceiveOutcome(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 300),
        ),
        ack: (_, _) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        nowMs: () => 1700000000000,
        schedule: (delay, callback) {
          scheduled.add(delay);
          final t = Timer(Duration.zero, () {});
          _timers.add(t);
          return t;
        },
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(scheduled, [const Duration(seconds: 300)]);
      loop.wakeNow();
      await Future<void>.delayed(Duration.zero);
      expect(
        scheduled.last,
        const Duration(seconds: 20),
        reason:
            '模拟内核仍报 300s（旧契约/服务端兜底）时，叫醒轮空手也不许沿用 —— 第二条仍要等 5 分钟；'
            '1.6.8 的注释写着"丢一次唤醒最多 20 秒补取"，代码必须做到',
      );
      loop.stop();
    });

    test('降级重排只换定时器：300s → 20s，不额外跑一轮', () async {
      final scheduled = <Duration>[];
      var polls = 0;
      final loop = FnthinkReceiveLoop(
        poll: () async {
          polls++;
          return const FnthinkReceiveOutcome(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 300),
          );
        },
        ack: (_, _) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        nowMs: () => 1700000000000,
        schedule: (delay, callback) {
          scheduled.add(delay);
          final t = Timer(Duration.zero, () {});
          _timers.add(t);
          return t;
        },
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(scheduled, [const Duration(seconds: 300)]);
      expect(polls, 1);

      loop.reschedule(const Duration(seconds: 20));
      expect(scheduled, [
        const Duration(seconds: 300),
        const Duration(seconds: 20),
      ], reason: 'degraded 只换排期；旧 300s 不被替换，短轮询就要等满 5 分钟才生效');
      expect(polls, 1, reason: '重排不是补轮：探针由 probeOnStale 负责，这里多跑一轮会重复取货');
      loop.stop();
    });

    test('门铃落在在途那一轮上：不叫停它，这一轮收尾后立刻补一轮（只排一个定时器）', () async {
      final h = _Harness();
      final scheduled = <Duration>[];
      final held = Completer<FnthinkReceiveOutcome>();
      var cancelCalls = 0;
      final loop = FnthinkReceiveLoop(
        poll: () => held.future,
        pollNow: () async => _ok(const []),
        ack: h.ack,
        persist: h.persist,
        nowMs: () => 1700000000000,
        cancelPoll: () async {
          cancelCalls++;
          if (!held.isCompleted) held.complete(_ok(const []));
        },
        schedule: (delay, callback) {
          scheduled.add(delay);
          final t = Timer(Duration.zero, () {});
          _timers.add(t);
          return t;
        },
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      loop.wakeNow();
      await Future<void>.delayed(Duration.zero);
      // T219：这一发长轮询正带着货回来（服务端先 resolve waiter、再发 SSE），
      // 叫停它 = 服务端已 writableFinished 不退回 = 那条消息等满 180 秒（2026-11-28 的 184 秒）。
      expect(
        cancelCalls,
        0,
        reason: '门铃复用了「立即收取」的入口，把在途那一发 abort 掉：货已经写进响应，服务端不退回',
      );
      expect(
        scheduled,
        isEmpty,
        reason: '这一轮还没收尾，不许长出第二个排期者（两个 _tick = 重复 ack、未读数上下跳）',
      );

      held.complete(_ok(const []));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(cancelCalls, 0);
      expect(scheduled, [Duration.zero], reason: '门铃那一笔在收尾时兑现：立刻补一轮，而不是等常态间隔');
      loop.stop();
    });

    test('排下去的那一下真的会再起一轮（回调没接错地方）', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          _ok([_msg('m_1')]),
          _ok([_msg('m_2')]),
        ],
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.pollCalls, 1);
      expect(h.callbacks, hasLength(1));

      h.callbacks.single(); // 模拟定时器到点
      await Future<void>.delayed(Duration.zero);
      expect(h.pollCalls, 2);
      expect(h.persisted.map((m) => m.messageId), ['m_1', 'm_2']);
      loop.stop();
    });

    test('一轮里冒出来的异常不断链：按一个保守间隔排回去', () async {
      final h = _Harness();
      final loop = FnthinkReceiveLoop(
        poll: () async => throw StateError('不该冒出来的错'),
        ack: h.ack,
        persist: h.persist,
        schedule: h.schedule,
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled, [const Duration(seconds: 60)]);
    });
  });

  group('T215 片2：连续失败退避', () {
    FnthinkReceiveOutcome fail(String reason) => FnthinkReceiveOutcome(
      status: FnthinkPollStatus.transportError,
      reason: reason,
      nextDelay: const Duration(seconds: 20),
    );

    test('连续失败按 5→15→30→60，成功清零', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          fail('transport:SocketException'),
          fail('transport:SocketException'),
          fail('gateway-timeout:554'),
          fail('transport:HandshakeException'),
          _ok(const []),
        ],
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled, [const Duration(seconds: 5)]);

      for (final expected in const [
        Duration(seconds: 15),
        Duration(seconds: 30),
        Duration(seconds: 60),
        Duration(seconds: 20),
      ]) {
        h.callbacks.last();
        await Future<void>.delayed(Duration.zero);
        expect(h.scheduled.last, expected);
      }
      loop.stop();
    });

    test('手动取消那一发不算失败，立刻重跑', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [fail('transport:RequestAbortedException')],
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled.single, Duration.zero);
      loop.stop();
    });

    // ── 2026-12-12 延迟修复变更③：读 body 超时立刻补一发（每段连续失败只补一次）──
    //
    // 「响应头到了、body 没来」与「服务端连响应头都没回」在 status 上是同一个
    // （transportError），只有 reason 分得开。前者立刻补一发是对的：服务端那一发已经把货
    // 交出去并在等 ack（变更①的 5s 回收窗兜底），这批字节没落地，等 5/15/30/60 只是拖。
    test('body 读超时：第一次立刻补一发；第二次同因失败回到退避表', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          fail('transport:FnthinkBodyReadTimeout'),
          fail('transport:FnthinkBodyReadTimeout'),
        ],
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled, [
        Duration.zero,
      ], reason: '响应头都到手了，货已经在服务端等 ack —— 立刻补一发');

      h.callbacks.last();
      await Future<void>.delayed(Duration.zero);
      expect(
        h.scheduled.last,
        const Duration(seconds: 15),
        reason:
            '第二次同因失败 `_failureStreak` 已是 2 ⇒ 回退到退避表；'
            '不设这一格就会变成对着坏连接狂敲的热循环',
      );
      loop.stop();
    });

    test('body 读超时不污染其它失败：send 超时仍走退避表第一档', () async {
      final h = _Harness();
      final loop = h.loop(pollScript: [fail('transport:TimeoutException')]);
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(
        h.scheduled.single,
        const Duration(seconds: 5),
        reason: 'send 超时 = 服务端连响应头都没回，那是网络/服务端的事，必须照常退避',
      );
      loop.stop();
    });

    test('429 的 Retry-After 优先于本退避', () async {
      final h = _Harness();
      final loop = h.loop(
        pollScript: [
          const FnthinkReceiveOutcome(
            status: FnthinkPollStatus.rateLimited,
            reason: 'rate-limited:17',
            nextDelay: Duration(seconds: 17),
          ),
        ],
      );
      loop.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.scheduled.single, const Duration(seconds: 17));
      loop.stop();
    });
  });

  group('⑤ 显示与 ack 的取值', () {
    /// 三条一轮：落库都成功，display 的行为决定每条报的是 displayed 还是 delivered。
    Future<
      (
        List<(String, String)> acks,
        FnthinkLoopReport report,
        List<String> order,
      )
    >
    roundWith({
      Future<bool> Function(String messageId)? display,
      List<String> failPersistFor = const [],
    }) async {
      final acks = <(String, String)>[];
      final order = <String>[];
      final loop = FnthinkReceiveLoop(
        poll: () async =>
            _ok([_msg('m_1'), _msg('m_2', sender: 'endpoint:ep_7')]),
        ack: (id, result) async {
          acks.add((id, result));
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (message) async {
          order.add('persist:${message.messageId}');
          if (failPersistFor.contains(message.messageId)) {
            throw StateError('盘满');
          }
          return true;
        },
        display: display == null
            ? null
            : (message) async {
                order.add('display:${message.messageId}');
                return await display(message.messageId);
              },
        schedule: (delay, callback) => Timer(Duration.zero, () {}),
      );
      return (acks, await loop.runOnce(), order);
    }

    test('显示成功 ⇒ 报 displayed；一条消息一轮只 ack 一次', () async {
      final (acks, report, _) = await roundWith(display: (_) async => true);
      expect(acks, [('m_1', 'displayed'), ('m_2', 'displayed')]);
      expect(report.displayed, 2);
      expect(report.acked, 2);
    });

    test('显示失败（权限被关）⇒ 退回 delivered，仍然 ack', () async {
      final (acks, report, _) = await roundWith(
        display: (id) async => id != 'm_2',
      );
      expect(acks, [('m_1', 'displayed'), ('m_2', 'delivered')]);
      expect(report.displayed, 1);
      expect(report.acked, 2, reason: '没显示不等于没收到：这条确实已经在本机表里了');
    });

    test('display 抛异常 ⇒ 按未显示处理，不把整轮带崩', () async {
      final (acks, report, _) = await roundWith(
        display: (id) async => throw StateError('渠道炸了'),
      );
      expect(acks.map((a) => a.$2).toSet(), {'delivered'});
      expect(report.acked, 2);
      expect(report.displayed, 0);
    });

    test('没接显示链路（null）⇒ 一律 delivered（这就是 T48 之前的形状）', () async {
      final (acks, report, order) = await roundWith();
      expect(acks.map((a) => a.$2).toSet(), {'delivered'});
      expect(report.displayed, 0);
      expect(
        order.where((o) => o.startsWith('display:')),
        isEmpty,
        reason: '没有链路就不该假装调用过',
      );
    });

    test('顺序：先落库再显示；落库失败的那条既不显示也不 ack', () async {
      final (acks, _, order) = await roundWith(
        display: (_) async => true,
        failPersistFor: ['m_2'],
      );
      expect(order, ['persist:m_1', 'display:m_1', 'persist:m_2']);
      expect(acks, [('m_1', 'displayed')], reason: 'm_2 没落到盘上，连显示都不许发生');
    });
  });

  group('⑥ ack 记账只在服务端收下之后', () {
    /// 三条一轮，ack 结果可编程；记到账上的 (id, result, at) 全收回 `writes`。
    Future<(List<(String, String, int)> writes, FnthinkLoopReport report)>
    roundWithAck({
      Map<String, FnthinkAckResult> ackByMessage = const {},
      int? at,
      bool Function()? noHook,
    }) async {
      final writes = <(String, String, int)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1'), _msg('m_2')]),
        ack: (id, result) async =>
            ackByMessage[id] ??
            const FnthinkAckResult(
              status: FnthinkPollStatus.ok,
              nextDelay: Duration(seconds: 20),
            ),
        persist: (_) async => true,
        recordAck: (noHook?.call() ?? false)
            ? null
            : ({required messageId, required result, required at}) async {
                writes.add((messageId, result, at));
                return true;
              },
        nowMs: () => at ?? 1700000000000,
        schedule: (delay, callback) => Timer(Duration.zero, () {}),
      );
      return (writes, await loop.runOnce());
    }

    const rateLimited = FnthinkAckResult(
      status: FnthinkPollStatus.rateLimited,
      nextDelay: Duration(seconds: 30),
      serverReceipt: 'queued',
    );
    const rejected = FnthinkAckResult(
      status: FnthinkPollStatus.rejectedUnsigned,
      nextDelay: Duration(seconds: 20),
      reason: 'rejected-unsigned',
    );

    test('服务端收下 ⇒ 记上，且记的是这一条该报的那个结论', () async {
      final (writes, report) = await roundWithAck();
      expect(writes, [
        ('m_1', 'delivered', 1700000000000),
        ('m_2', 'delivered', 1700000000000),
      ]);
      expect(report.acked, 2);
    });

    test('撞 429 的那条不记 ⇒ 本机不许以为自己报过了', () async {
      final (writes, report) = await roundWithAck(
        ackByMessage: {'m_1': rateLimited},
      );
      expect(
        writes,
        isEmpty,
        reason: '429 没报成。记下来就是详情写"我报过 delivered"而服务端没收到，于是这条永远重发',
      );
      expect(report.acked, 0);
    });

    test('验签失败那条不记（与 429 同一条道理：没报成 ≠ 报过了）', () async {
      final (writes, _) = await roundWithAck(ackByMessage: {'m_2': rejected});
      expect(writes.map((w) => w.$1), ['m_1']);
    });

    test('记的是**报出去那一刻**的时钟，不是本轮开始那一刻', () async {
      var tick = 1700000000000;
      final writes = <(String, String, int)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1')]),
        ack: (id, result) async {
          tick = 1700000012345; // 一次往返之后
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (_) async => true,
        recordAck: ({required messageId, required result, required at}) async {
          writes.add((messageId, result, at));
          return true;
        },
        nowMs: () => tick,
        schedule: (delay, callback) => Timer(Duration.zero, () {}),
      );
      await loop.runOnce();
      expect(writes.single.$3, 1700000012345);
    });

    test('记账钩子抛异常不断链：账照记、本轮照收', () async {
      final writes = <(String, String, int)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1'), _msg('m_2')]),
        ack: (id, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        recordAck: ({required messageId, required result, required at}) async {
          if (messageId == 'm_1') throw StateError('表被占着');
          writes.add((messageId, result, at));
          return true;
        },
        schedule: (delay, callback) => Timer(Duration.zero, () {}),
      );
      final report = await loop.runOnce();
      expect(report.acked, 2, reason: '本机记忆丢了不等于 ack 没成功');
      expect(writes.map((w) => w.$1), ['m_2']);
    });

    test('没接记账钩子 ⇒ 一次都不写（那一列的空是"没人写"，不是"写失败"）', () async {
      final (writes, report) = await roundWithAck(noHook: () => true);
      expect(writes, isEmpty);
      expect(report.acked, 2);
    });
  });

  group('账目可见但不泄露内容', () {
    test('summary 里有各档计数，却没有标题与正文', () async {
      final h = _Harness();
      final report = await h
          .loop(
            pollScript: [
              _ok([_msg('m_1')], pending: 7),
            ],
          )
          .runOnce();
      final text = report.summary;
      expect(text, contains('待取 7'));
      expect(text, contains('ack 1/0_skip0'));
      expect(text, isNot(contains('机箱温度')));
      expect(text, isNot(contains('温度 63 度')));
    });
  });

  group('等本机答复的配对请求要过循环这一层', () {
    test('这一轮 poll 带回的那一条，会出现在这一轮的账里', () async {
      final h = _Harness();
      final report = await h
          .loop(
            pollScript: [
              _ok(
                const [],
                pairRequests: const [
                  FnthinkPairRequest(
                    requestId: 'pr_9',
                    requester: '8KMNPQRSTVWX999777',
                    requesterPublicKey: 'AAAA',
                    level: 'L1',
                  ),
                ],
              ),
            ],
          )
          .runOnce();
      expect(
        report.pairRequests.map((r) => r.requestId),
        ['pr_9'],
        reason:
            '循环是"服务端有什么要本机答复"的唯一读者。这里把它丢了，'
            '页面就只能自己去 poll 一次 —— 那是第二个读法',
      );
      expect(report.summary, contains('待配对 1'));
    });

    test('取货失败的那一轮不带回任何请求（账里是空的，由调用方决定不改口）', () async {
      final h = _Harness();
      final report = await h
          .loop(
            pollScript: [
              const FnthinkReceiveOutcome(
                status: FnthinkPollStatus.transportError,
                nextDelay: Duration(seconds: 30),
                reason: 'transport',
              ),
            ],
          )
          .runOnce();
      expect(
        report.status,
        isNot(FnthinkPollStatus.ok),
        reason: '"这轮没看到"必须能被分辨出来 —— 空的 pairRequests 在 ok 与失败两种轮里是两件事',
      );
      expect(report.pairRequests, isEmpty);
    });
  });

  group('远程指令那一格（片3c：命中就不按通知弹）', () {
    // ⚠ 这一组钉的是**循环里那一段顺序**（落库 → 问是不是指令 → 才决定弹不弹）。
    //   装配那一跳另有守卫（`test/architecture/fnthink_receive_wiring_test.dart`）：
    //   2026-10-12 量到 `buildFnthinkReceiveLoop` 漏传 `onCommand: spec.onCommand`，
    //   而**这一组当时全绿** —— 每条用例都把 hook 当构造参数直接递给循环，不经过装配点。
    //   两边都要有：这里管"接上之后对不对"，守卫管"到底接上了没有"。
    test('hook 回 true ⇒ 仍然落库，但不按通知弹，ack 报 delivered', () async {
      final shown = <String>[];
      final stored = <String>[];
      final acked = <(String, String)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('cmd_1')]),
        ack: (id, result) async {
          acked.add((id, result));
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (m) async {
          stored.add(m.messageId);
          return true;
        },
        display: (m) async {
          shown.add(m.messageId);
          return true;
        },
        onCommand: (_) async => true,
      );
      final report = await loop.runOnce();
      expect(stored, ['cmd_1'], reason: '指令也要进收件表 —— "对方到底对我做过什么"必须查得到');
      expect(shown, isEmpty, reason: '命中的指令按通知弹出来 = 把一次动作显示成一条消息（维护者报的正是这个形状）');
      expect(report.displayed, 0);
      expect(acked, [
        ('cmd_1', 'delivered'),
      ], reason: '没显示就不能报 displayed：那是在替服务端宣布"用户看过了"，而它下一秒就删正文');
    });

    test('hook 回 false ⇒ 照常显示、报 displayed（"这不是指令"那一条路一个字没变）', () async {
      final shown = <String>[];
      final acked = <(String, String)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1')]),
        ack: (id, result) async {
          acked.add((id, result));
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (_) async => true,
        display: (m) async {
          shown.add(m.messageId);
          return true;
        },
        onCommand: (_) async => false,
      );
      await loop.runOnce();
      expect(shown, ['m_1'], reason: '判定说不是指令，就必须与普通收件一模一样');
      expect(acked, [('m_1', 'displayed')]);
    });

    test('这一格没接（null）⇒ 一律按普通通知，不许静默丢弃', () async {
      // 生产里这就是 2026-10-12 之前那台设备的行为：消息看得见、ack 报 displayed、收件表有货，
      // 而没有任何东西执行、远程执行历史一行都不写 —— **没有症状**，所以只有守卫会喊。
      final shown = <String>[];
      final acked = <(String, String)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1')]),
        ack: (id, result) async {
          acked.add((id, result));
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (_) async => true,
        display: (m) async {
          shown.add(m.messageId);
          return true;
        },
      );
      final report = await loop.runOnce();
      expect(shown, ['m_1']);
      expect(acked, [('m_1', 'displayed')]);
      expect(
        report.status,
        FnthinkPollStatus.ok,
        reason: '没接这一格是合法形状（那台没装远程执行），不是错误',
      );
    });

    test('hook 抛异常 ⇒ 那一条按普通通知处理，且整轮不断（另一条照常收）', () async {
      final shown = <String>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1'), _msg('m_2')]),
        ack: (id, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        display: (m) async {
          shown.add(m.messageId);
          return true;
        },
        onCommand: (m) async {
          if (m.messageId == 'm_1') throw StateError('判定层坏了');
          return false;
        },
      );
      final report = await loop.runOnce();
      expect(shown, [
        'm_1',
        'm_2',
      ], reason: '"这一格坏了"不该让整批通知都取不到货 —— 那是把一条链的故障扩大成全链的故障');
      expect(report.acked, 2);
    });

    test('同一轮里只认得那一条：另一条照常显示，ack 各报各的', () async {
      final shown = <String>[];
      final acked = <(String, String)>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1'), _msg('cmd_2')]),
        ack: (id, result) async {
          acked.add((id, result));
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (_) async => true,
        display: (m) async {
          shown.add(m.messageId);
          return true;
        },
        onCommand: (m) async => m.messageId == 'cmd_2',
      );
      await loop.runOnce();
      expect(shown, ['m_1'], reason: '判定是按条做的；命中一条就把整轮都当指令 = 误伤别的消息');
      expect(acked, [('m_1', 'displayed'), ('cmd_2', 'delivered')]);
    });

    test('落库没成的那条**不去问**是不是指令（判定排在落库之后是语义）', () async {
      // 顺序在这里不是排版：没落到盘上的那条不显示也不 ack（ack 会让服务端删正文），
      // 而若先问判定、命中就把它从收件表外头"消化"掉，那台设备上就留下一条
      // 既没执行记录、也没收件行、正文还被服务端删掉的指令。
      var asked = 0;
      final acked = <String>[];
      final loop = FnthinkReceiveLoop(
        poll: () async => _ok([_msg('m_1')]),
        ack: (id, result) async {
          acked.add(id);
          return const FnthinkAckResult(
            status: FnthinkPollStatus.ok,
            nextDelay: Duration(seconds: 20),
          );
        },
        persist: (_) async => throw StateError('表被占着'),
        onCommand: (_) async {
          asked++;
          return true;
        },
      );
      final report = await loop.runOnce();
      expect(asked, 0, reason: '判定层在落库失败那条上响了 ⇒ 那一条从此不进收件表');
      expect(acked, isEmpty);
      expect(report.persistedFailed, 1);
    });
  });
}

FnthinkDelivered _msg(String id, {String sender = '8K3FJ6QPTM9WZ4VHNS'}) =>
    FnthinkDelivered(
      messageId: id,
      type: 'notice',
      item: '',
      title: '机箱温度',
      body: '温度 63 度（$id）',
      sender: sender,
    );

/// B70：直接往假表里放一行（模拟"表里有、但这一轮没走过显示"）。
/// `_msg` 是内核形状（取货回来的），落库那一层是 [FnthinkInboxMessage]。
FnthinkInboxMessage _inbox(String id, {String sender = '8K3FJ6QPTM9WZ4VHNS'}) =>
    FnthinkInboxMessage(
      messageId: id,
      sender: sender,
      type: 'notice',
      item: '',
      title: '机箱温度',
      body: '温度 63 度（$id）',
      receivedAt: 1700000000000,
    );

FnthinkReceiveOutcome _ok(
  List<FnthinkDelivered> messages, {
  int pending = 0,
  List<FnthinkPairRequest> pairRequests = const [],
  List<FnthinkReceipt> receipts = const [],
}) => FnthinkReceiveOutcome(
  status: FnthinkPollStatus.ok,
  messages: messages,
  pending: pending,
  pairRequests: pairRequests,
  receipts: receipts,
  nextDelay: const Duration(seconds: 20),
);

/// T105 片③：回执不能只解析不落地 —— 而时刻必须是**服务端给的那个**。
void _t105cReceipts() {
  test('回执落进本机那一行：时刻用服务端给的，不用 nowMs 凑', () async {
    final written = <(String, String, int)>[];
    final h = _Harness();
    final loop = FnthinkReceiveLoop(
      poll: h.poll,
      ack: h.ack,
      persist: h.persist,
      recordAck: ({required messageId, required result, required at}) async {
        written.add((messageId, result, at));
        return true;
      },
    );

    h._pollScript.add(
      _ok(
        const [],
        receipts: [
          const FnthinkReceipt(
            messageId: 'm_out',
            receipt: 'delivered',
            at: 1780000000000,
          ),
        ],
      ),
    );
    await loop.runOnce();
    expect(written, [
      ('m_out', 'delivered', 1780000000000),
    ], reason: '回执不落地 ⇒ 发送侧永远只知道「我发出去了」');

    written.clear();
    h._pollScript.add(
      _ok(
        const [],
        receipts: [
          const FnthinkReceipt(messageId: 'm_old', receipt: 'delivered'),
        ],
      ),
    );
    await loop.runOnce();
    expect(written, isEmpty, reason: '拿刚刚取到回执的时间冒充「对面收下的时间」= 说假话；宁可不写');
  });
}

/// T154 端到端：回执除了记进收件那两列，还要落到**本机发出去那条**的送达格上。
///
/// 这一格与 `recordAck` 是两件事：前者回答「对端取走了没有」（改通知历史那一行），
/// 后者回答「这条收件我什么时候认过」。它们的落点、容忍缺失的方式都不同 ——
/// 所以这里的用例故意把 `recordAck` 留空，并让一部分回执不带时刻：
/// 端到端那一格在这些情况下**照样**要收到。
void _t154ReceiptDelivery() {
  test('每条回执都交给 recordDelivery（与 recordAck 接没接、带不带时刻无关）', () async {
    final applied = <(String, String)>[];
    final h = _Harness();
    final loop = FnthinkReceiveLoop(
      poll: h.poll,
      ack: h.ack,
      persist: h.persist,
      // 故意不给 recordAck：端到端那一格是另一条链，不许靠它捎带。
      recordDelivery: (messageId, receipt) async {
        applied.add((messageId, receipt));
      },
    );

    h._pollScript.add(
      _ok(
        const [],
        receipts: [
          const FnthinkReceipt(
            messageId: 'm_out_1',
            receipt: 'delivered',
            at: 1780000000000,
          ),
          // 旧服务端/坏载荷：没有时刻。收件那两列不猜时刻，而送达格照样该被改。
          const FnthinkReceipt(messageId: 'm_out_2', receipt: 'expired'),
        ],
      ),
    );
    await loop.runOnce();

    expect(applied, [
      ('m_out_1', 'delivered'),
      ('m_out_2', 'expired'),
    ], reason: '少了这一格 ⇒ 历史里那条永远停在「已推送到服务器·待目标设备上线」');
  });

  test('端到端那一格自己抛异常 ⇒ 不带走这一轮（后面那条回执照落）', () async {
    final applied = <String>[];
    final h = _Harness();
    final loop = FnthinkReceiveLoop(
      poll: h.poll,
      ack: h.ack,
      persist: h.persist,
      recordDelivery: (messageId, receipt) async {
        if (messageId == 'm_out_1') throw StateError('库被占着');
        applied.add(messageId);
      },
    );

    h._pollScript.add(
      _ok(
        const [],
        receipts: [
          const FnthinkReceipt(
            messageId: 'm_out_1',
            receipt: 'delivered',
            at: 1780000000000,
          ),
          const FnthinkReceipt(
            messageId: 'm_out_2',
            receipt: 'delivered',
            at: 1780000000001,
          ),
        ],
      ),
    );
    await loop.runOnce();

    expect(
      applied,
      ['m_out_2'],
      reason:
          '一条回执写不进历史比"后面那条回执也丢了"轻得多 —— '
          '发送本身已经成功，不该因为记账失败让整轮停摆',
    );
  });
}

/// 三个依赖的程序化替身 + 排期捕获。
class _Harness {
  _Harness({this.failPersistFor = const []});

  final List<String> failPersistFor;
  final List<FnthinkReceiveOutcome> _pollScript = [];
  final Set<String> _seen = {};

  int pollCalls = 0;
  final List<String> ackOrder = [];
  final List<String> ackResults = [];
  final List<FnthinkInboxMessage> persisted = [];
  final List<Duration> scheduled = [];
  final List<void Function()> callbacks = [];
  final Map<String, List<FnthinkAckResult>> ackByMessage = {};

  int pollNowCalls = 0;

  /// B70：呈现过没有的假账（messageId → 时刻；缺键 = 0 = 没呈现过）。
  final Map<String, int> displayedMarkers = {};

  Future<int> displayedAt(String messageId) async =>
      displayedMarkers[messageId] ?? 0;

  Future<bool> markDisplayed({
    required String messageId,
    required int at,
  }) async {
    displayedMarkers[messageId] = at;
    return true;
  }

  Future<FnthinkReceiveOutcome> poll() async {
    final i = pollCalls;
    pollCalls++;
    if (_pollScript.isEmpty) return _ok(const []);
    return _pollScript[i < _pollScript.length ? i : _pollScript.length - 1];
  }

  /// 手动「立即收取」那一发（T185）：与 [poll] 分开是为了让用例看得出**哪一条路被走了**。
  Future<FnthinkReceiveOutcome> pollNow() async {
    pollNowCalls++;
    return _ok(const []);
  }

  Future<FnthinkAckResult> ack(String messageId, String result) async {
    ackOrder.add(messageId);
    ackResults.add(result);
    final scripted = ackByMessage[messageId];
    if (scripted != null && scripted.isNotEmpty) return scripted.removeAt(0);
    return const FnthinkAckResult(
      status: FnthinkPollStatus.ok,
      nextDelay: Duration(seconds: 20),
    );
  }

  Future<bool> persist(FnthinkInboxMessage message) async {
    if (failPersistFor.contains(message.messageId)) {
      throw StateError('落库失败：${message.messageId}');
    }
    persisted.add(message);
    // 同一个 id 第二次见到 = 服务端在重发（表里那行已经在）⇒ 回 false（ignore 没插进去）
    return _seen.add(message.messageId);
  }

  Timer schedule(Duration delay, void Function() callback) {
    scheduled.add(delay);
    // 不自动按间隔回调（那会变成同步递归）：把回调存下来，由用例自己"点一下"，
    // 这样连"排下去的那一下真的会再起一轮"都能观察到。
    callbacks.add(callback);
    final timer = Timer(Duration.zero, () {});
    _timers.add(timer);
    return timer;
  }

  FnthinkReceiveLoop loop({
    List<FnthinkReceiveOutcome>? pollScript,
    int Function()? nowMs,
    Future<void> Function(FnthinkInboxMessage message)? onPersistFailed,
    Future<void> Function()? beforeRound,
    Future<bool> Function(FnthinkInboxMessage message)? display,
    Future<int> Function(String messageId)? displayedAtOf,
    Future<bool> Function({required String messageId, required int at})?
    markDisplayed,
    Future<bool> Function(FnthinkInboxMessage message)? onCommand,
  }) {
    if (pollScript != null) {
      _pollScript
        ..clear()
        ..addAll(pollScript);
      pollCalls = 0;
    }
    return FnthinkReceiveLoop(
      poll: poll,
      pollNow: pollNow,
      ack: ack,
      persist: persist,
      onPersistFailed: onPersistFailed,
      beforeRound: beforeRound,
      display: display,
      displayedAtOf: displayedAtOf,
      markDisplayed: markDisplayed,
      onCommand: onCommand,
      nowMs: nowMs ?? () => 1700000000000,
      schedule: schedule,
    );
  }
}

/// 让出几轮事件循环（不用 `pumpEventQueue`，免得依赖它的具体语义）。
Future<void> _settle() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 假定时器：只记下回调，由用例自己"点一下"。`Timer` 是接口，实现它即可顶替。
class _FakeTimer implements Timer {
  _FakeTimer(this.delay, this._callback);

  final Duration delay;
  final void Function() _callback;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }
}

/// 2026-12-11「通知栏常驻且更新、却收不到幻念通知；打开软件瞬间收到全部积压」。
///
/// 病根形状：某一轮在 `await poll()`（或落库 / 显示 / ack 的某一步）上**永久挂住**，
/// 于是 `_inRound` 让之后每一拍都 `skipped: round-in-progress`；而定时器只在**一轮跑完之后**
/// 才排下一颗 —— 卡住的那一刻起就没有下一拍了，循环自己永远醒不过来。
/// 看门狗盯的是「在途那一轮多久**没有任何进展**」，到预算就作废那一轮并立刻重起。
void _roundStuckWatchdog() {
  group('看门狗：在途那一轮卡死', () {
    test('永久挂住 ⇒ 到预算作废那一轮并立刻重起（之后不再永远 skipped）', () async {
      var now = 1700000000000;
      final timers = <_FakeTimer>[];
      var pollCalls = 0;
      final hang = Completer<FnthinkReceiveOutcome>(); // 永不完成
      final loop = FnthinkReceiveLoop(
        poll: () {
          pollCalls++;
          return pollCalls == 1
              ? hang.future
              : Future<FnthinkReceiveOutcome>.value(_ok(const []));
        },
        pollNow: () async => _ok(const []),
        ack: (messageId, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        nowMs: () => now,
        schedule: (delay, cb) {
          final t = _FakeTimer(delay, cb);
          timers.add(t);
          return t;
        },
        roundStuckBudget: const Duration(seconds: 90),
      );

      loop.start();
      await _settle();
      expect(loop.inRound, isTrue);
      expect(pollCalls, 1);
      expect(timers, hasLength(1), reason: '在途那一轮要挂上自己的看门狗');

      // 没有任何进展地走过预算 ⇒ 到点。
      now += 100000;
      timers.single.fire();
      await _settle();

      expect(pollCalls, 2, reason: '不作废并重起的话，这台就永远不再取货（表现正是"通知栏在更新、却收不到"）');
      loop.stop();
      for (final t in timers) {
        t.cancel();
      }
    });

    test('期间有进展 ⇒ 只按剩下的时间重新计时，不复位', () async {
      var now = 1700000000000;
      final timers = <_FakeTimer>[];
      var pollCalls = 0;
      final hangPersist = Completer<bool>(); // 永不完成：这一轮卡在落库上
      final loop = FnthinkReceiveLoop(
        poll: () async {
          pollCalls++;
          return _ok([_msg('m_1')]);
        },
        pollNow: () async => _ok(const []),
        ack: (messageId, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) => hangPersist.future,
        nowMs: () => now,
        schedule: (delay, cb) {
          final t = _FakeTimer(delay, cb);
          timers.add(t);
          return t;
        },
        roundStuckBudget: const Duration(seconds: 90),
      );

      loop.start();
      await _settle();
      expect(loop.inRound, isTrue);
      expect(pollCalls, 1);

      // poll 回来之后打过进展点：看门狗到点时「距上次进展」还没到预算 ⇒ 不许复位。
      now += 50000;
      timers.single.fire();
      await _settle();
      expect(pollCalls, 1, reason: '有进展却复位 = 一次慢轮询就被当成卡死，代价是重复取货与重复 ack');
      expect(loop.inRound, isTrue);
      expect(
        timers.last.delay,
        const Duration(seconds: 40),
        reason: '按剩下的时间重新挂一枚，而不是每到点就复位',
      );

      // 再没有进展地走过预算 ⇒ 这一回才作废。
      now += 100000;
      timers.last.fire();
      await _settle();
      expect(pollCalls, 2);

      loop.stop();
      for (final t in timers) {
        t.cancel();
      }
    });

    test('手动那一轮撞上卡死的那一轮 ⇒ 入口立刻作废它，不返回 round-in-progress', () async {
      var now = 1700000000000;
      final timers = <_FakeTimer>[];
      var pollNowCalls = 0;
      final hang = Completer<FnthinkReceiveOutcome>();
      final loop = FnthinkReceiveLoop(
        poll: () => hang.future,
        pollNow: () async {
          pollNowCalls++;
          return _ok(const []);
        },
        // 叫停对这一发没用（它不是 hold），入口那一格照样要作废它。
        cancelPoll: () async {},
        ack: (messageId, result) async => const FnthinkAckResult(
          status: FnthinkPollStatus.ok,
          nextDelay: Duration(seconds: 20),
        ),
        persist: (_) async => true,
        nowMs: () => now,
        schedule: (delay, cb) {
          final t = _FakeTimer(delay, cb);
          timers.add(t);
          return t;
        },
        roundStuckBudget: const Duration(seconds: 90),
      );

      loop.runOnce(); // 故意不 await：这一轮永远挂住
      await _settle();
      expect(loop.inRound, isTrue);

      now += 100000; // 走过预算
      final manual = await loop.runOnce(manual: true);

      expect(
        manual.skipped,
        isFalse,
        reason: '卡死的那一轮不先作废，用户点「立即收取」只会一直拿到 round-in-progress',
      );
      expect(pollNowCalls, 1);

      for (final t in timers) {
        t.cancel();
      }
    });
  });
}
