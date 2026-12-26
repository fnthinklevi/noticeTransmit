import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
// T61：pickUpdateChangelog 的参数类型（`Locale` 住在 widgets/dart:ui 那层）。
import 'package:flutter/widgets.dart' show Locale;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:open_filex/open_filex.dart';

import 'services/pinned_http_client.dart';
import 'services/platform_channel.dart';
import 'services/update_checksums.dart';
import 'services/update_download_urls.dart';
import 'services/update_server_regions.dart';

import 'package:permission_handler/permission_handler.dart';

/// SSL 证书固定（默认关闭）
///
/// 指纹通过 `--dart-define` 注入，格式（与原生 NetworkClient 统一用 CERT_PINS 名）：
/// ```
/// --dart-define=CERT_PINS="notice.fnthink.top=AA:BB:CC:...;xget.fnthink.top=DD:EE:..."
/// ```
/// 未注入或为空时仅做标准 TLS 验证。获取方式与多 pin/轮换策略见 base.md「3.5 证书固定」。
///
/// ⚠️ 本项目使用 Cloudflare CDN，边缘证书由 Cloudflare 自动管理、指纹不固定，
/// 直接固定叶子证书指纹会导致证书续期后 App 全体断连——启用前务必确认证书策略
/// （推荐固定源站证书 + 至少 2 个备份 pin）。
final _pinnedFingerprints = certPinsFromEnvironment();
final _updateHttpClient = PinnedHttpClient.create(
  pinnedFingerprints: _pinnedFingerprints,
);

/// 检查更新失败的那一档（措辞归界面，服务层只存码与外部原文）。
enum UpdateFailureKind { serverMessage, cdnBlocked, httpStatus, network }

class AppUpdateManager {
  /// 更新服务器分大陆／国际两档（T95，档位表见 `services/update_server_regions.dart`）。
  ///
  /// ⚠ 这里存的是**本次正在用的那一档**，不是"缓存优化"：安装包地址是那一次检查从某一台
  ///   取回来的，随后的相对地址补全与镜像合成必须用**同一台**的 apiBase ——
  ///   界面上换档不能把上一次拿到的地址补到另一台底下去。
  UpdateServerRegion _region = UpdateServerRegion.defaultRegion;

  static const String _githubMirrorUrl =
      'https://xget.fnthink.top/gh/fnthinklevi/noticeTransmit/releases/download';
  static const String _githubDirectUrl =
      'https://github.com/fnthinklevi/noticeTransmit/releases/download';
  static const String _prefsKeyAutoCheck = 'auto_check_update';
  static const String _prefsKeyLastCheckTime = 'last_update_check_time';
  static const String _prefsKeyIgnoredVersion = 'ignored_version';
  static const String _prefsKeyPendingApkPath = 'pending_apk_path';
  static const String _prefsKeyPendingApkVersion = 'pending_apk_version';

  /// 回退版本号：仅当 native getAppVersion 调用失败时使用。
  /// 发版时同步更新为当前版本号。
  static const String _fallbackVersion = '1.6.13';
  static const int _fallbackBuild = 228;

  static const String _defaultDownloadDir =
      '/storage/emulated/0/Download/FnthinkNotice';

  static const int _checkIntervalHours = 24;

  static AppUpdateManager? _instance;
  static AppUpdateManager get instance => _instance ??= AppUpdateManager._();

  AppUpdateManager._();

  bool _autoCheck = true;
  String _currentVersion = _fallbackVersion;
  int _currentBuild = _fallbackBuild;
  String? _lastError;
  UpdateFailureKind? _lastFailureKind;
  int? _lastFailureCode;

  /// 最近一次安装被完整性校验阻止的结论；null = 没被阻止过。
  ///
  /// ⚠ 这里存的是**码 + 原生那句原文**，不存中文句子。此前它存的是双语句子，而双语是
  /// 服务层自己用 `_isEnglish` 现拼的（第二份本地化机制：ARB 是第一份）—— 新文案只会
  /// 继续往那套三元上长，且英文界面下漏中文。现在措辞归界面（见 `main_page_update` 的
  /// `installBlockText`，四档穷尽由编译器把关）。
  UpdateInstallBlock? _lastInstallBlock;

  /// 最近一次安装被阻止的结论；无则 null
  UpdateInstallBlock? get lastInstallBlock => _lastInstallBlock;

  /// 最近一次系统下载器（DownloadManager）任务的 downloadId，安装回退时使用
  String? _lastDownloadId;

  /// 最近一次成功下载用的地址，以及它是否来自 GitHub 兜底源。
  ///
  /// 安装时的 sha256 判据要跟着**来源**走：CDN 那份按 `version.json` 判，
  /// GitHub 兜底那份按同一 Release 的 `sha256sums.txt` 判（两者不是同一个文件）。
  String? _lastDownloadUrl;
  bool _lastDownloadUsedGithubFallback = false;

  /// 本次会话正在用的那一档（页面展示、下载补全都以它为准）。
  ///
  /// T76 ⓐ 那句仍然成立：**更新这条链路与幻念推送的服务地址是两件事**，切一边不动另一边。
  /// T95 之后多出来的那句话是：更新这一边自己也**可选**（两档 + 自动/手动），
  /// 所以它不再是一个可以写进提示文案的固定主机名 —— 想知道现在走哪台，读这一枚。
  UpdateServerRegion get region => _region;

