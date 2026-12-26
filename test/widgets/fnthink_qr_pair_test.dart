/// 扫码配对（`docs/todo.md` §2）那一族的 widget 用例。
///
/// 钉四件事：
///  ① 配对弹层的「手动输入 / 扫码配对」是二选一的两枚按钮：切到扫码那格显示扫码按钮、
///     收起步输入框；扫回来的那份请求灌进两格 + 档位，**不自动提交**，并切回手动那格；
///     扫码页返回 null（用户退回来）时一个字都不动、仍留在扫码那格；
///  ② 扫码页判不过 ⇒ 留在页上只说同一句、继续扫；判过 ⇒ 原样 `pop` 回那份请求；
///     扫到的原文不落任何日志（静态守卫那条）；
///  ③ 相机打不开 ⇒ 降级说明在场、不崩；
///  ④ 身份卡只在口令还没「死」的时候画二维码（active / unknown 画，expired / consumed /
///     notPublished 不画）—— 画一枚死码等于让这台替它作担保；没有契约也不画。
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/pages/fnthink_qr_scan_page.dart';
import 'package:notice_transmit/services/fnthink_credential_store.dart';
import 'package:notice_transmit/services/fnthink_identity_service.dart';
import 'package:notice_transmit/theme/app_colors.dart';
import 'package:notice_transmit/widgets/app_page_route.dart';
import 'package:notice_transmit/widgets/app_root.dart';
import 'package:notice_transmit/widgets/fnthink_identity_card.dart';
import 'package:notice_transmit/widgets/fnthink_pair_dialog.dart';

import '../support/scroll_into_view.dart';

/// 真契约（字段名 / 前缀 / 版本 / 档位表全从它读，测试不抄任何一份）。
final FnthinkContract contract = FnthinkContract.readFile();
final String peerAddress = FnthinkAddressCode.generate(contract).value;
final String peerCode = FnthinkPairingCode.generate(contract).value;
final String lowestLevel = contract.pairRequestableLevels.first;
final String highestLevel = contract.pairRequestableLevels.last;

/// 对端那台「本机身份」卡上会拼出来的明文载荷（与身份卡同一份拼装作者）。
String payload({String? to, String? code, String? level, int? version}) {
  return FnthinkPairingRequest(
    addressCode: to ?? peerAddress,
    pairingCode: code ?? peerCode,
    level: level ?? lowestLevel,
    contractVersion: version ?? contract.contractVersion,
  ).qrText(contract);
}

/// 身份卡真正印进二维码的那串：明文载荷套上封套（与身份卡同一个作者）。
String sealedPayload({String? to, String? code, String? level, int? version}) {
  return FnthinkPairingQrEnvelope.seal(
    payload(to: to, code: code, level: level, version: version),
  );
}

/// 取出某个二维码白底板（key）里 PrettyQrDataView 手上的数据串。
String qrDataUnder(WidgetTester tester, String key) {
  final view = tester.widget(
    find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'PrettyQrDataView',
      ),
    ),
  );
  // ignore: avoid_dynamic_calls
  return (view as dynamic).data as String;
}

/// 取出身份卡里画二维码的那个 widget 手上拿的数据串（PrettyQrDataView 是
/// pretty_qr_code 的库内 widget，不导出；这里按运行时类型找它，只读 `data`）。
String qrDataOf(WidgetTester tester) =>
    qrDataUnder(tester, 'fnthink-pairing-qr');

AppLocalizations l10nAt(WidgetTester tester, Finder finder) =>
    AppLocalizations.of(tester.element(finder.first));

