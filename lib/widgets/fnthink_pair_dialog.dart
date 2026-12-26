import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fnthink_push/fnthink_push.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import 'fnthink_own_qr_dialog.dart';
import 'ios_form_dialog.dart';

/// 「配对另一台设备」那一格的输入弹层与提交结论（#176 片3，T28-B 的 B 侧）。
///
/// 为什么是弹层而不是页面里三格常驻输入框：这一发要输入的**口令是一次性的**。摆在那儿
/// 就总要有人决定"它什么时候清掉"，而最容易写的两种实现（存进 state 方便回填、存进 prefs
/// 方便重来）都把"这一把只出现一次"变成了"这把长期可见"。弹层关掉就是它消失的时候。
///
/// controller 归弹层自己（与 `_HostDialog`、`showFnthinkSendDialog` 同一条理由）：调用方在
/// `await showDialog` 返回的那一刻 dispose 会打在还在跑退场动画的 TextField 上，而那种崩
/// 只在"真点过一次"时现形。
///
/// 三条红线，各对应一次会在用户那侧静默发生的失真：
///  ① **提交 ≠ 配上**：服务端 `pairing.autoApprove=false`，这一发只让对面那台多出一条待确认。
///     结论那句由 [fnthinkPairSubmitText] 唯一作者写成"已提交，等对方确认"，不许出现"配对成功"；
///  ② **档位只列契约够得着的那几档**（[FnthinkContract.pairRequestableLevels]）。弹层里不写
///     任何一个 `L1`/`L2`/`L3` 字面量：请求超档在服务端是整条拒（`level-too-high`）而不是压到封顶，
///     把 L3 摆出来等于让用户点一句必被拒的话，而拒信与"口令错"同形；
///  ③ **这一发不许留下口令的副本**：不落 prefs、不进表、不进日志，也不拼进任何异常文本。
typedef FnthinkPairInput = ({String target, String code, String level});

/// 「扫码配对」那一枚要打开的扫码页由宿主（配对页）交进来：弹层自己不认识扫码页
/// （widgets 层不反向依赖 pages 层）。返回 `null` = 用户从扫码页退回来了，两格一个字都不动。
typedef FnthinkPairScanOpener = Future<FnthinkPairingRequest?> Function(
  BuildContext context,
  FnthinkContract contract,
);

/// 读一次「本机现在能不能亮出配对二维码」：可用时返回封套后的二维码文本，不可用返回 null。
/// 由宿主（配对页）注入：弹层自己不认识凭证库/坐标器（widgets 不反向依赖 services 的装配）。
typedef FnthinkPairSelfQrLoader = Future<String?> Function();

/// 扫码格里「没有可用二维码 ⇒ 新建」那一枚的出口：动作必须与设备配对页身份卡上的
/// 「挂出一枚新口令」完全一致（宿主那边走同一个 `fnthinkIssuePairingCode`）。
/// 返回 true = 已经挂出并发布成功，弹层随后重读 [FnthinkPairSelfQrLoader] 换成「展示自己二维码」。
typedef FnthinkPairNewCodeIssuer = Future<bool> Function(BuildContext context);

/// 配对方式二选一：手动输入（地址码 + 一次性口令）／扫码配对。
/// 顶部的两枚按钮切换；扫到之后自动回到「手动输入」那格给人核对再点「发过去」。
enum _PairMode { manual, scan }

