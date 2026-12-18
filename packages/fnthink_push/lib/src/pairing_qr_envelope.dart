import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart' show DartAesGcm;

/// 配对二维码的「封套」：把配对载荷（`FnthinkPairingRequest.qrText`）加密后再印成二维码。
///
/// 为什么需要它：二维码是唯一会被**屏幕上的通用扫码器 / 相册识别**读到的出口，
/// 明文载荷里同时有协议名、地址码与一次性口令 —— 用户拿系统相机扫一眼就看光。
/// 封套把整条载荷变成 `fnp1:` 开头的不透明串，只有本 App 的扫码页会解开。
///
/// ⚠ 安全边界（别把它说成密码学意义上的端到端保密）：两台设备配对前没有共享密钥，
/// 而本 App 是开源的 —— 这里用应用内置密钥做 AES-256-GCM，能挡住普通扫码器、
/// 截屏转发与随手改动（AEAD 校验不通过就解不开），但拿到源码/安装包的人仍能提取密钥。
/// 真正的访问控制仍是服务端那把 5 分钟过期、配对即消耗的一次性口令；封套只负责
/// 「不让二维码直接把协议与口令明文摊开」。
///
/// 约定：
///  ① 内层明文载荷**仍是** `FnthinkPairingRequest.qrText` 的那一串（契约字段序/前缀单一作者），
///     封套不解释字段、不碰契约、不进服务端协议；服务端配对接口收的始终是解开后的请求对象。
///  ② 文本形态 `fnp1:<base64url(nonce || ciphertext || mac)>`：
///     - `fnp1` 是封套版本，日后换算法/换格式时递增，旧码按旧版本解；
///     - nonce 12 字节随机（每次出码都不同，同一载荷印两次也是两串不同的密文）；
///     - AES-256-GCM，AAD 绑定域名串，改一个字节 `open` 就回 null。
///  ③ [open] 对「不是封套的文本」（旧版明文二维码、配对链接）返回 null，由调用方回落到
///     原来的 `FnthinkPairingRequest.parse` —— 旧码照扫不误，只是新码不再明文。
class FnthinkPairingQrEnvelope {
  const FnthinkPairingQrEnvelope._();

  /// 封套版本前缀。只出现在这个文件里（界面/扫码页不许抄字面量）。
  static const String prefix = 'fnp1:';

  static const int _nonceLength = 12;

  /// AES-GCM 认证标签长度：16 字节是 256 位标签（GCM 允许 12–16，取满）。
  static const int _macLength = 16;

  /// 域名分隔串：同时用作密钥派生输入与 AAD，避免这枚密钥被复用到别处还能互解。
  static const String _domain = 'fnthink-pairing-qr-envelope:v1';

  static final List<int> _aad = utf8.encode(_domain);

  static final SecretKeyData _keyData = SecretKeyData(
    crypto.sha256.convert(utf8.encode('$_domain:key')).bytes,
  );

  static final DartAesGcm _aes = DartAesGcm.with256bits();

  static final Random _random = Random.secure();

  /// 把一条明文载荷封成二维码里印的那串文本（非确定性：每次调用换新 nonce）。
  static String seal(String payload) {
    final nonce = Uint8List.fromList(
      List<int>.generate(_nonceLength, (_) => _random.nextInt(256)),
    );
    final box = _aes.encryptSync(
      utf8.encode(payload),
      secretKeyData: _keyData,
      nonce: nonce,
      aad: _aad,
    );
    final blob = Uint8List(_nonceLength + box.cipherText.length + _macLength);
    blob.setRange(0, _nonceLength, nonce);
    blob.setRange(
      _nonceLength,
      _nonceLength + box.cipherText.length,
      box.cipherText,
    );
    blob.setRange(
      _nonceLength + box.cipherText.length,
      blob.length,
      box.mac.bytes,
    );
    // 去掉 `=` 填充：二维码里少几个字符就少一排模块，而补齐在解码侧做。
    final encoded = base64Url.encode(blob).replaceAll('=', '');
    return '$prefix$encoded';
  }

  /// 解一条封套文本。
  ///
  /// - 不是本封套的文本（不以 [prefix] 开头）⇒ 返回 null，调用方按旧的明文/配对链接路径处理；
  /// - 是封套但**解不开**（被改过、截断、不是本 App 封的）⇒ 同样返回 null ——
  ///   调用方回落到 `parse` 时会以 `prefix` 拒掉，用户看到的仍是同一句通用失败；
  /// - 解开了 ⇒ 返回内层明文载荷串（还要再过 `FnthinkPairingRequest.parse` 那一份判据）。
  ///
  /// 不抛异常：扫到任何垃圾串都只是「这张不行」。
  static String? open(String text) {
    if (!text.startsWith(prefix)) return null;
    final body = text.substring(prefix.length);
    if (body.isEmpty) return null;
    final List<int> blob;
    try {
      blob = base64Url.decode(base64Url.normalize(body));
    } catch (_) {
      return null;
    }
    // 至少要有 nonce + 1 字节密文 + 标签；空密文不是一条载荷。
    if (blob.length <= _nonceLength + _macLength) return null;
    final nonce = blob.sublist(0, _nonceLength);
    final macStart = blob.length - _macLength;
    final cipherText = blob.sublist(_nonceLength, macStart);
    final mac = blob.sublist(macStart);
    try {
      final clear = _aes.decryptSync(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKeyData: _keyData,
        aad: _aad,
      );
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }
}
