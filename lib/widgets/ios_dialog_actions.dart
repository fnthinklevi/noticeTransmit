import 'package:cupertino_ui/cupertino_ui.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import 'app_dialog_text_style.dart';

/// 「有更新」那一屏用户选的那一档（T90 片21）。
enum UpdateChoice { ignore, later, update }

/// 恢复冲突的三个结果（T90 片25）。
/// 取消 / 仅导入空缺项 / 覆盖全部 —— 三者**都会写盘**，
/// 所以它不是 `bool` 能忍的（形状上它们都是「做了事」，意义上它们不同）。
enum ConflictChoice { fillGaps, overwrite }

/// 数据库打不开、且本次迁移前已自动留了快照时的三档选择（P1-1）。
enum DatabaseOpenFailureChoice { retry, restoreSnapshot, cancel }

/// 确认弹窗的统一入口 —— 三条路，形状不同但**都只有一个作者**：
///
/// - [askConfirm]：**删除类**一律走它。T06 之后长成 `CupertinoAlertDialog`（base.md §UI 强约束），
///   返回 `true` 才算用户确认。
/// - [showInfo]：**只读说明框**（一句标题 + 一段正文 + 一个「好」）走它。T90 片5 补的这一条
///   不是为了少写四行，而是为了堵一个后门 —— 台账划掉一个文件有两种办法：真的走 helper，
///   或者自己手搭一枚 `CupertinoAlertDialog`。后者过了风格闸（Material 那件确实没了），
///   但标题字号、按钮色、`barrierDismissible` 会重新各页一份，与换根组件之前的散是同一样东西。
///   守卫见 `ui_style_guards_test.dart`「划掉台账的那几屏必须走 helper」。
/// - [showPermissionGuide]：**系统权限引导**（图标 + 说明 + 拒绝 / 允许），片11 建的。
/// - [showUpdatePrompt] / [showForceUpdatePrompt]：**有更新**那一枚（T90 片21）——
///   三颗等分档位（含「忽略」＝写进忽略名单）与强制更新那颗「只有一条出路」的，形状不同，
///   各是一颗入口；两者的内容（徽标 / 版本行 / 更新日志）由调用方往 [body] 塞。
///
/// ⚠ 换根组件之后 `_modalUp()` 那类"有没有模态盖在上面"的判据不能再只认 Material 四类 ——
/// `CupertinoAlertDialog` 走 `DialogRoute`，不是 `Dialog` 的子类。
class IosDialogActions {
  IosDialogActions._();