  bool get autoCheck => _autoCheck;
  String? get lastError => _lastError;
  UpdateFailureKind? get lastFailureKind => _lastFailureKind;
  int? get lastFailureCode => _lastFailureCode;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _autoCheck = prefs.getBool(_prefsKeyAutoCheck) ?? true;
    await _reloadRegion();
    await _updateVersionInfo();
    // 更新完成后（新版本已启动）自动删除上一次下载的安装包
    await _cleanupInstalledApk();
    // 清理原生暂存的已校验安装包副本（用户取消安装时的残留）
    await _cleanupStagedCopies();
  }

  Future<String> resolveDownloadDir() async {
    if (!Platform.isAndroid) {
      return (await getTemporaryDirectory()).path;
    }
    try {
      return await AppChannels.notification.invokeMethod('getDownloadDirectory')
          as String;
    } catch (e) {
      return _defaultDownloadDir;
    }
  }

  /// 清理原生暂存的已校验安装包副本（filesDir/update/verified_*.apk）。
  ///
  /// 该副本由原生 installSystemDownload 在安装前暂存（校验与安装必须是
  /// 同一份文件，消除 TOCTOU 窗口）。用户在系统安装器上取消后原生无法
  /// 感知，副本会永久残留（每次几十 MB），只能由 Dart 侧在 App 启动时兜底清理。
  ///
  /// 保留条件：存在比当前版本新的待安装记录（用户可能稍后继续安装）；
  /// 否则（已升级完成 / 无 pending / 记录已清）清空整个目录。
  /// 即便误清也不影响后续安装——installSystemDownload 每次都会重新暂存。
  /// 注意：仅在启动时清理；绝不能在 installApk 返回后立即清理，
  /// 此时系统安装器可能正在读取该文件。
  Future<void> _cleanupStagedCopies() async {
    if (!Platform.isAndroid) return;
    try {
      // path_provider 在 Android 上 getApplicationSupportDirectory == filesDir，
      // 与原生 File(filesDir, "update") 同一目录
      final supportDir = await getApplicationSupportDirectory();
      final updateDir = Directory('${supportDir.path}/update');
      if (!await updateDir.exists()) return;
      final prefs = await SharedPreferences.getInstance();
      final pendingVersion = prefs.getString(_prefsKeyPendingApkVersion);
      final pendingNewer =
          pendingVersion != null &&
          _compareVersions(pendingVersion, _currentVersion) > 0;
      if (pendingNewer) {
        debugPrint('暂存副本保留：待安装版本 $pendingVersion 尚未完成安装');
        return;
      }
      var removed = 0;
      await for (final entity in updateDir.list()) {
        try {
          await entity.delete(recursive: true);
          removed++;
        } catch (_) {}
      }
      if (removed > 0) debugPrint('已清理更新暂存副本 $removed 个');
    } catch (e) {
      debugPrint('清理更新暂存副本失败: $e');
    }
  }

  /// 更新完成后清理：若当前版本已等于上次下载安装包的目标版本，则删除该安装包
  Future<void> _cleanupInstalledApk() async {
    if (!Platform.isAndroid) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingPath = prefs.getString(_prefsKeyPendingApkPath);
      final pendingVersion = prefs.getString(_prefsKeyPendingApkVersion);
      if (pendingPath == null || pendingPath.isEmpty) return;
      // 版本已升级（当前版本 == 下载时的目标版本）说明安装成功
      final installed =
          pendingVersion == null || pendingVersion == _currentVersion;
      if (installed) {
        final file = File(pendingPath);
        if (await file.exists()) {
          await file.delete();
          debugPrint('更新后已自动删除安装包: $pendingPath');
        }
        await prefs.remove(_prefsKeyPendingApkPath);
        await prefs.remove(_prefsKeyPendingApkVersion);
      }
    } catch (e) {
      debugPrint('清理已安装包失败: $e');
    }
  }

  Future<void> _updateVersionInfo() async {
    if (Platform.isAndroid) {
      try {
        debugPrint('Calling getAppVersion method channel...');
        final result = await AppChannels.notification.invokeMethod(
          'getAppVersion',
        );
        debugPrint(
          'getAppVersion result: $result, type: ${result.runtimeType}',
        );
        if (result is Map) {
          _currentVersion =
              result['versionName']?.toString() ?? _fallbackVersion;
          _currentBuild =
              int.tryParse(
                result['versionCode']?.toString() ?? '$_fallbackBuild',
              ) ??
              _fallbackBuild;
        } else {
          debugPrint('Result is not a Map, using fallback values');
          _currentVersion = _fallbackVersion;
          _currentBuild = _fallbackBuild;
        }
        debugPrint(
          'Version from native: $_currentVersion build $_currentBuild',
        );
      } catch (e, stack) {
        debugPrint('Failed to get version from native: $e');
        debugPrint('Stack trace: $stack');
        _currentVersion = _fallbackVersion;
        _currentBuild = _fallbackBuild;
      }
    } else {
      _currentVersion = _fallbackVersion;
      _currentBuild = _fallbackBuild;
    }
  }

  Future<void> setAutoCheck(bool value) async {
    _autoCheck = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKeyAutoCheck, value);
  }

  String get currentVersion => _currentVersion;
  int get currentBuild => _currentBuild;

  /// 本机这版在「本次更新的内容」里的身份：必须带构建号，
  /// 否则同一 versionName 的 build 级更新会被 `whats_new_shown_version` 当成已弹过。
  String get currentIdentity =>
      whatsNewIdentity(_currentVersion, _currentBuild);

  Future<bool> shouldCheckNow() async {
    if (!_autoCheck) return false;
    final prefs = await SharedPreferences.getInstance();
    final lastCheck = prefs.getInt(_prefsKeyLastCheckTime) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final diffHours = (now - lastCheck) / (1000 * 60 * 60);
    return diffHours >= _checkIntervalHours;
  }

  Future<void> _markChecked() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _prefsKeyLastCheckTime,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// 重新读一次「本机该用哪一台」（启动时一次、每次检查更新前再一次）。
  ///
  /// ⚠ 这不是缓存刷新 optimization：用户在「更新服务器」那一页钉完档，紧接着就会点
  ///   检查更新 —— 那一发必须走他刚选的那台，否则这一格改了等于没改。
  Future<void> _reloadRegion() async {
    _region = (await UpdateServerSettings.load()).region;
  }

  Future<VersionCheckResult?> checkUpdate({
    bool force = false,
    UpdateProbeReport? onProbe,
    // 与 `measureEndpointLatency` 同一个理由：这一发要能在用例里被替身接住，
    // 否则"检查更新走的是钉住那一台"这句话只能靠真机回答。
    http.Client? client,
  }) async {
    _lastError = null;
    _lastFailureKind = null;
    _lastFailureCode = null;
    if (!force && !(await shouldCheckNow())) return null;

    final httpClient = client ?? _updateHttpClient;
    await _reloadRegion();
    // 这一发**本身就是**一次探测：不再另发一发去"探健康度"。
    // 另发那一发与用户真正要走的那一条不是同一次往返（时机、重试、命中的边缘节点都不同），
    // 而它的结论会替用户做换档的决定 —— 用检查更新那一发的结果记账，
    // 界面上写的"可用"才与用户按下去会发生的事是同一件事。
    final watch = Stopwatch();
    Future<void> report({
      required bool reachable,
      required int latencyMs,
      int? httpCode,
      VersionCheckResult? result,
    }) async {
      await onProbe?.call(
        probe: UpdateServerProbe(
          region: _region,
          reachable: reachable,
          latencyMs: latencyMs,
          httpCode: httpCode,
          latestVersion: result?.latestVersion,
          latestBuild: result?.latestBuild,
          downloadHost: result == null
              ? null
              : Uri.tryParse(result.downloadUrl)?.host,
        ),
      );
    }

    // 1. 尝试 API 模式（Node.js 服务器），失败后指数退避重试一次
    //    （403 系 Cloudflare 评分抖动导致，重试通常可恢复）
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        watch
          ..reset()
          ..start();
        final uri = Uri.parse('${_region.apiBase}/api/version/check').replace(
          queryParameters: {
            'version': currentVersion,
            'build': currentBuild.toString(),
            'platform': 'android',
          },
        );
        debugPrint('检查更新：请求地址 $uri（第 ${attempt + 1} 次）');

        final response = await httpClient
            .get(uri)
            .timeout(const Duration(seconds: 15));
        debugPrint('检查更新：响应状态码 ${response.statusCode}');
        if (response.statusCode == 200) {
          // 只按 UTF-8 解，不走 `response.body`（T85a：实测——没有 charset 时 `text/*`
          // 与无 content-type 的响应按 latin-1 解，`application/json` 那档才走 UTF-8。
          // CDN/反代把类型改写成 text/plain 或吃掉那个头，changelog 里的中文就会"解成功"
          // 成 mojibake 并显示到更新弹窗上）。解不出来就抛给下面那个 catch：
          // 这一发判成"检查更新异常"，而不是把坏字给用户看。
          final data = jsonDecode(
            utf8.decode(response.bodyBytes, allowMalformed: false),
          );
          if (data['code'] == 0) {
            final result = VersionCheckResult.fromJson(data['data']);
            debugPrint(
              '检查更新：最新版本 ${result.latestVersion}，hasUpdate=${result.hasUpdate}',
            );
            await report(
              reachable: true,
              latencyMs: watch.elapsedMilliseconds,
              httpCode: response.statusCode,
              result: result,
            );
            await _markChecked();
            return result;
          }
          _lastFailureKind = UpdateFailureKind.serverMessage;
          _lastError = data['message']?.toString();
        }
        // Cloudflare/CDN 拦截（Bot Fight Mode / WAF）：同一域别的路径也在同一套
        // 防护后面，重试与换路径都救不了 ⇒ 直接给出可操作提示。
        if (_isCloudflareBlocked(response.statusCode, response.headers)) {
          _lastFailureKind = UpdateFailureKind.cdnBlocked;
          _lastFailureCode = response.statusCode;
          debugPrint('检查更新：被 CDN 拦截，直接给出可操作提示');
          await report(
            reachable: false,
            latencyMs: watch.elapsedMilliseconds,
            httpCode: response.statusCode,
          );
          return null;
        }
        // 404 等非 200 状态：这一台今天给不出可用的回答，直接收尾。
        debugPrint('检查更新：API 返回 ${response.statusCode}');
        // 200 但业务码不是 0 也会走到这里：**这一台今天给不了用户可用的回答**，
        // 所以记成不可达（httpCode 仍是 200，界面上说得出"通了但答得不对"）。
        await report(
          reachable: false,
          latencyMs: watch.elapsedMilliseconds,
          httpCode: response.statusCode,
        );
        // 原来这一发之后还要去拉 `/api/version.json`（所谓“静态回退”），而服务端
        // **没有那个路由** —— 两台实测都是 Express 自己回的 `Cannot GET /api/version.json`
        // （维护者 2026-10-07 确认：故意没做）。留着它只多做一件事：让用户白等第二个 15 秒
        // 超时，然后仍然报同一个 HTTP 码。故此处直接收尾；措辞由界面按 kind 组
        // （「检查更新失败：服务器返回 HTTP N」），服务层只留状态码。
        _lastFailureKind = UpdateFailureKind.httpStatus;
        _lastFailureCode = response.statusCode;
        _lastError = 'HTTP ${response.statusCode}';
        return null;
      } catch (e) {
        // 网络异常 → 重试一次后仍失败就报这一发的原话
        debugPrint('检查更新：API 异常（第 ${attempt + 1} 次）$e');
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
        // 两发都没发出去：httpCode 留 null（"没回话"与"回了 500"不是一件事，
        // 用户在界面上要能看出该等一会还是该换一台）。
        await report(reachable: false, latencyMs: watch.elapsedMilliseconds);
        // 错误原话留给界面（与静态那发抛出来时同一份字符串）；
        // 网络异常与"服务器回了错"在界面上是两个不同的下一步。
        _lastFailureKind = UpdateFailureKind.network;
        _lastError ??= e.toString();
        return null;
      }
    }
    return null;
  }

  /// 判断 HTTP 响应是否为 Cloudflare/CDN 拦截（Bot Fight Mode / WAF 等）。
  ///
  /// Cloudflare 拦截特征：状态码 403/429 + 响应头含 `cf-ray`，或
  /// `server` 头为 cloudflare。命中时同一域别的路径也在同一套防护后面，
  /// 重试或换路径都救不了 —— 直接给出可操作提示。
  bool _isCloudflareBlocked(int statusCode, Map<String, String> headers) {
    if (statusCode != 403 && statusCode != 429) return false;
    final lower = headers.map((k, v) => MapEntry(k.toLowerCase(), v));
    return lower.containsKey('cf-ray') ||
        (lower['server']?.toLowerCase().contains('cloudflare') ?? false);
  }

  /// 比较两个语义化版本号，返回 >0 / 0 / <0
  int _compareVersions(String v1, String v2) {
    List<int> toParts(String v) => v.split('.').map((s) {
      return int.tryParse(s) ?? 0;
    }).toList();
    final parts1 = toParts(v1.isEmpty ? '0' : v1);
    final parts2 = toParts(v2.isEmpty ? '0' : v2);
    final maxLen = parts1.length > parts2.length
        ? parts1.length
        : parts2.length;
    for (int i = 0; i < maxLen; i++) {
      final p1 = i < parts1.length ? parts1[i] : 0;
      final p2 = i < parts2.length ? parts2[i] : 0;
      if (p1 > p2) return 1;
      if (p1 < p2) return -1;
    }
    return 0;
  }

  /// 获取当前设备 ABI 标识
  static String get deviceAbi {
    if (Platform.isAndroid) {
      // android-arm → armeabi-v7a, android-arm64 → arm64-v8a,
      // android-x64 → x86_64, android → 融合包
      return Platform.isAndroid ? 'arm64' : 'all'; // Flutter TARGET_PLATFORM
    }
    return 'all';
  }

  /// 获取真实设备 ABI（通过 MethodChannel 从原生获取）
  static Future<String> _getRealAbi() async {
    try {
      final abis = await AppChannels.notification.invokeMethod(
        'getSupportedAbis',
      );
      if (abis is List && abis.isNotEmpty) {
        for (final abi in abis) {
          final s = abi.toString();
          if (s.startsWith('arm64')) return 'arm64';
          if (s.startsWith('armeabi')) return 'arm32';
          if (s.startsWith('x86_64')) return 'x86_64';
        }
      }
    } catch (_) {}
    return 'arm64'; // 默认 arm64
  }

  Future<String> downloadApk(
    String downloadUrl, {
    int? totalSize,
    Function(double progress)? onProgress,
    Function()? onCancel,
    String? appName,
    String? version,
    String? notificationTitle,
  }) async {
    _lastDownloadUrl = null;
    _lastDownloadUsedGithubFallback = false;
    if (Platform.isAndroid) {
      // Android：调用系统下载器（DownloadManager），无需存储权限，
      // 后台下载不中断，通知栏自动显示进度（各品牌系统下载器接管）。
      return _downloadWithSystemDownloader(
        downloadUrl,
        totalSize: totalSize,
        onProgress: onProgress,
        appName: appName,
        version: version,
        notificationTitle: notificationTitle,
      );
    }
    // 桌面等其他平台：保持原有自实现下载（保存到临时目录）
    return _downloadLegacy(
      downloadUrl,
      totalSize: totalSize,
      onProgress: onProgress,
      onCancel: onCancel,
      appName: appName,
      version: version,
    );
  }

  /// 系统下载器（DownloadManager）下载实现。
  ///
  /// 下载源按优先级依次尝试（共三个）：
  /// 1. CDN（cdn2.fnthink.top，主源）
  /// 2. GitHub 国内加速镜像（xget.fnthink.top）
  /// 3. GitHub 官方直链（github.com）
  /// 后两个均按设备 ABI 取对应安装包。备用地址先做 HEAD 探测，
  /// 可用才交给系统下载器；主地址失败或中途失败自动切换下一个。
  /// 下载到公共 Download/FnthinkNotice 目录，返回本地文件路径；
  /// 路径获取失败时返回空字符串（安装时回退系统安装器 content uri）。
  Future<String> _downloadWithSystemDownloader(
    String downloadUrl, {
    int? totalSize,
    Function(double progress)? onProgress,
    String? appName,
    String? version,
    String? notificationTitle,
  }) async {
    final abiKey = await _getRealAbi();
    final candidates = _buildCandidateUrls(downloadUrl, version, abiKey);
    String? lastError;
    final errors = <String>[];
    for (int i = 0; i < candidates.length; i++) {
      final url = candidates[i];
      if (i > 0) {
        // 备用地址先探测可用性，避免系统下载器进入失败态
        final ok = await _probeUrl(url);
        if (!ok) {
          errors.add('$url → 探测不可用');
          debugPrint('系统下载器：备用地址不可用，跳过 $url');
          continue;
        }
      }
      final fileName =
          '${appName ?? 'noticeTransmit'}_${version ?? 'update'}'
          '${i == 0 ? '' : '_retry$i'}.apk';
      try {
        final path = await _downloadSingleWithSystem(
          url,
          fileName: fileName,
          version: version,
          onProgress: onProgress,
          notificationTitle: notificationTitle,
        );
        _lastDownloadUrl = url;
        _lastDownloadUsedGithubFallback = i > 0;
        return path;
      } catch (e) {
        errors.add('$url → $e');
        lastError = e.toString();
        debugPrint('系统下载器：地址 $url 失败 - $e');
      }
    }
    if (errors.isNotEmpty) {
      debugPrint('下载源全部失败，明细：\n${errors.join('\n')}');
    }
    throw UpdateFailureException(
      UpdateFailure.allUrlsFailed,
      detail: lastError,
    );
  }

  /// 使用系统下载器下载单个地址并轮询进度，失败时抛异常
  Future<String> _downloadSingleWithSystem(
    String downloadUrl, {
    required String fileName,
    String? version,
    Function(double progress)? onProgress,
    String? notificationTitle,
  }) async {
    final id = await AppChannels.notification.invokeMethod(
      'startSystemDownload',
      {
        'url': downloadUrl,
        'fileName': fileName,
        'title': notificationTitle ?? '',
      },
    );
    if (id == null || id.toString().isEmpty) {
      throw const UpdateFailureException(UpdateFailure.downloaderStartFailed);
    }
    _lastDownloadId = id.toString();

    // DownloadManager 状态码：1 等待 / 2 下载中 / 4 暂停 / 8 完成 / 16 失败
    const statusSuccessful = 8;
    const statusFailed = 16;

    var lastProgress = -1.0;
    while (true) {
      await Future.delayed(const Duration(milliseconds: 600));
      Map<Object?, Object?> info;
      try {
        info = await AppChannels.notification.invokeMethod(
          'getSystemDownloadProgress',
          {'downloadId': _lastDownloadId},
        ) as Map<Object?, Object?>;
      } catch (e) {
        throw const UpdateFailureException(UpdateFailure.progressQueryFailed);
      }
      final status = (info['status'] as int?) ?? -1;
      if (status == statusSuccessful) {
        onProgress?.call(1.0);
        final path = await _getSystemDownloadedPath();
        await _recordPendingApk(path ?? '', version);
        return path ?? '';
      }
      if (status == statusFailed) {
        final reason = (info['reason'] as int?) ?? 0;
        final reasonText = info['reasonText']?.toString() ?? '';
        debugPrint(
          '系统下载器失败：$downloadUrl status=$status reason=$reason($reasonText)'
          '${await _httpStatusDiagnosis(downloadUrl)}',
        );
        throw UpdateFailureException(
          UpdateFailure.downloaderFailed,
          detail: reasonText.isEmpty ? null : reasonText,
        );
      }
      final progress = ((info['progress'] as num?) ?? 0).toDouble();
      if (progress != lastProgress) {
        lastProgress = progress;
        onProgress?.call(progress);
      }
    }
  }

  /// 构建下载候选 URL 列表（按优先级排序，共三个下载源）：
  /// 1. CDN 主地址（cdn2.fnthink.top，version.json 下发，已按 ABI 匹配）
  /// 2. GitHub 国内加速镜像（xget.fnthink.top，按设备 ABI 取包）
  /// 3. GitHub 官方直链（github.com，按设备 ABI 取包）
  List<String> _buildCandidateUrls(
    String downloadUrl,
    String? version,
    String abiKey,
  ) {
    final urls = <String>[];
    void add(String u) {
      final s = u.trim();
      if (s.isNotEmpty && !urls.contains(s)) urls.add(s);
    }

    add(downloadUrl);
    // 镜像上的那一份与 CDN 主地址是**同一个文件**，所以沿用主地址的文件名 ——
    // 不再按 `abiKey` 猜一个 `notice_<平台>_<版本>.apk`：归档名的规则改过一次
    // （T66 加构件号，2026-12-05 又回到只有版本号），猜出来的名字每次都在改口径的
    // 那一天变成 404，而这条只在 CDN 挂掉时才走到。
    for (final mirror in buildMirrorApkUrls(
      downloadUrl: downloadUrl,
      version: version,
      serverUrl: _region.apiBase,
      mirrorBases: [_githubMirrorUrl, _githubDirectUrl],
    )) {
      add(mirror);
    }
    return urls;
  }

  /// 读服务端那条地理回读（T96 片2，`GET /api/version/region`）。
  ///
  /// **fail-closed**：非 200 / 业务码不是 0 / 没有 `country` 字段 —— 一律回 `null`（=「不知道」）。
  /// 拿到 null 的调用方要**回落**另一套判据（时延实测），不许拿「没读到」当「读到国际档」：
  /// 那一下会把一台大陆设备钉在默认那一台上，而界面上看不出它其实是被猜的。
  ///
  /// 问的是默认那一档那台（片1b 之后服务端只在部署声明了信任时才回国家码，
  /// 而两台各自部署、各自声明 —— 问哪台都行，问默认那台少一次可能的跨洋请求）。
  Future<String?> fetchRegionCountry({
    UpdateServerRegion region = UpdateServerRegion.defaultRegion,
    Duration timeout = const Duration(seconds: 4),
    http.Client? client,
  }) async {
    final httpClient = client ?? _updateHttpClient;
    try {
      final response = await httpClient
          .get(Uri.parse('${region.apiBase}/api/version/region'))
          .timeout(timeout);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: false),
      );
      if (data is! Map || data['code'] != 0) return null;
      final payload = data['data'];
      if (payload is! Map) return null;
      return payload['country']?.toString();
    } catch (_) {
      // 连不上 / 超时 / 体不是 JSON —— 全都是「不知道」。这里不记账也不报错：
      // 这一发只是选档的第一步，失败的自然结果是走第二步（时延实测），而不是让用户看见一条错误。
      return null;
    }
  }

  /// 主动探一台更新服务器（T95：打开「更新服务器」那一页时两台各探一次）。
  ///
  /// ⚠ 走**检查更新同一条路**：同一个 http 客户端（`PinnedHttpClient` 那层浏览器 UA 是
  ///   防 Cloudflare 403 的）、同一个 `/api/version/check`。换 UA、换路径（比如去问
  ///   `/health`）探出来的"可用/不可用"与用户按下去会发生的事不是同一件事，
  ///   而这一页的结论是拿去替用户换档的。
  /// ⚠ 问的是**极低的版本号**（`0.0.0+0`）：这样这台必然回答"有更新"，于是同一发里
  ///   多读到两件真话——它报告的最新版、它下发的安装包落在哪个 CDN。
  ///   两台的 `version.json` 是各自部署的那一份（同一份代码、两份数据文件），会漂；
  ///   漂了的时候界面上只有这一格看得见。
  /// ⚠ 探测**不读也不写** `_lastError`、不 `_markChecked`：它不是"检查过更新"，
  ///   把 24 小时那一档的时钟拨了会让真正的自动检查少跑一次。
  Future<UpdateServerProbe> probeUpdateServer(
    UpdateServerRegion region, {
    Duration timeout = const Duration(seconds: 6),
    http.Client? client,
  }) async {
    final httpClient = client ?? _updateHttpClient;
    final watch = Stopwatch()..start();
    try {
      final uri = Uri.parse('${region.apiBase}/api/version/check').replace(
        queryParameters: {
          'version': '0.0.0',
          'build': '0',
          'platform': 'android',
        },
      );
      final response = await httpClient.get(uri).timeout(timeout);
      final latency = watch.elapsedMilliseconds;
      if (response.statusCode != 200) {
        return UpdateServerProbe(
          region: region,
          reachable: false,
          latencyMs: latency,
          httpCode: response.statusCode,
        );
      }
      final data = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: false),
      );
      final payload = data is Map && data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : const <String, dynamic>{};
      final downloads = payload['downloads'];
      final asset = downloads is Map && downloads.isNotEmpty
          ? (downloads['all'] ?? downloads.values.first)?.toString()
          : null;
      return UpdateServerProbe(
        region: region,
        // 200 但业务码不是 0：这一台今天给不了可用的回答（与 checkUpdate 同一判据，
        // 两处分两套口径就会长成"徽标绿着但更新失败"那种查不出来的现象）。
        reachable: data is Map && data['code'] == 0,
        latencyMs: latency,
        httpCode: response.statusCode,
        latestVersion: payload['latestVersion']?.toString(),
        latestBuild: int.tryParse(payload['latestBuild']?.toString() ?? ''),
        downloadHost: asset == null ? null : Uri.tryParse(asset)?.host,
      );
    } catch (e) {
      debugPrint('探测更新服务器：${region.apiHost} → $e');
      return UpdateServerProbe(
        region: region,
        reachable: false,
        latencyMs: watch.elapsedMilliseconds,
      );
    }
  }

  /// HEAD 探测 URL 是否可下载（返回 true 表示 HTTP 200）。
  /// 失败时打印状态码与关键响应头，便于排查 404 等下载源问题。
  Future<bool> _probeUrl(String url) async {
    try {
      final response = await _updateHttpClient
          .send(http.Request('HEAD', Uri.parse(url)))
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) return true;
      debugPrint(
        '探测下载源失败：$url → HTTP ${response.statusCode} '
        'content-type=${response.headers['content-type'] ?? '-'} '
        'content-length=${response.headers['content-length'] ?? '-'}',
      );
      return false;
    } catch (e) {
      debugPrint('探测下载源异常：$url → $e');
      return false;
    }
  }

  /// 对下载地址做一次 HEAD 请求，返回 HTTP 状态码与关键响应头诊断信息。
  /// 用于系统下载器失败后补充打印，定位是 404 / 重定向 / 限流等问题。
  Future<String> _httpStatusDiagnosis(String url) async {
    try {
      final response = await _updateHttpClient
          .send(http.Request('HEAD', Uri.parse(url)))
          .timeout(const Duration(seconds: 6));
      final headers = response.headers;
      return '；HTTP ${response.statusCode} '
          'content-type=${headers['content-type'] ?? '-'} '
          'content-length=${headers['content-length'] ?? '-'} '
          'location=${headers['location'] ?? '-'} '
          'server=${headers['server'] ?? '-'}';
    } catch (e) {
      return '；HTTP 请求异常 $e';
    }
  }

  Future<String?> _getSystemDownloadedPath() async {
    try {
      final path = await AppChannels.notification.invokeMethod(
        'getDownloadedApkPath',
        {'downloadId': _lastDownloadId},
      );
      return path?.toString();
    } catch (_) {
      return null;
    }
  }

  /// 自实现下载（仅非 Android 平台使用）
  Future<String> _downloadLegacy(
    String downloadUrl, {
    int? totalSize,
    Function(double progress)? onProgress,
    Function()? onCancel,
    String? appName,
    String? version,
  }) async {
    // 优先公共下载目录，失败时回退到应用私有目录
    late String downloadDirPath;
    try {
      downloadDirPath = await resolveDownloadDir();
    } catch (_) {
      final appDir = await getApplicationDocumentsDirectory();
      downloadDirPath = '${appDir.path}/downloads';
    }

    final downloadsDir = Directory(downloadDirPath);
    if (!await downloadsDir.exists()) {
      await downloadsDir.create(recursive: true);
    }

    final fileName = 'app_update_${DateTime.now().millisecondsSinceEpoch}.apk';
    final savePath = '${downloadsDir.path}/$fileName';
    final file = File(savePath);

    await _cleanupOldApks(downloadsDir);

    final urls = _buildDownloadUrls(downloadUrl, appName, version);

    for (int i = 0; i < urls.length; i++) {
      try {
        final url = urls[i];
        debugPrint('下载APK：尝试 $url');

        var fileTotalSize = totalSize ?? 0;

        final response = await _updateHttpClient.send(
          http.Request('GET', Uri.parse(url)),
        );

        if (response.statusCode != 200) {
          if (i < urls.length - 1) {
            debugPrint('下载APK：地址 $url 返回 ${response.statusCode}，尝试下一个');
            continue;
          }
          throw UpdateFailureException(
            UpdateFailure.httpStatus,
            status: response.statusCode,
          );
        }

        if (fileTotalSize == 0) {
          fileTotalSize = response.contentLength ?? 0;
        }
        final clHeader = response.headers['content-length'];
        if (fileTotalSize == 0 && clHeader != null) {
          fileTotalSize = int.tryParse(clHeader) ?? 0;
        }

        var received = 0;
        // 使用 RandomAccessFile 异步写入，避免 sync I/O 阻塞
        final raf = await file.open(mode: FileMode.write);
        try {
          await for (final bytes in response.stream) {
            await raf.writeFrom(bytes);
            received += bytes.length;
            if (fileTotalSize > 0 && onProgress != null) {
              onProgress(received / fileTotalSize);
            }
          }
        } finally {
          await raf.close();
        }

        debugPrint('下载APK：成功，路径 $savePath');
        _lastDownloadUrl = downloadUrl;
        _lastDownloadUsedGithubFallback = false;
        await _recordPendingApk(savePath, version);
        return savePath;
      } catch (e) {
        debugPrint('下载APK：地址 ${urls[i]} 失败 - $e');
        // 清理未完成的文件
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
        if (i < urls.length - 1) {
          debugPrint('下载APK：尝试下一个地址');
        } else {
          rethrow;
        }
      }
    }

    throw const UpdateFailureException(UpdateFailure.allUrlsFailed);
  }

  List<String> _buildDownloadUrls(
    String downloadUrl,
    String? appName,
    String? version,
  ) {
    final urls = <String>[];

    if (downloadUrl.isNotEmpty) {
      urls.add(_getFullUrl(downloadUrl));
    }

    // 镜像上的那一份与 CDN 主地址是同一个文件 ⇒ 沿用主地址的文件名，不猜名字。
    // `appName` 这一枚闸门保持原样（它代表"这台确实配过应用名"，缺时原本就不走回退）。
    urls.addAll(
      buildMirrorApkUrls(
        downloadUrl: downloadUrl,
        version: version,
        serverUrl: _region.apiBase,
        mirrorBases: [_githubMirrorUrl],
        skip: appName == null,
      ),
    );

    return urls;
  }

  /// 安装前完整性校验（P0 安全加固）：下载包签名必须与当前应用签名一致。
  ///
  /// 可信根 = 本机已安装应用的签名证书，独立于任何分发服务器 ——
  /// 即使更新服务器被入侵、镜像被投毒或 CDN 被劫持，非本项目签名密钥
  /// 签署的安装包也会被拒绝安装（攻击者无法伪造他人密钥的签名）。
  /// 校验失败时删除安装包，防止用户后续绕过 App 误装。
  Future<UpdateInstallBlock?> _verifyApkSignature(String filePath) async {
    try {
      final result = await AppChannels.notification.invokeMethod(
        'verifyApkSignature',
        {'filePath': filePath},
      );
      if (result is Map && result['valid'] == true) return null;
      final detail = result is Map ? (result['detail']?.toString() ?? '') : '';
      debugPrint('更新包完整性校验未通过: $detail');
      // 删除被判定不可信的安装包，避免用户绕过 App 后误装
      try {
        final file = File(filePath);
        if (await file.exists()) await file.delete();
        await _clearPendingApkRecord();
      } catch (_) {}
      return detail.isNotEmpty
          ? UpdateInstallBlock(
              UpdateInstallBlockReason.integrityFailed,
              nativeDetail: detail,
            )
          : const UpdateInstallBlock(UpdateInstallBlockReason.integrityFailed);
    } catch (e) {
      debugPrint('完整性校验调用失败（按校验不通过处理）: $e');
      // 原生校验通道不可用时安全优先：拒绝安装
      return const UpdateInstallBlock(UpdateInstallBlockReason.unverifiable);
    }
  }

  Future<void> _clearPendingApkRecord() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKeyPendingApkPath);
      await prefs.remove(_prefsKeyPendingApkVersion);
    } catch (_) {}
  }

  /// 从 GitHub 兜底源同一目录读 `sha256sums.txt`，取本次下载那一份的期望值。
  ///
  /// 不能沿用 `version.json` 的 sha256：那一份是按**发版脚本本地构建**回填的，
  /// 而 Release 上的包由 CI 构建（2026-11-21 实测 v1.6.7 arm64 差 97 字节）；
  /// 两个文件不同源，sha 必然对不上，N3 会把正常兜底误判成"损坏"。
  /// 清单读不到 ⇒ 回 null（调用方跳过 sha，签名校验仍 fail-closed）。
  Future<String?> _fallbackExpectedSha256(String abi) async {
    final apkUrl = _lastDownloadUrl;
    if (apkUrl == null || apkUrl.isEmpty) return null;
    final manifestUrl = checksumManifestUrlFor(apkUrl);
    if (manifestUrl == null) return null;
    try {
      final response = await _updateHttpClient
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) {
        debugPrint('兜底源校验清单不可用（HTTP ${response.statusCode}），跳过 sha256');
        return null;
      }
      // 清单是纯 ASCII 文本：坏字节按异常处理（catch 里跳过 sha），
      // 不用 allowMalformed 把错误静默替换掉（T85a 守卫）。
      return pickSha256ForAsset(
        utf8.decode(response.bodyBytes),
        assetName: apkAssetNameOf(apkUrl) ?? '',
        abi: abi,
      );
    } catch (e) {
      debugPrint('兜底源校验清单读取失败（跳过 sha256，签名兜底）: $e');
      return null;
    }
  }

  /// 安装前传输层完整性校验（N3）：安装包 sha256 必须与 version.json 下发的
  /// 期望值一致（按设备 ABI 取对应字段）。
  ///
  /// 定位：签名校验是**可信根**（独立于分发服务器），sha256 是**附加层**——
  /// 防 CDN 传输损坏与传输途中篡改（签名校验前执行，双重防线）。
  /// 行为约定：
  /// - 期望值缺失（旧服务端数据未含 sha256 字段）→ **跳过校验**（兼容性优先，
  ///   签名校验仍会执行）；
  /// - 不匹配 → 与签名失败同等处理：删除安装包 + 清 pending 记录 + 阻止安装；
  /// - 校验通道异常 → 跳过 sha256（签名校验 fail-closed 兜底，可信根不受影响）。
  Future<UpdateInstallBlock?> _verifyFileSha256(
    String filePath,
    String expectedSha256,
  ) async {
    final expected = expectedSha256.toLowerCase().trim();
    if (expected.isEmpty) return null; // 无期望值：跳过（兼容旧数据）
    try {
      final actual = await AppChannels.notification.invokeMethod(
        'computeFileSha256',
        {'filePath': filePath},
      );
      final actualHex = actual?.toString().toLowerCase().trim() ?? '';
      if (actualHex == expected) return null;
      debugPrint('更新包 sha256 校验未通过: expected=$expected actual=$actualHex');
      // 与签名失败同等处理：删除被判定损坏的安装包，避免用户绕过 App 误装
      try {
        final file = File(filePath);
        if (await file.exists()) await file.delete();
        await _clearPendingApkRecord();
      } catch (_) {}
      return const UpdateInstallBlock(
        UpdateInstallBlockReason.checksumMismatch,
      );
    } catch (e) {
      debugPrint('sha256 校验调用失败（跳过，签名校验兜底）: $e');
      return null;
    }
  }

  Future<bool> installApk(
    String filePath, {
    Map<String, String> sha256ByAbi = const {},
    VersionCheckResult? update,
  }) async {
    _lastInstallBlock = null;
    // T203：待读的那一份日志**只在这里**落盘 —— 此刻本机还是旧版本，
    // 按「versionName + build」判这一发到底有没有升级，patch 和 build 更新都算。
    // 落不下只少弹一次，不许因此把安装这一发挡掉。
    try {
      await stageWhatsNewChangelog(
        prefs: await SharedPreferences.getInstance(),
        fromVersion: _currentVersion,
        fromBuild: _currentBuild,
        update: update,
      );
    } catch (e) {
      debugPrint('落盘待读更新日志失败: $e');
    }
    try {
      if (Platform.isAndroid) {
        final status = await Permission.requestInstallPackages.request();
        if (!status.isGranted) {
          openAppSettings();
          return false;
        }
        // N3 传输层校验：本地路径可算时先比对 sha256（签名校验前执行）
        if (filePath.isNotEmpty) {
          final abi = await _getRealAbi();
          // 兜底源是 CI 构建的另一个文件，与 version.json 那一份不是逐字节相同
          // ⇒ 拿 CDN 的 sha 判它必然误拦；改读同一 Release 的 sha256sums.txt。
          // 清单缺席/读不到则跳过 sha（签名校验仍是 fail-closed 的可信根）。
          final expected = _lastDownloadUsedGithubFallback
              ? await _fallbackExpectedSha256(abi) ?? ''
              : (sha256ByAbi[abi] ?? sha256ByAbi['all'] ?? '');
          if (expected.isNotEmpty) {
            final blockReason = await _verifyFileSha256(filePath, expected);
            if (blockReason != null) {
              _lastInstallBlock = blockReason;
              return false;
            }
          }
        }
        // P0 安全加固：本地路径场景在安装前强制校验（content uri 场景
        // 由原生 installSystemDownload 内部校验，两条路径均不可绕过）。
        if (filePath.isNotEmpty) {
          final blockReason = await _verifyApkSignature(filePath);
          if (blockReason != null) {
            _lastInstallBlock = blockReason;
            return false;
          }
        }
        // 系统下载器下载的文件：本地路径获取失败时（如 content uri 无法转路径），
        // 由原生通过系统安装器直接安装（原生侧会先校验暂存副本的签名与版本）。
        if (filePath.isEmpty && _lastDownloadId != null) {
          final res = await AppChannels.notification.invokeMethod(
            'installSystemDownload',
            {'downloadId': _lastDownloadId},
          );
          // 兼容原生返回格式：Map {ok, detail}（原生透传双语失败原因）或旧版 bool
          final ok = res is Map ? res['ok'] == true : res == true;
          if (!ok) {
            // detail 来自原生 I18n（随 App 语言），缺失时用 Dart 侧双语回退
            final detail = res is Map ? res['detail']?.toString() ?? '' : '';
            _lastInstallBlock = detail.isNotEmpty
                ? UpdateInstallBlock(
                    UpdateInstallBlockReason.integrityFailed,
                    nativeDetail: detail,
                  )
                : const UpdateInstallBlock(
                    UpdateInstallBlockReason.integrityFailed,
                  );
          }
          return ok;
        }
      }
      final result = await OpenFilex.open(
        filePath,
        type: 'application/vnd.android.package-archive',
      );

      // 不再使用脆弱的定时删除；安装包路径已记录，下次启动时
      // 若检测到版本已升级，会由 _cleanupInstalledApk 自动删除。
      return result.type == ResultType.done;
    } catch (e) {
      return false;
    }
  }

  /// 首启那一句的正文（null = 什么都不弹）。判据全在 [pickWhatsNewChangelog]（纯函数）。
  ///
  /// ⚠ `kWhatsNewAutoPopup == false` 时这里**直接回 null**：维护者把这一版的主动弹关掉了
  /// （发版前拍板，见 base.md §10.2 步骤 8.1），但「更多 → 更新内容」那一行走
  /// [readWhatsNewEntry]，不受这一枚影响。
  Future<String?> readWhatsNewChangelog({required Locale locale}) async {
    if (!kWhatsNewAutoPopup) {
      debugPrint('本版关闭了升级后首启主动弹（kWhatsNewAutoPopup=false），跳过');
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final detailed = pickWhatsNewChangelog(
      pendingVersion: prefs.getString(kWhatsNewVersionKey),
      changelogZh: prefs.getString(kWhatsNewZhKey),
      changelogEn: prefs.getString(kWhatsNewEnKey),
      shownVersion: prefs.getString(kWhatsNewShownKey),
      currentVersion: currentIdentity,
      // ⚠ 必须把 versionName 一并交出去：待读那一份是**旧版本**落的盘，
      // 1.6.10 及更早只写 versionName（见 [whatsNewSameVersion] 的实测说明）。
      currentVersionName: _currentVersion,
      locale: locale,
    );
    if (detailed == null) return null;
    return pickWhatsNewPopupText(detailed, locale: locale);
  }

  /// 「更多 → 更新内容」那一行的正文（null = 本机没有这一版可看的更新内容）。
  ///
  /// 与首启那一枚**同源同判据**（同一个纯函数、同一份落盘），只少两条闸：
  /// ① 不看「弹过没有」——这一行本来就是随时可看的；
  /// ② 不看 [kWhatsNewAutoPopup]——关掉主动弹不等于把内容也藏起来。
  /// 「装的不是落盘那一版」「两份都空白」这两条仍然成立 ⇒ 不会拿别的版本的日志凑数。
  Future<String?> readWhatsNewEntry({required Locale locale}) async {
    final prefs = await SharedPreferences.getInstance();
    return pickWhatsNewChangelog(
      pendingVersion: prefs.getString(kWhatsNewVersionKey),
      changelogZh: prefs.getString(kWhatsNewZhKey),
      changelogEn: prefs.getString(kWhatsNewEnKey),
      shownVersion: prefs.getString(kWhatsNewShownKey),
      currentVersion: currentIdentity,
      currentVersionName: _currentVersion,
      locale: locale,
      skipShownGate: true,
    );
  }

  /// 弹过就记这一版的身份（versionName+build，不是布尔）：每次升级都还能再弹一次。
  Future<void> markWhatsNewShown(String identity) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kWhatsNewShownKey, identity);
  }

  /// 记录本次下载的安装包路径与目标版本，供更新完成后自动清理
  Future<void> _recordPendingApk(String path, String? version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKeyPendingApkPath, path);
      if (version != null && version.isNotEmpty) {
        await prefs.setString(_prefsKeyPendingApkVersion, version);
      } else {
        await prefs.remove(_prefsKeyPendingApkVersion);
      }
    } catch (e) {
      debugPrint('记录待安装APK失败: $e');
    }
  }

  Future<void> _cleanupOldApks(Directory downloadsDir) async {
    try {
      final files = downloadsDir.listSync().whereType<File>().toList();
      files.sort(
        (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
      );
      for (int i = 1; i < files.length; i++) {
        await files[i].delete();
        debugPrint('清理旧APK文件: ${files[i].path}');
      }
    } catch (e) {
      debugPrint('清理旧APK文件失败: $e');
    }
  }

  /// 把服务端下发的相对地址补成绝对地址（用**当前这一档**的 apiBase）。
  ///
  /// 原来这里是第二条"怎么补"的实现（`startsWith('http')` 那一段自己写了一遍），
  /// 与 `update_download_urls.dart` 里的 `absoluteUpdateUrl` 同一件事两份 ——
  /// 换成复用那一枚，档位这件事就只剩"从哪台补"这一个变量。
  String _getFullUrl(String url) =>
      absoluteUpdateUrl(url, serverUrl: _region.apiBase);

  Future<void> setIgnoredVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKeyIgnoredVersion, version);
  }

  Future<String?> getIgnoredVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefsKeyIgnoredVersion);
  }
}