void main() {
  group('配对弹层的「手动输入 / 扫码配对」二选一', () {
    testWidgets('切到扫码 → 打开相机扫码 → 扫到一份请求 ⇒ 回到手动格、两格与档位都填上、说清来路，但不自动提交', (
      tester,
    ) async {
      final results = <FnthinkPairInput?>[];
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: Builder(
            builder: (context) => Center(
              child: CupertinoButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  final input = await showFnthinkPairDialog(
                    context: context,
                    contract: contract,
                    onScan: (_, _) async => FnthinkPairingRequest(
                      addressCode: peerAddress,
                      pairingCode: peerCode,
                      level: highestLevel,
                      contractVersion: contract.contractVersion,
                    ),
                  );
                  results.add(input);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      final l10n = l10nAt(tester, find.byKey(const ValueKey('open')));
      // 没扫之前：两枚模式按钮都在、默认停在「手动输入」那格；两格是空的、提交是灰的；
      // 「打开相机扫码」那枚要切到扫码格才出现。
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-manual')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-scan')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkPairModeManual), findsOneWidget);
      expect(find.text(l10n.fnthinkPairModeScan), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scanned')),
        findsNothing,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('fnthink-pair-peer-target')),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(
        tester
            .widget<GestureDetector>(
              find.byKey(const ValueKey('fnthink-pair-peer-submit')),
            )
            .onTap,
        isNull,
      );
      // 切到「扫码配对」：两格收起来，只留扫码说明 + 那颗实心按钮；提交仍不可用。
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-scan')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-code')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan-hint')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkPairPeerScan), findsOneWidget);
      expect(
        tester
            .widget<GestureDetector>(
              find.byKey(const ValueKey('fnthink-pair-peer-submit')),
            )
            .onTap,
        isNull,
        reason: '扫码那格两格是空的：这一发不许发出去',
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-pair-peer-scan')));
      await tester.pumpAndSettle();
      // 扫到了：自动切回「手动输入」那格给人核对；两格填上、来路提示在、档位选的是扫到的那档。
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('fnthink-pair-peer-target')),
            )
            .controller!
            .text,
        peerAddress,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('fnthink-pair-peer-code')),
            )
            .controller!
            .text,
        peerCode,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scanned')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkPairPeerScanned), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(ValueKey('fnthink-pair-peer-level-$highestLevel')),
            )
            .selected,
        isTrue,
        reason: '扫到的档位在契约名单里 ⇒ 就选它，不许擅自压到最低',
      );
      expect(
        results,
        isEmpty,
        reason: '扫码只负责「填」：扫完不自动提交（提交仍要点「发过去」，而且提交 ≠ 配对成功）',
      );
      // 填全了 ⇒ 提交键变成可点；点下去原样交回那一对 + 那一档。
      final submit = find.byKey(const ValueKey('fnthink-pair-peer-submit'));
      await centerInView(tester, submit);
      await tester.pumpAndSettle();
      expect(tester.widget<GestureDetector>(submit).onTap, isNotNull);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(results, hasLength(1));
      expect(results.single!.target, peerAddress);
      expect(results.single!.code, peerCode);
      expect(results.single!.level, highestLevel);
    });

    testWidgets('从扫码页退回来（null）⇒ 仍留在扫码那格、两格原样空着、提交仍不会发出去', (tester) async {
      final results = <FnthinkPairInput?>[];
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: Builder(
            builder: (context) => Center(
              child: CupertinoButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  final input = await showFnthinkPairDialog(
                    context: context,
                    contract: contract,
                    onScan: (_, _) async => null,
                  );
                  results.add(input);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-scan')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fnthink-pair-peer-scan')));
      await tester.pumpAndSettle();
      // 退回来仍停在扫码格：扫码按钮和说明还在，两格没有露出来。
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan-hint')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scanned')),
        findsNothing,
      );
      // 提交键此时是灰的：点了也发不出去（液态玻璃后动作由 `GlassDialogAction` 画成
      // `GestureDetector`，禁用即 `onTap == null`）。
      final submit = find.byKey(const ValueKey('fnthink-pair-peer-submit'));
      expect(tester.widget<GestureDetector>(submit).onTap, isNull);
      expect(results, isEmpty);
      // 切回手动那格：两格原样空着。
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-manual')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('fnthink-pair-peer-target')),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('fnthink-pair-peer-code')),
            )
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('手动输入地址码 + 口令能直接提交；切去扫码再切回来手打的内容不丢', (tester) async {
      final results = <FnthinkPairInput?>[];
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: Builder(
            builder: (context) => Center(
              child: CupertinoButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  final input = await showFnthinkPairDialog(
                    context: context,
                    contract: contract,
                    onScan: (_, _) async => null,
                  );
                  results.add(input);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        peerAddress,
      );
      await tester.enterText(
        find.byKey(const ValueKey('fnthink-pair-peer-code')),
        peerCode,
      );
      await tester.pump();
      final submit = find.byKey(const ValueKey('fnthink-pair-peer-submit'));
      expect(tester.widget<GestureDetector>(submit).onTap, isNotNull);
      // 切去扫码格：提交变灰；再切回手动格：手打的两格原样还在、提交又可点。
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-scan')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<GestureDetector>(submit).onTap, isNull);
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-manual')),
      );
      await tester.pumpAndSettle();
      await centerInView(tester, submit);
      await tester.pumpAndSettle();
      expect(tester.widget<GestureDetector>(submit).onTap, isNotNull);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('fnthink-pair-peer-target')),
            )
            .controller!
            .text,
        peerAddress,
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(results, hasLength(1));
      expect(results.single!.target, peerAddress);
      expect(results.single!.code, peerCode);
      expect(results.single!.level, lowestLevel);
    });

    testWidgets('没有给 onScan 就不画那排模式按钮与扫码按钮（没有出口的按钮是假话）', (tester) async {
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: Builder(
            builder: (context) => Center(
              child: CupertinoButton(
                key: const ValueKey('open'),
                onPressed: () =>
                    showFnthinkPairDialog(context: context, contract: contract),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-manual')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-scan')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan')),
        findsNothing,
      );
      // 手输那格照常在场。
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-target')),
        findsOneWidget,
      );
    });
  });

  group('配对弹层扫码格里的「展示自己二维码 / 挂出一枚新口令」', () {
    /// 打开配对弹层（带扫码入口与新按钮的两个回调），记下读口/写口被调了几次。
    Future<({List<int> loads, List<int> issues})> pumpPairDialog(
      WidgetTester tester, {
      Locale locale = const Locale('zh'),
      Future<String?> Function()? onLoadSelfQr,
      Future<bool> Function()? onIssueNewCode,
    }) async {
      final loads = <int>[];
      final issues = <int>[];
      await tester.pumpWidget(
        AppRoot(
          locale: locale,
          dark: false,
          home: Builder(
            builder: (context) => Center(
              child: CupertinoButton(
                key: const ValueKey('open'),
                onPressed: () => showFnthinkPairDialog(
                  context: context,
                  contract: contract,
                  onScan: (_, _) async => null,
                  onLoadSelfQr: onLoadSelfQr == null
                      ? null
                      : () {
                          loads.add(1);
                          return onLoadSelfQr();
                        },
                  onIssueNewCode: onIssueNewCode == null
                      ? null
                      : (_) {
                          issues.add(1);
                          return onIssueNewCode();
                        },
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('fnthink-pair-peer-mode-scan')),
      );
      await tester.pumpAndSettle();
      return (loads: loads, issues: issues);
    }

    testWidgets('有可用二维码 ⇒ 显示「展示自己二维码」，点开看到同一串封套码，关闭回到弹层且不新建', (tester) async {
      final sealed = sealedPayload();
      final h = await pumpPairDialog(
        tester,
        onLoadSelfQr: () async => sealed,
        onIssueNewCode: () async => true,
      );
      final btn = find.byKey(const ValueKey('fnthink-pair-peer-own-qr'));
      expect(btn, findsOneWidget);
      final l10n = l10nAt(tester, btn);
      expect(
        find.descendant(
          of: btn,
          matching: find.text(l10n.fnthinkPairShowOwnQr),
        ),
        findsOneWidget,
      );
      expect(
        find.text(l10n.fnthinkArmPairing),
        findsNothing,
        reason: '已经有可用码时不该再诱导挂新口令（那会把手里还能用的口令换掉）',
      );
      // 进弹层读一次 + 切到扫码格重读一次。
      expect(h.loads, hasLength(2));
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(find.text(l10n.fnthinkPairOwnQrTitle), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-own-qr-plate')),
        findsOneWidget,
      );
      expect(qrDataUnder(tester, 'fnthink-own-qr-plate'), sealed);
      expect(find.text(l10n.fnthinkPairingQrHint), findsOneWidget);
      expect(h.issues, isEmpty, reason: '只是展示已有码，不许顺手挂一枚新的');
      await tester.tap(find.byKey(const ValueKey('fnthink-own-qr-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fnthink-own-qr-plate')), findsNothing);
      expect(btn, findsOneWidget, reason: '关掉展示层仍在扫码格，按钮原样还在');
    });

    testWidgets('没有可用二维码 ⇒ 按钮变成「挂出一枚新口令」，挂成后重读并变成「展示自己二维码」', (tester) async {
      String? current;
      final h = await pumpPairDialog(
        tester,
        onLoadSelfQr: () async => current,
        onIssueNewCode: () async {
          current = sealedPayload();
          return true;
        },
      );
      final btn = find.byKey(const ValueKey('fnthink-pair-peer-own-qr'));
      final l10n = l10nAt(tester, btn);
      expect(
        find.descendant(of: btn, matching: find.text(l10n.fnthinkArmPairing)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: btn,
          matching: find.text(l10n.fnthinkPairShowOwnQr),
        ),
        findsNothing,
      );
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(h.issues, hasLength(1));
      expect(h.loads, hasLength(3), reason: '首次 + 切扫码格 + 新建成功后重读各一次');
      expect(
        find.descendant(
          of: btn,
          matching: find.text(l10n.fnthinkPairShowOwnQr),
        ),
        findsOneWidget,
      );
      expect(current, isNotNull);
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(qrDataUnder(tester, 'fnthink-own-qr-plate'), current);
    });

    testWidgets('新建没上到服务器（false）⇒ 按钮留在「挂出一枚新口令」，不假装已经有码', (tester) async {
      final h = await pumpPairDialog(
        tester,
        onLoadSelfQr: () async => null,
        onIssueNewCode: () async => false,
      );
      final btn = find.byKey(const ValueKey('fnthink-pair-peer-own-qr'));
      final l10n = l10nAt(tester, btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(h.issues, hasLength(1));
      expect(
        find.descendant(of: btn, matching: find.text(l10n.fnthinkArmPairing)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fnthink-own-qr-plate')), findsNothing);
    });

    testWidgets('没有给新按钮的回调 ⇒ 扫码格里不画它（没有出口的按钮是假话）', (tester) async {
      await pumpPairDialog(tester);
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-scan')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('fnthink-pair-peer-own-qr')),
        findsNothing,
      );
    });

    testWidgets('扫码格两枚全宽按钮同规格：同高 44dp、同圆角/字号/字重/图标间距，只分主次配色', (tester) async {
      await pumpPairDialog(
        tester,
        onLoadSelfQr: () async => sealedPayload(),
        onIssueNewCode: () async => true,
      );
      final scan = find.byKey(const ValueKey('fnthink-pair-peer-scan'));
      final own = find.byKey(const ValueKey('fnthink-pair-peer-own-qr'));
      expect(scan, findsOneWidget);
      expect(own, findsOneWidget);

      final scanSize = tester.getSize(scan);
      final ownSize = tester.getSize(own);
      expect(scanSize.height, 44);
      expect(ownSize.height, scanSize.height);
      expect(ownSize.width, scanSize.width);

      Finder boxOf(Finder button) => find
          .descendant(
            of: button,
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          )
          .first;

      for (final (button, primary) in [(scan, true), (own, false)]) {
        final decoration =
            tester.widget<Container>(boxOf(button)).decoration!
                as BoxDecoration;
        expect(decoration.borderRadius, BorderRadius.circular(10));
        if (primary) {
          expect(decoration.color, AppColors.blue);
          expect(decoration.border, isNull);
        } else {
          expect(decoration.color, isNull);
          expect(decoration.border, isA<Border>());
        }

        final icon = tester.widget<Icon>(
          find.descendant(of: button, matching: find.byType(Icon)),
        );
        expect(icon.size, 18);
        final text = tester.widget<Text>(
          find.descendant(of: button, matching: find.byType(Text)),
        );
        expect(text.style!.fontSize, 15);
        expect(text.style!.fontWeight, FontWeight.w600);
        expect(text.style!.color, icon.color);
        expect(text.maxLines, isNull);
        expect(text.softWrap, isNot(false));
        expect(text.overflow, isNot(TextOverflow.ellipsis));

        final row = tester.widget<Row>(
          find.descendant(of: button, matching: find.byType(Row)).first,
        );
        expect(row.children[1], isA<SizedBox>());
        expect((row.children[1] as SizedBox).width, 8);

        final blue = AppColors.systemBlue(tester.element(button));
        expect(text.style!.color, primary ? AppColors.onAccent : blue);
      }
    });

    for (final locale in const [Locale('zh'), Locale('en')]) {
      testWidgets('扫码格两枚按钮在 ${locale.languageCode} 下文案完整不截断（窄屏也不丢字）', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pumpPairDialog(
          tester,
          locale: locale,
          onLoadSelfQr: () async => sealedPayload(),
          onIssueNewCode: () async => true,
        );
        final scan = find.byKey(const ValueKey('fnthink-pair-peer-scan'));
        final own = find.byKey(const ValueKey('fnthink-pair-peer-own-qr'));
        final l10n = l10nAt(tester, scan);
        for (final (button, label) in [
          (scan, l10n.fnthinkPairPeerScan),
          (own, l10n.fnthinkPairShowOwnQr),
        ]) {
          final text = find.descendant(of: button, matching: find.text(label));
          expect(text, findsOneWidget);
          final w = tester.widget<Text>(text);
          expect(w.maxLines, isNull);
          expect(w.overflow, isNot(TextOverflow.ellipsis));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('扫码页', () {
    /// 把扫码页推起来，并留一个能把原文喂进去的回调 + 记录 pop 回来的那份请求。
    Future<({ValueChanged<String> feed, List<FnthinkPairingRequest?> popped})>
    openScanner(WidgetTester tester) async {
      final popped = <FnthinkPairingRequest?>[];
      late ValueChanged<String> feed;
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: Builder(
            builder: (context) => Center(
              child: CupertinoButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  final request = await Navigator.of(context)
                      .push<FnthinkPairingRequest>(
                        AppPageRoute<FnthinkPairingRequest>(
                          builder: (_) => FnthinkQrScanPage(
                            contract: contract,
                            scannerBuilder: (context, onRaw) {
                              feed = onRaw;
                              return const SizedBox.expand(
                                key: ValueKey('fake-viewfinder'),
                              );
                            },
                          ),
                        ),
                      );
                  popped.add(request);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      return (feed: feed, popped: popped);
    }

    testWidgets('判过 ⇒ 原样 pop 回那份请求（两项 + 档位）；扫的是加密封套后的码', (tester) async {
      final h = await openScanner(tester);
      expect(find.byType(FnthinkQrScanPage), findsOneWidget);
      expect(find.byKey(const ValueKey('fnthink-scan-hint')), findsOneWidget);
      h.feed(sealedPayload(level: highestLevel));
      await tester.pumpAndSettle();
      expect(find.byType(FnthinkQrScanPage), findsNothing);
      expect(h.popped, hasLength(1));
      final request = h.popped.single!;
      expect(request.addressCode, peerAddress);
      expect(request.pairingCode, peerCode);
      expect(request.level, highestLevel);
      expect(request.contractVersion, contract.contractVersion);
    });

    testWidgets('旧版明文码（升级前印的）仍能扫过（两台设备版本不一致也不卡死）', (tester) async {
      final h = await openScanner(tester);
      h.feed(payload(level: highestLevel));
      await tester.pumpAndSettle();
      expect(find.byType(FnthinkQrScanPage), findsNothing);
      expect(h.popped, hasLength(1));
      expect(h.popped.single!.addressCode, peerAddress);
      expect(h.popped.single!.pairingCode, peerCode);
    });

    testWidgets('判不过 ⇒ 留在这一页只说通用那句，换一张对的再扫就过', (tester) async {
      final h = await openScanner(tester);
      final l10n = l10nAt(tester, find.byType(FnthinkQrScanPage));
      h.feed('https://example.com/not-a-pairing-code');
      await tester.pump();
      expect(find.byType(FnthinkQrScanPage), findsOneWidget);
      expect(h.popped, isEmpty);
      expect(
        find.byKey(const ValueKey('fnthink-scan-rejected')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkScanRejected), findsOneWidget);
      expect(find.byKey(const ValueKey('fnthink-scan-hint')), findsNothing);
      // 版本对不上、多带未知字段、口令形状不对 都塌成同一句（原因不进界面）。
      final sealed = sealedPayload();
      final mid = sealed.length ~/ 2;
      final tampered =
          '${sealed.substring(0, mid)}${sealed[mid] == 'A' ? 'B' : 'A'}'
          '${sealed.substring(mid + 1)}';
      for (final bad in [
        payload(version: contract.contractVersion + 1),
        sealedPayload(version: contract.contractVersion + 1),
        '${payload()}&extra=1',
        payload(code: 'not-a-code'),
        tampered,
        'fnp1:not-a-real-envelope',
      ]) {
        h.feed(bad);
        await tester.pump();
        expect(find.text(l10n.fnthinkScanRejected), findsOneWidget);
        expect(h.popped, isEmpty);
      }
      // 下一张对的照样能过（判不过不把页面卡死）。
      h.feed(sealedPayload());
      await tester.pumpAndSettle();
      expect(h.popped, hasLength(1));
      expect(h.popped.single!.addressCode, peerAddress);
    });

    testWidgets('相机打不开（模拟器无摄像头 / 没授权）⇒ 降级那一句在场，不崩', (tester) async {
      await tester.pumpWidget(
        const AppRoot(
          locale: Locale('zh'),
          dark: false,
          home: Scaffold(body: FnthinkQrScanUnavailable()),
        ),
      );
      final l10n = l10nAt(tester, find.byType(FnthinkQrScanUnavailable));
      expect(
        find.byKey(const ValueKey('fnthink-scan-unavailable')),
        findsOneWidget,
      );
      expect(find.text(l10n.fnthinkScanUnavailable), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('真取景口拿到的相机列表为空（模拟器没配摄像头）⇒ 自己落到降级屏', (tester) async {
      const cameraChannel = MethodChannel('plugins.flutter.io/camera');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        cameraChannel,
        (call) async => call.method == 'availableCameras' ? <dynamic>[] : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          cameraChannel,
          null,
        ),
      );
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: FnthinkQrScanPage(contract: contract),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FnthinkQrScanPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-scan-unavailable')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('身份卡上的配对二维码', () {
    late FnthinkArmedPairingCode armed;
    setUp(() {
      armed = FnthinkArmedPairingCode(
        code: FnthinkPairingCode.parse(contract, peerCode)!,
        armedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
        ttlSeconds: 300,
      );
    });

    /// 把身份卡单独泵起来（放进可滚列：一张卡比 600 高的测试视口长）。
    Future<void> pumpCard(
      WidgetTester tester, {
      required FnthinkIdentitySnapshot snapshot,
      required Future<FnthinkArmedPairingCode?> Function() onArm,
      required Future<({bool ok, String? reason})> Function(String code)
      onPublish,
      FnthinkContract? contractOverride,
      bool withContract = true,
    }) async {
      await tester.pumpWidget(
        AppRoot(
          locale: const Locale('zh'),
          dark: false,
          home: Scaffold(
            body: SingleChildScrollView(
              child: FnthinkIdentityCard(
                load: () async => snapshot,
                onArm: onArm,
                onPublish: onPublish,
                contract: withContract ? (contractOverride ?? contract) : null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    FnthinkIdentitySnapshot snapshot({
      FnthinkArmedPairingCode? pairing,
      bool consumed = false,
      bool withAddress = true,
    }) => (
      addressCode: withAddress ? peerAddress : null,
      pairing: pairing,
      pairingConsumed: consumed,
      identity: const FnthinkDeviceIdentity(
        publicKey: 'pk_test_0000',
        plan: 'androidKeyStoreEd25519',
        keystoreBacked: true,
      ),
      credentialError: null,
    );

    testWidgets('口令有效（已挂出、服务器收下）⇒ 画码 + 那句提示', (tester) async {
      await pumpCard(
        tester,
        snapshot: snapshot(pairing: armed),
        onArm: () async => armed,
        onPublish: (_) async => (ok: true, reason: null),
      );
      // 刚进页面：没问过服务器 ⇒ 读数不完整（unknown），也画码（码可能还有效）。
      expect(find.byKey(const ValueKey('fnthink-pairing-qr')), findsOneWidget);
      // 画进码里的是加密封套：普通扫码器看不到协议名 / 地址码 / 一次性口令明文；
      // 本 App 解出来仍是同一条明文载荷（契约字段序、版本、最低档）。
      final sealed = qrDataOf(tester);
      expect(sealed, startsWith(FnthinkPairingQrEnvelope.prefix));
      for (final leak in ['fnthink-push', peerAddress, peerCode]) {
        expect(
          sealed,
          isNot(contains(leak)),
          reason: '二维码明文里出现 `$leak` = 封套没盖住',
        );
      }
      expect(FnthinkPairingQrEnvelope.open(sealed), payload());
      // 点一次「挂出」：服务器确认 ⇒ active，码仍在、提示语跟着。
      await tester.ensureVisible(
        find.byKey(const ValueKey('fnthink-arm-pairing')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      final l10n = l10nAt(tester, find.byType(FnthinkIdentityCard));
      expect(
        find.byKey(const ValueKey('fnthink-pairing-acked')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fnthink-pairing-qr')), findsOneWidget);
      expect(find.text(l10n.fnthinkPairingQrHint), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('看起来过期 ⇒ 不画码（不让对端去扫一枚死码），原有的过期那句仍在', (tester) async {
      final stale = FnthinkArmedPairingCode(
        code: armed.code,
        armedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch - 400 * 1000,
        ttlSeconds: 300,
      );
      await pumpCard(
        tester,
        snapshot: snapshot(pairing: stale),
        onArm: () async => stale,
        onPublish: (_) async => (ok: true, reason: null),
      );
      final l10n = l10nAt(tester, find.byType(FnthinkIdentityCard));
      expect(find.byKey(const ValueKey('fnthink-pairing-qr')), findsNothing);
      expect(find.text(l10n.fnthinkPairingLifecycleExpired), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fnthink-pairing-regenerate')),
        findsOneWidget,
      );
    });

    testWidgets('没用过但服务器没收到（notPublished）⇒ 不画码', (tester) async {
      await pumpCard(
        tester,
        snapshot: snapshot(pairing: armed),
        onArm: () async => armed,
        onPublish: (_) async => (ok: false, reason: 'pair-arm-http:500'),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('fnthink-arm-pairing')),
      );
      await tester.tap(find.byKey(const ValueKey('fnthink-arm-pairing')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fnthink-pairing-local-only')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fnthink-pairing-qr')), findsNothing);
    });

    testWidgets('已经用过（consumed）⇒ 不画码', (tester) async {
      await pumpCard(
        tester,
        snapshot: snapshot(pairing: armed, consumed: true),
        onArm: () async => armed,
        onPublish: (_) async => (ok: true, reason: null),
      );
      expect(find.byKey(const ValueKey('fnthink-pairing-qr')), findsNothing);
    });

    testWidgets('没有契约 ⇒ 不画码（载荷的字段名/前缀/版本只从契约读，不自己编一份）', (tester) async {
      await pumpCard(
        tester,
        snapshot: snapshot(pairing: armed),
        onArm: () async => armed,
        onPublish: (_) async => (ok: true, reason: null),
        withContract: false,
      );
      expect(find.byKey(const ValueKey('fnthink-pairing-qr')), findsNothing);
    });
  });
}
