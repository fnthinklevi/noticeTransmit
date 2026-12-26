import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/models/fnthink_peer.dart';
import 'package:notice_transmit/pages/fnthink_consent_gate.dart';
import 'package:notice_transmit/pages/fnthink_send_page.dart';
import 'package:notice_transmit/services/fnthink_contract_loader.dart';
import 'package:notice_transmit/services/fnthink_webhook_targets.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/fnthink_card.dart';
import 'package:notice_transmit/widgets/primary_action_button.dart';

import '../support/scroll_into_view.dart';

/// 那张共用发送页（T98 片④）。
///
/// 这一族原来有两副形状：名单行与收件详情走一枚只有标题＋正文的弹层，远程执行那一格走
/// 一张独立的指令页。收成一张页之后，这一组用例钉的是**页自己的形状**，不是两档各自的功能：
///  ① 两档并排给（不是藏在两个入口里），进来停在谁那档由入口决定；
///  ② 指令档没有契约就**灰着留着**并说原因（藏起来＝用户以为这一页压根没这功能）；
///  ③ 名单"读不出来"与"真的没有"是两句（这一路要人挑收件人，挑错对象比不挑更坏）；
///  ④ "为什么发不出去"那句在页面最上面（提交键常在视口外 ⇒ 点了没反应）；
///  ⑤ 预填那两格由调用方给（回复＝只给标题 ⇒ 主操作是灰的）。
///
/// 两档"发出去那一发"各自的证据不在这里：纯文本那一档在 `fnthink_settings_page_test.dart`
/// （名单行那一路打的是真链路），指令那一档在 `remote_execution_pages_test.dart`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // T118 同意门读 prefs 那枚同意版本；这一组测的是这张页自己的形状，不是门
    // （门自己那几条单列在 fnthink_consent_gate_test.dart）。不记同意的话，
    // 两档的提交都停在弹窗上，红在一个与用例无关的地方。
    SharedPreferences.setMockInitialValues(<String, Object>{
      'fnthink.consent_version': 1,
    });
    // T118：门那一道在 widget 测试里必须走这份同步读出来的契约 —— 真 IO 在假时钟下不会完成。
    debugFnthinkConsentSettingsOverride = FnthinkSettings(
      contract: FnthinkContract.readFile(),
    );
    addTearDown(() => debugFnthinkConsentSettingsOverride = null);
  });

  final contract = FnthinkContract.readFile();
  const peerAddress = '8K3FJ6QPTM9WZ4VHNS';
  const peer = FnthinkPeer(
    peerAddress: peerAddress,
    publicKey: 'pk-AAAA',
    level: 'L2',
    grantedAt: 1700000000000,
  );

  // T122：目标二选一 —— Webhook 那一类（T204 的行件用例也用这一枚）。
  const hook = FnthinkWebhookTarget(
    channelId: 'fc_hook_1',
    name: 'NAS 的端点',
    target: 'https://push.example.com/api/fnthink/p/ep_1/SECRET000000000000000',
  );

  Future<AppLocalizations> pump(
    WidgetTester tester, {
    Future<List<FnthinkPeer>> Function()? loadPeers,
    Future<FnthinkContract> Function()? contractOf,
    String? preselectedPeer,
    String prefillTitle = '',
    String prefillBody = '',
    FnthinkSendTier initialTier = FnthinkSendTier.notice,
    void Function(String peer, String title, String text)? onSend,
    // T122：Webhook 那一组的两个注入口（不传 ⇒ 默认空名单，页面画"还没有启用的通道"）。
    Future<List<FnthinkWebhookTarget>?> Function()? loadWebhooks,
    void Function(FnthinkWebhookTarget target, String title, String body)?
    onSendWebhook,
  }) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: FnthinkSendPage(
          preselectedPeer: preselectedPeer,
          prefillTitle: prefillTitle,
          prefillBody: prefillBody,
          initialTier: initialTier,
          deps: FnthinkSendDeps(
            saveRemoteExecution: (_) async {},
            loadPeers: loadPeers ?? () async => const [peer],
            send:
                ({
                  required String peer,
                  required String title,
                  required String text,
                }) async {
                  onSend?.call(peer, title, text);
                  return const FnthinkSendResult(
                    status: FnthinkSendStatus.accepted,
                    messageId: 'm_send_1',
                  );
                },
            contractOf: contractOf ?? () async => contract,
            loadWebhooks: loadWebhooks ?? () async => const [],
            sendToWebhook:
                ({
                  required FnthinkWebhookTarget target,
                  required String title,
                  required String body,
                }) async {
                  onSendWebhook?.call(target, title, body);
                  return const FnthinkSendResult(
                    status: FnthinkSendStatus.accepted,
                    messageId: 'm_hook_1',
                  );
                },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(FnthinkSendPage)));
  }

  /// 把某一枚问号滚到、点开。⚠ 不能直接 `tap`：这一页是 ListView，说明格常在视口外，
  /// 而 `ensureVisible` 对**还不在树上**的键抛 No element（与上面那几条用例如出一辙）。
  Future<void> openHelp(WidgetTester tester, String helpKeyName) async {
    final target = find.byKey(ValueKey(helpKeyName));
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
      );
    } else {
      await centerInView(tester, target);
    }
    // ⚠ 这一泵不能省：`ensureVisible` 只是**排了一次滚动**，不 pump 就仍然打在视口外
    //   （表现是一句 hitTest 警告 + "弹层没起来"，看着像 helpKey 漂了）。
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  group('两档并排给，进来停在哪一档由入口决定', () {
    testWidgets('默认停在纯文本那一档：档位／动作那几格不在树上', (tester) async {
      await pump(tester);
      expect(
        find.byKey(const ValueKey('fnthink-send-tier-notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-send-tier-command')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fnthink-send-title')), findsOneWidget);
      // 指令档的那些格没被画出来 —— 不是"藏在小屏后面"，是这一档根本用不上它们。
      expect(find.byKey(const ValueKey('remote-send-level-L2')), findsNothing);
      expect(
        find.byKey(const ValueKey('remote-send-action-alert:ring')),
        findsNothing,
      );
    });

    testWidgets('点另一枚就换档：档位那一排与动作那一格出现', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('fnthink-send-tier-command')));
      await tester.pumpAndSettle();
      // 指令档列三个互斥档位 L1 只读基础状态 / L2 应用动作 / L3 系统设置。
      expect(
        find.byKey(const ValueKey('remote-send-level-L1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remote-send-level-L2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remote-send-level-L3')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remote-send-action-alert:ring')),
        findsOneWidget,
      );
      // L2 列应用动作、不列 L3 设置；与 L3 monitoring 重叠的旧监听动作也不出现。
      expect(
        find.byKey(const ValueKey('remote-send-action-location:get')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remote-send-action-monitoring')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('remote-send-action-listener:start')),
        findsNothing,
      );
      // 换档之后纯文本那两格撤掉：留着它们，用户会以为发出去的一条同时带着正文。
      expect(find.byKey(const ValueKey('fnthink-send-body')), findsNothing);
    });

    testWidgets('远程执行那一格进来时停在指令档（默认 L2 应用动作）', (tester) async {
      await pump(tester, initialTier: FnthinkSendTier.command);
      expect(
        find.byKey(const ValueKey('remote-send-level-L2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remote-send-level-L1')),
        findsOneWidget,
        reason: 'L1 只读基础状态查询与 L2/L3 同为可选档位',
      );
      expect(find.byKey(const ValueKey('fnthink-send-body')), findsNothing);
    });

    testWidgets('切到 L1 只看只读状态查询，选中电量后发出 L1 指令', (tester) async {
      final asked = <({String peer, String title, String text})>[];
      await pump(
        tester,
        preselectedPeer: peerAddress,
        initialTier: FnthinkSendTier.command,
        onSend: (p, t, x) => asked.add((peer: p, title: t, text: x)),
      );
      await tester.tap(find.byKey(const ValueKey('remote-send-level-L1')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('remote-send-action-battery:get')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remote-send-action-alert:ring')),
        findsNothing,
        reason: 'L1 档不能混入 L2 动作',
      );
      await tester.tap(
        find.byKey(const ValueKey('remote-send-action-battery:get')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('remote-send-submit')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('remote-send-submit')));
      await tester.pumpAndSettle();
      // 指令那一档要过二次确认弹层（与既有发送页用例同一手法）。
      final confirm = find.byType(CupertinoDialogAction);
      if (confirm.evaluate().isNotEmpty) {
        await tester.tap(confirm.last);
      }
      await tester.pumpAndSettle();
      expect(asked, hasLength(1));
      final command = RemoteCommandEnvelope.decode(asked.single.text);
      expect(command, isNotNull);
      expect(command!.level, 'L1');
      expect(command.item, 'battery:get');
    });
  });

  testWidgets('契约读不到 ⇒ 指令档**灰着留着**并说原因，纯文本档照常能发', (tester) async {
    await pump(
      tester,
      contractOf: () async => throw const FnthinkContractUnavailable('missing'),
    );
    final command = find.byKey(const ValueKey('fnthink-send-tier-command'));
    expect(command, findsOneWidget, reason: '藏起来＝用户以为这一页没有指令这一档');
    expect(
      tester.widget<CupertinoButton>(command).onPressed,
      isNull,
      reason: '契约不在而这一枚还能点 ⇒ 点下去是一张填不动的表单',
    );
    expect(
      find.byKey(const ValueKey('remote-send-contract-error')),
      findsOneWidget,
    );
    // 纯文本那一档不依赖契约，不能因为它读不到就一并停掉。
    expect(find.byKey(const ValueKey('fnthink-send-submit')), findsOneWidget);
  });

  testWidgets('指令档进不去时从远程那一格进来 ⇒ 退回纯文本档，而不是空着一屏', (tester) async {
    await pump(
      tester,
      initialTier: FnthinkSendTier.command,
      contractOf: () async => throw const FnthinkContractUnavailable('missing'),
    );
    expect(find.byKey(const ValueKey('fnthink-send-body')), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-send-level-L2')), findsNothing);
  });

  group('名单那三种"没有"分开说', () {
    testWidgets('读失败 ⇒ 说的是读不出来，不是"还没有配对过任何设备"', (tester) async {
      await pump(tester, loadPeers: () async => throw StateError('db'));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(FnthinkSendPage)),
      );
      expect(find.text(l10n.remotePeersReadFailedShort), findsOneWidget);
      // T123：断言按 key（断形状不断措辞）—— 「读不出来」与「真的没有」是两句，
      // 画哪一句由这一格是哪一个 key 说清，不靠读文案去猜。
      expect(
        find.byKey(const ValueKey('remote-send-peers-unknown')),
        findsOneWidget,
      );
      // T149 片8：整段（含"这不是还没配对过"与那条去处）挪进问号，页面上留短说。
      expect(
        find.text(l10n.remotePeersReadFailed),
        findsNothing,
        reason: '整段不许同时挂在页面上',
      );
      await openHelp(tester, 'remote-send-peers-unknown-help');
      expect(
        find.text(l10n.remotePeersReadFailed),
        findsOneWidget,
        reason:
            '"读不出来"与"真的没有"这一句区分 + 那条去处必须还读得到：搬进问号时搬丢了，'
            '屏幕上就只剩一句与"没设备"同形的短话',
      );
      expect(
        find.byKey(const ValueKey('remote-send-peers-empty')),
        findsNothing,
      );
      // 「去配对」那枚是**空态**的出路：读不出来时不知道有没有设备，
      // 更不该把人支去配对（那是把"读失败"说成"你没设备"的同一个错，换了个形式）。
      expect(find.byKey(const ValueKey('fnthink-send-go-pair')), findsNothing);
      // 空名单那句**不再是**「还没有任何远程执行记录」（那是执行历史那格的话，串台）
      expect(find.text(l10n.fnthinkSendTargetNoPeer), findsNothing);
    });

    testWidgets('真的空着 ⇒ 是那句"还没有配对过任何设备"，不是读不出来', (tester) async {
      await pump(tester, loadPeers: () async => const <FnthinkPeer>[]);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(FnthinkSendPage)),
      );
      // T123 的正解，三件都按 key 断：① 空名单那一格说的是"还没配对过设备"
      // （并给出处），不是"没有执行历史"、也不是"读不出来"。
      final emptyNote = find.byKey(const ValueKey('remote-send-peers-empty'));
      expect(emptyNote, findsOneWidget);
      expect(tester.widget<Text>(emptyNote).data, l10n.fnthinkSendTargetNoPeer);
      expect(
        find.byKey(const ValueKey('remote-send-peers-unknown')),
        findsNothing,
      );
      expect(find.text(l10n.remoteHistoryEmpty), findsNothing);
      expect(find.text(l10n.remotePeersReadFailed), findsNothing);
      // ② 空态要给**可点的一枚**去处（只说"没有"而不给出路 = 让用户自己猜）；
      // 置灰的那一枚等于没给 —— 所以连"它按得动"一起断。
      final goPair = find.byKey(const ValueKey('fnthink-send-go-pair'));
      expect(goPair, findsOneWidget);
      expect(
        tester.widget<FnthinkInlineAction>(goPair).onPressed,
        isNotNull,
        reason: '枚在那儿但按不动 ⇒ 空态那条出路仍然只是文案',
      );
    });
  });

  // T204 ①：目标列表换公共行件 —— 形状与配对页／端点页同一枚，key 逐字搬。
  testWidgets('目标列表走 FnthinkPeerRow：设备那一行带档位徽标，选中那台行尾亮对勾', (tester) async {
    await pump(tester, preselectedPeer: peerAddress);
    final row = find.ancestor(
      of: find.byKey(const ValueKey('remote-send-peer-$peerAddress')),
      matching: find.byType(FnthinkPeerRow),
    );
    expect(row, findsOneWidget, reason: '目标列表又退回页内自搭的 chip ⇒ 与配对页／端点页读成两种行');
    // 主文案仍是那一枚 `Text`：key 与宿主都没搬（闸门按它定位）。
    expect(
      find.byKey(const ValueKey('remote-send-peer-$peerAddress')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('remote-send-peer-$peerAddress-level')),
      findsOneWidget,
      reason: '档位徽标是这一行的读数位；摘掉它，行里就只剩一个地址码',
    );
    expect(
      find.byKey(const ValueKey('remote-send-peer-$peerAddress-selected')),
      findsOneWidget,
      reason: '带着对端进来却没画出选中 ⇒ 用户看不出这一发会打给谁',
    );
    // 标题那一段的组标题也换成了公共的 `FnthinkRowLabel`（12px 小字不再是组标题）。
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('fnthink-send-target-devices')),
        matching: find.byType(FnthinkRowLabel),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Webhook 那一组也走 FnthinkPeerRow，选中后行尾亮对勾且清掉设备收件人', (tester) async {
    await pump(tester, loadWebhooks: () async => const [hook]);
    final row = find.ancestor(
      of: find.byKey(const ValueKey('fnthink-send-target-webhook-fc_hook_1')),
      matching: find.byType(FnthinkPeerRow),
    );
    expect(row, findsOneWidget, reason: 'Webhook 那一组又退回页内自搭的 chip');
    await tester.tap(
      find.byKey(const ValueKey('fnthink-send-target-webhook-fc_hook_1')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const ValueKey('fnthink-send-target-webhook-fc_hook_1-selected'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('指令档：档位与动作收在同一张 FnthinkCard（T204 ②）', (tester) async {
    await pump(tester, initialTier: FnthinkSendTier.command);
    final card = find.ancestor(
      of: find.byKey(const ValueKey('remote-send-level-L2')),
      matching: find.byType(FnthinkCard),
    );
    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('remote-send-action-alert:ring')),
      ),
      findsOneWidget,
      reason: '档位与动作各占一张卡 ⇒ "选哪档"与"选哪项"又被拆成两件事',
    );
  });

  testWidgets('预填：回复那一条标题带着走，正文空着 ⇒ 主操作是灰的', (tester) async {
    final l10n = await pump(
      tester,
      preselectedPeer: peerAddress,
      prefillTitle: '回复：机箱温度',
    );
    final title = tester.widget<CupertinoTextField>(
      find.byKey(const ValueKey('fnthink-send-title')),
    );
    expect(title.controller!.text, '回复：机箱温度');
    expect(
      tester
          .widget<PrimaryActionButton>(
            find.byKey(const ValueKey('fnthink-send-submit')),
          )
          .onPressed,
      isNull,
      reason: '空正文发出去那边只收到一句空话，而回执照样算"送达"',
    );
    // 为什么是灰的写在键上（这一族的规矩：不藏、不换名、只置灰并说清楚）。
    expect(find.text(l10n.fnthinkSendEmptyBody), findsWidgets);
  });

  testWidgets('带着对端进来 ⇒ 那一台已经选中，卡片标题说的是它', (tester) async {
    final l10n = await pump(tester, preselectedPeer: peerAddress);
    expect(
      find.text(l10n.fnthinkSendSheetTitle(peerAddress)),
      findsOneWidget,
      reason: '从哪一行进来就该已经站在这一台上；还要人再挑一次＝那一行白点',
    );
  });

  testWidgets('纯文本那一档：点发送 ⇒ 打的是注入的那一发，收件人是选中的那一台', (tester) async {
    final asked = <({String peer, String title, String text})>[];
    await pump(
      tester,
      preselectedPeer: peerAddress,
      onSend: (p, t, x) => asked.add((peer: p, title: t, text: x)),
    );
    await tester.enterText(
      find.byKey(const ValueKey('fnthink-send-body')),
      '门已开',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
    await tester.pumpAndSettle();

    expect(asked.single.peer, peerAddress);
    expect(asked.single.text, '门已开');
    expect(
      find.byKey(const ValueKey('fnthink-send-note')),
      findsOneWidget,
      reason: '结论留在这一页上：用户回头还能看见自己那一发是什么结果',
    );
  });

  testWidgets('指令档没选中对端 ⇒ 那句"为什么发不出去"在页面最上面，不在提交那格底下', (tester) async {
    await pump(
      tester,
      initialTier: FnthinkSendTier.command,
      loadPeers: () async => const [],
    );
    await tester.tap(find.byKey(const ValueKey('remote-send-level-L2')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('remote-send-action-alert:ring')),
    );
    await tester.pumpAndSettle();
    // ⚠ 动作一多（T124 片B 陆续加了三个）这张卡就越长：提交键可能**还没被 build**
    //   （ListView 懒布局）—— `ensureVisible` 对"不在树上"的键抛 No element，
    //   这里要用会自己滚到"建出来为止"的那一枚。
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('remote-send-submit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remote-send-submit')));
    await tester.pumpAndSettle();

    final blocked = find.byKey(const ValueKey('fnthink-send-blocked'));
    // ⚠ 按完提交之后人停在页面**底部**（上面 scrollUntilVisible 是为了够得着提交键）——
    //   那句解释画在页面**最上面**（清单还在视口之外），懒布局下它此刻根本没被 build。
    //   所以先滚回去把"它真的在树上"这一步做成这枚 key 的存在性（向上滚到建出来为止）。
    await tester.scrollUntilVisible(
      blocked,
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(blocked, findsOneWidget);
    // 位置那一半：与它同屏可比的锚是「发给谁」那张卡的第一枚 note ——
    // 解释必须在**那张卡之上**（"按了没反应而解释在屏幕外"是这一路最不能出现的形状；
    // 拿提交键做锚要两枚同时在树上，而它们一个在头一个在尾，永远凑不到同一屏）。
    expect(
      tester.getTopLeft(blocked).dy,
      lessThan(
        tester
            .getTopLeft(
              find.byKey(const ValueKey('fnthink-send-target-devices')),
            )
            .dy,
      ),
    );
  });

  // T122：目标二选一 —— Webhook 那一类
  testWidgets('通知档选一条 Webhook 通道 ⇒ 那一发把标题与正文交给 sendToWebhook（不再走设备那一发）', (
    tester,
  ) async {
    FnthinkWebhookTarget? gotTarget;
    String? gotTitle;
    String? gotBody;
    var deviceSent = 0;
    await pump(
      tester,
      loadWebhooks: () async => const [hook],
      onSend: (p, t, x) => deviceSent++,
      onSendWebhook: (target, title, body) {
        gotTarget = target;
        gotTitle = title;
        gotBody = body;
      },
    );
    await tester.enterText(
      find.byKey(const ValueKey('fnthink-send-body')),
      '门已开',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('fnthink-send-target-webhook-fc_hook_1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fnthink-send-submit')));
    await tester.pumpAndSettle();

    expect(gotTarget?.channelId, 'fc_hook_1');
    expect(gotTitle, '');
    expect(gotBody, '门已开');
    expect(deviceSent, 0, reason: '选了 Webhook 还往设备那一发打 ⇒ 目标选择器形同虚设');
  });

  testWidgets('指令档里 Webhook 那一组**不出现**，只有一句原因', (tester) async {
    final l10n = await pump(
      tester,
      initialTier: FnthinkSendTier.command,
      loadWebhooks: () async => const [hook],
    );
    expect(
      find.byKey(const ValueKey('fnthink-send-target-webhook-fc_hook_1')),
      findsNothing,
      reason: '指令档列出一个发不出去的目标（Webhook 没有配对关系与档位授权）',
    );
    expect(
      find.byKey(const ValueKey('fnthink-send-target-webhook-only-notice')),
      findsOneWidget,
      reason: '不列它就要说清为什么 —— 一句不写的"少了一组"看起来像页面坏了',
    );
    // T149 片8：那一组为什么少掉了，页面上留一行短说，整段（含"切回纯文本那一档"那条出路）进问号。
    expect(
      tester
          .widget<Text>(
            find.byKey(
              const ValueKey('fnthink-send-target-webhook-only-notice'),
            ),
          )
          .data,
      l10n.fnthinkSendTargetWebhookOnlyForNoticeShort,
    );
    expect(
      find.text(l10n.fnthinkSendTargetWebhookOnlyForNotice),
      findsNothing,
      reason: '整段不许同时挂在页面上',
    );
    await openHelp(tester, 'fnthink-send-target-webhook-only-notice-help');
    expect(
      find.text(l10n.fnthinkSendTargetWebhookOnlyForNotice),
      findsOneWidget,
      reason:
          '「要发到通道就切回一条通知」是这一格唯一的出路：搬进问号时搬丢了，'
          '用户只知道自己这档发不出去，不知道自己站错了哪一档',
    );
  });

  testWidgets('两档的区别：页面上是短说，整段在那枚问号里（T149 片8）', (tester) async {
    final l10n = await pump(tester);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('fnthink-send-vs-command')))
          .data,
      l10n.fnthinkSendNoticeVsCommandShort,
      reason: '挑错一档就要白按一次 ⇒ 这一行必须留在原地能对上',
    );
    expect(
      find.text(l10n.fnthinkSendNoticeVsCommand),
      findsNothing,
      reason: '整段（含"最高那一档还要过延时确认"）不许同时摊在页面上',
    );
    await openHelp(tester, 'fnthink-send-vs-command-help');
    expect(
      find.text(l10n.fnthinkSendNoticeVsCommand),
      findsOneWidget,
      reason: '「指令要配对关系与档位授权」这句是指令档为什么灰着的唯一出处，一个字不许少',
    );
  });

  testWidgets('通道空态那句：页面上是短说，「去那一页建一条」在那枚问号里（T149 片8）', (tester) async {
    final l10n = await pump(tester);
    final empty = find.byKey(
      const ValueKey('fnthink-send-target-webhooks-empty'),
    );
    await tester.scrollUntilVisible(
      empty,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<Text>(empty).data,
      l10n.fnthinkSendTargetWebhookEmptyShort,
    );
    expect(
      find.text(l10n.fnthinkSendTargetWebhookEmpty),
      findsNothing,
      reason: '整段不许同时挂在页面上',
    );
    await openHelp(tester, 'fnthink-send-target-webhooks-empty-help');
    expect(
      find.text(l10n.fnthinkSendTargetWebhookEmpty),
      findsOneWidget,
      reason:
          '「去幻念通道那一页建一条（填接入端点的推送地址，并开着它）」是这条空态的出路：'
          '只剩"还没有"而不说去哪儿建，用户就当场卡住',
    );
  });

  testWidgets('两枚参数说明：短说在原地，整段在问号里（T149 片8）', (tester) async {
    final l10n = await pump(tester, initialTier: FnthinkSendTier.command);
    for (final (action, noteKey, short, full) in [
      (
        'channel:toggle',
        'remote-send-channel-id-why',
        l10n.remoteSendChannelIdWhyShort,
        l10n.remoteSendChannelIdWhy,
      ),
      (
        'notifications:report',
        'remote-send-report-count-why',
        l10n.remoteSendReportCountWhyShort,
        l10n.remoteSendReportCountWhy,
      ),
    ]) {
      await tester.tap(find.byKey(ValueKey('remote-send-action-$action')));
      await tester.pumpAndSettle();
      final note = find.byKey(ValueKey(noteKey));
      await tester.scrollUntilVisible(
        note,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<Text>(note).data,
        short,
        reason: '$action 那一格页面上留的是短说',
      );
      expect(find.text(full), findsNothing, reason: '$action：整段不许同时挂在页面上');
      await openHelp(tester, '$noteKey-help');
      expect(
        find.text(full),
        findsOneWidget,
        reason:
            '$action：这一格为什么非手填不可 / 对面拿到的只是消息而不是读取权 —— '
            '这两句是用户敢不敢填的依据，搬进问号不许搬丢',
      );
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
    }
  });
}