/// 打开输入弹层。返回 null = 用户取消 ⇒ 调用方一个字节都不该发出去。
///
/// [prefill] 是刚被点开的那条配对链接里读出来的那份请求（#176 片4）。它**只进这一层的内存**：
/// 地址码是公开标识，口令是 singleUse 的秘密 —— 预填它的唯一理由是"用户不必手抄 20 位"，
/// 而不是"让它留在界面上等人回来找"。传了 prefill 也不自动发：那一发仍要人点一次。
///
/// [onScan] 是「扫码配对」那一路的出口（`docs/todo.md` §2 扫码配对）：扫到的那份请求走的也是
/// 同一条路 —— 只填两格 + 档位，不自动提交（提交仍是用户点「发过去」那一下，且服务端
/// `autoApprove=false`，提交 ≠ 配对成功）。不传就**不画**那排「手动输入 / 扫码配对」按钮
/// （没有出口的按钮是假话）。
Future<FnthinkPairInput?> showFnthinkPairDialog({
  required BuildContext context,
  required FnthinkContract contract,
  FnthinkPairingRequest? prefill,
  FnthinkPairScanOpener? onScan,
  FnthinkPairSelfQrLoader? onLoadSelfQr,
  FnthinkPairNewCodeIssuer? onIssueNewCode,
}) {
  return showDialog<FnthinkPairInput>(
    context: context,
    builder: (context) => _FnthinkPairDialog(
      contract: contract,
      prefill: prefill,
      onScan: onScan,
      onLoadSelfQr: onLoadSelfQr,
      onIssueNewCode: onIssueNewCode,
    ),
  );
}

class _FnthinkPairDialog extends StatefulWidget {
  const _FnthinkPairDialog({
    required this.contract,
    this.prefill,
    this.onScan,
    this.onLoadSelfQr,
    this.onIssueNewCode,
  });

  final FnthinkContract contract;
  final FnthinkPairingRequest? prefill;
  final FnthinkPairScanOpener? onScan;

  /// 见 [FnthinkPairSelfQrLoader]。两个回调都给了才画扫码格里那枚「展示自己二维码 /
  /// 新建口令」按钮（没有出口的按钮是假话，与 `onScan` 同一条规矩）。
  final FnthinkPairSelfQrLoader? onLoadSelfQr;
  final FnthinkPairNewCodeIssuer? onIssueNewCode;

  @override
  State<_FnthinkPairDialog> createState() => _FnthinkPairDialogState();
}

class _FnthinkPairDialogState extends State<_FnthinkPairDialog> {
  late final TextEditingController _target = TextEditingController(
    text: widget.prefill?.addressCode ?? '',
  );
  late final TextEditingController _code = TextEditingController(
    text: widget.prefill?.pairingCode ?? '',
  );

  /// 选中那一档。没带链接/没扫到码时取契约名单里的**最低**一档（`capabilities.levels`
  /// 按权限升序，第一项就是 `grantDefaults` 那一档）：要对方给更高的授权得由用户自己
  /// 往上点，而不是界面替他挑一个"通常够用"的。
  late String _level = _resolveLevel(widget.prefill?.level);

  /// 两格是刚扫码填上的（不是打的、也不是链接带来的）：要说清来路，免得用户以为是自己填的。
  bool _scanned = false;

  /// 当前停在「手动输入」还是「扫码配对」（只有宿主给了 [onScan] 才画那排切换按钮）。
  _PairMode _mode = _PairMode.manual;

  /// 自己那张码：`null` = 现在没有可用二维码（按钮改画「新建」）；非 null = 封套后的码。
  String? _selfQr;

  /// 首次读 / 切到扫码格时正在重读本机二维码状态：读完前先不画那枚按钮，免得把
  /// 「还不知道」画成「没有可用码」诱导用户误点新建（把手里还能用的口令换掉）。
  bool _selfQrLoading = false;

  /// 「新建」正在执行（挂码 + 发布 + 结论弹层）期间的防重入。
  bool _selfQrBusy = false;

  @override
  void initState() {
    super.initState();
    if (widget.onLoadSelfQr != null && widget.onIssueNewCode != null) {
      _selfQrLoading = true;
      unawaited(_reloadSelfQr());
    }
  }

  /// 重读本机有没有可用二维码。读失败按「没有」处理（宁可让人点新建，也不亮一枚假码）。
  Future<void> _reloadSelfQr() async {
    final load = widget.onLoadSelfQr;
    if (load == null) return;
    String? text;
    try {
      text = await load();
    } catch (_) {
      text = null;
    }
    if (!mounted) return;
    setState(() {
      _selfQr = text;
      _selfQrLoading = false;
    });
  }

