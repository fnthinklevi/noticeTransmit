import 'package:flutter/widgets.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

import '../theme/app_colors.dart';

/// 本机配对二维码的白底板（身份卡与「展示自己二维码」弹层共用的那一种画法）。
///
/// 必须垫白底 `AppColors.qrPlate`：深色模式下二维码直接画在深色玻璃上会吸光扫不出来。
/// 纠错等级取 M（屏幕显示比打印更吃反光）；`data` 是封套后的串（由
/// `fnthinkPairingQrText` 唯一产出），本组件不解释内容。
class FnthinkPairingQrPlate extends StatelessWidget {
  const FnthinkPairingQrPlate({super.key, required this.data, this.size = 180});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.qrPlate,
          borderRadius: BorderRadius.circular(12),
        ),
        child: SizedBox(
          width: size,
          height: size,
          child: PrettyQrView.data(
            data: data,
            errorCorrectLevel: QrErrorCorrectLevel.M,
          ),
        ),
      ),
    );
  }
}