/// T61 更新流双语：**按软件语言只显示一种**，取不到英文那一份就回退中文。
///
/// 为什么不返回"两段拼起来"：混排的更新日志读起来像半成品，而英文用户拿到一整段中文
/// 又等于没做 —— 两种都比"英文系统显示英文、这一版没写英文就显示中文"更差。
/// ⚠ 这里判的是**软件语言**（应用实际用的那个 locale），不是系统语言：
/// 用户在设置里切过语言之后，系统语言与软件语言就是两件事。
String pickUpdateChangelog({
  required String zh,
  required String en,
  required Locale locale,
}) {
  if (locale.languageCode != 'en') return zh;
  final trimmed = en.trim();
  // 空白也算"没有"：服务端可能存下一个空串或几个换行，那不是一段说明。
  return trimmed.isEmpty ? zh : trimmed;
}

/// 更新日志的**显示文本**：把 CRLF 与字面量 `\n` 统一成真换行。
///
/// 服务端历史上把换行存成 JSON 里的字面量 `\n`（两个字符），旧界面在渲染前才替换。
/// 现在摘要与全文都要读同一份 → 这一句就是唯一作者，别在两处各 replace 一次。
String normalizeUpdateChangelog(String raw) =>
    raw.replaceAll('\r\n', '\n').replaceAll('\\n', '\n');

