import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;

import '../models/device_snapshot.dart';
import 'fnthink_contract_loader.dart';
import 'fnthink_credential_store.dart';
import 'fnthink_identity_service.dart';
import 'pinned_http_client.dart';
import 'secure_storage_service.dart';

/// 账号站点：`.com` 国内站与 `.top` 国际站物理隔离，两站账号与 Cookie 互不通用。
enum FnthinkAccountSite { cn, global }

extension FnthinkAccountSiteX on FnthinkAccountSite {
  String get id => this == FnthinkAccountSite.cn ? 'cn' : 'global';

  String get baseUrl => this == FnthinkAccountSite.cn
      ? 'https://notice.fnthink.com'
      : 'https://notice.fnthink.top';

  String get domain => Uri.parse(baseUrl).host;

  static FnthinkAccountSite? fromId(String? raw) {
    if (raw == 'cn') return FnthinkAccountSite.cn;
    if (raw == 'global') return FnthinkAccountSite.global;
    return null;
  }
}

/// 账号接口失败：`code` 是服务端 `error` 字段（或本地校验码），`extra` 保留
/// `captchaRequired` / `email` / `retryAfterSeconds` 等附加字段供界面分流。
class FnthinkAccountException implements Exception {
  const FnthinkAccountException(
    this.code, {
    this.message,
    this.statusCode,
    this.extra = const {},
  });

  final String code;
  final String? message;
  final int? statusCode;
  final Map<String, Object?> extra;

  bool get captchaRequired => extra['captchaRequired'] == true;
  bool get resetCaptcha => extra['resetCaptcha'] == true;
  String? get email => extra['email'] as String?;
  int? get retryAfterSeconds => (extra['retryAfterSeconds'] as num?)?.toInt();

  @override
  String toString() =>
      'FnthinkAccountException($code${message == null ? '' : ': $message'})';
}

