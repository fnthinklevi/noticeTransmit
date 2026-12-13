import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 本机登记的一行：一个**名称** ＋ 打开它的**目标**（T124 片B 的 `app:launch`）。
///
/// ⚠ 名称是**用户自己起的**（对面按名字对这条登记）—— 本机的清单不出门，
/// 出门的只有"请你打开 <这个名字>"。
@immutable
class FnthinkShortcut {
  const FnthinkShortcut({
    required this.name,
    required this.target,
    this.nameProblem,
    this.targetProblem,
  });

  final String name;
  final String target;

  /// 名称不合规的原因码（[validateFnthinkShortcutName] 的返回值）；null = 合规。
  final String? nameProblem;

  /// 目标不合规的原因码（[validateFnthinkShortcutTarget] 的返回值）；null = 合规。
  final String? targetProblem;

  /// 这一行读得出来但**系统打不开**（B24①）。
  ///
  /// 坏行是 R26 之前存进去的存量 —— 那时这一层的判据比原生 `AppLaunch.parseTarget` 宽，
  /// 于是「内部空格 / 全角空格 / C1 控制字符 / 超长」都存得下，而原生一律拒。
  /// 它们被静默跳过时，用户看见的只是「少了一条」，而他登记过的东西凭空消失了。
  bool get isBroken => nameProblem != null || targetProblem != null;

  @override
  bool operator ==(Object other) =>
      other is FnthinkShortcut &&
      other.name == name &&
      other.target == target &&
      other.nameProblem == nameProblem &&
      other.targetProblem == targetProblem;

  @override
  int get hashCode => Object.hash(name, target, nameProblem, targetProblem);

  @override
  String toString() => isBroken
      ? 'FnthinkShortcut($name ⇒ $target, 坏行: ${nameProblem ?? targetProblem})'
      : 'FnthinkShortcut($name ⇒ $target)';
}

/// 存哪儿：prefs 里一段 JSON（与 `loadWebhookUrls` 同一个做法）。
///
/// 为什么不入库：这张表只有两个读者（执行器那一格与它自己的页），没有第二条查询路；
/// 为它动 DB 版本（迁移 + 备份 + 恢复三条链）是拿大炮打蚊子。
const String kFnthinkShortcutsKey = 'fnthink.shortcuts';

/// 名称上限（与契约 `reports.app:launch.maxChars` 同值：对面能带过来的名字最长这么长）。
const int kFnthinkShortcutNameCap = 32;

/// 目标上限（**与原生 `AppLaunch.MAX_TARGET_CHARS` 同值**）。
///
/// 原生那一侧才是「能不能打开」的裁决者（`AppLaunch.parseTarget` → `launch`）：
/// Dart 这里放行的串必须原生也认，否则就是「页面存得下、永远打不开」，
/// 而远程那一发只会收到 `app-launch-refused`，用户看不出为什么。
const int kFnthinkShortcutTargetCap = 512;

/// 原生 `AppLaunch.parseTarget` 逐字拒掉的那两类字符。
///
/// ⚠ 这**不是** Dart 的空白/控制字符判定，而是 Kotlin 那两把尺子：
///   * `Char.isISOControl()` = `Character.isISOControl` ⇒ U+0000–U+001F 与 U+007F–U+009F；
///   * `Char.isWhitespace()` = `Character.isWhitespace` ⇒ U+0009–U+000D、U+001C–U+001F、
///     U+0020、U+1680、U+2000–U+200A、U+2028、U+2029、U+205F、U+3000。
/// R26 之前这里只拒 `rune < 0x20 || rune == 0x7F`，于是**内部空格、全角空格、C1 控制字符**
/// 都能存进表里，而原生一律回 false。
bool _isNativeRejectedRune(int rune) {
  if (rune <= 0x1F || (rune >= 0x7F && rune <= 0x9F)) {
    return true; // isISOControl
  }
  switch (rune) {
    case 0x20: // 空格
    case 0x1680: // OGHAM SPACE MARK
    case 0x2028: // LINE SEPARATOR
    case 0x2029: // PARAGRAPH SEPARATOR
    case 0x205F: // MEDIUM MATHEMATICAL SPACE
    case 0x3000: // 全角空格
      return true;
    default:
      return rune >= 0x2000 && rune <= 0x200A; // EN QUAD … HAIR SPACE
  }
}