/// 首屏摘要：按行取前 [maxLines] 条**非空**行（T169）。
///
/// 不替服务端识别"标题行"：日志的写法是那一侧的自由，猜哪一行是标题只会在下一版
/// 换写法时静默丢内容。取前几条非空行是唯一不需要猜的规则。
List<String> updateChangelogSummary(String raw, {int maxLines = 4}) {
  return normalizeUpdateChangelog(raw)
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .take(maxLines)
      .toList(growable: false);
}

/// 摘要之外还有没有内容（决定要不要画「查看完整更新内容」）。
bool updateChangelogHasMore(String raw, {int maxLines = 4}) {
  final total = normalizeUpdateChangelog(raw)
      .split('\n')
      .where((line) => line.trim().isNotEmpty)
      .length;
  return total > maxLines;
}

/// T203「这次更新带来了什么」那一份**待读**日志的三个键。
///
/// 为什么是"升级前落盘"而不是"装完再联网查一次"：查回来的是**最新**版的日志，用户隔两天
/// 打开就可能读到"下一次的更新" —— 那是一句不实陈述（roadmap T203 把那一档否了）。
/// 侧载／外部链接下载的那批拿不到这三枚键 ⇒ 默认什么都不弹（不许弹空壳）。
const String kWhatsNewVersionKey = 'whats_new_version';
const String kWhatsNewZhKey = 'whats_new_changelog_zh';
const String kWhatsNewEnKey = 'whats_new_changelog_en';

