import 'package:material_ui/material_ui.dart';

import 'app_dialog_text_style.dart';
import 'app_glass.dart';

/// 表单型弹层的**外壳**（T90 片12）：标题 + 一叠字段 + 取消/保存。
///
/// 为什么要有它：`rule_edit_page`（part 文件 `rule_edit_widgets.dart`）里「新增条件 / 编辑条件 /
/// 新增动作 / 编辑动作」四枚对话框各写了一遍 `AlertDialog` 外壳 —— 圆角、背景色、按钮顺序、
/// 字号在四处各存一遍，而它们描述的是同一件事：一张要填几格的表。四份的下一幕与片11 那两枚
/// 重复框一样：改一处忘三处。
///
/// ⚠ 字段内容由调用方给（[fields]），本组件**不碰业务**：条件要的是「类型 + 值 + 逻辑」，
/// 动作要的是「类型 + 参数」，硬统一会逼出一个带一堆开关的假通用件。
/// 校验与 pop 时机也留在调用方（[onSubmit]）—— 每个表单的"能不能提交"判据不同，
/// 而这一层唯一该负责的是形状。
class IosFormDialog extends StatelessWidget {
  const IosFormDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.cancelText,
    required this.submitText,
    required this.onSubmit,
    this.submitEnabled = true,
    this.submitKey,
  });

  final String title;

  /// 从上到下排的字段（label + 控件由调用方组成）。
  final List<Widget> fields;
  final String cancelText;
  final String submitText;

  /// 保存那颗按下去时执行的动作（由调用方决定校验、写回与 `Navigator.pop`）。
  final VoidCallback onSubmit;

  /// 提交那颗**现在能不能按**。默认 true（片12 那四枚表单都是恒可用的：校验不过就地提示）。
  /// ⚠ 只有**幻念那两枚**（发一条 / 配对，片19）传 false：它们的判据是"填全了才让发"，
  ///   所以那颗在没填全时必须是灰的 —— 判据留在调用方，这里只管画成灰的。
  final bool submitEnabled;

  /// 提交那颗的 key。⚠ **不是装饰**：发版闸门与 `fnthink_settings_page_test` 的六条用例都是
  ///   按 `fnthink-send-submit` / `fnthink-pair-peer-submit` 这两枚 key 找到那颗钮的
  ///   （闸门还要读它的 `onPressed` 判「空正文不许能发」）—— 而壳外面挂不了 key，
  ///   所以这个口子是这两处真实需求逼出来的。
  final Key? submitKey;

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      title: title,
      content: Padding(
        padding: const EdgeInsets.only(top: 10),
        // 玻璃弹层已把 content 放进有界可滚的容器；这里只负责字段列。
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: fields,
        ),
      ),
      actions: <GlassDialogAction>[
        GlassDialogAction(
          label: cancelText,
          textStyle: appDialogCancelStyle(context),
          onPressed: () => Navigator.pop(context),
        ),
        GlassDialogAction(
          key: submitKey,
          label: submitText,
          isDefaultAction: true,
          // T90 片19：提交那颗可以是灰的 —— 判据留在调用方，这里只负责画成灰的。
          onPressed: submitEnabled ? onSubmit : null,
        ),
      ],
    );
  }
}