/// 目标校验（纯函数）：只有两种合法形态 —— `<包名>/<类名>` 或一条**带 scheme 的 URI**。
///
/// 这两种正是维护者裁定的两条合法路（那枚 App 自己公开的 deeplink，或本机登记的组件名）；
/// 别的一律拒 —— 放行一个"看着像"的串，点下去才知道系统不认，而那时指令已经执行过了。
///
/// ⚠ 判据必须与原生 `AppLaunch.parseTarget` 逐条对齐（长度 / 字符 / 两种形态的切分），
/// 见 [kFnthinkShortcutTargetCap] 与 [_isNativeRejectedRune]。
String? validateFnthinkShortcutTarget(String target) {
  final t = target.trim();
  if (t.isEmpty) return 'empty';
  if (t.length > kFnthinkShortcutTargetCap) return 'too-long';
  for (final rune in t.runes) {
    if (_isNativeRejectedRune(rune)) return 'control-char';
  }
  final slash = t.indexOf('/');
  final colon = t.indexOf(':');
  // 组件形态：`pkg/cls`（斜杠在冒号之前；斜杠不能在头）
  if (slash > 0 && (colon < 0 || slash < colon)) {
    final pkg = t.substring(0, slash);
    final cls = t.substring(slash + 1);
    if (pkg.contains('.') && cls.isNotEmpty) return null;
    return 'bad-component';
  }
  // URI 形态：scheme 必须合法（字母开头，其后字母/数字/+/-/.）
  if (colon > 0) {
    final scheme = t.substring(0, colon);
    if (RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*$').hasMatch(scheme)) return null;
    return 'bad-scheme';
  }
  return 'not-a-target';
}

/// 名称校验（纯函数）：非空、去空白后 ≤ [kFnthinkShortcutNameCap]、无控制字符。
String? validateFnthinkShortcutName(String name) {
  final n = name.trim();
  if (n.isEmpty) return 'empty';
  if (n.length > kFnthinkShortcutNameCap) return 'too-long';
  for (final rune in n.runes) {
    if (rune < 0x20 || rune == 0x7F) return 'control-char';
  }
  return null;
}

/// 读那一张表。**读不出来回空表**（不是抛）：这张表坏了不该让页面或执行链崩。
///
/// ⚠ **结构坏**（不是对象 / 缺 `name` 或 `target`）只能跳过并留下痕迹（debugPrint）——
/// 连这两个字段都拿不到，造不出这一行。
/// ⚠ **内容坏**（两个字段都在、只是不合规）**保留并标出原因**（B24①）：它们是 R26 之前
/// 的存量，静默跳过等于用户登记过的东西凭空消失，而他看见的只是「少了一条」。
Future<List<FnthinkShortcut>> loadFnthinkShortcuts() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kFnthinkShortcutsKey);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final out = <FnthinkShortcut>[];
    var dropped = 0;
    for (final row in decoded) {
      if (row is! Map) {
        dropped++;
        continue;
      }
      final name = row['name'];
      final target = row['target'];
      if (name is! String || target is! String) {
        dropped++;
        continue;
      }
      // 两个校验函数内部都先 trim，与这里存进去的 trim 后值同一口径。
      out.add(
        FnthinkShortcut(
          name: name.trim(),
          target: target.trim(),
          nameProblem: validateFnthinkShortcutName(name),
          targetProblem: validateFnthinkShortcutTarget(target),
        ),
      );
    }
    if (dropped > 0) {
      debugPrint('[fnthink] 快捷入口表里有 $dropped 行结构损坏（已跳过，未静默删）');
    }
    return out;
  } catch (e) {
    debugPrint('[fnthink] 快捷入口表读取失败（按空表处理）: $e');
    return const [];
  }
}

/// 写回。**写前逐行校验**：不合法的行在这里就拒（调用方拿 String 说得出是哪一处不对）。
///
/// ⚠ 带 [FnthinkShortcut.nameProblem] / [FnthinkShortcut.targetProblem] 的行**放行** ——
/// 那是读表时就已经标出来的**存量坏行**，原样写回是「保留」，不是引入新的坏行。
/// 若连它们一起拒，用户删一条合法行时会把没动过的坏行一起弄丢（B24① 与 B24② 的交叉点）。
Future<void> saveFnthinkShortcuts(List<FnthinkShortcut> rows) async {
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    if (row.isBroken) continue;
    final nameProblem = validateFnthinkShortcutName(row.name);
    if (nameProblem != null) {
      throw ArgumentError('第 ${i + 1} 行的名称不合规（$nameProblem）：${row.name}');
    }
    final targetProblem = validateFnthinkShortcutTarget(row.target);
    if (targetProblem != null) {
      throw ArgumentError('第 ${i + 1} 行的目标不合规（$targetProblem）：${row.target}');
    }
  }
  final prefs = await SharedPreferences.getInstance();
  final encoded = jsonEncode([
    for (final row in rows) {'name': row.name, 'target': row.target},
  ]);
  await prefs.setString(kFnthinkShortcutsKey, encoded);
}

/// 一条登记要找的名称在不在表里（执行器那一格用的读口；**精确匹配，不猜**）。
///
/// ⚠ 坏行（[FnthinkShortcut.isBroken]）**也会命中**：远程点名它时，本机把 `target` 交给
/// 原生 `AppLaunch.launch` ⇒ `parseTarget` 拒 ⇒ 回 `app-launch-refused`。这比「名字找不到」
/// 更接近真相 —— 用户登记过它，只是打不开（B24①）。
FnthinkShortcut? findFnthinkShortcut(List<FnthinkShortcut> rows, String name) {
  final wanted = name.trim();
  for (final row in rows) {
    if (row.name == wanted) return row;
  }
  return null;
}
