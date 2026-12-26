import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:notice_transmit/pages/fnthink_consent_gate.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:notice_transmit/models/fnthink_inbox_message.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/models/fnthink_remote_execution_record.dart';
import 'package:notice_transmit/services/fnthink_remote_execution.dart';
import 'package:notice_transmit/pages/fnthink_send_page.dart';
import 'package:notice_transmit/pages/history_page.dart';
import 'package:notice_transmit/services/notification_service.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/fnthink_card.dart';
import 'package:notice_transmit/widgets/history_row_tile.dart';
import 'package:notice_transmit/widgets/primary_action_button.dart';

import '../test_setup.dart';

/// T48 收件展示层：历史页的「收件（幻念）」那一档。
///
/// 两条各对应一个"写歪了用户会怎么被骗"：
///  ① 方向是**数据源切换**，不是又一个筛选条件 —— 收件行与转发记录来自两张表、分页口径不同，
///     拼进同一条时间线的表现是"翻页时同一条出现两次、或整条一次都不出现"；
///  ② 未读点只跟着表里 `read` 那一列，页面**不自建第二份"看没看过"** —— 点完一条就重新读表。
///     已读就**不画**这个点（不画 ≠ 画一个透明的占位），所以断言看的是"点在不在"。
///
/// ⚠ 这里刻意**不开真库**：收件那两件事走页面构造参数注入的那对来源。
/// 上一版把 `test/database` 那套 `createSchemaForTest + debugDatabase` 搬进 `testWidgets`，
/// 结果整份用例卡在 00:00 —— 那条路要向平台通道要真实库路径，而桩答 null 就永远等不到。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  stubNativeChannels();

  setUp(() async {
    await GetIt.instance.reset();
    GetIt.instance.registerSingleton<NotificationService>(
      NotificationService(),
    );
    // T118：「回复 / 重发」走的是同一张发送页 ⇒ 它那一档也要过同意门。
    SharedPreferences.setMockInitialValues(<String, Object>{
      'fnthink.consent_version': 1,
    });
    debugFnthinkConsentSettingsOverride = FnthinkSettings(
      contract: FnthinkContract.readFile(),
    );
  });
  tearDown(() => debugFnthinkConsentSettingsOverride = null);
  tearDown(() async => GetIt.instance.reset());
  tearDownAll(clearNativeChannelStubs);

  FnthinkInboxMessage row(
    String id, {
    bool read = false,
    String sender = 'endpoint:ep_7',
    String direction = kFnthinkDirectionIn,
    int sentAt = 0,
    int ackedAt = 0,
    String? ackResult,
    String? title,
    String? body,
    String sbnKey = '',
  }) => FnthinkInboxMessage(
    messageId: id,
    sender: sender,
    type: 'notice',
    item: '',
    title: title ?? '机箱温度',
    body: body ?? '温度 63 度（$id）',
    receivedAt: 1780000000000,
    sentAt: sentAt,
    read: read,
    ackResult:
        ackResult ?? (direction == kFnthinkDirectionOut ? '' : 'displayed'),
    ackedAt: ackedAt,
    direction: direction,
    sbnKey: sbnKey,
  );

  /// 一张替身"表"：loader 每次被调用都返回当下的状态，标已读就地改它 ——
  /// 这样"页面重新读表"在测试里是一次真的读表，而不是对写死期望的附和。
  late List<FnthinkInboxMessage> table;
  late List<FnthinkInboxMessage> sentTable;
  late List<String> marked;
  late int loads;
  late int sentLoads;

  /// 「回复 / 重发」要用到的两个替身（T48 收尾）：名单里有没有那一台、以及发出去那一下。
  /// 记账放进 [sent] 是因为这一格的语义全在"发的是谁、标题与正文各是什么"上。
  late List<({String address, String title, String text})> sent;
  late FnthinkSendResult Function() sendResult;
  late List<String> findPeerCalls;

  Future<void> pump(
    WidgetTester tester, {
    String initialDirection = 'forwarded',
    FnthinkPeer? rosterPeer,
    String? focusMessageId,
    Map<String, FnthinkRemoteExecutionRecord> commandRecords = const {},
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: HistoryPage(
          initialDirection: initialDirection,
          focusMessageId: focusMessageId,
          // T124② 片2：详情拆回传正文用的契约。生产取 loader 缓存，这里直接给真契约。
          reportContract: FnthinkContract.readFile(),
          forwardedLoader: fakeForwardedLoader(const []),
          forwardedCountLoader: () async => 0,
          onClear: () async {},
          onExport: () async => <String, dynamic>{},
          onClearToday: () async => 0,
          onClearLastN: (_) async => 0,
          inboxLoader: () async {
            loads++;
            return List.of(table);
          },
          // 「我发过的」那一档的替身（T43）：同一张表的另一半，用另一个记账位。
          sentLoader: () async {
            sentLoads++;
            return List.of(sentTable);
          },
          inboxMarkRead: (id) async {
            marked.add(id);
            final at = table.indexWhere((m) => m.messageId == id);
            if (at < 0) return false; // 那行已经不在了（被保留策略裁掉）
            table[at] = row(id, read: true, sender: table[at].sender);
            return true;
          },
          // 名单替身：**只有传了 rosterPeer 才算在册**（生产那边是 `FnthinkPeerService.list`）。
          inboxFindPeer: (address) async {
            findPeerCalls.add(address);
            return rosterPeer != null && rosterPeer.peerAddress == address
                ? rosterPeer
                : null;
          },
          inboxSendTo: ({required peer, required title, required text}) async {
            sent.add((address: peer, title: title, text: text));
            return sendResult();
          },
          // T98 片④：那枚弹层换成一张共用页之后，页上还要摊开名单好让人换目标 ——
          // 生产的默认读口是 `FnthinkPeerService.list`，这里给同一个替身（一人一册）。
          inboxListPeers: () async =>
              rosterPeer == null ? const [] : [rosterPeer],
          // T141①：指令行的状态读口替身（按消息号建映射）。
          remoteCommandRecordsLoader: (ids) async => {
            for (final id in ids)
              if (commandRecords[id] != null) id: commandRecords[id]!,
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  AppLocalizations l10n(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(HistoryPage)));

  Future<void> toInbox(WidgetTester tester) async {
    await tester.tap(find.text(l10n(tester).fnthinkDirInbox));
    await tester.pumpAndSettle();
  }

  setUp(() {
    table = [row('m_unread'), row('m_read', read: true)];
    sentTable = [];
    marked = <String>[];
    loads = 0;
    sentLoads = 0;
    sent = [];
    findPeerCalls = [];
    sendResult = () => const FnthinkSendResult(
      status: FnthinkSendStatus.accepted,
      messageId: 'm_reply_1',
    );
  });

  testWidgets('默认停在「转发」档：表里有收件也不混进这张列表', (tester) async {
    await pump(tester);
    expect(find.text(l10n(tester).fnthinkDirInbox), findsOneWidget);
    expect(find.text('机箱温度'), findsNothing, reason: '两张表不拼同一条时间线：没切到收件档就不该看见它');
  });

  testWidgets('切到收件档 ⇒ 未读那行有圆点，已读那行根本不画点', (tester) async {
    await pump(tester);
    await toInbox(tester);
    expect(find.text('机箱温度'), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('fnthink-inbox-unread-m_unread')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('fnthink-inbox-unread-m_read')),
      findsNothing,
      reason: '不画 ≠ 画一个透明的点：圆点的有无就是 read 那一列的投影',
    );
  });

  testWidgets('收件表是空的 ⇒ 明说"还没有收到过"，不是一片白', (tester) async {
    table = [];
    await pump(tester);
    await toInbox(tester);
    expect(find.text(l10n(tester).fnthinkInboxEmpty), findsOneWidget);
  });

  testWidgets('点开一条 ⇒ 详情读得到全文，已读是"写表 + 重新读表"的结果', (tester) async {
    await pump(tester);
    await toInbox(tester);
    await tester.tap(find.byKey(const ValueKey('fnthink-inbox-row-m_unread')));
    await tester.pumpAndSettle();
    expect(
      find.text('温度 63 度（m_unread）'),
      findsWidgets,
      reason: '列表只给一行，详情要能读全文',
    );
    expect(marked, ['m_unread']);

    // 收起弹层：它占底部 70%，左上角那一下落在它的 barrier 上。
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('fnthink-inbox-unread-m_unread')),
      findsNothing,
      reason: '页面没自己抹状态：它重新读了一次表，而表里 read 已经是 1',
    );
  });

  testWidgets('那行在点开的一瞬间被裁掉了 ⇒ 列表不留下点不开的幽灵行', (tester) async {
    await pump(tester);
    await toInbox(tester);
    // 与点开同一瞬间发生：另一头把它裁掉了，于是标已读回 false。
    table.removeWhere((m) => m.messageId == 'm_unread');
    await tester.tap(find.byKey(const ValueKey('fnthink-inbox-row-m_unread')));
    await tester.pumpAndSettle();
    expect(marked, ['m_unread']);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('fnthink-inbox-row-m_unread')),
      findsNothing,
      reason: '表里没有了还挂在界面上，等于让用户去点一条不存在的东西',
    );
  });

  testWidgets('首页那张未读卡把人直接放进收件档：一进来就读表，不等那一次「切」', (tester) async {
    await pump(tester, initialDirection: 'received');
    expect(
      find.text('机箱温度'),
      findsNWidgets(2),
      reason: '没点过方向条就看见收件行 —— 预置档真的生效了',
    );
    expect(loads, 1, reason: 'initState 里读一次。少了这一次读，预置档就是一张永远的空表');
  });

  testWidgets('默认档不预读收件表：进历史页不该顺手查另一张表', (tester) async {
    await pump(tester);
    expect(loads, 0);
  });

  // ── T83：点通知跳进来，展开的就是那一条 ──────────────────────────────
  // 这一族用例钉的是"那一次点击到底被不被接住"。判据③（拿不到 id 不许猜一条）与
  // "读表之前没有行可展开"这两件事，都只有在这里才看得见 —— 原生那一半的接线形状
  // 由 `FnthinkNotificationOpenContractTest` 钉，交付一次即清由 `FnthinkOpenTargetTest` 钉。
  group('点通知跳进来（focusMessageId）', () {
    testWidgets('带着 messageId 进来 ⇒ 读完表就自动展开那一条，并标成已读', (tester) async {
      await pump(
        tester,
        initialDirection: 'received',
        focusMessageId: 'm_unread',
      );
      expect(
        find.text('温度 63 度（m_unread）'),
        findsWidgets,
        reason: '点的是这一条，详情却没起来 ⇒ 那一次点击又被吞了一次',
      );
      expect(marked, ['m_unread'], reason: '跳进来就是看过了：不标已读，首页那个未读数会一直举着');
    });

    testWidgets('那一条已经不在表里 ⇒ 明说"不在了"，不许悄悄停在列表', (tester) async {
      await pump(
        tester,
        initialDirection: 'received',
        focusMessageId: 'm_already_pruned',
      );
      expect(
        find.text(l10n(tester).fnthinkMessageGoneFromHistory),
        findsOneWidget,
        reason: '什么都不显示，用户只会读成"App 坏了" —— 而他刚刚明明点了一条通知',
      );
      expect(
        find.text('温度 63 度（m_unread）'),
        findsNothing,
        reason: '找不到就展开别的行，比什么都不做更糟（判据③：不许猜一条）',
      );
      expect(marked, isEmpty, reason: '没展开的那条不许被标成已读');
    });

    testWidgets('普通进入（没人指定）⇒ 一次弹层都不起，也不说那句"不在了"', (tester) async {
      await pump(tester, initialDirection: 'received');
      expect(
        find.text(l10n(tester).fnthinkMessageGoneFromHistory),
        findsNothing,
        reason: '那句话是一次跳转的答复，不是给每次进页的欢迎语',
      );
      expect(find.text('温度 63 度（m_unread）'), findsNothing);
    });
  });

  group('收件详情里的「回复 / 重发」（T48 收尾）', () {
    const peerAddress = 'PEER00000000000001';
    const peer = FnthinkPeer(
      peerAddress: peerAddress,
      publicKey: 'AAAApeerPublicKeyBytes',
      level: 'L1',
      grantedAt: 1767223200000,
    );

    Future<void> openDetail(WidgetTester tester, String id) async {
      await toInbox(tester);
      await tester.tap(find.byKey(ValueKey('fnthink-inbox-row-$id')));
      await tester.pumpAndSettle();
    }

    testWidgets('发送方在名单里 ⇒ 回复/重发两个入口在；不在名单里 ⇒ 一个都不给', (tester) async {
      // 在册：那一格才有入口
      table = [row('m_from_peer', sender: peerAddress)];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_from_peer');
      expect(find.byKey(const ValueKey('fnthink-inbox-reply')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-inbox-resend')),
        findsOneWidget,
      );
      // T148 差异⑧：这两枚的**形状**由公共件给出 —— 判在 widget 类型与那两枚标签上，
      // 不判字号/色值字面量（颜色的唯一作者是 `FnthinkInlineAction.colorOf`）。
      expect(
        tester
            .widget<FnthinkInlineAction>(
              find.byKey(const ValueKey('fnthink-inbox-reply')),
            )
            .label,
        l10n(tester).fnthinkReply,
        reason: '那枚 key 不再挂在行内动作件上 ⇒ 详情弹层又长回第五种动作形状',
      );
      expect(
        tester
            .widget<FnthinkInlineAction>(
              find.byKey(const ValueKey('fnthink-inbox-resend')),
            )
            .label,
        l10n(tester).fnthinkResend,
      );

      // 不在册：连查都不用查第二次 —— 给一个必然 403 的按钮比不给更坏
      await tester.tapAt(const Offset(20, 20)); // 收弹层
      await tester.pumpAndSettle();
      table = [row('m_from_peer', sender: peerAddress)];
      await pump(tester); // 这次不传 rosterPeer ⇒ 替身答"不在册"
      await openDetail(tester, 'm_from_peer');
      expect(find.byKey(const ValueKey('fnthink-inbox-reply')), findsNothing);
      expect(find.byKey(const ValueKey('fnthink-inbox-resend')), findsNothing);
    });

    testWidgets('回复：标题预填「回复：<原标题>」而正文留空 ⇒ 「发送」是灰的', (tester) async {
      table = [row('m_from_peer', sender: peerAddress)];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_from_peer');

      // ⚠ 先在**这一页**上解一次 l10n：push 出去之后 HistoryPage 成了 offstage，
      //   `find.byType` 默认不看 offstage ⇒ 在这儿取会抛 "No element"（不是页面坏了，是尺站错了地方）。
      final expectedTitle = l10n(tester).fnthinkReplyTitle('机箱温度');
      await tester.tap(find.byKey(const ValueKey('fnthink-inbox-reply')));
      await tester.pumpAndSettle();
      final title = tester.widget<CupertinoTextField>(
        find.byKey(const ValueKey('fnthink-send-title')),
      );
      expect(title.controller!.text, expectedTitle);
      // T98 片④：发一条那枚表单弹层换成了共用那张页 ⇒ 主操作是公共件
      //  `PrimaryActionButton`（断的还是同一件事：没填全不许能提交）。
      final submit = tester.widget<PrimaryActionButton>(
        find.byKey(const ValueKey('fnthink-send-submit')),
      );
      expect(
        submit.onPressed,
        isNull,
        reason: '回复的正文是留空的：空正文发出去那边只收到一句空话，而回执照样算"送达"',
      );
    });

    testWidgets('不点发送就退出这一页 ⇒ 一个字节都不发（草稿不带回来）', (tester) async {
      table = [row('m_from_peer', sender: peerAddress)];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_from_peer');

      await tester.tap(find.byKey(const ValueKey('fnthink-inbox-reply')));
      await tester.pumpAndSettle();
      // 一张页没有「取消」那一枚了：退出这一页就是取消。
      Navigator.of(tester.element(find.byType(FnthinkSendPage))).pop();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-send-body')),
        findsNothing,
        reason: '退出了这一页而输入框还在 ⇒ 根本没退成',
      );
      expect(sent, isEmpty, reason: '取消之后还是发出去了 ⇒ 「取消」说的与做的不一致');
    });

    testWidgets('重发：原文预填进那一页，点发送 ⇒ 发的是这条的标题与正文', (tester) async {
      table = [row('m_from_peer', sender: peerAddress)];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_from_peer');

      await tester.tap(find.byKey(const ValueKey('fnthink-inbox-resend')));
      await tester.pumpAndSettle();
      final title = tester.widget<CupertinoTextField>(
        find.byKey(const ValueKey('fnthink-send-title')),
      );
      final body = tester.widget<CupertinoTextField>(
        find.byKey(const ValueKey('fnthink-send-body')),
      );
      expect(title.controller!.text, '机箱温度');
      expect(body.controller!.text, '温度 63 度（m_from_peer）');

      await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(sent.single.address, peerAddress, reason: '发的是这条的发送方，不是别人');
      expect(sent.single.title, '机箱温度');
      expect(sent.single.text, '温度 63 度（m_from_peer）');
      expect(
        find.byKey(const ValueKey('fnthink-send-note')),
        findsOneWidget,
        reason: '结论行留在**发出去的那一页**上：用户刚按了发送，回头就能看见自己那一发的结果',
      );
    });

    testWidgets('T189 回复源通知：只在收件带着 sbnKey 时出现，空串时连按钮都不给', (tester) async {
      const key = '0|com.dewu|10086|null|10251';
      table = [row('m_with_key', sender: peerAddress, sbnKey: key)];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_with_key');
      expect(
        find.byKey(const ValueKey('fnthink-inbox-reply-source')),
        findsOneWidget,
        reason: '这条带着源通知的 sbnKey：不给入口等于"能回而不让回"',
      );
      expect(
        tester
            .widget<FnthinkInlineAction>(
              find.byKey(const ValueKey('fnthink-inbox-reply-source')),
            )
            .label,
        l10n(tester).fnthinkReplySource,
      );

      // 点开是那一张弹层：三个输入格都在（回复内容 / 高级密钥 / 二步验证码）。
      await tester.tap(
        find.byKey(const ValueKey('fnthink-inbox-reply-source')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-reply-source-text')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-reply-source-key')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-reply-source-totp')),
        findsOneWidget,
      );
      expect(
        find.text(l10n(tester).fnthinkReplySourceHint(peer.whoLabel)),
        findsOneWidget,
        reason: '提示里要说清这一发去哪台设备：不写名字，用户分不清是回给谁',
      );

      // 只写正文、不填凭据 ⇒ 本地就拦下（一个字节都不发）。
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-reply-source-text')),
        '收到，谢谢',
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-reply-source-send')));
      await tester.pumpAndSettle();
      expect(find.text(l10n(tester).remoteSendNeedsCredential), findsOneWidget);
      expect(sent, isEmpty, reason: '缺凭据还发出去了 ⇒ 这一道门写在了别处');
    });

    testWidgets('T189 回复源通知：空 sbnKey 时连按钮都不给', (tester) async {
      table = [row('m_no_key', sender: peerAddress)];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_no_key');
      expect(
        find.byKey(const ValueKey('fnthink-inbox-reply-source')),
        findsNothing,
        reason:
            '空串 = 这一条背后没有驻留通知：给按钮点下去必然是一句 no_active_notification，'
            '那是把"这条没有源通知"说成"对面没接住"',
      );
      // 另外两枚仍在：不给这一枚，不等于把这一条的回复能力一起收走。
      expect(find.byKey(const ValueKey('fnthink-inbox-reply')), findsOneWidget);
    });

    testWidgets('发送方为空（收件行没有来源）⇒ 根本不查名单，也不给入口', (tester) async {
      table = [row('m_no_sender', sender: '')];
      await pump(tester, rosterPeer: peer);
      await openDetail(tester, 'm_no_sender');
      expect(find.byKey(const ValueKey('fnthink-inbox-reply')), findsNothing);
      expect(
        findPeerCalls,
        isEmpty,
        reason: '没有来源就没有可问的地址：拿空串去查名单是白跑一趟，也说明判据写歪了',
      );
    });
  });
  group('「我发过的」那一档（T43）', () {
    Future<void> toSent(WidgetTester tester) async {
      await tester.tap(find.text(l10n(tester).fnthinkDirSent));
      await tester.pumpAndSettle();
    }

    testWidgets('发出档只列发出那半，对端那一列说的是「收件人」', (tester) async {
      table = [row('m_in')];
      sentTable = [
        row(
          'm_out',
          direction: kFnthinkDirectionOut,
          sender: 'PEER00000000000001',
        ),
      ];
      await pump(tester);
      expect(find.text('机箱温度'), findsNothing, reason: '没切档之前不看幻念那两档');

      await toSent(tester);
      expect(sentLoads, 1, reason: '切到发出档要读那一本账，而不是拿收件那份顶上');
      expect(
        find.byKey(const ValueKey('fnthink-inbox-row-m_out')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-inbox-row-m_in')),
        findsNothing,
        reason: '收件那半出现在发出档 ⇒ 两本账混起来了（用户会以为自己也发过这条）',
      );
      expect(
        find.textContaining(l10n(tester).fnthinkRecipient),
        findsOneWidget,
        reason: '发出行上的对端是收件人：只说地址码，用户不知道那是谁',
      );
    });

    testWidgets('发出档的行不画未读点（发出的一条没有「未读」这回事）', (tester) async {
      sentTable = [row('m_out', direction: kFnthinkDirectionOut, read: false)];
      await pump(tester);
      await toSent(tester);
      expect(
        find.byKey(const ValueKey('fnthink-inbox-unread-m_out')),
        findsNothing,
        reason: '画了点 ⇒ 用户以为有一条要去看，而那是他自己发出去的',
      );
    });

    testWidgets('发出档：没回执说「排队中」，回执到了翻成已送达 / 已显示', (tester) async {
      // P2-7：此前发出档的状态格对 outgoing 恒为空 —— 手动发出去的一条
      // 在列表里永远看不出"到了没有"，只有点进详情才知道。
      sentTable = [
        row('m_wait', direction: kFnthinkDirectionOut),
        row(
          'm_delivered',
          direction: kFnthinkDirectionOut,
          ackResult: 'delivered',
          ackedAt: 1780000001000,
        ),
        row(
          'm_displayed',
          direction: kFnthinkDirectionOut,
          ackResult: 'displayed',
          ackedAt: 1780000002000,
        ),
      ];
      await pump(tester);
      await toSent(tester);
      String statusOf(String id) => tester
          .widget<Text>(
            find.byKey(ValueKey('fnthink-inbox-status-message-$id')),
          )
          .data!;
      expect(statusOf('m_wait'), l10n(tester).deliveryQueued);
      expect(statusOf('m_delivered'), l10n(tester).deliveryPeerDelivered);
      expect(statusOf('m_displayed'), l10n(tester).deliveryPeerDisplayed);
    });

    testWidgets('点开一条发出的：不标已读、也不重读收件表', (tester) async {
      sentTable = [row('m_out', direction: kFnthinkDirectionOut)];
      await pump(tester);
      await toSent(tester);
      final inboxLoadsBefore = loads;
      await tester.tap(find.byKey(const ValueKey('fnthink-inbox-row-m_out')));
      await tester.pumpAndSettle();

      expect(marked, isEmpty, reason: '标了已读 ⇒ 首页未读数会被自己发的消息减掉');
      expect(loads, inboxLoadsBefore, reason: '发出档不该去重读收件那张表（两本账各有各的读法）');
    });

    testWidgets('发出的档是空的 ⇒ 说「还没有发过」，不是收件档那句空话', (tester) async {
      await pump(tester);
      await toSent(tester);
      expect(find.text(l10n(tester).fnthinkSentEmpty), findsOneWidget);
      expect(
        find.text(l10n(tester).fnthinkInboxEmpty),
        findsNothing,
        reason: '两档的空态说同一句话 ⇒ 用户分不清这台是没收到过还是没发过',
      );
    });
  });
  // ===== T105 片①：详情那一行把「谁」与「什么时候」都写出来 =====
  //
  // 改之前那一行是两个裸值（一串地址码 + 一个光秃秃的时间）：读不出哪个是谁、哪个是什么时候。
  // 这里钉三件：两个标签在、两个标签各归各的档、且发出档里不许出现「接收时间」
  // （对端什么时候真的收到，本机今天拿不到 —— 见 T105 片③）。措辞不钉，钉的是“这句话里有没有那个词”。
  group('T105 片①：收发详情那一行的四个词', () {
    const addr = 'PEER00000000000001';

    Future<void> open(WidgetTester tester, String id) async {
      await tester.tap(find.byKey(ValueKey('fnthink-inbox-row-$id')));
      await tester.pumpAndSettle();
    }

    testWidgets('收件档：写「发送人」与「接收时间」', (tester) async {
      table = [row('m_in', sender: addr)];
      await pump(tester);
      await toInbox(tester);
      await open(tester, 'm_in');

      expect(
        find.textContaining('${l10n(tester).fnthinkSender}\uff1a$addr'),
        findsOneWidget,
        reason: '发送人只有裸地址码、没有标签 ⇒ 用户读不出那一串是谁',
      );
      expect(
        find.textContaining('${l10n(tester).fnthinkReceivedAt}\uff1a'),
        findsOneWidget,
        reason: '收件档那个时间是**本机收到**的时刻，不写词就会被当作对方发的时刻读',
      );
    });

    testWidgets('收件/发出的时刻显示到秒', (tester) async {
      table = [row('m_sec')];
      await pump(tester);
      await toInbox(tester);
      final expected = historyRowTime(1780000000000, withSeconds: true);
      expect(
        find.text(expected),
        findsOneWidget,
        reason: '行内时刻只到分 ⇒ 对延迟时长的读数只能精确到分钟',
      );
      await open(tester, 'm_sec');
      expect(
        find.textContaining(expected),
        findsWidgets,
        reason: '详情里那一句「接收时间」也必须到秒',
      );
    });

    testWidgets('收件档：服务端给过受理时刻 ⇒ 多一句「发送时间」', (tester) async {
      table = [row('m_in', sender: addr, sentAt: 1779999000000)];
      await pump(tester);
      await toInbox(tester);
      await open(tester, 'm_in');

      expect(
        find.textContaining(l10n(tester).fnthinkSentAt),
        findsOneWidget,
        reason: '服务端给了时刻而界面不画 ⇒ 收件详情读不出「对方什么时候发的」',
      );
    });

    testWidgets('收件档：没这个时刻（旧服务端/旧行）⇒ 那一句不出现', (tester) async {
      table = [row('m_in', sender: addr)];
      await pump(tester);
      await toInbox(tester);
      await open(tester, 'm_in');

      expect(
        find.textContaining(l10n(tester).fnthinkSentAt),
        findsNothing,
        reason: '把 0 留成 1970 年那一刻比不显示更坏：用户会以为那是真的发送时间',
      );
    });
    testWidgets('发出档：服务端回过执 ⇒ 多一句「对端接收时间」与回执词', (tester) async {
      sentTable = [
        row(
          'm_out',
          direction: kFnthinkDirectionOut,
          sender: addr,
          ackedAt: 1779999000000,
          ackResult: 'delivered',
        ),
      ];
      await pump(tester);
      await tester.tap(find.text(l10n(tester).fnthinkDirSent));
      await tester.pumpAndSettle();
      await open(tester, 'm_out');

      expect(
        find.textContaining(l10n(tester).fnthinkPeerAckedAt),
        findsOneWidget,
        reason: '回执带回了时刻而界面不画 ⇒ 发送侧永远只知道「我发出去了」',
      );
      expect(find.textContaining('delivered'), findsOneWidget);
    });

    testWidgets('发出档：还没回执（ackedAt=0）⇒ 那一句不出现', (tester) async {
      sentTable = [row('m_out', direction: kFnthinkDirectionOut, sender: addr)];
      await pump(tester);
      await tester.tap(find.text(l10n(tester).fnthinkDirSent));
      await tester.pumpAndSettle();
      await open(tester, 'm_out');

      expect(
        find.textContaining(l10n(tester).fnthinkPeerAckedAt),
        findsNothing,
        reason: '没回执就画一个时间 = 当着用户面编一个对面收到的时刻',
      );
    });

    testWidgets('发出档：写「收件人」与「发送时间」', (tester) async {
      sentTable = [row('m_out', direction: kFnthinkDirectionOut, sender: addr)];
      await pump(tester);
      await tester.tap(find.text(l10n(tester).fnthinkDirSent));
      await tester.pumpAndSettle();
      await open(tester, 'm_out');

      expect(
        find.textContaining(
          '${l10n(tester).fnthinkRecipient}\uff1a$addr \u00b7 ${l10n(tester).fnthinkSentAt}\uff1a',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(l10n(tester).fnthinkSentAt),
        findsOneWidget,
        reason: '发出档那个时间是本机发出去的时刻 —— 写的是“发送时间”',
      );
      expect(
        find.textContaining(l10n(tester).fnthinkReceivedAt),
        findsNothing,
        reason: '发出档出现“接收时间” ⇒ 用户会以为那是对方收到的时刻（本机今天拿不到）',
      );
    });
  });

  // ===== T141①：收件行把指令原文换成「一条远程指令（状态/原因）」 =====
  //
  // 维护者 2026-10-17 拍板：界面要显示。三条判据：① 指令行的标题换成人话（动作走
  // `fnthinkRemoteActionLabel` 那位唯一作者）；② 状态/原因来自判定层落的执行记录
  // （按消息号关联），理由走 `remoteReasonText` 词表外原样带出；③ 信封原文不上屏。
  // 记录还没有（刚落库未判定/存量行）⇒ 只换标题不画状态，不编「还没执行」。
  group('T141①：指令行显示', () {
    FnthinkRemoteExecutionRecord record(
      String state, {
      String reason = '',
      String result = '',
    }) => FnthinkRemoteExecutionRecord(
      execId: 'e-1',
      direction: kFnthinkRemoteDirectionIn,
      peerAddress: 'endpoint:ep_7',
      level: 'L2',
      item: 'listener:start',
      argument: '',
      state: state,
      source: 'fnthink',
      createdAt: 1780000000000,
      reason: reason,
      result: result,
      messageId: 'm-1',
    );

    testWidgets('被拒的那条：标题是人话，状态带没做成的理由，原文不上屏', (tester) async {
      table = [
        row(
          'm-1',
          title: '',
          body: RemoteCommandEnvelope.encode(
            level: 'L2',
            item: 'listener:start',
          ),
        ),
      ];
      await pump(
        tester,
        initialDirection: 'received',
        commandRecords: {
          'm-1': record(RemoteExecutionStates.failed, reason: 'switch-off'),
        },
      );

      expect(find.textContaining('一条远程指令'), findsOneWidget);
      expect(
        find.textContaining('一条远程指令 · '),
        findsOneWidget,
        reason: '动作人话与标题同一行，用户读得出对面想做什么',
      );
      expect(
        find.textContaining('没做成'),
        findsOneWidget,
        reason: '状态词走 remoteHistoryFailed（唯一作者），不是页面手翻的',
      );
      expect(
        find.textContaining('远程执行总开关关着'),
        findsOneWidget,
        reason: '理由走 remoteReasonText 翻人话；机器词 switch-off 不许上屏',
      );
      expect(find.textContaining('switch-off'), findsNothing);
      expect(
        find.textContaining('FRX1'),
        findsNothing,
        reason: '信封原文（含凭据字段）不尾上屏 —— 它住在详情与库里，不在行上',
      );
    });

    testWidgets('记录还没有 ⇒ 只换标题不画状态，不编「还没执行」', (tester) async {
      table = [
        row(
          'm-1',
          title: '',
          body: RemoteCommandEnvelope.encode(
            level: 'L2',
            item: 'listener:start',
          ),
        ),
      ];
      await pump(tester, initialDirection: 'received');

      expect(find.textContaining('一条远程指令'), findsOneWidget);
      expect(
        find.textContaining('等执行'),
        findsNothing,
        reason: '没有记录 ≠ 还在等执行：把不知道画成pending是替判定层说话',
      );
      expect(find.textContaining('没做成'), findsNothing);
    });

    testWidgets('普通消息行照旧（标题/正文不换形状）', (tester) async {
      table = [row('m-2')];
      await pump(tester, initialDirection: 'received');

      expect(find.textContaining('一条远程指令'), findsNothing);
      expect(find.text('机箱温度'), findsOneWidget);
    });
  });

  group('T124② 片2：收件详情把回传图像画出来', () {
    // 1x1 透明 PNG：让 Image.memory 真的解得出（坏字节会走 errorBuilder，测的就不是这一格）。
    const png =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8'
        '/x8AAusB9Y9Z1ZkAAAAASUVORK5CYII=';

    testWidgets('标题是 camera-snap、正文是图像 JSON ⇒ 画图 + 画事实文字，不把 JSON 原文摊开', (
      tester,
    ) async {
      table = [
        row(
          'm_photo',
          title: 'camera-snap',
          body: jsonEncode({
            'text': '2026-10-18 12:00 1x1 NT_20261018_120000.jpg',
            'imageBase64': png,
          }),
        ),
      ];
      await pump(tester, initialDirection: 'received');
      await tester.tap(find.byKey(const ValueKey('fnthink-inbox-row-m_photo')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('fnthink-inbox-image-m_photo')),
        findsOneWidget,
        reason: '收件详情没把契约声明的那张图渲染出来',
      );
      expect(
        find.text('2026-10-18 12:00 1x1 NT_20261018_120000.jpg'),
        findsOneWidget,
        reason: '事实文字要显示（旧渲染端不认识图像时至少还有这一行）',
      );
      expect(
        find.textContaining('imageBase64'),
        findsNothing,
        reason: '解析成功后不该把 JSON 原文摊在详情里',
      );
    });

    testWidgets('发送端说太大 ⇒ 详情明说没有随这条发出，不画空图', (tester) async {
      table = [
        row(
          'm_big',
          title: 'camera-snap',
          body: jsonEncode({
            'text': '2026-10-18 12:00 NT_big.jpg',
            'imageOmitted': 'too-large',
          }),
        ),
      ];
      await pump(tester, initialDirection: 'received');
      await tester.tap(find.byKey(const ValueKey('fnthink-inbox-row-m_big')));
      await tester.pumpAndSettle();

      expect(
        find.text(l10n(tester).fnthinkPhotoOmitted),
        findsOneWidget,
        reason: '发送端明确说没发图像，详情不能画一张空图让用户以为拿到了',
      );
      expect(
        find.byKey(const ValueKey('fnthink-inbox-image-m_big')),
        findsNothing,
      );
    });
  });
}
