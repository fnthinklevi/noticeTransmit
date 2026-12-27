import 'dart:typed_data';
import 'dart:ui' as ui;

import '../theme/app_colors.dart';
import 'fnthink_account_service.dart';

/// 头像原图上限：超过直接拒绝，避免把超大图片整张解码进内存。
const int avatarMaxInputBytes = 15 * 1024 * 1024;

/// 上传与服务端硬上限：本机压缩后的头像必须不超过 64KB。
const int avatarMaxOutputBytes = 65536;

/// 压缩目标边长阶梯：先 256，超过 64KB 再逐级降到 192 / 128。
const List<int> avatarTargetSizes = <int>[256, 192, 128];

const String avatarMimePng = 'image/png';

class AvatarProcessedImage {
  const AvatarProcessedImage({
    required this.bytes,
    required this.mime,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final String mime;
  final int width;
  final int height;
}

/// 本机头像压缩：中心裁成正方形、白底、按 [avatarTargetSizes] 逐级编码 PNG，
/// 返回第一档不超过 64KB 的结果；都超标抛 `avatar_too_large`。
///
/// 不发起网络请求、不写临时文件；调用方传入的字节来自用户主动选择。
Future<AvatarProcessedImage> processAvatarImage(Uint8List sourceBytes) async {
  if (sourceBytes.isEmpty) {
    throw const FnthinkAccountException('invalid_avatar');
  }
  if (sourceBytes.length > avatarMaxInputBytes) {
    throw const FnthinkAccountException('avatar_too_large');
  }
  ui.Codec codec;
  try {
    codec = await ui.instantiateImageCodec(sourceBytes);
  } catch (_) {
    throw const FnthinkAccountException('invalid_avatar');
  }
  try {
    ui.Image source;
    try {
      final frame = await codec.getNextFrame();
      source = frame.image;
    } catch (_) {
      throw const FnthinkAccountException('invalid_avatar');
    }
    try {
      final width = source.width;
      final height = source.height;
      if (width <= 0 || height <= 0) {
        throw const FnthinkAccountException('invalid_avatar');
      }
      final side = width < height ? width : height;
      final src = ui.Rect.fromLTWH(
        (width - side) / 2,
        (height - side) / 2,
        side.toDouble(),
        side.toDouble(),
      );
      for (final size in avatarTargetSizes) {
        final result = await _encodeSquare(source, src, size);
        if (result != null) return result;
      }
    } finally {
      source.dispose();
    }
  } finally {
    codec.dispose();
  }
  throw const FnthinkAccountException('avatar_too_large');
}

Future<AvatarProcessedImage?> _encodeSquare(
  ui.Image source,
  ui.Rect src,
  int size,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final dst = ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
  // 透明原图统一铺白底，避免 PNG 透明区域在不同主题下显色不一致。
  canvas.drawRect(dst, ui.Paint()..color = AppColors.onAccent);
  canvas.drawImageRect(
    source,
    src,
    dst,
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  final picture = recorder.endRecording();
  ui.Image? rendered;
  try {
    rendered = await picture.toImage(size, size);
    final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (bytes.isEmpty || bytes.length > avatarMaxOutputBytes) return null;
    return AvatarProcessedImage(
      bytes: bytes,
      mime: avatarMimePng,
      width: size,
      height: size,
    );
  } finally {
    rendered?.dispose();
    picture.dispose();
  }
}