class FnthinkAccountInfo {
  const FnthinkAccountInfo({
    required this.id,
    required this.username,
    required this.email,
    required this.totpEnabled,
    this.emailVerifiedAt,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String username;
  final String email;
  final bool totpEnabled;
  final int? emailVerifiedAt;
  final int? createdAt;
  final int? updatedAt;

  factory FnthinkAccountInfo.fromJson(Map<String, Object?> json) =>
      FnthinkAccountInfo(
        id: (json['id'] as num?)?.toInt() ?? 0,
        username: json['username'] as String? ?? '',
        email: json['email'] as String? ?? '',
        totpEnabled: json['totpEnabled'] == true,
        emailVerifiedAt: (json['emailVerifiedAt'] as num?)?.toInt(),
        createdAt: (json['createdAt'] as num?)?.toInt(),
        updatedAt: (json['updatedAt'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'username': username,
    'email': email,
    'totpEnabled': totpEnabled,
    'emailVerifiedAt': emailVerifiedAt,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

class FnthinkAccountSession {
  const FnthinkAccountSession({
    required this.site,
    required this.account,
    required this.cookie,
  });

  final FnthinkAccountSite site;
  final FnthinkAccountInfo account;

  /// 一期账号会话 Cookie（`fn_account_sid=...`）。落安全存储，不写日志。
  final String cookie;

  FnthinkAccountSession copyWith({FnthinkAccountInfo? account}) =>
      FnthinkAccountSession(
        site: site,
        account: account ?? this.account,
        cookie: cookie,
      );

  Map<String, Object?> toJson() => {
    'site': site.id,
    'cookie': cookie,
    'account': account.toJson(),
  };

  static FnthinkAccountSession? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, Object?>();
    final site = FnthinkAccountSiteX.fromId(map['site'] as String?);
    final cookie = map['cookie'] as String? ?? '';
    final account = map['account'];
    if (site == null || cookie.isEmpty || account is! Map) return null;
    return FnthinkAccountSession(
      site: site,
      account: FnthinkAccountInfo.fromJson(account.cast<String, Object?>()),
      cookie: cookie,
    );
  }
}

/// 本机设备绑定到某账号的本地记录（只保留页面展示与状态上报需要的字段）。
class FnthinkAccountBinding {
  const FnthinkAccountBinding({
    required this.site,
    required this.accountId,
    required this.accountUsername,
    required this.addressCode,
    required this.alias,
    required this.statusVisible,
    required this.sameAccountL1,
    required this.archiveEnabled,
    required this.boundAtMs,
  });

  final FnthinkAccountSite site;
  final int accountId;
  final String accountUsername;
  final String addressCode;
  final String alias;
  final bool statusVisible;
  final bool sameAccountL1;
  final bool archiveEnabled;
  final int boundAtMs;

  bool belongsTo(FnthinkAccountSite site, int accountId) =>
      this.site == site && this.accountId == accountId;

  FnthinkAccountBinding copyWith({
    String? alias,
    bool? statusVisible,
    bool? sameAccountL1,
    bool? archiveEnabled,
    int? boundAtMs,
    String? accountUsername,
  }) => FnthinkAccountBinding(
    site: site,
    accountId: accountId,
    accountUsername: accountUsername ?? this.accountUsername,
    addressCode: addressCode,
    alias: alias ?? this.alias,
    statusVisible: statusVisible ?? this.statusVisible,
    sameAccountL1: sameAccountL1 ?? this.sameAccountL1,
    archiveEnabled: archiveEnabled ?? this.archiveEnabled,
    boundAtMs: boundAtMs ?? this.boundAtMs,
  );

  Map<String, Object?> toJson() => {
    'site': site.id,
    'accountId': accountId,
    'accountUsername': accountUsername,
    'addressCode': addressCode,
    'alias': alias,
    'statusVisible': statusVisible,
    'sameAccountL1': sameAccountL1,
    'archiveEnabled': archiveEnabled,
    'boundAtMs': boundAtMs,
  };

  static FnthinkAccountBinding? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, Object?>();
    final site = FnthinkAccountSiteX.fromId(map['site'] as String?);
    final addressCode = map['addressCode'] as String? ?? '';
    if (site == null || addressCode.isEmpty) return null;
    return FnthinkAccountBinding(
      site: site,
      accountId: (map['accountId'] as num?)?.toInt() ?? 0,
      accountUsername: map['accountUsername'] as String? ?? '',
      addressCode: addressCode,
      alias: map['alias'] as String? ?? '',
      statusVisible: map['statusVisible'] != false,
      sameAccountL1: map['sameAccountL1'] == true,
      archiveEnabled: map['archiveEnabled'] == true,
      boundAtMs: (map['boundAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 官网 `/api/account/devices` 列表项（安卓端只在绑定对账时读需要的字段）。
class FnthinkAccountDevice {
  const FnthinkAccountDevice({
    required this.addressCode,
    required this.displayName,
    required this.alias,
    required this.role,
    required this.presence,
    required this.statusVisible,
    required this.sameAccountL1,
    required this.archiveEnabled,
    this.lastSeenAtMs,
    this.boundAtMs,
  });

  final String addressCode;
  final String displayName;
  final String alias;
  final String role;
  final String presence;
  final bool statusVisible;
  final bool sameAccountL1;
  final bool archiveEnabled;
  final int? lastSeenAtMs;
  final int? boundAtMs;

  factory FnthinkAccountDevice.fromJson(Map<String, Object?> json) =>
      FnthinkAccountDevice(
        addressCode: json['addressCode'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        alias: json['alias'] as String? ?? '',
        role: json['role'] as String? ?? '',
        presence: json['presence'] as String? ?? 'unknown',
        statusVisible: json['statusVisible'] != false,
        sameAccountL1: json['sameAccountL1'] == true,
        archiveEnabled: json['archiveEnabled'] == true,
        lastSeenAtMs: (json['lastSeenAt'] as num?)?.toInt(),
        boundAtMs: (json['boundAt'] as num?)?.toInt(),
      );
}

class FnthinkLoginResult {
  const FnthinkLoginResult._({
    this.account,
    this.twoFactorRequired = false,
    this.challengeToken,
    this.expiresInSeconds,
  });

  final FnthinkAccountInfo? account;
  final bool twoFactorRequired;
  final String? challengeToken;
  final int? expiresInSeconds;

  bool get loggedIn => account != null && !twoFactorRequired;
}

class FnthinkStatusReportResult {
  const FnthinkStatusReportResult._({
    required this.sent,
    required this.stored,
    this.skippedReason,
  });

  const FnthinkStatusReportResult.skipped(String reason)
    : this._(sent: false, stored: false, skippedReason: reason);

  final bool sent;
  final bool stored;
  final String? skippedReason;
}

/// 绑定签名原文（`fnthink-account-bind-v1`），按一期服务端逐行拼法，单测可独立核对。
String fnthinkAccountBindSignedText({
  required int accountId,
  required String addressCode,
  required bool statusVisible,
  required bool sameAccountL1,
  required bool archiveEnabled,
  required String alias,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-bind-v1',
  '$accountId',
  addressCode,
  statusVisible ? '1' : '0',
  sameAccountL1 ? '1' : '0',
  archiveEnabled ? '1' : '0',
  alias,
  nonce,
  '$ts',
].join('\n');

/// 状态上报签名原文（`fnthink-account-status-v1`）。
String fnthinkAccountStatusSignedText({
  required String addressCode,
  required String canonicalHash,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-status-v1',
  addressCode,
  canonicalHash,
  nonce,
  '$ts',
].join('\n');

/// 服务端 `canonicalizeStatus` 的 Dart 对照：键按 ASCII 升序、值只允许
/// null/boolean/有限 number/无控制字符且 ≤200 码点的 string；整体 UTF-8 ≤4096 字节。
/// 返回排序后的 JSON 字符串；不合法时抛 [FnthinkAccountException] `invalid_status`。
String fnthinkCanonicalizeStatusJson(Map<String, Object?> raw) {
  final keys = raw.keys.toList()..sort();
  final invalidKey = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,31}$');
  final control = RegExp(r'[\x00-\x1f\x7f]');
  final sorted = <String, Object?>{};
  for (final key in keys) {
    if (!invalidKey.hasMatch(key)) {
      throw const FnthinkAccountException('invalid_status');
    }
    var value = raw[key];
    if (value is num) {
      if (value is double && !value.isFinite) {
        throw const FnthinkAccountException('invalid_status');
      }
      value = _normalizeNumber(value);
    } else if (value is String) {
      if (value.runes.length > 200 || control.hasMatch(value)) {
        throw const FnthinkAccountException('invalid_status');
      }
    } else if (value != null && value is! bool) {
      throw const FnthinkAccountException('invalid_status');
    }
    sorted[key] = value;
  }
  if (keys.length > 24) {
    throw const FnthinkAccountException('invalid_status');
  }
  final json = jsonEncode(sorted);
  if (utf8.encode(json).length > 4096) {
    throw const FnthinkAccountException('invalid_status');
  }
  return json;
}

Object _normalizeNumber(num value) {
  if (value is int) return value;
  final d = value.toDouble();
  if (!d.isFinite) return value;
  if (d == d.roundToDouble() && d.abs() <= 9007199254740991.0) {
    return d.toInt();
  }
  return d;
}

/// 把设备快照映射为上报对象（≤24 键；空值不报，避免把"读不到"伪装成 0）。
/// 当前原生机型没有独立的机身温度字段，先报电池温度 `batteryTemperatureC`。
Map<String, Object?> fnthinkStatusFromSnapshot(DeviceSnapshot s) {
  final out = <String, Object?>{};
  void put(String key, Object? value) {
    if (value == null) return;
    if (value is String) {
      final clean = _clipString(value.trim());
      if (clean.isEmpty) return;
      out[key] = clean;
    } else if (value is num) {
      out[key] = _normalizeNumber(value);
    } else {
      out[key] = value;
    }
  }

  put('batteryLevel', s.batteryLevel);
  put('batteryCharging', s.batteryCharging);
  put('batteryChargingState', s.batteryChargingState);
  put('batteryTemperatureC', s.batteryTemperatureC);
  put('network', s.network);
  put('networkValidated', s.networkValidated);
  put('networkMetered', s.networkMetered);
  put('networkDownKbps', s.networkDownKbps);
  put('networkUpKbps', s.networkUpKbps);
  put('cellularSignalDbm', s.cellularSignalDbm);
  put('cellularSignalLevel', s.cellularSignalLevel);
  put('wifiRssiDbm', s.wifiRssiDbm);
  put('model', s.model);
  put('brand', s.brand);
  put('osVersion', s.osVersion);
  put('sdkInt', s.sdkInt);
  put('storageTotalMb', s.storageTotalMb);
  put('storageFreeMb', s.storageFreeMb);
  put('memoryTotalMb', s.memoryTotalMb);
  put('memoryAvailableMb', s.memoryAvailableMb);
  put('uptimeSeconds', s.uptimeSeconds);
  put('capturedAtMs', s.capturedAtMs);
  out['online'] = true;
  return out;
}

String _clipString(String raw) {
  final runes = raw.runes;
  if (runes.length <= 200) return raw;
  return String.fromCharCodes(runes.take(200));
}

/// 账号安全存储抽象；生产走 [SecureStorageService]，测试用内存实现。
abstract class FnthinkAccountStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FnthinkSecureAccountStore implements FnthinkAccountStore {
  FnthinkSecureAccountStore({SecureStorageService? storage})
    : _storage = storage ?? SecureStorageService();

  final SecureStorageService _storage;

  @override
  Future<String?> read(String key) => _storage.read(key);

  @override
  Future<void> write(String key, String value) => _storage.write(key, value);

  @override
  Future<void> delete(String key) => _storage.delete(key);
}

class _ApiResponse {
  const _ApiResponse(this.statusCode, this.headers, this.json, this.rawText);
  final int statusCode;
  final Map<String, String> headers;
  final Map<String, Object?> json;
  final String rawText;
}

/// 账号服务：按站点登录/2FA/找回密码、会话安全存储、设备绑定与状态上报。
///
/// 和 `FnthinkReceiveCoordinator` 的推送链路完全独立：不登录时本服务不启动任何循环，
/// 推送、配对与 `grantsBy` 授权都不读账号会话；会话 Cookie 只落在安全存储里。
class FnthinkAccountService extends ChangeNotifier {
  FnthinkAccountService({
    http.Client? client,
    FnthinkAccountStore? store,
    FnthinkContractLoader? contracts,
    Future<FnthinkCredentialStore> Function()? credentialsBuilder,
    FnthinkIdentityService? identity,
    FnthinkDeviceSnapshotReader? snapshotReader,
    FnthinkAccountSigner? signer,
    DateTime Function()? now,
    String Function()? nonceGenerator,
    Map<FnthinkAccountSite, String>? baseUrlOverrides,
  }) : _client = client ?? PinnedHttpClient.create(),
       _store = store ?? FnthinkSecureAccountStore(),
       _contracts = contracts ?? FnthinkContractLoader(),
       _credentialsBuilder =
           credentialsBuilder ?? (() async => throw StateError('未注入凭证读取器')),
       _identity = identity ?? FnthinkIdentityService(),
       _snapshotReader = snapshotReader ?? (() async => null),
       // ignore: prefer_initializing_formals
       _signer = signer,
       _now = now ?? DateTime.now,
       _nonceGenerator = nonceGenerator ?? _randomNonce,
       _baseUrlOverrides = baseUrlOverrides ?? const {} {
    _baseUrls = {
      for (final site in FnthinkAccountSite.values)
        site: _baseUrlOverrides[site] ?? site.baseUrl,
    };
  }

  static const siteStoreKey = 'fnthink.account.site';
  static const bindingStoreKey = 'fnthink.account.binding';
  static const _sessionKeyPrefix = 'fnthink.account.session.';
  static const autoReportInterval = Duration(minutes: 1);

  final http.Client _client;
  final FnthinkAccountStore _store;
  final FnthinkContractLoader _contracts;
  final Future<FnthinkCredentialStore> Function() _credentialsBuilder;
  final FnthinkIdentityService _identity;
  final FnthinkDeviceSnapshotReader _snapshotReader;
  final FnthinkAccountSigner? _signer;
  final DateTime Function() _now;
  final String Function() _nonceGenerator;
  final Map<FnthinkAccountSite, String> _baseUrlOverrides;
  late final Map<FnthinkAccountSite, String> _baseUrls;

  bool _initialized = false;
  FnthinkAccountSite _site = FnthinkAccountSite.cn;
  final Map<FnthinkAccountSite, FnthinkAccountSession> _sessions = {};
  FnthinkAccountBinding? _binding;
  Timer? _reportTimer;
  bool _reportInFlight = false;
  DateTime? _lastStatusReportAt;
  String? _lastStatusError;

  bool get isInitialized => _initialized;
  FnthinkAccountSite get site => _site;
  String baseUrlFor(FnthinkAccountSite site) => _baseUrls[site]!;

  FnthinkAccountSession? get session => _sessions[_site];
  FnthinkAccountInfo? get account => session?.account;
  bool get isLoggedIn => session != null;

  /// 当前这一站账号的本地绑定（别的站/别的账号的绑定不混进来）。
  FnthinkAccountBinding? get binding {
    final current = session;
    final b = _binding;
    if (current == null || b == null) return null;
    return b.belongsTo(current.site, current.account.id) ? b : null;
  }

  /// 本机保存的绑定记录（不分站点，用于退出/清理时判断归属）。
  FnthinkAccountBinding? get storedBinding => _binding;

  DateTime? get lastStatusReportAt => _lastStatusReportAt;
  String? get lastStatusError => _lastStatusError;
  bool get autoReportRunning => _reportTimer != null;

  String _sessionKey(FnthinkAccountSite site) => '$_sessionKeyPrefix${site.id}';

  /// 从安全存储加载站点、两站各自会话与本地绑定。不发网络请求。
  Future<void> init() async {
    if (_initialized) return;
    final siteId = await _store.read(siteStoreKey);
    _site = FnthinkAccountSiteX.fromId(siteId) ?? FnthinkAccountSite.cn;
    for (final site in FnthinkAccountSite.values) {
      final raw = await _store.read(_sessionKey(site));
      if (raw == null || raw.isEmpty) continue;
      try {
        final parsed = FnthinkAccountSession.fromJson(jsonDecode(raw));
        if (parsed != null) _sessions[site] = parsed;
      } catch (_) {
        // 坏数据按未登录处理，不阻塞启动。
      }
    }
    final rawBinding = await _store.read(bindingStoreKey);
    if (rawBinding != null && rawBinding.isNotEmpty) {
      try {
        _binding = FnthinkAccountBinding.fromJson(jsonDecode(rawBinding));
      } catch (_) {
        _binding = null;
      }
    }
    _initialized = true;
    _syncAutoReport();
    notifyListeners();
  }

  /// 校验并归一化地址码（扫码结果/手动输入都走契约同一份字母表）。
  Future<String?> normalizeAddressCode(String raw) async {
    try {
      final contract = await _contracts.load();
      return FnthinkAddressCode.parse(contract, raw)?.value;
    } catch (_) {
      return null;
    }
  }

  /// 本机已生成地址码的分组展示形式（每 6 位一段）；未生成返回 null，绝不顺手生成。
  Future<String?> localAddressCodeLabel() async {
    final code = await _storedAddressCode();
    return code?.formatted;
  }

  Future<void> _persistSite() => _store.write(siteStoreKey, _site.id);

  Future<void> _saveSession(FnthinkAccountSession session) async {
    _sessions[session.site] = session;
    await _store.write(_sessionKey(session.site), jsonEncode(session.toJson()));
  }

  Future<void> _clearSession(FnthinkAccountSite site) async {
    _sessions.remove(site);
    await _store.delete(_sessionKey(site));
    final b = _binding;
    if (b != null && b.site == site) {
      _binding = null;
      await _store.delete(bindingStoreKey);
    }
    _syncAutoReport();
  }

  Future<void> _saveBinding(FnthinkAccountBinding binding) async {
    _binding = binding;
    await _store.write(bindingStoreKey, jsonEncode(binding.toJson()));
    _syncAutoReport();
  }

  Future<void> _clearBinding() async {
    _binding = null;
    await _store.delete(bindingStoreKey);
    _syncAutoReport();
  }

  /// 切换当前账号站点：不注销另一站会话，也不把 A 站的 Cookie 带到 B 站。
  Future<void> switchSite(FnthinkAccountSite site) async {
    if (_site == site) return;
    _site = site;
    await _persistSite();
    _syncAutoReport();
    notifyListeners();
  }

  Future<_ApiResponse> _request(
    FnthinkAccountSite site,
    String method,
    String path, {
    Map<String, Object?>? body,
    bool auth = true,
  }) async {
    final base = _baseUrls[site]!;
    final uri = Uri.parse('$base/api/account$path');
    final request = http.Request(method, uri);
    request.headers['Accept'] = 'application/json';
    request.headers['Origin'] = base;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    if (auth) {
      final cookie = _sessions[site]?.cookie;
      if (cookie != null && cookie.isNotEmpty) {
        request.headers['Cookie'] = cookie;
      }
    }

    http.Response response;
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const FnthinkAccountException('network_timeout', message: '请求超时');
    } on SocketException {
      throw const FnthinkAccountException('network_error', message: '网络不可用');
    } on http.ClientException {
      throw const FnthinkAccountException('network_error', message: '网络请求失败');
    } catch (_) {
      throw const FnthinkAccountException('network_error', message: '网络请求失败');
    }

    String text;
    try {
      text = utf8.decode(response.bodyBytes);
    } on FormatException {
      // 2xx 的响应体必须严格 UTF-8；非 2xx 的网关错误页只按状态码报错。
      if (response.statusCode >= 200 && response.statusCode < 300) {
        throw const FnthinkAccountException('invalid_response');
      }
      text = '';
    }
    Map<String, Object?> decoded = const {};
    if (text.trim().isNotEmpty) {
      try {
        final raw = jsonDecode(text);
        if (raw is Map) decoded = raw.cast<String, Object?>();
      } catch (_) {
        // 非 JSON 响应（网关错误页等）下面按 HTTP 状态报错。
      }
    }
    final headers = <String, String>{};
    response.headers.forEach(
      (key, value) => headers[key.toLowerCase()] = value,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _ApiResponse(response.statusCode, headers, decoded, text);
    }

    final code = decoded['error'] as String? ?? 'http_${response.statusCode}';
    final extra = <String, Object?>{};
    for (final entry in decoded.entries) {
      if (entry.key == 'ok' || entry.key == 'error' || entry.key == 'message') {
        continue;
      }
      extra[entry.key] = entry.value;
    }
    if (auth && response.statusCode == 401 && code == 'unauthorized') {
      await _clearSession(site);
      notifyListeners();
    }
    throw FnthinkAccountException(
      code,
      message: decoded['message'] as String?,
      statusCode: response.statusCode,
      extra: extra,
    );
  }

  String? _extractSessionCookie(_ApiResponse response) {
    final setCookie = response.headers['set-cookie'];
    if (setCookie == null || setCookie.isEmpty) return null;
    final match = RegExp(r'fn_account_sid=([^;,\s]+)').firstMatch(setCookie);
    if (match == null) return null;
    return 'fn_account_sid=${match.group(1)}';
  }

  Future<FnthinkLoginResult> login({
    required String identifier,
    required String password,
    String? captchaToken,
  }) async {
    final site = _site;
    final response = await _request(
      site,
      'POST',
      '/login',
      auth: false,
      body: {
        'identifier': identifier.trim(),
        'password': password,
        if (captchaToken != null && captchaToken.isNotEmpty)
          'captchaToken': captchaToken,
      },
    );
    return _finishLogin(site, response);
  }

  Future<FnthinkLoginResult> verifyTwoFactor({
    required String challengeToken,
    required String code,
  }) async {
    final site = _site;
    final response = await _request(
      site,
      'POST',
      '/login/2fa',
      auth: false,
      body: {'challengeToken': challengeToken, 'code': code.trim()},
    );
    return _finishLogin(site, response);
  }

  Future<FnthinkLoginResult> _finishLogin(
    FnthinkAccountSite site,
    _ApiResponse response,
  ) async {
    if (response.json['twoFactorRequired'] == true) {
      return FnthinkLoginResult._(
        twoFactorRequired: true,
        challengeToken: response.json['challengeToken'] as String?,
        expiresInSeconds: (response.json['expiresInSeconds'] as num?)?.toInt(),
      );
    }
    final accountRaw = response.json['account'];
    if (accountRaw is! Map) {
      throw const FnthinkAccountException('invalid_response');
    }
    final cookie = _extractSessionCookie(response);
    if (cookie == null) {
      throw const FnthinkAccountException('missing_session_cookie');
    }
    final account = FnthinkAccountInfo.fromJson(
      accountRaw.cast<String, Object?>(),
    );
    await _saveSession(
      FnthinkAccountSession(site: site, account: account, cookie: cookie),
    );
    // 登录成功后拉一次设备列表，恢复本机绑定展示（失败不挡住登录结果）。
    try {
      await refreshDevices();
    } catch (_) {
      // 网络失败时保留本地记录，下次打开账号页再对账。
    }
    _syncAutoReport();
    notifyListeners();
    return FnthinkLoginResult._(account: account);
  }

  /// 网页/邮件注册相关：重发验证邮件（登录返回 `email_not_verified` 时用）。
  Future<String?> resendVerification(String email) async {
    final response = await _request(
      _site,
      'POST',
      '/resend-verification',
      auth: false,
      body: {'email': email.trim()},
    );
    return response.json['message'] as String?;
  }

  /// 忘记密码：发送重置邮件（官网链接完成重置）。必须带人机验证 token。
  Future<String?> forgotPassword({
    required String email,
    required String captchaToken,
  }) async {
    final response = await _request(
      _site,
      'POST',
      '/password/forgot',
      auth: false,
      body: {'email': email.trim(), 'captchaToken': captchaToken},
    );
    return response.json['message'] as String?;
  }

  Future<void> logout() async {
    final site = _site;
    if (!_sessions.containsKey(site)) return;
    try {
      await _request(site, 'POST', '/logout');
    } catch (_) {
      // 服务端不可达也清本地会话；Cookie 7 天自然过期。
    }
    await _clearSession(site);
    _lastStatusError = null;
    notifyListeners();
  }

  /// 用 `/me` 刷新当前账号信息；401 统一按会话失效清理。
  Future<FnthinkAccountInfo?> refreshAccount() async {
    final current = session;
    if (current == null) return null;
    final response = await _request(current.site, 'GET', '/me');
    final raw = response.json['account'];
    if (raw is! Map) throw const FnthinkAccountException('invalid_response');
    final account = FnthinkAccountInfo.fromJson(raw.cast<String, Object?>());
    await _saveSession(current.copyWith(account: account));
    _syncAutoReport();
    notifyListeners();
    return account;
  }

  /// 拉取当前账号的已绑定设备列表，并按本机地址码对账本地绑定态。
  Future<List<FnthinkAccountDevice>> refreshDevices() async {
    final current = session;
    if (current == null) return const [];
    final response = await _request(current.site, 'GET', '/devices');
    final rawList = response.json['devices'];
    final devices = <FnthinkAccountDevice>[];
    if (rawList is List) {
      for (final raw in rawList) {
        if (raw is Map) {
          devices.add(
            FnthinkAccountDevice.fromJson(raw.cast<String, Object?>()),
          );
        }
      }
    }
    await _reconcileBinding(current, devices);
    notifyListeners();
    return devices;
  }

  Future<FnthinkAddressCode?> _storedAddressCode() async {
    try {
      return await (await _credentialsBuilder()).storedAddressCode();
    } catch (_) {
      // 凭证损坏时不擅自换码；按"本机还没地址码"处理。
      return null;
    }
  }

  Future<void> _reconcileBinding(
    FnthinkAccountSession current,
    List<FnthinkAccountDevice> devices,
  ) async {
    final local = await _storedAddressCode();
    final localValue = local?.value;
    final existing = _binding;
    final mine =
        existing != null &&
        existing.belongsTo(current.site, current.account.id);

    if (localValue != null) {
      FnthinkAccountDevice? matched;
      for (final d in devices) {
        if (d.addressCode == localValue) {
          matched = d;
          break;
        }
      }
      if (matched != null) {
        final next = FnthinkAccountBinding(
          site: current.site,
          accountId: current.account.id,
          accountUsername: current.account.username,
          addressCode: localValue,
          alias: matched.alias,
          statusVisible: matched.statusVisible,
          sameAccountL1: matched.sameAccountL1,
          archiveEnabled: matched.archiveEnabled,
          boundAtMs: matched.boundAtMs ?? existing?.boundAtMs ?? 0,
        );
        if (!_sameBinding(existing, next)) await _saveBinding(next);
        return;
      }
    }
    if (mine) {
      // 服务端已没有本机地址码的 active 绑定（别处解绑/账号注销）⇒ 清本地展示。
      await _clearBinding();
    }
  }

  bool _sameBinding(FnthinkAccountBinding? a, FnthinkAccountBinding b) {
    if (a == null) return false;
    return a.site == b.site &&
        a.accountId == b.accountId &&
        a.addressCode == b.addressCode &&
        a.alias == b.alias &&
        a.statusVisible == b.statusVisible &&
        a.sameAccountL1 == b.sameAccountL1 &&
        a.archiveEnabled == b.archiveEnabled &&
        a.boundAtMs == b.boundAtMs;
  }

  /// 绑定本机到当前账号。`addressCodeInput` 可以来自扫码或手动输入，但必须等于本机地址码
  /// （绑定请求用本机私钥签名，别的设备的地址码本机签不出有效签名）。
  Future<FnthinkAccountBinding> bindDevice({
    required String addressCodeInput,
    required String alias,
    required bool statusVisible,
  }) async {
    final current = session;
    if (current == null) {
      throw const FnthinkAccountException('unauthorized');
    }
    final contract = await _contracts.load();
    final parsed = FnthinkAddressCode.parse(contract, addressCodeInput);
    if (parsed == null) {
      throw const FnthinkAccountException('invalid_address_code');
    }
    final trimmedAlias = alias.trim();
    if (trimmedAlias.length > 40 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(trimmedAlias)) {
      throw const FnthinkAccountException('invalid_alias');
    }
    final local = await (await _credentialsBuilder()).ensureAddressCode();
    if (parsed.value != local.value) {
      throw const FnthinkAccountException('local_address_mismatch');
    }
    final nowMs = _now().toUtc().millisecondsSinceEpoch;
    final ts = nowMs ~/ 1000;
    final nonce = _nonceGenerator();
    final signedText = fnthinkAccountBindSignedText(
      accountId: current.account.id,
      addressCode: local.value,
      statusVisible: statusVisible,
      sameAccountL1: false,
      archiveEnabled: false,
      alias: trimmedAlias,
      nonce: nonce,
      ts: ts,
    );
    final signature = await _signText(signedText);
    final response = await _request(
      current.site,
      'POST',
      '/devices/bind',
      body: {
        'addressCode': local.value,
        'alias': trimmedAlias,
        'statusVisible': statusVisible,
        'sameAccountL1': false,
        'archiveEnabled': false,
        'nonce': nonce,
        'ts': ts,
        'signature': signature,
      },
    );
    final deviceRaw = response.json['device'];
    final deviceMap = deviceRaw is Map
        ? deviceRaw.cast<String, Object?>()
        : const <String, Object?>{};
    final binding = FnthinkAccountBinding(
      site: current.site,
      accountId: current.account.id,
      accountUsername: current.account.username,
      addressCode: local.value,
      alias: deviceMap['alias'] as String? ?? trimmedAlias,
      statusVisible: deviceMap['statusVisible'] is bool
          ? deviceMap['statusVisible'] as bool
          : statusVisible,
      sameAccountL1: false,
      archiveEnabled: false,
      boundAtMs: (deviceMap['boundAt'] as num?)?.toInt() ?? nowMs,
    );
    await _saveBinding(binding);
    notifyListeners();
    if (binding.statusVisible) {
      try {
        await reportStatusNow();
      } catch (e) {
        _lastStatusError = _errorCodeOf(e);
        notifyListeners();
      }
    }
    return binding;
  }

  Future<void> unbindDevice() async {
    final current = session;
    final currentBinding = binding;
    if (current == null) {
      throw const FnthinkAccountException('unauthorized');
    }
    if (currentBinding == null) {
      await _clearBinding();
      notifyListeners();
      return;
    }
    try {
      await _request(
        current.site,
        'DELETE',
        '/devices/${currentBinding.addressCode}',
      );
    } on FnthinkAccountException catch (e) {
      if (e.code != 'device_not_bound') rethrow;
    }
    await _clearBinding();
    _lastStatusError = null;
    notifyListeners();
  }

  Future<String> _signText(String text) async {
    String? signature;
    final custom = _signer;
    if (custom != null) {
      signature = await custom(Uint8List.fromList(utf8.encode(text)));
    } else {
      final bytes = await _identity.signCanonicalBytes(utf8.encode(text));
      if (bytes != null) signature = base64Encode(bytes);
    }
    if (signature == null || signature.isEmpty) {
      throw const FnthinkAccountException('signing_unavailable');
    }
    return signature;
  }

  Future<String> _signStatusText(String text) => _signText(text);

  static String _randomNonce() {
    final rng = Random.secure();
    final bytes = List<int>.generate(24, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// 立即按当前绑定上报一次设备状态。未登录/未绑定/关闭状态可见时跳过。
  Future<FnthinkStatusReportResult> reportStatusNow() async {
    final current = session;
    final currentBinding = binding;
    if (current == null) {
      return const FnthinkStatusReportResult.skipped('not_logged_in');
    }
    if (currentBinding == null) {
      return const FnthinkStatusReportResult.skipped('not_bound');
    }
    if (!currentBinding.statusVisible) {
      return const FnthinkStatusReportResult.skipped('status_hidden');
    }
    final local = await _storedAddressCode();
    if (local == null || local.value != currentBinding.addressCode) {
      // 本机地址码被重置或已不存在 ⇒ 原绑定不再对应这台设备。
      await _clearBinding();
      _lastStatusError = 'local_address_changed';
      notifyListeners();
      return const FnthinkStatusReportResult.skipped('local_address_changed');
    }
    final snapshot = await _snapshotReader();
    if (snapshot == null) {
      _lastStatusError = 'snapshot_unavailable';
      notifyListeners();
      return const FnthinkStatusReportResult.skipped('snapshot_unavailable');
    }
    final status = fnthinkStatusFromSnapshot(snapshot);
    final canonical = fnthinkCanonicalizeStatusJson(status);
    final hash = crypto.sha256.convert(utf8.encode(canonical)).toString();
    final ts = _now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final nonce = _nonceGenerator();
    final signedText = fnthinkAccountStatusSignedText(
      addressCode: currentBinding.addressCode,
      canonicalHash: hash,
      nonce: nonce,
      ts: ts,
    );
    final signature = await _signStatusText(signedText);
    try {
      final response = await _request(
        current.site,
        'POST',
        '/devices/status',
        auth: false,
        body: {
          'addressCode': currentBinding.addressCode,
          'status': status,
          'nonce': nonce,
          'ts': ts,
          'signature': signature,
        },
      );
      _lastStatusReportAt = _now();
      _lastStatusError = null;
      notifyListeners();
      return FnthinkStatusReportResult._(
        sent: true,
        stored: response.json['stored'] == true,
      );
    } on FnthinkAccountException catch (e) {
      if (e.code == 'device_not_bound') {
        await _clearBinding();
        _lastStatusError = e.code;
        notifyListeners();
        return const FnthinkStatusReportResult.skipped('device_not_bound');
      }
      _lastStatusError = e.code;
      notifyListeners();
      rethrow;
    }
  }

  void _syncAutoReport() {
    final shouldRun =
        _initialized && isLoggedIn && binding?.statusVisible == true;
    if (shouldRun) {
      if (_reportTimer != null) return;
      _reportTimer = Timer.periodic(autoReportInterval, (_) {
        unawaited(_autoReportTick());
      });
    } else {
      _reportTimer?.cancel();
      _reportTimer = null;
    }
  }

  Future<void> _autoReportTick() async {
    if (_reportInFlight) return;
    if (!isLoggedIn || binding == null) {
      _syncAutoReport();
      return;
    }
    _reportInFlight = true;
    try {
      await reportStatusNow();
    } on FnthinkAccountException catch (e) {
      _lastStatusError = e.code;
      debugPrint('[account] 状态上报失败：$e');
    } catch (e) {
      _lastStatusError = _errorCodeOf(e);
      debugPrint('[account] 状态上报异常：$e');
    } finally {
      _reportInFlight = false;
    }
  }

  String _errorCodeOf(Object e) =>
      e is FnthinkAccountException ? e.code : 'report_failed';

  @override
  void dispose() {
    _reportTimer?.cancel();
    _reportTimer = null;
    super.dispose();
  }
}

typedef FnthinkDeviceSnapshotReader = Future<DeviceSnapshot?> Function();
typedef FnthinkAccountSigner = Future<String?> Function(Uint8List bytes);