/// 弹过之后记的是**版本身份**（versionName+build）而不是布尔（与主备引导那枚同一条纪律）：
/// 每次升级都还能再弹一次，包括同一 versionName 的 build 级更新。
const String kWhatsNewShownKey = 'whats_new_shown_version';

/// 「这次更新」的身份：versionName + build。
///
/// 只记 versionName 会把 1.6.10+188 → 1.6.10+189 误判成「这一版已经弹过」；
/// build 缺失时退回 versionName，兼容没有 latestBuild 的老服务端数据。
String whatsNewIdentity(String version, int build) {
  final v = version.trim();
  return build > 0 ? '$v+$build' : v;
}

/// 本版升级后首启「更新内容」弹窗的一句话文案（发版前拍板，见 base.md §10.2 步骤 8.1）。
///
/// 只影响首启弹窗这一处；「更多 → 更新内容」仍读完整的 `update.md` 条目。
/// 两项都留空 = 弹窗直接展示完整日志的默认摘要（与旧版一致）。
const String kWhatsNewBriefZh =
    '新增 L1/L2/L3 远程控制与旁路唤醒，并修复通知转发稳定性问题；升级后请将位置开关关闭再重新打开，完成「始终允许」后台定位授权。';
const String kWhatsNewBriefEn =
    'Added L1/L2/L3 remote control and bypass wake, with notification forwarding stability fixes; after upgrading, toggle Location off and on again to grant background location ("Allow all the time").';

