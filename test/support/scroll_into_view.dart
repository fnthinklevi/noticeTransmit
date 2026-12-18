import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 把目标滚进视口**并尽量居中**（替代 `tester.ensureVisible`）。
///
/// 为什么不直接 `tester.ensureVisible`：它按 `alignment: 0.0` 把目标顶到视口
/// 最上沿（y≈0），而子页从 R342 起是 `GlassAppBar` + `extendBodyBehindAppBar: true`，
/// 顶栏（透明但仍命中测试）盖在 y=0 起 `kToolbarHeight + 状态栏` 那一条上
/// ⇒ `ensureVisible` 之后的 tap 会打在顶栏上（hitTest 警告 + 点了个空）。
/// 居中之后目标落在顶栏之下，与真人手指点的位置一致。
Future<void> centerInView(WidgetTester tester, Finder target) =>
    Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