  /// 单动作的说明框（T90 片5）。不返回什么 —— 它没有任何"用户的选择"要带走。
  ///
  /// [retryLabel] + [onRetry] 是 P3 新加的：调用方想多一枚"重试"按钮就传，不传就
  /// 和以前一样只有"好"。重试按钮排在"好"**之前**（iOS 习惯：次要/危险动作在左）。
  static Future<void> showInfo(
    BuildContext context, {
    required String title,
    required String message,
    String? okText,
    String? helpText,
    VoidCallback? onHelp,
    String? retryLabel,
    VoidCallback? onRetry,
  }) {
    final l10n = AppLocalizations.of(context);
    return showCupertinoDialog<void>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          // P3：重试按钮排在 ok 之前（iOS 习惯：次要动作在左）。两者必须成对传。
          if (retryLabel != null && onRetry != null)
            CupertinoDialogAction(
              onPressed: () {
                Navigator.pop(ctx);
                onRetry();
              },
              child: Text(retryLabel),
            ),
          // T201 ⑤：失败结论旁那一枚说明入口（成功那一发不传，两个都不出现）。
          if (helpText != null && onHelp != null)
            CupertinoDialogAction(
              onPressed: () {
                Navigator.pop(ctx);
                onHelp();
              },
              child: Text(helpText),
            ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(okText ?? l10n.ok),
          ),
        ],
      ),
    );
  }

  /// 破坏性动作的**统一确认框**（T06）。返回 true = 用户确认执行。
  ///
  /// 为什么要有它而不是让每个调用点自己搭 `AlertDialog`：上面的 `confirm` 只给
  /// actions，于是标题/圆角/按钮顺序在八处各抄一遍，"哪些删除有确认"就跟着漂移 ——
  /// webhook 与自建应用通道的删除一直是没有确认的（点一下就没了，还会连带丢凭据）。
  /// **删除类动作一律走这里**，且确认要写在"执行删除的那个函数"里（单一咽喉），
  /// 而不是写在每个调用点，否则新增入口时必然漏掉一条。
  /// ⚠ [barrierDismissible] 默认 **false**（Cupertino 语义「必须答」），但**换件过来的调用点要按旧行为显式传**：
  ///   Material `showDialog` 默认点得穿，那些框「点外面」= 没答 = 不执行；在这里悄悄改成 false
  ///   会让「看一眼又想收回去」那条出路消失（片6 与片11 各撞过一次，方向相反）。
  static Future<bool> askConfirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmText,
    String? cancelText,
    bool destructive = true,
    bool barrierDismissible = false,
  }) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showCupertinoDialog<bool>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            textStyle: appDialogCancelStyle(ctx),
            child: Text(cancelText ?? l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: destructive,
            isDefaultAction: !destructive,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// 系统权限引导框（T90 片11）：图标 + 标题 + 说明 + 「拒绝 / 允许」，返回 true = 允许。
  ///
  /// 为什么要有它：这一屏在 `app_filter_page` 与 `rule_edit_page` 里**逐字重复过两份**
  /// （连"允许"那颗去请求的原生方法名都一样）。重复的下一幕不是多两行代码，
  /// 而是两处的文案与行为各改各的 —— 用户在筛选页看到 A 说法、在规则页看到 B 说法，
  /// 而它们讲的是同一个系统权限。
  ///
  /// ⚠ `barrierDismissible: true` 是**照旧行为**保留的：旧的那两枚用的是 Material
  /// `showDialog`（默认点得穿外面），点外面 = 没选 = 不请求权限。这里不能顺手改成
  /// "必须答"——那会让"看一眼又想收回去"这条路消失（片6 撞过同一件事，方向相反）。
  static Future<bool> showPermissionGuide(
    BuildContext context, {
    required IconData icon,
    Color iconColor = AppColors.blue,
    String? title,
    required String message,
    required String rejectText,
    required String allowText,
  }) async {
    final picked = await showCupertinoDialog<bool>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CupertinoAlertDialog(
        // 标题走 content 而不是 CupertinoAlertDialog 的 title：这一屏的形状是
        // 「图标在上、标题居中、说明在下」，塞进 title 会变成标题左对齐 + 图标悬空。
        // ⚠ [title] 可省：`main_page_dialogs` 那枚通知权限提醒本来就只有「图标 + 说明」两行，
        //   给它编一句标题要动 ARB ⇒ 措辞是维护者的决定，不在装配点里替他定。
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: iconColor),
            const SizedBox(height: 14),
            if (title != null) ...[
              Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryLabel(context),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppColors.primaryLabel(context),
              ),
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(rejectText),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(allowText),
          ),
        ],
      ),
    );
    return picked == true;
  }

  /// 「二选一，两条路都要做事」那一枚（T90 片22）。返回 true = 用户选了 [confirmText] 那一档。
  ///
  /// 为什么要有它而不是给 `askConfirm` 加个 `onCancel`：**那一族里「取消」= 什么都不做**
  /// （删除被用户撤回），而这一枚的「暂不」**也要写盘** —— 它同样把语言落到「跟随系统」并
  /// 记下系统语言，只是**不**顺手刷新界面。给 `askConfirm` 加回调，等于让"取消"这个动作
  /// 在同一个参数面上既是"什么都没发生"又是"发生了一件事"，后人照着用必然踩。
  ///
  /// ⚠ [barrierDismissible] 默认 **true**（照旧那枚 Material `showDialog` 的行为）：
  ///   这一枚的第三种结局是「点外面 = 先不切」，与「暂不」的结果**不同**（后者写了盘），
  ///   所以这一句不能改成 false —— 那会把「看一眼又想收回去」这条路也变成一次写盘。
  /// ⚠ 两颗都不是破坏性动作：[confirmText] 那一颗是 `isDefaultAction`（蓝）。
  static Future<bool> askEitherWay(
    BuildContext context, {
    required String title,
    required String message,
    required String deferText,
    required String confirmText,
    bool barrierDismissible = true,
  }) async {
    final picked = await showCupertinoDialog<bool>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(deferText),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return picked == true;
  }

  /// 「长文说明型」那一枚（T90 片26）：一段说明 + **一颗**「知道了」。
  ///
  /// 与 [showInfo] 的差别：`showInfo` 的正文是**一句**（`Text(message)`），而这一枚要容纳
  /// 一组「小标题 + 描述」的条目 + 一个提示框（T90 片26 的规则引导）。
  /// 把它压进 `showInfo` 就得给 `message` 开一个 `Widget?` 口 —— 那样的参数面开始能接
  /// 任何东西，而本来只能表达「一句说明」。
  ///
  /// 未传 [bodyHeight] 时，正文默认限制为最高 [_explainerBodyMaxHeight] 并在框内滚动：
  /// 长文不能把整个弹层拉到整屏高、比例失调；短正文仍按自身高度收缩。
  static Future<T?> showExplainer<T>(
    BuildContext context, {
    required String title,
    required Widget body,
    String? gotItText,

    /// 正文固定高度（给自带高度的正文用，例如规则测试器那枚应用选择器的 420）。
    /// 不给的话高度由内容自己决定（封顶为 [_explainerBodyMaxHeight]，超出则内部滚动）。
    double? bodyHeight,
    bool barrierDismissible = true,
  }) {
    final l10n = AppLocalizations.of(context);
    return showCupertinoDialog<T>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      // ⚠ 默认开着（照旧那枚 Material `showDialog` 的行为）；说明型应该先占屏幕读完。
      barrierDismissible: barrierDismissible,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: bodyHeight == null
              ? _ExplainerScrollBody(child: body)
              : SizedBox(height: bodyHeight, child: body),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(gotItText ?? l10n.ok),
          ),
        ],
      ),
    );
  }

  /// 「三选一决策」那一枚（T90 片25）。返回用户选的那一档（`ConflictChoice`），
  /// 取消或点外面返回 `null`。
  ///
  /// 为什么不是 [askConfirm] 也不是 [askEitherWay]：那两枚的「取消」都是「什么都不做」，
  /// 而这一枚的中间那档（仅导入空缺项）**也是一个真的决策** ——
  /// 它与「覆盖全部」都会写盘。拿它去拆「二选一」的参数面，就会出现「取消」
  /// 这个动作在同一个参数位上既是「什么都不做」又是「取消了选它」的情况。
  /// 三枚动作各身不同（取消 / 覆盖（红、破坏性）/ 仅导入空缺项）也各自有定义，
  /// 同样实现在这里不复制、只在这里定义。
  static Future<ConflictChoice?> askThreeWay(
    BuildContext context, {
    required String title,
    required String message,
    required String cancelText,
    required String fillGapsText,
    required String overwriteText,
    bool barrierDismissible = true,
  }) async {
    final picked = await showCupertinoDialog<ConflictChoice>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => CupertinoAlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(message),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: CupertinoDialogAction(
                    onPressed: () => Navigator.pop(ctx),
                    textStyle: appDialogCancelStyle(ctx),
                    child: Text(cancelText),
                  ),
                ),
                // ⚠ 中间那一档是**默认行为（没动作）**，不是破坏性一鞘
                //   （覆盖才是破坏性那一鞘）。
                Expanded(
                  child: CupertinoDialogAction(
                    onPressed: () =>
                        Navigator.pop(ctx, ConflictChoice.fillGaps),
                    child: Text(fillGapsText),
                  ),
                ),
                Expanded(
                  child: CupertinoDialogAction(
                    isDestructiveAction: true,
                    onPressed: () =>
                        Navigator.pop(ctx, ConflictChoice.overwrite),
                    child: Text(overwriteText),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return picked;
  }

  /// 数据库打不开且有迁移前快照时的三档选择（P1-1）。
  ///
  /// 为什么不是 [askConfirm]：那一枚只有「取消 / 确认」两档，而这里「重试打开」与
  /// 「恢复迁移前备份」都是**真的决策**（前者再试一次迁移，后者用旧库覆盖当前库），
  /// 把它们压进 confirm/cancel 会让「取消」在同一参数位上既表示「什么都不做」又表示
  /// 「先不恢复」。三档各身不同，形状与 [askThreeWay] 同类，但结果是另一组语义。
  ///
  /// ⚠ 恢复那一档不是删除：`restoreFromBackup` 会先把当前库另存为 `.before-restore-*`，
  ///   校验通过才覆盖，所以这里不用 `isDestructiveAction` 染色。
  static Future<DatabaseOpenFailureChoice?> askDatabaseOpenFailure(
    BuildContext context, {
    required String title,
    required String message,
    required String retryText,
    required String restoreText,
    String? cancelText,
    bool barrierDismissible = false,
  }) {
    final l10n = AppLocalizations.of(context);
    return showCupertinoDialog<DatabaseOpenFailureChoice>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () =>
                Navigator.pop(ctx, DatabaseOpenFailureChoice.cancel),
            textStyle: appDialogCancelStyle(ctx),
            child: Text(cancelText ?? l10n.cancel),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () =>
                Navigator.pop(ctx, DatabaseOpenFailureChoice.retry),
            child: Text(retryText),
          ),
          CupertinoDialogAction(
            onPressed: () =>
                Navigator.pop(ctx, DatabaseOpenFailureChoice.restoreSnapshot),
            child: Text(restoreText),
          ),
        ],
      ),
    );
  }

  /// 有更新的那一枚弹层（T90 片21）。返回用户选的那一档（`UpdateChoice`）。
  ///
  /// 为什么不是 `askConfirm`：那一族是「一问一答」，而这一屏的形状是**三颗等分的档位**，
  /// 其中「忽略」按下还要顺手把这一版写进忽略名单（下次不再提示）—— 它带走的是一次**设置**，
  /// 不是一次确认，所以走 `Navigator.pop(choice)` 而不是 `pop(true)`。
  ///
  /// ⚠ [barrierDismissible] 默认 **true**，且**必须**由调用方按 `forceUpdate` 覆盖：
  ///   旧形状是 `showDialog(barrierDismissible: !forceUpdate)` —— 强推那一版**点外面不许关**
  ///   （唯一一条出路就是立刻更新），非强推点外面 = 先不更新。`showCupertinoDialog` 默认 false，
  ///   照抄默认会让"稍后再说"这条出路消失，漏传又会把强推那一版变成可以点穿（两条都撞过）。
  /// ⚠ [titleBadge] 是标题**上方**那枚红标（强推才出现）。它走 `content` 而不是 `title`：
  ///   `CupertinoAlertDialog` 的 title 是居中一行的文字，徽标要塞进去得改成行内流，不值当。
  static Future<UpdateChoice?> showUpdatePrompt(
    BuildContext context, {
    required String title,
    required String ignoreText,
    required String laterText,
    required String updateText,
    Widget? titleBadge,
    Widget? body,
    bool barrierDismissible = true,
  }) {
    return showCupertinoDialog<UpdateChoice>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => CupertinoAlertDialog(
        // ⚠ 三个按钮不走 actions —— iOS 语义 3 枚及以上自动竖排。
        //   手动塞进 content 末尾横排一个 Row，紧凑得多。
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (titleBadge != null) ...[titleBadge, const SizedBox(height: 12)],
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryLabel(ctx),
              ),
            ),
            if (body != null) ...[const SizedBox(height: 12), body],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: CupertinoDialogAction(
                    onPressed: () => Navigator.pop(ctx, UpdateChoice.ignore),
                    child: Text(ignoreText),
                  ),
                ),
                Expanded(
                  child: CupertinoDialogAction(
                    onPressed: () => Navigator.pop(ctx, UpdateChoice.later),
                    child: Text(laterText),
                  ),
                ),
                Expanded(
                  child: CupertinoDialogAction(
                    isDefaultAction: true,
                    onPressed: () => Navigator.pop(ctx, UpdateChoice.update),
                    child: Text(updateText),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 强制更新那一枚（片21 的第二颗入口）：**只有一条出路** —— 一颗默认色的「立即更新」。
  ///
  /// 为什么单独一颗而不是给上面那枚加个 `onlyUpdate` 开关：上面那枚的「忽略 / 稍后」在这一屏
  /// 不存在，这一屏的「点外面不许关」也不由本组件决定（它在 `showDialog` 上，本组件没有那个口）。
  /// 一个开关会把三颗等分 + 可点穿 + 两颗次要按钮这三件事全变成条件分支，而这一屏根本不走那三条。
  static Future<UpdateChoice?> showForceUpdatePrompt(
    BuildContext context, {
    required String title,
    required String updateText,
    Widget? titleBadge,
    Widget? body,
  }) {
    return showCupertinoDialog<UpdateChoice>(
      barrierColor: AppColors.dialogBarrier,
      context: context,
      // ⚠ 照旧行为：强推那枚点外面**不许**关（`showDialog(barrierDismissible: false)`），
      // 而 `showCupertinoDialog` 的默认恰好也是 false —— 这一处默认是对的，但写成显式值，
      // 免得后人照着上面那颗「默认 true」的注释把这句删掉。
      barrierDismissible: false,
      builder: (ctx) => CupertinoAlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (titleBadge != null) ...[titleBadge, const SizedBox(height: 12)],
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryLabel(ctx),
              ),
            ),
            if (body != null) ...[const SizedBox(height: 12), body],
          ],
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, UpdateChoice.update),
            child: Text(updateText),
          ),
        ],
      ),
    );
  }
}

/// 说明型弹层正文的默认视口高度上限（逻辑像素）。
const double _explainerBodyMaxHeight = 300;

/// 给未指定固定高度的说明正文套一层「最高 300、超出在框内滚动」的视口。
///
/// 不直接用外层 [CupertinoAlertDialog] 自带的滚动：那会把标题、正文、按钮整组一起拉成
/// 整屏高，正文越长框越失调；这里只限制正文区域，标题与按钮保持原位。
class _ExplainerScrollBody extends StatefulWidget {
  const _ExplainerScrollBody({required this.child});

  final Widget child;

  @override
  State<_ExplainerScrollBody> createState() => _ExplainerScrollBodyState();
}

class _ExplainerScrollBodyState extends State<_ExplainerScrollBody> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      key: const ValueKey('explainer-body-viewport'),
      constraints: const BoxConstraints(maxHeight: _explainerBodyMaxHeight),
      child: CupertinoScrollbar(
        controller: _controller,
        child: SingleChildScrollView(
          key: const ValueKey('explainer-body-scroll'),
          controller: _controller,
          primary: false,
          child: widget.child,
        ),
      ),
    );
  }
}