/// 本版是否在升级后首启**主动**弹「这次更新带来了什么」。
///
/// **拍板口径与流程见 base.md §10.2 步骤 8.1**：发版前由助手给这一版更新内容做一份更简洁的
/// 总结，维护者确认「可行否」并同时拍板这一版弹不弹 —— 弹 = 保持 `true`；不弹 = 改成 `false`
/// 再构建。**不弹只关掉「主动弹」这一半**，「更多 → 更新内容」那一行照常可看
/// （[AppUpdateManager.readWhatsNewEntry] 不看这一枚）。
///
/// ⚠ 为什么是**编译期常量**而不是服务端字段：落盘发生在**旧版本**确认安装的那一刻
/// （[stageWhatsNewChangelog] 在 [AppUpdateManager.installApk] 里），而「弹不弹」是
/// **新版本**首启时才判的 —— 服务端字段要生效得让旧客户端认得它，而旧客户端不认；
/// 常量则天然跟着新包走，一版一个决定，不会被上一版的数据污染。
const bool kWhatsNewAutoPopup = true;

/// 记下来的那一枚（待读身份 / 已弹身份）与本机这一版是不是**同一版**。
///
/// ⚠⚠ 1.6.11 起待读身份是 `versionName+build`，但 **1.6.10 及更早的客户端落盘时只写
/// versionName**（那一版的 [stageWhatsNewChangelog] 是 `update.latestVersion.trim()`）——
/// 而落盘那一发恰恰跑在**旧版本**上（安装那一刻本机装的还是旧的）。
/// 也就是说 1.6.10 → 1.6.11 这一次升级：待读值是 `1.6.11`，本机身份是 `1.6.11+190`，
/// 只按身份逐字比就**永远对不上** ⇒ 「1.6.11 必须弹」会静默落空（发版前读 v1.6.10 源码
/// 实测出来的，不是推断）。「已弹」那一枚同理：新旧客户端写法不同。
/// 故两种形态都认；其余一律判成「不是这一版」（宁可什么都不弹，也不拿别的版本的日志凑数）。
bool whatsNewSameVersion(
  String? recorded, {
  required String currentIdentity,
  String? currentVersionName,
}) {
  final value = recorded?.trim() ?? '';
  if (value.isEmpty) return false;
  if (value == currentIdentity.trim()) return true;
  final name = currentVersionName?.trim() ?? '';
  return name.isNotEmpty && value == name;
}

