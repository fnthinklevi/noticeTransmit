import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import 'app_glass.dart';
import 'fnthink_pairing_qr_plate.dart';

/// 「展示自己二维码」弹层：把本机当前可用的配对二维码放大给另一台设备扫。
///
/// 由配对弹层「扫码配对」格里那枚按钮打开（`docs/todo.md` §2 延伸）；内容就是身份卡上
/// 同一份封套后的码（`fnthinkPairingQrText` 唯一作者）。不在这里生成码、不打印、不留副本。
Future<void> showFnthinkOwnQrDialog(
  BuildContext context, {
  required String qrText,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext);
      return GlassDialog(
        title: l10n.fnthinkPairOwnQrTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            FnthinkPairingQrPlate(
              key: const ValueKey('fnthink-own-qr-plate'),
              data: qrText,
            ),
            const SizedBox(height: 10),
            Text(
              l10n.fnthinkPairingQrHint,
              key: const ValueKey('fnthink-own-qr-hint'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(dialogContext),
              ),
            ),
          ],
        ),
        actions: <GlassDialogAction>[
          GlassDialogAction(
            key: const ValueKey('fnthink-own-qr-close'),
            label: l10n.close,
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      );
    },
  );
}
