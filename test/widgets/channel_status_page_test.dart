import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/database/database_helper.dart';
import 'package:notice_transmit/models/email_channel.dart';
import 'package:notice_transmit/models/fnthink_channel.dart';
import 'package:notice_transmit/pages/channel_status_page.dart';
import 'package:notice_transmit/services/app_channel_service.dart';
import 'package:notice_transmit/services/channel_display.dart';
import 'package:notice_transmit/services/channel_failure_summary.dart';
import 'package:notice_transmit/services/channel_health_store.dart';
import 'package:notice_transmit/services/chain_self_check.dart';
import 'package:notice_transmit/services/email_service.dart';
import 'package:notice_transmit/services/fnthink_channel_service.dart';
import 'package:notice_transmit/services/webhook_service.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/widgets/fnthink_card.dart'
    show FnthinkMarkRole, FnthinkStatusMark;
import 'package:shared_preferences/shared_preferences.dart';

import '../test_setup.dart';

/// T10：通道状态页（首页「当前推送通道」点进来的那一页）。
///
/// 锁四件事：
/// 1. **按族分组**（四族，T104 起含幻念推送），每行给通道名 / 类型 / 关键链接 / 最近一次探测；
/// 2. 关键链接**只有 host[:port]** —— webhook 的凭据常在 path 与 query 里
///    （Server酱 `/<SENDKEY>.send`、钉钉 `?access_token=`），整条 URL 上屏就是泄露；
/// 3. 点某一行按**族**回调（配置页的"先加载再进页、退出回存"逻辑留在 MainPage，不复制）；
/// 4. 首次进入弹一条 tip，且落 prefs 后不再弹。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initTestDatabase();

  late AppChannelService appService;
  late WebhookService webhookService;
  late EmailService emailService;

  /// 保存链路可能自己生成/改写 id，所以 id 一律从服务侧回读，不在断言里硬抄
  String app1Id = 'app-1';
  String wh1Id = 'wh-1';
  final opened = <String>[];

  /// T220 片2b：这一格由宿主注入（真机上页面自己读送达日志；用例里不能真开库）。
  /// 默认空 Map = 一条失败都没有 ⇒ 每行都不画「最近一次失败」。
  Map<String, ChannelFailureSummary> failures = const {};

  /// T220 片2c：自检替身（真实现会往每一族真发一条测试消息，用例里一条都不发）。
  List<ChainCheckEntry> selfCheckResult = const [];
  int selfCheckCalls = 0;

  Widget buildApp() {
    return AppRoot(
      locale: const Locale('zh'),
      dark: false,
      home: ChannelStatusPage(
        onOpenChannel: (family) async => opened.add(family),
        loadFailures: () async => failures,
        selfCheck: () async {
          selfCheckCalls++;
          return selfCheckResult;
        },
      ),
    );
  }

  Future<void> seedAll() async {
    await appService.saveChannels([
      {
        'id': 'app-1',
        'name': '办公',
        'appType': 'wecom_app',
        'baseUrl': 'https://qyapi.weixin.qq.com',
        'secret': 'app-secret-should-not-show',
        'config': <String, dynamic>{},
        'enabled': true,
      },
    ]);
    await webhookService.saveChannels([
      {
        'id': 'wh-1',
        'name': '告警群',
        'type': 'dingtalk',
        'url': 'https://oapi.dingtalk.com/robot/send?access_token=SECRET123',
        'enabled': true,
      },
    ]);
    app1Id = appService.channels.first['id'] as String;
    wh1Id = webhookService.channels.first['id'] as String;
    emailService.cachedChannels = [
      const EmailChannel(
        id: 'e1',
        name: '主邮箱',
        enabled: true,
        smtpHost: 'smtp.example.com',
        smtpPort: 465,
        username: 'u@example.com',
        fromEmail: 'u@example.com',
        toEmail: 'to@example.com',
      ),
    ];
  }

  /// 备用模式的状态住在原生，测试里可翻转（默认未锁存、也没切回过）。
  bool backupEngaged = false;

  /// 「上一次切回」那两份留痕（T135）：时刻为 null = 从没切回过
  int? backupReleasedAt;
  bool backupReleasedAuto = false;

  /// 原生回的那个阈值（判据住在 `ChannelRouting.RECOVERY_SUCCESS_COUNT`，这里只当线值用）
  const int stubRecoveryCount = 3;

  final resetCalls = <String>[];

  Future<Object?> onChannelCall(MethodCall call) async {
    switch (call.method) {
      case 'getBackupMode':
        return {
          'engaged': backupEngaged,
          'releasedAt': backupReleasedAt,
          'releasedAuto': backupReleasedAuto,
          'recoveryCount': stubRecoveryCount,
        };
      case 'resetBackupMode':
        resetCalls.add(call.method);
        backupEngaged = false;
        return true;
      default:
        return null;
    }
  }

  setUp(() async {
    opened.clear();
    backupEngaged = false;
    backupReleasedAt = null;
    backupReleasedAuto = false;
    resetCalls.clear();
    failures = const {};
    selfCheckResult = const [];
    selfCheckCalls = 0;
    await GetIt.instance.reset();
    SharedPreferences.setMockInitialValues({});
    // 见 base.md（53）（54）：testWidgets 里不接住原生通道，服务侧那一句
    // `await invokeMethod(...)` 永远不返回 ⇒ 整批用例 did not complete。
    stubNativeChannels(onCall: onChannelCall);
    appService = AppChannelService(store: _FakeAppStore());
    webhookService = WebhookService(store: _FakeWebhookStore());
    emailService = EmailService(store: _FakeEmailStore());
    GetIt.instance.registerSingleton<AppChannelService>(appService);
    GetIt.instance.registerSingleton<WebhookService>(webhookService);
    GetIt.instance.registerSingleton<EmailService>(emailService);
    GetIt.instance.registerSingleton<ChannelHealthStore>(ChannelHealthStore());
  });

  tearDown(() async {
    clearNativeChannelStubs();
    await GetIt.instance.reset();
  });

  testWidgets('角色徽标由徽标件画出（tier 档），页里不再自搭壳（T148 片16）', (tester) async {
    // ⚠ 先播种再读：不 seedAll 时这一页没有行 ⇒ 上面那些"件在位"的断言会空过（本仓量过的假绿形状）。
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ChannelStatusPage)),
    );
    final marks = tester
        .widgetList<FnthinkStatusMark>(find.byType(FnthinkStatusMark))
        .toList();
    expect(
      marks.where((m) => m.role == FnthinkMarkRole.tier),
      isNotEmpty,
      reason:
          '徽标不走件 ⇒ 私有 `_RoleBadge` 那种壳长回来；它当年还躲在"全族扫描只认 Chip"的口径外，'
          '连"别再长一份"都没人管',
    );
    // 「主」实心、其余不上色 —— 这一格是**语义**（用户选了没有），不是配色偏好。
    expect(
      marks.any((m) => m.label == l10n.rolePrimary && m.filled),
      isTrue,
      reason: '主通道那一枚不再标成实心 ⇒ 与"没被选中"的那几枚混成一格',
    );
    expect(
      marks.where((m) => !m.filled).map((m) => m.label),
      isNot(contains(l10n.rolePrimary)),
      reason: '「主」出现在非实心那一档 ⇒ 界面替用户做了一个他没做过的决定',
    );
  });

  testWidgets('三族分组：族标题 + 每行的名字、类型、关键链接', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    for (final header in const ['Webhook', '邮件', '自建应用']) {
      expect(find.text(header), findsOneWidget, reason: '缺少族分组标题「$header」');
    }
    // 顺序也是契约：webhook → 邮件 → 自建应用
    double topOf(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(
      [topOf('Webhook'), topOf('邮件'), topOf('自建应用')],
      orderedEquals(<double>[topOf('Webhook'), topOf('邮件'), topOf('自建应用')]),
      reason: '族分组顺序变了就是页面结构变了',
    );
    expect(topOf('Webhook'), lessThan(topOf('邮件')));
    expect(topOf('邮件'), lessThan(topOf('自建应用')));

    expect(find.text('告警群'), findsOneWidget);
    expect(find.text('主邮箱'), findsOneWidget);
    expect(find.text('办公'), findsOneWidget);
    // 关键链接（脱敏后）与探测时间同行显示
    expect(find.textContaining('oapi.dingtalk.com'), findsOneWidget);
    expect(find.textContaining('smtp.example.com:465'), findsOneWidget);
    expect(find.textContaining('从未探测'), findsWidgets);
  });

  testWidgets('T220 片2b：最近一次失败只在真有失败时画那一行', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();
    failures = const {};

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // 对照组：一条失败都没有 ⇒ 三行都不画那一行（"从未失败"不许立牌子）。
    expect(
      find.byKey(ValueKey('channel-failure-webhook-$wh1Id')),
      findsNothing,
    );
    // 六档分类的读法有一枚常驻问号（"按问号弹层给解释"）。
    expect(
      find.byKey(const ValueKey('channel-status-failure-help')),
      findsOneWidget,
    );

    failures = {
      channelFailureKey(
        channelDeliveryKey('dingtalk'),
        wh1Id,
      ): const ChannelFailureSummary(
        // 时刻取"现在"，这一行的"多久之前"由现有的分档尺给，不在这里编文案。
        lastFailedAt: 0,
        httpCode: 502,
        message: '服务器错误 HTTP 502',
        kind: DeliveryFailureKind.httpServer,
        consecutiveFailures: 3,
      ),
    };

    // 换一棵树让 initState 重跑（同一棵树里 State 会复用，读不到刚注入的那一份）。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ChannelStatusPage)),
    );
    expect(
      find.byKey(ValueKey('channel-failure-webhook-$wh1Id')),
      findsOneWidget,
    );
    expect(
      find.textContaining(l10n.channelFailureKindHttpServer),
      findsWidgets,
      reason: '502 必须归到"对端服务器出错"那一档，而不是笼统一句失败',
    );
  });

  testWidgets('同类型多条通道：失败摘要只归到真正失败的那一条', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();
    await webhookService.saveChannels([
      ...webhookService.channels,
      {
        'id': 'wh-2',
        'name': '备用群',
        'type': 'dingtalk',
        'url': 'https://oapi.dingtalk.com/robot/send?access_token=SECRET456',
        'enabled': true,
      },
    ]);
    final wh2Id =
        webhookService.channels.firstWhere((c) => c['name'] == '备用群')['id']
            as String;
    failures = {
      channelFailureKey(
        channelDeliveryKey('dingtalk'),
        wh1Id,
      ): const ChannelFailureSummary(
        lastFailedAt: 0,
        httpCode: 500,
        message: '服务器错误 HTTP 500',
        kind: DeliveryFailureKind.httpServer,
        consecutiveFailures: 1,
      ),
    };

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('channel-failure-webhook-$wh1Id')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('channel-failure-webhook-$wh2Id')),
      findsNothing,
      reason: '同族健康通道不能读到兄弟通道的失败摘要',
    );

    // 迁移前的旧族级日志（无 channel_id）：同类型有多条活跃通道时不猜归属，两边都不画。
    failures = {
      channelDeliveryKey('dingtalk'): const ChannelFailureSummary(
        lastFailedAt: 0,
        httpCode: 500,
        message: '迁移前旧日志',
        kind: DeliveryFailureKind.httpServer,
        consecutiveFailures: 1,
      ),
    };
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('channel-failure-webhook-$wh1Id')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('channel-failure-webhook-$wh2Id')),
      findsNothing,
    );
  });

  testWidgets('T220 片2c：一键自检先确认，结果框四族各一行', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();
    selfCheckResult = [
      const ChainCheckEntry(
        family: 'webhook',
        state: ChainCheckState.ok,
        channelName: '告警群',
        message: 'OK',
      ),
      const ChainCheckEntry(
        family: 'app',
        state: ChainCheckState.failed,
        channelName: '办公',
        message: 'HTTP 403',
      ),
      const ChainCheckEntry(family: 'email', state: ChainCheckState.noChannel),
      const ChainCheckEntry(
        family: 'fnthink',
        state: ChainCheckState.noChannel,
      ),
    ];

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('channel-self-check')));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ChannelStatusPage)),
    );
    // 先确认再发：不确认那一步等于"点一下就往每一族真发一条"。
    expect(find.text(l10n.channelSelfCheckConfirmTitle), findsOneWidget);
    expect(selfCheckCalls, 0, reason: '还没确认就跑，等于确认框白问了');

    await tester.tap(
      find.widgetWithText(CupertinoDialogAction, l10n.channelSelfCheck),
    );
    await tester.pumpAndSettle();

    expect(selfCheckCalls, 1);
    expect(find.text(l10n.channelSelfCheckResultTitle), findsOneWidget);
    final body = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join('\n');
    // 四行齐：通过、未通过、两族"没有已启用的通道"。
    expect(body, contains(l10n.channelSelfCheckOk));
    expect(body, contains(l10n.channelSelfCheckFailed));
    expect(
      body,
      contains(l10n.channelSelfCheckNoChannelLine(channelFamilyName('email'))),
    );
    expect(
      body,
      contains(
        l10n.channelSelfCheckNoChannelLine(channelFamilyName('fnthink')),
      ),
    );
  });

  testWidgets('凭据不得上屏：URL 的 path 与 query、密钥都不出现', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final onScreen = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' | ');
    expect(onScreen, isNot(contains('SECRET123')));
    expect(onScreen, isNot(contains('access_token')));
    expect(onScreen, isNot(contains('/robot/send')));
    expect(onScreen, isNot(contains('app-secret-should-not-show')));
  });

  testWidgets('点某行按族回调', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('channel-status-webhook-$wh1Id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('channel-status-email-e1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('channel-status-app-$app1Id')));
    await tester.pumpAndSettle();

    expect(opened, ['webhook', 'email', 'app']);
  });

  testWidgets('首次进入弹 tip，第二次不再弹（prefs 记账）', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('此处列出所有已启用通道'), findsOneWidget);

    // 收进问号的那半句（原来直接画在引导条里）：T97 片6 搬的位置，话一字没改 ——
    // 点开那一枚必须还能读到它，否则"搬进弹窗"就成了"删掉"。
    await tester.tap(find.byKey(const ValueKey('channel-status-guide-help')));
    await tester.pumpAndSettle();
    expect(find.textContaining('点击任意条目可直接进入其配置页'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('channel_status_guide_seen'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(
      find.textContaining('此处列出所有已启用通道'),
      findsNothing,
      reason: '每次都弹就成了打扰，"只提示一次"靠的就是那个 prefs 键',
    );
  });

  testWidgets('探测过的通道显示时效与状态；没启用的不出现', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await seedAll();
    await GetIt.instance<ChannelHealthStore>().record(
      'webhook',
      'wh-1',
      reachable: false,
      latencyMs: 1200,
    );

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('状态异常'), findsOneWidget);
    expect(find.textContaining('分钟前探测'), findsOneWidget);
    expect(find.text('状态正常'), findsNothing);

    // 关掉一条 → 不再列它（与首页同一判据：enabled != true 就出局）
    // 关掉一条 → 再走一次"进配置页再回来"的回路，它就该消失。
    // ⚠ 必须是**回调返回之后**才重取：本页在 build 时现取 collectActiveChannels，
    // 没有订阅服务，所以只在返回点刷新 —— 这正是 _open() 里 setState 的职责。
    await appService.saveChannels([
      {
        'id': 'app-1',
        'name': '办公',
        'appType': 'wecom_app',
        'baseUrl': 'https://qyapi.weixin.qq.com',
        'config': <String, dynamic>{},
        'enabled': false,
      },
    ]);
    await tester.tap(find.byKey(const ValueKey('channel-status-email-e1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('channel-status-app-$app1Id')),
      findsNothing,
      reason: '从配置页回来没有重取数据（禁用后仍显示）',
    );
  });
  group('T11 主备角色', () {
    testWidgets('弹层里改成备用 → 服务落库、页面徽标跟着变', (tester) async {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      // 新库没写过 role → 一律"主"（老语义：全量推）
      expect(find.text('主'), findsNWidgets(3));
      final whId = webhookService.channels.first['id'] as String;

      await tester.tap(find.byKey(const ValueKey('channel-status-open-roles')));
      await tester.pumpAndSettle();
      expect(find.textContaining('仅当所有主通道都不可用时'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('role-picker-webhook-$whId')),
          matching: find.text('备'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        webhookService.channels.first['role'],
        'backup',
        reason: '改了没落库 = 重启设置就丢',
      );
      // 点遮罩关掉弹层（BottomSheet 默认可点外关闭），再看页面徽标
      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();

      expect(find.text('备'), findsOneWidget);
      expect(find.text('主'), findsNWidgets(2));
    });

    testWidgets('「不参与」也有一句解释：保留配置但不推送（#136 接上 mainBackupExcluded）', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      final whId = webhookService.channels.first['id'] as String;

      await tester.tap(find.byKey(const ValueKey('channel-status-open-roles')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('可随时重新启用'),
        findsNothing,
        reason: '一条都没标"不参与"时不该凭空冒出一句解释',
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('role-picker-webhook-$whId')),
          matching: find.text('不参与'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        webhookService.channels.first['role'],
        'none',
        reason: '选了没落库 = 关掉弹层就复原，用户以为点了没反应',
      );
      expect(
        find.textContaining('可随时重新启用'),
        findsOneWidget,
        reason: '「未设置」有解释行而「不参与」没有 ⇒ 用户分不清"保留配置随时归队"和"这条已经废了"',
      );
    });

    testWidgets('备用模式横幅：锁存时出现，点「切回主通道」调原生并消失', (tester) async {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();
      backupEngaged = true;

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      expect(
        find.textContaining('当前正通过备用通道推送'),
        findsOneWidget,
        reason: '降级是自动的，界面不说清楚，用户只会觉得修好了还在走备用',
      );

      await tester.tap(find.byKey(const ValueKey('backup-mode-switch-back')));
      await tester.pumpAndSettle();

      expect(resetCalls, ['resetBackupMode']);
      expect(
        find.textContaining('当前正通过备用通道推送'),
        findsNothing,
        reason: '切回后横幅要跟着消失，否则按钮像是没生效',
      );
    });

    // ── T135：切回这件事必须用户看得见（自动那一条尤其要说凭什么）────────────
    // 为什么单独三行：这一族最容易长成的缺陷不是"少一句话"，而是**说错主语**——
    // 把自动判的那次说成用户切的（他就不知道自己那枚按钮没生效过），
    // 或把八十小时前的切回一直挂在屏幕上（那就不是状态，是历史）。

    testWidgets('自动切回那一行：带什么时候、凭什么', (tester) async {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();
      backupReleasedAt = DateTime.now().millisecondsSinceEpoch - 40 * 60 * 1000;
      backupReleasedAuto = true;

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.textContaining('自动回到主通道'),
        findsOneWidget,
        reason: '主通道自己修好、系统自己切回来 —— 不写这一句，用户看到的就是"我配的东西今天自己变了"',
      );
      expect(
        find.textContaining('40 分钟前'),
        findsOneWidget,
        reason: '"什么时候"是这件事能不能核对的关键：没有时间就等于不可核对',
      );
      expect(
        find.textContaining('连续 3 次探测成功'),
        findsOneWidget,
        reason: '那个次数是原生判据带回来的（recoveryCount），界面不自己抄一份',
      );
      expect(
        find.byKey(const ValueKey('backup-mode-switch-back')),
        findsNothing,
        reason: '已经回到主通道还挂着「切回主通道」那枚按钮 = 屏幕上有一个不会生效的动作',
      );
    });

    testWidgets('手动切回那一行说的是手动，不冒充系统判的', (tester) async {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();
      backupReleasedAt = DateTime.now().millisecondsSinceEpoch - 5 * 60 * 1000;
      backupReleasedAuto = false;

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.textContaining('切回主通道'), findsOneWidget);
      expect(
        find.textContaining('连续'),
        findsNothing,
        reason: '那一次是用户自己点的，把探测次数挂上去是替他记了一件他没做过的判断',
      );
    });

    testWidgets('从没切回过就没有那一行（缺留痕不许造出一句"已回到主通道"）', (tester) async {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.textContaining('回到主通道'),
        findsNothing,
        reason: 'releasedAt 为 null（老数据、或超过时效）时报"已回到主通道"就是凭空一句',
      );
    });

    testWidgets('那枚「自动切备」开关：默认开，关掉写 prefs 并当场说清关掉是什么形状', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('channel-status-open-roles')));
      await tester.pumpAndSettle();

      const key = ValueKey('backup-auto-switch');
      final switchFinder = find.byKey(key);
      expect(
        tester.widget<CupertinoSwitch>(switchFinder).value,
        isTrue,
        reason: '默认档必须是开：今天的行为本来就是自动切备',
      );
      expect(
        find.textContaining('仅发送主通道'),
        findsNothing,
        reason: '默认档不需要说明书；那句"关掉会怎样"是关掉之后才要说的',
      );

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool('channel_auto_backup'),
        isFalse,
        reason: '这一发的读者是原生路由（flutter.channel_auto_backup），没写进去就是关了个空开关',
      );
      expect(tester.widget<CupertinoSwitch>(switchFinder).value, isFalse);
      expect(
        find.textContaining('仅发送主通道'),
        findsOneWidget,
        reason: '关掉之后"只发主、失败自动重试、绝不切备"必须当场说清，不然下一屏就是"我的通知怎么不切了"',
      );
    });

    testWidgets('主通道超过 5 条只提示、不阻止保存', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await appService.saveChannels([
        for (var i = 0; i < 6; i++)
          {
            'id': 'app-$i',
            'name': '应用$i',
            'appType': 'wecom_app',
            'baseUrl': 'https://qyapi.weixin.qq.com',
            'config': <String, dynamic>{},
            'enabled': true,
          },
      ]);

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      expect(find.text('主'), findsNWidgets(6), reason: '全部默认主通道');

      await tester.tap(find.byKey(const ValueKey('channel-status-open-roles')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('建议不超过 5 条'),
        findsOneWidget,
        reason: '超过推荐值要给提示（但不设硬上限）',
      );
    });
  });

  // ===== T104 片③④：第四族进这一页 =====
  //
  // 这里只喂 `cachedChannels` 那一份内存列表，不建库 —— 装载与校验是服务那侧的账
  // （`fnthink_channel_service_test`），这一页要钉的是"配好的那条到底出现不出现、
  // 出现时三列说的是什么"。生产里那份列表由装配链的 `list()` 填（T103 的装载点）。
  group('T104 第四族（幻念推送）在这一页', () {
    const peerAddress = '8KMNPQRSTVWX999777';
    late FnthinkChannelService channelService;

    void seedFnthink({bool enabled = true, String role = 'backup'}) {
      channelService.cachedChannels = [
        FnthinkChannel(
          id: 'fc_dev',
          name: '机房那台',
          target: peerAddress,
          targetKind: FnthinkChannelTarget.device,
          enabled: enabled,
          role: role,
          createdAt: 1780000111000,
          updatedAt: 1780000111000,
        ),
      ];
    }

    setUp(() {
      // 与生产同一个解析口：`collectActiveChannels()` 读的是 GetIt 里那**一个**实例的缓存。
      channelService = FnthinkChannelService();
      GetIt.instance.registerSingleton<FnthinkChannelService>(channelService);
    });

    testWidgets('族标题在最后，行有锚点、关键链接是那台地址码、角色画译文', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();
      seedFnthink();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.text('幻念推送'),
        findsOneWidget,
        reason: '族名没登记进 `_familyNames` 时这里会画成英文 token「fnthink」',
      );
      expect(
        find.byKey(const ValueKey('channel-status-fnthink-fc_dev')),
        findsOneWidget,
        reason: '一行都不画 = 它照在转发而这一页看不见（T104 的病灶）',
      );
      expect(find.text('机房那台'), findsOneWidget);
      // 设备目标的关键链接就是那台地址码（不含凭据，且是用户认设备的那串）
      expect(find.textContaining(peerAddress), findsOneWidget);
      // 排在最后：这一族的徽标多数时刻是「未知」，摆第一行会把整页顶格变成未知
      expect(
        tester.getTopLeft(find.text('幻念推送')).dy,
        greaterThan(tester.getTopLeft(find.text('自建应用')).dy),
      );
      expect(
        find.text('备'),
        findsOneWidget,
        reason: '另三族那三行没写过角色 ⇒ 一律画「主」，而这一条存的是 backup ⇒ 角色列跨族同一个徽标',
      );
    });

    testWidgets('从没测过 ⇒ 那一行说「未知」＋「从未探测」，不是一句"状态正常"', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      seedFnthink();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('状态未知'), findsOneWidget);
      expect(find.textContaining('从未探测'), findsOneWidget);
      expect(
        find.text('状态正常'),
        findsNothing,
        reason: '这一族没有非侵入探针，没人手动测过就没有证据 —— 恒绿是谎',
      );
    });

    testWidgets('人手动测过之后，结论只上这一行（键是通道 id，不是 host）', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      seedFnthink();
      await GetIt.instance<ChannelHealthStore>().record(
        kFnthinkChannelSlug,
        'fc_dev',
        reachable: true,
        latencyMs: 40,
      );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.text('状态正常'),
        findsOneWidget,
        reason: '详情页页脚那一枚测完，这一页要跟着改口径（读的是同一对键）',
      );
      expect(find.textContaining('分钟前探测'), findsOneWidget);
    });

    testWidgets('服务器那格的结论不冒充这条通道（片① 拆开的两种主语）', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      seedFnthink();
      await GetIt.instance<ChannelHealthStore>().record(
        kFnthinkServerFamily,
        'push.example.com',
        reachable: false,
        latencyMs: 9000,
      );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.text('状态异常'),
        findsNothing,
        reason:
            '一台中转机不通就宣布这条通道坏了 ⇒ 用户会去详情页点「仅探测」（那一发是真往对面发通知）。'
            '两件事的下一步动作不同，界面上必须先分清',
      );
      expect(find.text('状态未知'), findsOneWidget);
    });

    testWidgets('点那一行回调的是 fnthink（不是被 default 带去自建应用那页）', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      seedFnthink();

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('channel-status-fnthink-fc_dev')),
      );
      await tester.pumpAndSettle();

      expect(opened, ['fnthink']);
    });

    testWidgets('主备弹层里出现幻念那一行，三段都在且当前档选中的是库里那一档（T113）', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await seedAll();
      seedFnthink(); // 库里那一条存的是 backup

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('channel-status-open-roles')));
      await tester.pumpAndSettle();

      final picker = find.byKey(const ValueKey('role-picker-fnthink-fc_dev'));
      expect(
        picker,
        findsOneWidget,
        reason: '弹层不列这一族 = 维护者报的那条本身（能配能显示，主备面上看不见）',
      );
      expect(
        find.descendant(of: picker, matching: find.text('不参与')),
        findsOneWidget,
        reason: '只列一行却不给全套档位 = 这一族在主备面上只能"减半档"',
      );
      expect(
        tester.widget<SegmentedButton<String>>(picker).selected,
        const <String>{'backup'},
        reason: '弹层里的当前档必须是库里那一档，不能按"默认主"猜一个',
      );
      // ⚠ 这一条**故意不点**那三段：点下去会走 `updateChannelRole` → DB，而这个 harness
      //   没接住库那枚通道 —— `testWidgets` 里那个 await 永不返回（test_setup 记过同一坑，
      //   第一版就是这么把整批用例拖成 10 分钟超时的）。写路径与"真落库"在
      //   `fnthink_channel_service_test` 里钉（那里有 ffi 库）。
    });

    testWidgets('停用 ⇒ 这一页不再列它（与首页同一判据）', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      seedFnthink(enabled: false);

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('幻念推送'), findsNothing);
      expect(
        find.byKey(const ValueKey('channel-status-fnthink-fc_dev')),
        findsNothing,
        reason: '停用的通道不进这份清单 —— 三族同一判据，幻念不许是第二种规矩',
      );
    });
  });
}

class _FakeAppStore implements AppChannelStore {
  List<Map<String, dynamic>> rows = [];

  @override
  Future<List<Map<String, dynamic>>> getAppChannels() async => rows;

  @override
  Future<void> saveAppChannels(List<Map<String, dynamic>> channels) async {
    rows = List.of(channels);
  }
}

class _FakeEmailStore implements EmailChannelStore {
  List<Map<String, dynamic>> rows = [];

  @override
  Future<List<Map<String, dynamic>>> getEmailChannels() async => rows;

  @override
  Future<void> saveEmailChannels(List<Map<String, dynamic>> channels) async {
    rows = channels.map(Map<String, dynamic>.from).toList();
  }
}

class _FakeWebhookStore implements WebhookChannelStore {
  List<Map<String, dynamic>> rows = [];

  @override
  Future<List<Map<String, dynamic>>> getWebhookChannels() async => rows;

  @override
  Future<void> saveWebhookChannels(List<Map<String, dynamic>> channels) async {
    rows = channels.map(Map<String, dynamic>.from).toList();
  }
}