/// 「这次更新带来了什么」的**唯一写入点**（T203；守卫钉这一处）。
///
/// 此刻本机装的还是旧版本，所以「目标身份 ≠ 本机身份」在这里判得准。
/// 每次真正升级都落盘：patch（1.6.9→1.6.10）和 build 级（1.6.10+188→+189）都算，
/// 不再只认 major/minor。返回**有没有真的落**，让调用方能留一行痕迹。
/// `update` 为 null / `hasUpdate == false` = 不是从「检查更新→确认安装」那条路来的，照原样不落。
Future<bool> stageWhatsNewChangelog({
  required SharedPreferences prefs,
  required String fromVersion,
  required int fromBuild,
  required VersionCheckResult? update,
}) async {
  if (update == null || !update.hasUpdate) return false;
  final targetIdentity = whatsNewIdentity(
    update.latestVersion,
    update.latestBuild,
  );
  final currentIdentity = whatsNewIdentity(fromVersion, fromBuild);
  if (targetIdentity == currentIdentity) return false;
  // 两份都是空白 ⇒ 落进去就是一句空话，首启那一枚会弹成空壳。
  if (normalizeUpdateChangelog(update.changelog).trim().isEmpty &&
      normalizeUpdateChangelog(update.changelogEn).trim().isEmpty) {
    return false;
  }
  await prefs.setString(kWhatsNewVersionKey, targetIdentity);
  await prefs.setString(kWhatsNewZhKey, update.changelog);
  await prefs.setString(kWhatsNewEnKey, update.changelogEn);
  return true;
}