  /// 扫码格里的「新建口令」：与身份卡「挂出一枚新口令」走宿主同一个流程；
  /// 成功后重读本机码，按钮随之变成「展示自己二维码」。
  Future<void> _issueNewCode() async {
    final issue = widget.onIssueNewCode;
    if (issue == null || _selfQrBusy) return;
    setState(() => _selfQrBusy = true);
    bool ok = false;
    try {
      ok = await issue(context);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (!ok) {
      setState(() => _selfQrBusy = false);
      return;
    }
    String? text;
    try {
      text = await widget.onLoadSelfQr?.call();
    } catch (_) {
      text = null;
    }
    if (!mounted) return;
    setState(() {
      _selfQr = text;
      _selfQrLoading = false;
      _selfQrBusy = false;
    });
  }

  /// 链接里 / 二维码里带来的那一档 → 本机够得着的一档。
  String _resolveLevel(String? wanted) {
    final levels = widget.contract.pairRequestableLevels;
    if (wanted == null) return levels.first;
    if (levels.contains(wanted)) return wanted;
    // 带来的那一档本机够不着（今日只有 L3 这一种，而 parse 已确认它在词表里）：
    // 取够得着的**最高**那一档。压到最低会把"对方让你请求 L2"显示成"这台只肯收 L1"，
    // 那是两个不同的意图，而用户看得见的只有这一排 chip。
    return levels.last;
  }

  /// 打开扫码页；带回来一份请求就照「链接带来」那一路填：两格 + 档位，**不自动提交**。
  Future<void> _scan() async {
    final open = widget.onScan;
    if (open == null) return;
    final scanned = await open(context, widget.contract);
    if (!mounted || scanned == null) return;
    _target.text = scanned.addressCode;
    _code.text = scanned.pairingCode;
    setState(() {
      _level = _resolveLevel(scanned.level);
      _scanned = true;
      // 扫到了就回到「手动输入」那一格：两格已填满 + 来路提示 + 档位，接着点「发过去」。
      _mode = _PairMode.manual;
    });
  }

  @override
  void dispose() {
    _target.dispose();
    _code.dispose();
    super.dispose();
  }

  /// 扫码那一格在显示时，两格输入框是收起来的（二选一）；提交也只在「手动输入」那格可用。
  bool get _showScanPane => widget.onScan != null && _mode == _PairMode.scan;

  bool get _ready =>
      _mode == _PairMode.manual &&
      _target.text.trim().isNotEmpty &&
      _code.text.trim().isNotEmpty;

  /// 顶部「手动输入 / 扫码配对」两枚等宽按钮。
  Widget _modeSwitchRow(AppLocalizations l10n) {
    return Row(
      children: [
        Expanded(
          child: _PairModeButton(
            keyName: 'fnthink-pair-peer-mode-manual',
            icon: Icons.keyboard,
            label: l10n.fnthinkPairModeManual,
            selected: _mode == _PairMode.manual,
            onTap: () => setState(() => _mode = _PairMode.manual),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _PairModeButton(
            keyName: 'fnthink-pair-peer-mode-scan',
            icon: Icons.qr_code_scanner,
            label: l10n.fnthinkPairModeScan,
            selected: _mode == _PairMode.scan,
            onTap: () {
              setState(() => _mode = _PairMode.scan);
              // 切进扫码格时重读一次：口令可能在这之前刚好过期/被用掉，
              // 按钮得从「展示自己二维码」改成「新建口令」。
              if (widget.onLoadSelfQr != null &&
                  widget.onIssueNewCode != null) {
                unawaited(_reloadSelfQr());
              }
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final levels = widget.contract.pairRequestableLevels;
    return IosFormDialog(
      title: l10n.fnthinkPairPeerTitle,
      cancelText: l10n.cancel,
      submitText: _ready
          ? l10n.fnthinkPairPeerSubmit
          : l10n.fnthinkPairPeerIncomplete,
      // 少填一样 ⇒ 不发：这一发带走一次性的口令，半填的提交换回的只会是「口令错」，
      // 而那枚口令本来能配成。判据只有这一处（调用方不再判一次空）⇒ 外壳只管画成灰的。
      submitEnabled: _ready,
      submitKey: const ValueKey('fnthink-pair-peer-submit'),
      onSubmit: () => Navigator.pop(context, (
        target: _target.text.trim(),
        code: _code.text.trim(),
        level: _level,
      )),
      fields: [
        if (widget.onScan != null) ...[
          _modeSwitchRow(l10n),
          const SizedBox(height: 12),
        ],
        if (_showScanPane) ...[
          Text(
            l10n.fnthinkScanHint,
            key: const ValueKey('fnthink-pair-peer-scan-hint'),
            style: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: _PairActionButton(
              key: const ValueKey('fnthink-pair-peer-scan'),
              icon: Icons.camera_alt_outlined,
              label: l10n.fnthinkPairPeerScan,
              onPressed: _scan,
              primary: true,
            ),
          ),
          // 二选一之外的另一个方向：让对面扫本机。有可用码就展示码；没有就变成
          // 「挂出一枚新口令」（与身份卡那枚同一条流程），挂成后这枚跟着改成展示码。
          if (widget.onLoadSelfQr != null &&
              widget.onIssueNewCode != null &&
              !_selfQrLoading) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: _selfQr == null
                  ? _PairActionButton(
                      key: const ValueKey('fnthink-pair-peer-own-qr'),
                      icon: Icons.add_circle_outline,
                      label: l10n.fnthinkArmPairing,
                      onPressed: _selfQrBusy ? null : _issueNewCode,
                    )
                  : _PairActionButton(
                      key: const ValueKey('fnthink-pair-peer-own-qr'),
                      icon: Icons.qr_code_2,
                      label: l10n.fnthinkPairShowOwnQr,
                      onPressed: _selfQrBusy
                          ? null
                          : () => showFnthinkOwnQrDialog(
                              context,
                              qrText: _selfQr!,
                            ),
                    ),
            ),
          ],
        ] else ...[
          TextField(
            key: const ValueKey('fnthink-pair-peer-target'),
            controller: _target,
            autocorrect: false,
            decoration: InputDecoration(
              hintText: l10n.fnthinkPairPeerTargetHint,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('fnthink-pair-peer-code'),
            controller: _code,
            autocorrect: false,
            decoration: InputDecoration(hintText: l10n.fnthinkPairPeerCodeHint),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.fnthinkPairPeerCodeNote,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          // 预填不是自动填：用户得知道这两格为什么已经满了，否则他会以为"这台自己填的"，
          // 而下一跳其实是"我刚点开的链接里带来的那台"。少这句，点「发过去」的人不知道发给谁。
          if (widget.prefill != null) ...[
            const SizedBox(height: 6),
            Text(
              l10n.fnthinkPairPeerPrefilled,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
          // 扫出来的那一对同样不是用户自己打的：不说这一句，他会以为这两格本来就空着、是自己
          // 手滑粘进去的，而下一跳其实是"我刚扫的那台"。
          if (_scanned) ...[
            const SizedBox(height: 6),
            Text(
              l10n.fnthinkPairPeerScanned,
              key: const ValueKey('fnthink-pair-peer-scanned'),
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              children: [
                for (final level in levels)
                  ChoiceChip(
                    key: ValueKey('fnthink-pair-peer-level-$level'),
                    label: Text(level),
                    selected: _level == level,
                    onSelected: (_) => setState(() => _level = level),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // 为什么这里没有更高的那一档：它不是"还没加载出来"，也不是"本机坏了"。
          // 少这句时用户的下一步动作是翻设置或重挂口令，而真答案是"那台设备要本地确认"。
          Text(
            l10n.fnthinkPairPeerLevelNote(levels.last),
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      ],
    );
  }
}

/// 弹层顶部「手动输入 / 扫码配对」二选一里的那一枚按钮。
///
/// 形状沿用 [FnthinkChoiceChip] 的选中态（蓝底 + 蓝边 + 加粗），但放大到 44dp 高、15px 字 ——
/// 原来那枚行内蓝字「扫码填入」太小，维护者要求做成一眼看得见的按钮，并且与手输二选一。
class _PairModeButton extends StatelessWidget {
  const _PairModeButton({
    required this.keyName,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String keyName;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final blue = AppColors.systemBlue(context);
    final foreground = selected ? blue : AppColors.primaryLabel(context);
    return CupertinoButton(
      key: ValueKey(keyName),
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? blue.withValues(alpha: 0.12) : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? blue : AppColors.separator(context),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 扫码格里两枚全宽按钮的唯一作者：主场「打开相机扫码」用实心蓝底，副场
/// 「展示自己二维码 / 挂出一枚新口令」用描边蓝字。高度、圆角、字号、字重、图标尺寸与
/// 图标间距全部同档，只切主次配色 —— 原先一枚 `FnthinkFilledAction`（按内容高度）和
/// 一枚自搭描边钮（固定 44dp）并排，高度/内边距各说各话，看起来像两代控件。
///
/// 文案不设 `maxLines` / `TextOverflow.ellipsis`：窄屏或长英文允许换行，不允许把
/// 「Show my QR code」截成「Show my…」；`minHeight: 44` 让单行时两枚严格同高（44dp），
/// 真换行时高度一起长而不是溢出。
class _PairActionButton extends StatelessWidget {
  const _PairActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// true = 实心蓝底主操作；false = 透明底蓝描边次操作。
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final blue = AppColors.systemBlue(context);
    final foreground = !enabled
        ? AppColors.tertiaryLabel(context)
        : (primary ? AppColors.onAccent : blue);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary
              ? (enabled ? AppColors.blue : AppColors.separator(context))
              : null,
          borderRadius: BorderRadius.circular(10),
          border: primary
              ? null
              : Border.all(
                  color: enabled
                      ? blue.withValues(alpha: 0.55)
                      : AppColors.separator(context),
                  width: 1,
                ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: foreground),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 提交那一发的结论。**全仓唯一一处**作者（与 [fnthinkSendResultText] 同一条纪律）：
/// 每一档说的都是"用户下一步做什么"，折叠成一句"配对失败"就是让他去点第二下 ——
/// 而那一发里带走的是一次性口令，点第二下的代价是那枚口令已经没了。
///
/// ⚠ `ok` 用的是 [FnthinkPairResult.ok]（状态 ok **且** 拿到 requestId **且** 那个状态词在契约
/// 名单里）：200 而说不出这条请求，就是服务器没记下它，此时"已提交"是假话。
/// ⚠ 前置失败那几句（没同意中转 / 签不出来）各自成句，不与"服务器拒了"混：那两种情况下
/// 一个字节都没离机，让用户去查网络会得到一句永远不成立的解释。
String fnthinkPairSubmitText(AppLocalizations l10n, FnthinkPairResult result) {
  if (result.ok) {
    return l10n.fnthinkPairPeerSubmitted(
      result.requestId ?? '',
      result.requestStatus ?? '',
    );
  }
  final reason = result.reason ?? 'no-answer';
  if (reason == 'not-consented') return l10n.fnthinkPairPeerNotConsented;
  if (reason == 'signing-unavailable') return l10n.fnthinkPairPeerNoSignature;
  return switch (result.status) {
    FnthinkPollStatus.transportError => l10n.fnthinkPairPeerTransportError,
    FnthinkPollStatus.rejectedUnsigned => l10n.fnthinkPairPeerUnsigned,
    FnthinkPollStatus.rateLimited => l10n.fnthinkPairPeerRateLimited,
    FnthinkPollStatus.replayed => l10n.fnthinkPairPeerReplayed,
    FnthinkPollStatus.needsCalibration => l10n.fnthinkPairPeerNeedsCalibration,
    _ => l10n.fnthinkPairPeerFailed(reason),
  };
}
