import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/avatar_image_processor.dart';
import 'package:notice_transmit/services/fnthink_account_service.dart';

Future<Uint8List> _pngFromCanvas(
  int width,
  int height,
  void Function(ui.Canvas canvas, ui.Size size) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final size = ui.Size(width.toDouble(), height.toDouble());
  paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

Future<Uint8List> _solidPng(
  int width,
  int height,
  ui.Color color, {
  bool transparent = false,
}) => _pngFromCanvas(width, height, (canvas, size) {
  if (!transparent) {
    canvas.drawRect(ui.Offset.zero & size, ui.Paint()..color = color);
  }
});

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<List<int>> _rgbaAt(ui.Image image, int x, int y) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final offset = (y * image.width + x) * 4;
  final list = data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return [list[offset], list[offset + 1], list[offset + 2], list[offset + 3]];
}

Future<void> _expectCode(Future<Object?> future, String code) async {
  try {
    await future;
    fail('应当抛出 FnthinkAccountException($code)');
  } on FnthinkAccountException catch (e) {
    expect(e.code, code);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('空字节与坏图返回 invalid_avatar；超过 15MB 直接返回 avatar_too_large', () async {
    await _expectCode(processAvatarImage(Uint8List(0)), 'invalid_avatar');
    await _expectCode(
      processAvatarImage(Uint8List.fromList([1, 2, 3, 4])),
      'invalid_avatar',
    );
    await _expectCode(
      processAvatarImage(Uint8List(avatarMaxInputBytes + 1)),
      'avatar_too_large',
    );
  });

  test('普通图片中心裁正方形并输出不超过 64KB 的 256 像素 PNG', () async {
    final source = await _pngFromCanvas(300, 200, (canvas, size) {
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 50, 200),
        ui.Paint()..color = const ui.Color(0xFFFF0000),
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(50, 0, 200, 200),
        ui.Paint()..color = const ui.Color(0xFF0000FF),
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(250, 0, 50, 200),
        ui.Paint()..color = const ui.Color(0xFF00FF00),
      );
    });
    final result = await processAvatarImage(source);
    expect(result.mime, 'image/png');
    expect(result.width, 256);
    expect(result.height, 256);
    expect(result.bytes.length, lessThanOrEqualTo(avatarMaxOutputBytes));
    final image = await _decode(result.bytes);
    addTearDown(image.dispose);
    expect(image.width, 256);
    expect(image.height, 256);
    // 中心裁剪后左右两侧的红/绿全部裁掉，左中右三个采样点都是蓝色。
    for (final x in [8, 128, 247]) {
      expect(await _rgbaAt(image, x, 128), [0, 0, 255, 255]);
    }
  });

  test('透明图片铺白底，输出完全不透明', () async {
    final source = await _solidPng(
      80,
      120,
      const ui.Color(0x00000000),
      transparent: true,
    );
    final result = await processAvatarImage(source);
    final image = await _decode(result.bytes);
    addTearDown(image.dispose);
    expect(result.width, 256);
    expect(await _rgbaAt(image, 2, 2), [255, 255, 255, 255]);
    expect(await _rgbaAt(image, 128, 128), [255, 255, 255, 255]);
  });

  test('高熵图片超过 64KB 时按 256 → 192 → 128 逐级降档', () async {
    const side = 512;
    final random = Random(42);
    final raw = Uint8List(side * side * 4);
    for (var i = 0; i < raw.length; i += 4) {
      raw[i] = random.nextInt(256);
      raw[i + 1] = random.nextInt(256);
      raw[i + 2] = random.nextInt(256);
      raw[i + 3] = 255;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(raw);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: side,
      height: side,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final source = data!.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();

    final result = await processAvatarImage(source);
    expect(avatarTargetSizes, [256, 192, 128]);
    expect(result.width, result.height);
    expect(avatarTargetSizes, contains(result.width));
    expect(result.width, lessThan(256));
    expect(result.bytes.length, lessThanOrEqualTo(avatarMaxOutputBytes));
    final decoded = await _decode(result.bytes);
    addTearDown(decoded.dispose);
    expect(decoded.width, result.width);
    expect(decoded.height, result.height);
  });
}