/// 首启弹窗展示的正文：有本版一句话文案（[kWhatsNewBriefZh]/[kWhatsNewBriefEn]）
/// 就只给这一句；否则回落到完整日志的默认摘要。语言裁决仍复用
/// [pickUpdateChangelog]（英文缺省回落中文），不在界面重写第二份。
String pickWhatsNewPopupText(
  String detailed, {
  required Locale locale,
  String briefZh = kWhatsNewBriefZh,
  String briefEn = kWhatsNewBriefEn,
}) {
  final brief = normalizeUpdateChangelog(
    pickUpdateChangelog(zh: briefZh, en: briefEn, locale: locale),
  ).trim();
  return brief.isEmpty ? detailed : brief;
}

/// 首启该不该弹、弹什么（返回 null = **什么都不弹**，不许弹空壳）。
///
/// 三条判据各自都在防一句不实陈述：
/// ① 没有待读日志（侧载／没走过那次确认安装）⇒ 无话可说；
/// ② 落盘的身份（versionName+build）与本机现在装的这版**对不上** ⇒ 那份日志说的不是"这次更新"
///    （后来又升了一版，或那一次压根没装上去）—— 判据在 [whatsNewSameVersion]，
///    它同时认 1.6.10 及更早客户端只落 versionName 的那一形态（否则 1.6.11 那次升级永远对不上）；
/// ③ 这一版已经弹过 ⇒ 别把"一次性"变成每次启动。
///
/// [currentVersionName] 给的是本机 versionName（与 [currentVersion] 那个身份并列）；
/// [skipShownGate] 只给「更多 → 更新内容」那一行用（那一行随时可看，不受"弹过没有"限制）。
String? pickWhatsNewChangelog({
  required String? pendingVersion,
  required String? changelogZh,
  required String? changelogEn,
  required String? shownVersion,
  required String currentVersion,
  String? currentVersionName,
  required Locale locale,
  bool skipShownGate = false,
}) {
  final pending = pendingVersion?.trim() ?? '';
  if (pending.isEmpty) return null;
  if (!whatsNewSameVersion(
    pending,
    currentIdentity: currentVersion,
    currentVersionName: currentVersionName,
  )) {
    return null;
  }
  if (!skipShownGate &&
      whatsNewSameVersion(
        shownVersion,
        currentIdentity: currentVersion,
        currentVersionName: currentVersionName,
      )) {
    return null;
  }
  final text = normalizeUpdateChangelog(
    pickUpdateChangelog(
      zh: changelogZh ?? '',
      en: changelogEn ?? '',
      locale: locale,
    ),
  ).trim();
  return text.isEmpty ? null : text;
}

class VersionCheckResult {
  final bool hasUpdate;
  final String latestVersion;
  final int latestBuild;
  final bool forceUpdate;
  final String changelog;

  /// T61 更新流双语：英文那一份。**空串 = 服务端没有这一版**（老数据），
  /// 界面按"取不到回退中文"处理，不是缺陷。中文那一份保持原样不动 ——
  /// 老包读的是它，把它改成对象的话它们 `toString()` 会显示 `{zh=…}`。
  final String changelogEn;

  final String downloadUrl;
  final int fileSize;
  final String minSupportedVersion;
  final Map<String, String> downloads;

  /// 各架构安装包的期望 sha256（N3 传输层校验；64 位小写十六进制）。
  /// 旧服务端数据无此字段时为空 —— installApk 跳过 sha256 校验（签名校验兜底）。
  final Map<String, String> sha256;

  VersionCheckResult({
    required this.hasUpdate,
    required this.latestVersion,
    required this.latestBuild,
    required this.forceUpdate,
    required this.changelog,
    // T61：默认空串而不是 required —— 补它不是为了"逼所有构造点都写"，
    // 而是老数据/老路径没有它时仍能构造出对象（回退中文由界面那一侧负责）。
    this.changelogEn = '',
    required this.downloadUrl,
    required this.fileSize,
    required this.minSupportedVersion,
    this.downloads = const {},
    this.sha256 = const {},
  });

  factory VersionCheckResult.fromJson(Map<String, dynamic> json) {
    final downloads = Map<String, String>.from(json['downloads'] as Map? ?? {});
    final fileSizes = Map<String, int>.from(
      (json['fileSizes'] as Map? ?? {}).map(
        (k, v) =>
            MapEntry(k.toString(), int.tryParse(v?.toString() ?? '0') ?? 0),
      ),
    );
    final sha256 = Map<String, String>.from(
      (json['sha256'] as Map? ?? {}).map(
        (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
      ),
    );
    // API 模式兼容：优先取直接字段，缺失时从 downloads/fileSizes map 回退（默认 arm64）
    final downloadUrl = (json['downloadUrl'] as String?)?.isNotEmpty == true
        ? json['downloadUrl'] as String
        : (downloads['arm64'] ?? downloads['all'] ?? '');
    final fileSize = ((json['fileSize'] as int?) ?? 0) > 0
        ? (json['fileSize'] as int)
        : (fileSizes['arm64'] ?? fileSizes['all'] ?? 0);
    return VersionCheckResult(
      hasUpdate: json['hasUpdate'] ?? false,
      latestVersion: json['latestVersion'] ?? '',
      latestBuild: json['latestBuild'] ?? 0,
      forceUpdate: json['forceUpdate'] ?? false,
      changelog: json['changelog'] ?? '',
      // T61：第二条读取路径（API 模式）。⚠ 两条路径都要写 —— 只改直接解析那一处，
      // 走 fromJson 的调用点拿到的 changelogEn 恒为空串，而界面按"取不到回退中文"
      // 处理 ⇒ 表现是"英文系统下仍然显示中文"，且没有任何一条用例会红。
      changelogEn: json['changelogEn'] ?? '',
      downloadUrl: downloadUrl,
      fileSize: fileSize,
      minSupportedVersion: json['minSupportedVersion'] ?? '',
      downloads: downloads,
      sha256: sha256,
    );
  }

  /// 包体大小那一行；**拿不到就给 null**，让界面出词（服务层不再住
  /// 「未知」这种会显示给用户的中文 —— T62 收尾）。
  String? get fileSizeStr {
    if (fileSize <= 0) return null;
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    if (fileSize < 1024 * 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// 一次「安装被完整性校验阻止」的**码**（措辞归界面，见 main_page_update 的 installBlockText）。
///
/// ⚠ 三档各自对应一件不同的事：签名不一致（可能被换包）、校验和不匹配（下载被截断或篡改）、
/// 校验通道不可用（我们**没法**判断）。把它们合成一句「校验失败」，用户就分不清
/// 该重试下载、该换网络，还是该来报 bug。
enum UpdateInstallBlockReason {
  integrityFailed,
  checksumMismatch,
  unverifiable,
}

/// 校验阻止的结论：码 + 原生那句原文（原生自己按 App 语言出文案，有就优先用它的）。
class UpdateInstallBlock {
  const UpdateInstallBlock(this.code, {this.nativeDetail});

  final UpdateInstallBlockReason code;
  final String? nativeDetail;
}

/// 更新流程失败的那个**码**（措辞在界面的 ARB 里，见 main_page_update 的 failureText）。
///
/// ⚠ 服务层此前抛的是 `Exception('中文句子')`，而页面把 `e.toString()` 塞进 l10n 模板 ——
/// 结果是英文界面下「英文模板 + 中文句子」混排，且每加一种失败就多一句服务层中文。
enum UpdateFailure {
  /// 所有候选地址都失败（具体明细在 detail 里，只进日志不进界面）。
  allUrlsFailed,

  /// 系统下载器压根起不来（DownloadManager 不可用或被禁）。
  downloaderStartFailed,

  /// 下载已起来但读不到进度 —— 轮询通道断了。
  progressQueryFailed,

  /// 系统下载器自己报失败，原生给了 reasonText（detail）。
  downloaderFailed,

  /// 直连下载拿到非 200 的状态码（status）。
  httpStatus,
}

/// 带码的更新失败。`toString()` 只给日志与上层兜底看，不是给用户看的句子。
class UpdateFailureException implements Exception {
  const UpdateFailureException(this.code, {this.detail, this.status});

  final UpdateFailure code;
  final String? detail;
  final int? status;

  @override
  String toString() =>
      'update:${code.name}'
      '${detail == null ? '' : '[$detail]'}'
      '${status == null ? '' : '[http$status]'}';
}
