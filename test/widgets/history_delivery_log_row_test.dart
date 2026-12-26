import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/models/notification_record.dart';
import 'package:notice_transmit/pages/history_page.dart';
import 'package:notice_transmit/services/filter_service.dart';
import 'package:notice_transmit/services/notification_service.dart';
import 'package:notice_transmit/theme/app_colors.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_setup.dart';

/// R18：详情弹层「送达记录」那一行此前有**第二个作者** —— 点色写死
/// `status == 'success' ? green : red` ⇒ `delivered` / `displayed`（对端已取走 / 已显示）、
/// `queued`（已受理）、`intercepted`（未推送）全被画成失败红点，而同一条记录上的 chip
/// 说的是另一句（2.5 判据③ 的镜像：不是假成功，是**假失败**）；同一行还会对根本没拿到
/// HTTP 响应的失败印出「HTTP 0」。
///
/// 这一组用例盯的就是那两件事：点色与状态词必须走 `delivery_display.dart` 唯一作者，
/// 没拿到响应的那一行不许印状态码。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initTestDatabase();

  setUp(() async {
    await GetIt.instance.reset();
    stubNativeChannels();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GetIt.instance.registerSingleton<NotificationService>(
      NotificationService(),
    );
    GetIt.instance.registerSingleton<FilterService>(FilterService());
  });

  tearDown(() async {
    await GetIt.instance.reset();
    clearNativeChannelStubs();
  });

  NotificationRecord oneRecord() {
    return NotificationRecord.fromMap({
      'id': 'n-log',
      'title': '取件码',
      'content': 'A-1-2345',
      'appName': '驿站',
      'packageName': 'com.example.station',
      // 按本地时区造（同 `history_row_tile_adoption_test` 那条踩过的坑）
      'postTime': DateTime(2025, 9, 25, 10, 40).millisecondsSinceEpoch,
      'time': '2026-10-10 10:00',
      'type': 'normal',
      'deviceName': '测试机',
      'channels': <String>[],
      'deliveryStatus': <String, dynamic>{},
    });
  }

  Future<void> pumpAndOpen(
    WidgetTester tester,
    List<Map<String, dynamic>> logs,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppRoot(
        locale: const Locale('zh'),
        dark: false,
        home: HistoryPage(
          forwardedLoader: fakeForwardedLoader([oneRecord()]),
          forwardedCountLoader: () async => 1,
          onClear: () async {},
          onExport: () async => <String, dynamic>{},
          onClearToday: () async => 0,
          onClearLastN: (_) async => 0,
          onPushNow: (_) async {},
          deliveryLogsLoader: (_) async => logs,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('history-row-n-log')));
    await tester.pumpAndSettle();
  }

  AppLocalizations zh(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(HistoryPage)));

  Color dotColor(WidgetTester tester, int i) {
    final c = tester.widget<Container>(
      find.byKey(ValueKey('delivery-log-dot-$i')),
    );
    return (c.decoration! as BoxDecoration).color!;
  }

  String rowText(WidgetTester tester, int i) =>
      tester.widget<Text>(find.byKey(ValueKey('delivery-log-text-$i'))).data!;

  List<Map<String, dynamic>> sixRows() => [
    {
      'tag': 'chan:wecom_app',
      'status': 'success',
      'http_code': 200,
      'message': 'OK',
      'timestamp': 6,
    },
    {
      'tag': 'chan:fnthink',
      'status': 'delivered',
      'http_code': 200,
      'message': '对端已取走',
      'timestamp': 5,
    },
    {
      'tag': 'chan:fnthink',
      'status': 'displayed',
      'http_code': 200,
      'message': '对端已显示',
      'timestamp': 4,
    },
    {
      'tag': 'chan:email',
      'status': 'queued',
      'http_code': 202,
      'message': '已受理',
      'timestamp': 3,
    },
    {
      'tag': 'chan:dingtalk',
      'status': 'intercepted',
      'http_code': 0,
      'message': '应用过滤',
      'timestamp': 2,
    },
    {
      'tag': 'chan:generic',
      'status': 'failed',
      'http_code': 502,
      'message': 'bad gateway',
      'timestamp': 1,
    },
  ];

  testWidgets('「送达记录」的点色走唯一作者（不是「非成功一律红」）', (tester) async {
    await pumpAndOpen(tester, sixRows());

    expect(dotColor(tester, 0), AppColors.green, reason: 'success 是绿');
    expect(
      dotColor(tester, 1),
      AppColors.green,
      reason: 'delivered = 对端已取走，画成红点就是一句假失败',
    );
    expect(
      dotColor(tester, 2),
      AppColors.green,
      reason: 'displayed = 对端已显示，同上',
    );
    expect(
      dotColor(tester, 3),
      AppColors.teal,
      reason: 'queued = 已受理（球在对面），不是失败',
    );
    expect(
      dotColor(tester, 4),
      AppColors.orange,
      reason: 'intercepted = 规则决定不发，与「发了没成」分档',
    );
    expect(dotColor(tester, 5), AppColors.red, reason: 'failed 才是红');
  });

  testWidgets('每一行都带状态词（与 chip 同一张词表）', (tester) async {
    await pumpAndOpen(tester, sixRows());
    final l10n = zh(tester);

    expect(rowText(tester, 0), contains(l10n.deliverySuccess));
    expect(rowText(tester, 1), contains(l10n.deliveryPeerDelivered));
    expect(rowText(tester, 2), contains(l10n.deliveryPeerDisplayed));
    expect(rowText(tester, 3), contains(l10n.deliveryQueued));
    expect(rowText(tester, 4), contains(l10n.deliveryNotPushed));
    expect(rowText(tester, 5), contains(l10n.deliveryFailed));
    // 原因原话照样留着（这一行的本职）
    expect(rowText(tester, 5), contains('bad gateway'));
  });

  testWidgets('认不出的状态不画成失败红点（未知就是未知）', (tester) async {
    await pumpAndOpen(tester, [
      {
        'tag': 'chan:generic',
        'status': 'weird_new_status',
        'http_code': 200,
        'message': '',
        'timestamp': 1,
      },
    ]);

    final color = dotColor(tester, 0);
    expect(color, isNot(AppColors.red), reason: '认不出不等于失败');
    expect(color, isNot(AppColors.green), reason: '认不出也不等于成功');
    expect(rowText(tester, 0), contains(zh(tester).deliveryUnknown));
  });

  testWidgets('没拿到 HTTP 响应的那一行不印「HTTP 0」', (tester) async {
    await pumpAndOpen(tester, [
      {
        'tag': 'chan:generic',
        'status': 'failed',
        'http_code': 0,
        'message': '连接超时',
        'timestamp': 2,
      },
      {
        'tag': 'chan:generic',
        'status': 'failed',
        'http_code': 502,
        'message': 'bad gateway',
        'timestamp': 1,
      },
    ]);

    final noResponse = rowText(tester, 0);
    expect(noResponse, contains('连接超时'), reason: '原因原话必须留着');
    expect(
      noResponse,
      isNot(contains('HTTP')),
      reason: '根本没拿到响应 ⇒ 不该印一个状态码（更不该印「HTTP 0」）',
    );
    expect(rowText(tester, 1), contains('HTTP 502'), reason: '真拿到码的照印');
  });
}
