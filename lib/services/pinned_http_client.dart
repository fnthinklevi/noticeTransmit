import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// 更新链路用的 HTTP 客户端工厂。
///
/// ## 这里为什么**不做**证书固定（B11，维护者 2026-12-13 拍板）
///
/// 原先本文件在 `HttpClient.badCertificateCallback` 上按 host 比对证书 DER 的 SHA256，
/// 看起来像固定，其实**机制是反的** —— 那个钩子**只在标准 TLS 校验失败时才会被调用**：
///
/// - 一张**合法 CA 签发**的证书（典型中间人：攻击者用自己 CA 签的证书）根本进不了回调
///   ⇒ 指纹从不比对 ⇒ 固定**完全不生效**；
/// - 指纹匹配时返回 `true` 的语义是「**放行一个本来会被拒的证书**」—— 那是给特定指纹
///   开后门，不是防护。
///
/// 而 Dart `HttpClient` 不提供「标准校验通过之后再比一次指纹」的钩子，要真固定得换传输层
/// 方案。**原生侧 `NetworkClient.buildCertificatePinner()` 用的是 OkHttp `CertificatePinner`
/// （SPKI pin），那才是对的写法**，默认关闭（`ENABLE_CERT_PINNING` + `CERT_PINS` 未注入）。
///
/// 更新链路真正的可信根是安装前的 **APK 签名校验**（`verifyApkSignature`：可信根 = 本机
/// 已装应用的签名证书，独立于任何分发服务器；即使更新服务器被入侵、镜像被投毒或 CDN 被
/// 劫持，非本项目签名密钥签署的安装包也会被拒绝安装）。
///
/// ## 这里真正在做的事
///
/// 只有一个：**浏览器 UA**。Dart 默认 UA（`Dart/3.x (dart:io)`）会被 Cloudflare Bot Fight
/// Mode / WAF 判成爬虫并回 HTTP 403，导致「检查更新：服务器响应错误 HTTP 403」。

/// 从 `--dart-define=CERT_PINS=...` 解析 host → 指纹的 map。
///
/// ⚠ **B11 之后这里解析出来的东西不再有任何作用**（见类注释）：[PinnedHttpClient.create]
/// 不再据此安装 `badCertificateCallback`。函数留着只因为调用方
/// （`lib/update_manager.dart`）还在引用它 —— 删它要动在途文件。
///
/// 格式：`host1=AA:BB:...;host2=CC:DD:...`（分号分隔，键值用 `=` 连接）。
/// 未注入或为空时返回空 map。
Map<String, String> certPinsFromEnvironment() {
  const env = String.fromEnvironment('CERT_PINS');
  return {
    for (final entry in env.split(';'))
      if (entry.contains('='))
        entry.split('=').first.trim(): entry.split('=').last.trim(),
  };
}

/// 只做标准 TLS 验证的 HTTP 客户端（带浏览器 UA）。
class PinnedHttpClient {
  static http.Client create({
    /// ⚠ **不再有任何作用**（B11）：这个类不再做证书固定，理由见文件头。
    /// 参数保留只为不动调用方；指纹比对该走原生侧 `NetworkClient`。
    Map<String, String> pinnedFingerprints = const {},
  }) {
    final httpClient = HttpClient();

    // 设置自定义 User-Agent：Dart 默认 UA（Dart/3.x (dart:io)）会被
    // Cloudflare Bot Fight Mode / WAF 识别为爬虫并返回 HTTP 403，
    // 导致「检查更新：服务器响应错误 HTTP 403」。模拟浏览器 UA 可正常访问。
    httpClient.userAgent =
        'Mozilla/5.0 (Linux; Android 13; FnthinkNotice/1.5) '
        'AppleWebKit/537.36 (KHTML, like Gecko) '
        'Chrome/120.0.0.0 Mobile Safari/537.36';

    return IOClient(httpClient);
  }
}
