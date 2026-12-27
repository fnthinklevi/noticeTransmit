import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform, SocketException;
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart'
    show getApplicationDocumentsDirectory;

import '../models/device_snapshot.dart';
import 'fnthink_account_phase3.dart';
import 'fnthink_contract_loader.dart';
import 'fnthink_credential_store.dart';
import 'fnthink_identity_service.dart';
import 'pinned_http_client.dart';
import 'secure_storage_service.dart';

/// 账号站点：`.com` 中国站与 `.top` 全球站物理隔离，另有一个用户自行配置的
/// 自定义站点（同一套账号服务端的其他 HTTPS 部署）；各站账号与 Cookie 互不通用。
enum FnthinkAccountSite { cn, global, custom }

extension FnthinkAccountSiteX on FnthinkAccountSite {
  String get id => switch (this) {
    FnthinkAccountSite.cn => 'cn',
    FnthinkAccountSite.global => 'global',
    FnthinkAccountSite.custom => 'custom',
  };

  /// 内置站点的默认地址；自定义站点需通过 [FnthinkAccountService.baseUrlFor] 读取。
  String get baseUrl => switch (this) {
    FnthinkAccountSite.cn => 'https://notice.fnthink.com',
    FnthinkAccountSite.global => 'https://notice.fnthink.top',
    FnthinkAccountSite.custom => throw StateError(
      '自定义站点地址需从 FnthinkAccountService 配置读取',
    ),
  };

  String get domain => switch (this) {
    FnthinkAccountSite.cn => 'notice.fnthink.com',
    FnthinkAccountSite.global => 'notice.fnthink.top',
    FnthinkAccountSite.custom => '',
  };

  static FnthinkAccountSite? fromId(String? raw) {
    if (raw == 'cn') return FnthinkAccountSite.cn;
    if (raw == 'global') return FnthinkAccountSite.global;
    if (raw == 'custom') return FnthinkAccountSite.custom;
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
    this.avatarVersion = 0,
    this.hasAvatar = false,
  });

  /// 服务端 `accounts.id` 是 UUID 字符串（`server/lib/account/security.js`
  /// `publicAccount` 返回 `row.id`），不能按 int 解析：否则真实服务器返回 UUID 时
  /// `json['id'] as num?` 直接抛 TypeError，Android 端登录/恢复会话全挂。
  final String id;
  final String username;
  final String email;
  final bool totpEnabled;
  final int? emailVerifiedAt;
  final int? createdAt;
  final int? updatedAt;

  /// 头像版本号：服务端每次上传/恢复默认都会递增；用于定位本机缓存文件与刷新显示。
  final int avatarVersion;

  /// 当前是否设置了自定义头像（恢复默认后版本号仍递增，因此不能只看版本号）。
  final bool hasAvatar;

  factory FnthinkAccountInfo.fromJson(Map<String, Object?> json) {
    final avatarVersion = (json['avatarVersion'] as num?)?.toInt() ?? 0;
    return FnthinkAccountInfo(
      // 兼容早期测试包可能落盘的整型 id：统一转字符串，不抛类型异常。
      id: json['id']?.toString() ?? '',
      username: json['username'] as String? ?? '',
      email: json['email'] as String? ?? '',
      totpEnabled: json['totpEnabled'] == true,
      emailVerifiedAt: (json['emailVerifiedAt'] as num?)?.toInt(),
      createdAt: (json['createdAt'] as num?)?.toInt(),
      updatedAt: (json['updatedAt'] as num?)?.toInt(),
      avatarVersion: avatarVersion,
      // 兼容旧会话 JSON（没有 hasAvatar）：版本号 > 0 视为有头像。
      hasAvatar: json['hasAvatar'] is bool
          ? json['hasAvatar'] == true
          : avatarVersion > 0,
    );
  }

  FnthinkAccountInfo copyWith({int? avatarVersion, bool? hasAvatar}) =>
      FnthinkAccountInfo(
        id: id,
        username: username,
        email: email,
        totpEnabled: totpEnabled,
        emailVerifiedAt: emailVerifiedAt,
        createdAt: createdAt,
        updatedAt: updatedAt,
        avatarVersion: avatarVersion ?? this.avatarVersion,
        hasAvatar: hasAvatar ?? this.hasAvatar,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'username': username,
    'email': email,
    'totpEnabled': totpEnabled,
    'emailVerifiedAt': emailVerifiedAt,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'avatarVersion': avatarVersion,
    'hasAvatar': hasAvatar,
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
const int defaultStatusReportIntervalSec = 60;
const int minStatusReportIntervalSec = 30;
const int maxStatusReportIntervalSec = 3600;

int? validStatusReportIntervalSec(Object? raw) {
  final int n;
  if (raw is int) {
    n = raw;
  } else if (raw is double && raw.isFinite && raw == raw.roundToDouble()) {
    n = raw.toInt();
  } else {
    return null;
  }
  if (n < minStatusReportIntervalSec || n > maxStatusReportIntervalSec) {
    return null;
  }
  return n;
}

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
    this.trusted = false,
    this.reportIntervalSec = defaultStatusReportIntervalSec,
  });

  final FnthinkAccountSite site;
  final String accountId;
  final String accountUsername;
  final String addressCode;
  final String alias;
  final bool statusVisible;
  final bool sameAccountL1;
  final bool archiveEnabled;
  final int boundAtMs;

  /// 第三期：本机是否为当前账号的「可信设备」（可签批网页敏感操作）。
  final bool trusted;

  /// 本机状态上报间隔（秒，30–3600），由云端保存并在设备上报/轮询响应中下发。
  final int reportIntervalSec;

  bool belongsTo(FnthinkAccountSite site, String accountId) =>
      accountId.isNotEmpty && this.site == site && this.accountId == accountId;

  FnthinkAccountBinding copyWith({
    String? alias,
    bool? statusVisible,
    bool? sameAccountL1,
    bool? archiveEnabled,
    int? boundAtMs,
    String? accountUsername,
    bool? trusted,
    int? reportIntervalSec,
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
    trusted: trusted ?? this.trusted,
    reportIntervalSec: reportIntervalSec ?? this.reportIntervalSec,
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
    'trusted': trusted,
    'reportIntervalSec': reportIntervalSec,
  };

  static FnthinkAccountBinding? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, Object?>();
    final site = FnthinkAccountSiteX.fromId(map['site'] as String?);
    final addressCode = map['addressCode'] as String? ?? '';
    if (site == null || addressCode.isEmpty) return null;
    return FnthinkAccountBinding(
      site: site,
      accountId: map['accountId']?.toString() ?? '',
      accountUsername: map['accountUsername'] as String? ?? '',
      addressCode: addressCode,
      alias: map['alias'] as String? ?? '',
      statusVisible: map['statusVisible'] != false,
      sameAccountL1: map['sameAccountL1'] == true,
      archiveEnabled: map['archiveEnabled'] == true,
      boundAtMs: (map['boundAtMs'] as num?)?.toInt() ?? 0,
      trusted: map['trusted'] == true,
      reportIntervalSec:
          validStatusReportIntervalSec(map['reportIntervalSec']) ??
          defaultStatusReportIntervalSec,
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
    this.reportIntervalSec = defaultStatusReportIntervalSec,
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
  final int reportIntervalSec;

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
        reportIntervalSec:
            validStatusReportIntervalSec(json['reportIntervalSec']) ??
            defaultStatusReportIntervalSec,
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
  required String accountId,
  required String addressCode,
  required bool statusVisible,
  required bool sameAccountL1,
  required bool archiveEnabled,
  required String alias,
  required String nonce,
  required int ts,
}) => [
  'fnthink-account-bind-v1',
  accountId,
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

class _BinaryResponse {
  const _BinaryResponse(this.statusCode, this.headers, this.bodyBytes);
  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;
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
    FnthinkSameAccountRequestExecutor? requestExecutor,
    DateTime Function()? now,
    String Function()? nonceGenerator,
    Map<FnthinkAccountSite, String>? baseUrlOverrides,
    Future<Directory> Function()? avatarDirectoryBuilder,
  }) : _client = client ?? PinnedHttpClient.create(),
       _store = store ?? FnthinkSecureAccountStore(),
       _contracts = contracts ?? FnthinkContractLoader(),
       _credentialsBuilder =
           credentialsBuilder ?? (() async => throw StateError('未注入凭证读取器')),
       _identity = identity ?? FnthinkIdentityService(),
       _snapshotReader = snapshotReader ?? (() async => null),
       // ignore: prefer_initializing_formals
       _signer = signer,
       // ignore: prefer_initializing_formals
       _requestExecutor = requestExecutor,
       _now = now ?? DateTime.now,
       _nonceGenerator = nonceGenerator ?? _randomNonce,
       _baseUrlOverrides = baseUrlOverrides ?? const {},
       _avatarDirectoryBuilder =
           avatarDirectoryBuilder ?? getApplicationDocumentsDirectory {
    _baseUrls = {
      for (final site in const [
        FnthinkAccountSite.cn,
        FnthinkAccountSite.global,
      ])
        site: _baseUrlOverrides[site] ?? site.baseUrl,
      if (_baseUrlOverrides[FnthinkAccountSite.custom] != null)
        FnthinkAccountSite.custom:
            _baseUrlOverrides[FnthinkAccountSite.custom]!,
    };
  }

  static const siteStoreKey = 'fnthink.account.site';
  static const customSiteStoreKey = 'fnthink.account.custom_site';
  static const bindingStoreKey = 'fnthink.account.binding';
  static const _sessionKeyPrefix = 'fnthink.account.session.';
  static const autoReportInterval = Duration(minutes: 1);
  static const requestPollInterval = Duration(seconds: 30);
  static const confirmationPollInterval = Duration(seconds: 30);
  static const archiveRetryInterval = Duration(seconds: 60);
  static const archiveQueueStoreKey = 'fnthink.account.archive.queue';

  final http.Client _client;
  final FnthinkAccountStore _store;
  final FnthinkContractLoader _contracts;
  final Future<FnthinkCredentialStore> Function() _credentialsBuilder;
  final FnthinkIdentityService _identity;
  final FnthinkDeviceSnapshotReader _snapshotReader;
  final FnthinkAccountSigner? _signer;
  final FnthinkSameAccountRequestExecutor? _requestExecutor;
  final DateTime Function() _now;
  final String Function() _nonceGenerator;
  final Map<FnthinkAccountSite, String> _baseUrlOverrides;
  final Future<Directory> Function() _avatarDirectoryBuilder;
  late final Map<FnthinkAccountSite, String> _baseUrls;

  bool _initialized = false;
  Directory? _avatarDir;
  Future<void>? _avatarFetchFuture;
  String? _avatarFetchKey;
  FnthinkAccountSite _site = FnthinkAccountSite.cn;
  String? _customSiteUrl;
  bool _customSiteEnabled = false;
  final Map<FnthinkAccountSite, FnthinkAccountSession> _sessions = {};
  FnthinkAccountBinding? _binding;
  Timer? _reportTimer;
  int? _runningReportIntervalSec;
  bool _reportInFlight = false;
  DateTime? _lastStatusReportAt;
  String? _lastStatusError;

  // ── 第三期（归档 / 可信确认 / 快捷请求）运行时状态 ──
  Timer? _confirmationTimer;
  Timer? _requestPollTimer;
  Timer? _archiveRetryTimer;
  bool _confirmationPollInFlight = false;
  bool _requestPollInFlight = false;
  Future<void>? _archiveFlushFuture;
  final List<FnthinkTrustedConfirmation> _pendingConfirmations = [];
  final List<FnthinkArchiveQueueItem> _archiveQueue = [];
  bool _archiveQueueLoaded = false;
  Future<void>? _archiveQueueLoadFuture;
  String? _lastArchiveError;
  String? _lastRequestPollError;
  String? _lastConfirmationError;
  DateTime? _lastArchiveSentAt;
  final Set<String> _inFlightRequestIds = <String>{};
  String? _pendingTrustConfirmationId;
  String? _pendingTrustConfirmationAddress;

  bool get isInitialized => _initialized;
  FnthinkAccountSite get site => _site;
  String baseUrlFor(FnthinkAccountSite site) => _baseUrls[site]!;

  /// 已保存的自定义站点地址（即使当前未启用也保留，方便再次启用/编辑）。
  String? get customSiteUrl => _customSiteUrl;

  bool get customSiteEnabled => _customSiteEnabled && _customSiteUrl != null;

  /// 自定义站点展示用主机名（含非默认端口；未配置时为空串）。
  String get customSiteHost => _displayHost(_customSiteUrl);

  String siteDisplayHost(FnthinkAccountSite site) =>
      site == FnthinkAccountSite.custom ? customSiteHost : site.domain;

  static String _displayHost(String? baseUrl) {
    if (baseUrl == null || baseUrl.isEmpty) return '';
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.host.isEmpty) return '';
    if (uri.hasPort && uri.port != 443) return '${uri.host}:${uri.port}';
    return uri.host;
  }

  /// 归一化自定义站点地址：只接受 HTTPS 的纯 origin（可省略 `https://`，
  /// 允许尾部 `/`，拒绝路径 / 查询 / 片段 / 用户信息 / 明文 HTTP）。
  static String? normalizeCustomSiteUrl(String raw) {
    var input = raw.trim();
    if (input.isEmpty || RegExp(r'\s').hasMatch(input)) return null;
    if (!input.contains('://')) input = 'https://$input';
    final uri = Uri.tryParse(input);
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'https') return null;
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    if (uri.path.isNotEmpty && uri.path != '/') return null;
    final host = uri.host.toLowerCase();
    if (host.startsWith('.') || host.endsWith('.') || host.contains('..')) {
      return null;
    }
    int? port;
    if (uri.hasPort) {
      try {
        port = uri.port;
      } catch (_) {
        return null;
      }
      if (port < 1 || port > 65535) return null;
    }
    try {
      final normalized = Uri(
        scheme: 'https',
        host: host,
        port: port == 443 ? null : port,
      ).toString();
      return normalized.endsWith('/')
          ? normalized.substring(0, normalized.length - 1)
          : normalized;
    } catch (_) {
      return null;
    }
  }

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
  int get currentAutoReportIntervalSec =>
      validStatusReportIntervalSec(binding?.reportIntervalSec) ??
      defaultStatusReportIntervalSec;
  String? get lastStatusError => _lastStatusError;
  bool get autoReportRunning => _reportTimer != null;
  List<FnthinkTrustedConfirmation> get pendingConfirmations =>
      List<FnthinkTrustedConfirmation>.unmodifiable(_pendingConfirmations);

  /// 「设为可信设备」收到 428 等待其他可信手机批准时暂存的 confirmationId。
  /// 仅在当前绑定地址码与发起时一致时有效，供用户在对方批准后带 confirmationId 重试。
  String? get pendingTrustConfirmationId {
    final current = binding;
    if (current == null || _pendingTrustConfirmationId == null) return null;
    return _pendingTrustConfirmationAddress == current.addressCode
        ? _pendingTrustConfirmationId
        : null;
  }

  bool get confirmationPolling => _confirmationTimer != null;
  bool get requestPolling => _requestPollTimer != null;
  bool get archiveRetryRunning => _archiveRetryTimer != null;
  int get archiveQueueLength => _archiveQueue.length;
  String? get lastArchiveError => _lastArchiveError;
  String? get lastRequestPollError => _lastRequestPollError;
  String? get lastConfirmationError => _lastConfirmationError;
  DateTime? get lastArchiveSentAt => _lastArchiveSentAt;

  String _safeAvatarSegment(String raw) =>
      raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  String _avatarAccountPrefix(FnthinkAccountSite site, String accountId) =>
      '${site.name}_${_safeAvatarSegment(accountId)}_';

  String _avatarFileName(FnthinkAccountSite site, FnthinkAccountInfo account) =>
      '${_avatarAccountPrefix(site, account.id)}v${account.avatarVersion}.img';

  String _avatarFilePath(
    Directory dir,
    FnthinkAccountSite site,
    FnthinkAccountInfo account,
  ) => '${dir.path}${Platform.pathSeparator}${_avatarFileName(site, account)}';

  /// 当前账号头像的本机缓存文件（同步读，仅当缓存目录已解析且文件存在时非空）。
  File? get cachedAvatarFile {
    final current = session;
    final dir = _avatarDir;
    if (current == null || dir == null || !current.account.hasAvatar) {
      return null;
    }
    final file = File(_avatarFilePath(dir, current.site, current.account));
    return file.existsSync() ? file : null;
  }

  Future<Directory?> _ensureAvatarDir() async {
    final existing = _avatarDir;
    if (existing != null) return existing;
    try {
      final dir = await _resolveAvatarDirPath();
      await dir.create(recursive: true);
      _avatarDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Directory> _resolveAvatarDirPath() async {
    final base = await _avatarDirectoryBuilder();
    return Directory('${base.path}${Platform.pathSeparator}account_avatars');
  }

  Future<void> _deleteAvatarFilesFor(
    FnthinkAccountSite site,
    String accountId, {
    String? keepPath,
  }) async {
    try {
      final dir = _avatarDir ?? await _resolveAvatarDirPath();
      if (!await dir.exists()) return;
      final prefix = _avatarAccountPrefix(site, accountId);
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.path.split(Platform.pathSeparator).last;
        if (!name.startsWith(prefix)) continue;
        if (keepPath != null && entity.path == keepPath) continue;
        try {
          await entity.delete();
        } catch (_) {
          // 清理失败不影响主流程，下次写入/退出会再尝试。
        }
      }
    } catch (_) {
      // 缓存目录不可用时视为没有本机缓存。
    }
  }

  /// 取当前账号头像的本地缓存：命中当前版本文件直接返回；缺失则静默下载；
  /// 弱网/离线返回 null（界面保留首字母头像）。`avatar_not_set` 会清旧缓存。
  Future<File?> loadCachedAvatarFile() async {
    final current = session;
    if (current == null || !current.account.hasAvatar) return null;
    final dir = await _ensureAvatarDir();
    if (dir == null) return null;
    final target = File(_avatarFilePath(dir, current.site, current.account));
    if (await target.exists()) return target;
    await fetchAvatarIfNeeded();
    final updated = session;
    if (updated == null ||
        !updated.account.hasAvatar ||
        updated.site != current.site ||
        updated.account.id != current.account.id) {
      return null;
    }
    final next = File(_avatarFilePath(dir, updated.site, updated.account));
    return (await next.exists()) ? next : null;
  }

  /// 按当前会话的 `avatarVersion` 下载并落盘头像；弱网/离线静默失败。
  String _avatarVersionKeyOf(FnthinkAccountSession current) =>
      '${current.site.id}|${current.account.id}|${current.account.avatarVersion}';

  bool _sessionStillWantsAvatar(FnthinkAccountSession current) {
    final latest = _sessions[current.site];
    return latest != null &&
        latest.account.id == current.account.id &&
        latest.account.hasAvatar &&
        latest.account.avatarVersion == current.account.avatarVersion;
  }

  Future<void> fetchAvatarIfNeeded({bool force = false}) async {
    final dir = await _ensureAvatarDir();
    if (dir == null) return;
    // 同一次调用已尝试过但仍未落盘的版本不重试（防弱网死循环）；
    // 若下载途中版本号推进了（本机上传/远端新头像），下一轮会继续拉新版本。
    final attempted = <String>{};
    while (true) {
      final current = session;
      if (current == null || !current.account.hasAvatar) return;
      final target = File(_avatarFilePath(dir, current.site, current.account));
      if (!force && await target.exists()) return;
      final versionKey = _avatarVersionKeyOf(current);
      if (attempted.contains(versionKey)) return;
      attempted.add(versionKey);

      final inFlight = _avatarFetchFuture;
      if (inFlight != null && _avatarFetchKey == versionKey) {
        await inFlight;
      } else {
        final future = _downloadAvatar(current, dir, target);
        _avatarFetchKey = versionKey;
        _avatarFetchFuture = future;
        try {
          await future;
        } finally {
          if (identical(_avatarFetchFuture, future)) {
            _avatarFetchFuture = null;
            _avatarFetchKey = null;
          }
        }
      }
    }
  }

  Future<void> _downloadAvatar(
    FnthinkAccountSession current,
    Directory dir,
    File target,
  ) async {
    _BinaryResponse response;
    try {
      response = await _requestBytes(current.site, 'GET', '/me/avatar');
    } on FnthinkAccountException catch (e) {
      if (e.code == 'avatar_not_set') {
        final latest = _sessions[current.site];
        if (latest != null &&
            latest.account.id == current.account.id &&
            latest.account.avatarVersion == current.account.avatarVersion &&
            latest.account.hasAvatar) {
          await _deleteAvatarFilesFor(current.site, current.account.id);
          await _saveSession(
            latest.copyWith(account: latest.account.copyWith(hasAvatar: false)),
          );
          notifyListeners();
        }
      }
      return;
    } catch (_) {
      return;
    }
    if (response.bodyBytes.isEmpty) return;
    // 下载途中用户登出、切换账号或本机已上传新版本：迟到旧响应直接丢弃，不写盘也不删新缓存。
    if (!_sessionStillWantsAvatar(current)) return;
    try {
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(response.bodyBytes, flush: true);
      if (!_sessionStillWantsAvatar(current)) {
        try {
          if (await tmp.exists()) await tmp.delete();
        } catch (_) {
          // 临时文件清理失败不掩盖「会话已失效/已换版本」的丢弃语义。
        }
        return;
      }
      if (await target.exists()) await target.delete();
      await tmp.rename(target.path);
      if (!_sessionStillWantsAvatar(current)) {
        try {
          if (await target.exists()) await target.delete();
        } catch (_) {
          // 临时文件清理失败不掩盖「会话已失效/已换版本」的丢弃语义。
        }
        return;
      }
      await _deleteAvatarFilesFor(
        current.site,
        current.account.id,
        keepPath: target.path,
      );
      notifyListeners();
    } catch (_) {
      // 落盘失败不影响账号其他能力，下次打开再重试。
    }
  }

  /// 登录态下先刷新 `/me`，有自定义头像时按新版本拉取；整体静默，弱网保留旧缓存。
  Future<void> refreshAccountAndAvatar() async {
    if (!isLoggedIn) return;
    try {
      final account = await refreshAccount();
      if (account == null || !account.hasAvatar) return;
      await fetchAvatarIfNeeded();
    } catch (_) {
      // 弱网/离线保留旧缓存或首字母头像，不把错误抛给更多页。
    }
  }

  /// 上传已在本机压缩好的头像字节（PNG/JPEG），并用响应版本号更新会话与本地缓存。
  Future<void> uploadAvatar(Uint8List bytes, String mime) async {
    final current = session;
    if (current == null) {
      throw const FnthinkAccountException('unauthorized');
    }
    final response = await _request(
      current.site,
      'POST',
      '/me/avatar',
      body: {'imageBase64': base64Encode(bytes), 'mime': mime},
    );
    final version = (response.json['avatarVersion'] as num?)?.toInt();
    if (version == null || version <= 0) {
      throw const FnthinkAccountException('invalid_response');
    }
    final latest = _sessions[current.site] ?? current;
    final updated = latest.copyWith(
      account: latest.account.copyWith(avatarVersion: version, hasAvatar: true),
    );
    await _saveSession(updated);
    final dir = await _ensureAvatarDir();
    if (dir != null) {
      final target = File(_avatarFilePath(dir, updated.site, updated.account));
      try {
        final tmp = File('${target.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        if (await target.exists()) await target.delete();
        await tmp.rename(target.path);
        await _deleteAvatarFilesFor(
          updated.site,
          updated.account.id,
          keepPath: target.path,
        );
      } catch (_) {
        // 本机缓存写失败不回滚上传；界面仍可回退首字母或下次重新下载。
      }
    }
    notifyListeners();
  }

  /// 恢复默认头像：服务端递增版本并删除图片，本机同步删掉该账号所有头像缓存。
  Future<void> resetAvatar() async {
    final current = session;
    if (current == null) {
      throw const FnthinkAccountException('unauthorized');
    }
    final response = await _request(current.site, 'DELETE', '/me/avatar');
    final version = (response.json['avatarVersion'] as num?)?.toInt();
    if (version == null) {
      throw const FnthinkAccountException('invalid_response');
    }
    final latest = _sessions[current.site] ?? current;
    await _saveSession(
      latest.copyWith(
        account: latest.account.copyWith(
          avatarVersion: version,
          hasAvatar: false,
        ),
      ),
    );
    await _deleteAvatarFilesFor(current.site, latest.account.id);
    notifyListeners();
  }

  String _sessionKey(FnthinkAccountSite site) => '$_sessionKeyPrefix${site.id}';

  Future<void>? _initFuture;

  /// 从安全存储加载站点、两站各自会话与本地绑定。不发网络请求。
  ///
  /// single-flight：冷启动恢复（main）/ 更多页卡片 / 首次归档补库可能并发触发，
  /// 并发重入会把定时器与监听重复挂一遍。
  Future<void> init() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _initOnce().whenComplete(() {
      _initFuture = null;
    });
  }

  Future<void> _initOnce() async {
    await _loadCustomSiteConfig();
    final siteId = await _store.read(siteStoreKey);
    var restoredSite =
        FnthinkAccountSiteX.fromId(siteId) ?? FnthinkAccountSite.cn;
    if (restoredSite == FnthinkAccountSite.custom && !customSiteEnabled) {
      restoredSite = FnthinkAccountSite.cn;
    }
    _site = restoredSite;
    for (final site in FnthinkAccountSite.values) {
      if (site == FnthinkAccountSite.custom && !customSiteEnabled) continue;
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
    await _loadArchiveQueue();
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

  /// 账号页「填入本机地址码」按钮：用户显式点按才走生成口（第一次真要绑定/收货），
  /// 返回分组展示形式；凭证损坏或读取失败返回 null（不悄悄换一枚）。
  Future<String?> ensureLocalAddressCodeLabel() async {
    try {
      final code = await (await _credentialsBuilder()).ensureAddressCode();
      return code.formatted;
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistSite() => _store.write(siteStoreKey, _site.id);

  Future<void> _loadCustomSiteConfig() async {
    String? raw;
    try {
      raw = await _store.read(customSiteStoreKey);
    } catch (_) {
      raw = null;
    }
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final url = normalizeCustomSiteUrl(decoded['baseUrl'] as String? ?? '');
      if (url == null) return;
      _customSiteUrl = url;
      _customSiteEnabled = decoded['enabled'] == true;
      if (_customSiteEnabled) {
        _baseUrls[FnthinkAccountSite.custom] =
            _baseUrlOverrides[FnthinkAccountSite.custom] ?? url;
      }
    } catch (_) {
      // 坏配置按未配置处理，不阻塞启动。
      _customSiteUrl = null;
      _customSiteEnabled = false;
    }
  }

  Future<void> _persistCustomSite() async {
    final url = _customSiteUrl;
    if (url == null) {
      await _store.delete(customSiteStoreKey);
      return;
    }
    await _store.write(
      customSiteStoreKey,
      jsonEncode({'baseUrl': url, 'enabled': _customSiteEnabled}),
    );
  }

  Future<void> _saveSession(FnthinkAccountSession session) async {
    _sessions[session.site] = session;
    await _store.write(_sessionKey(session.site), jsonEncode(session.toJson()));
  }

  Future<void> _clearSession(FnthinkAccountSite site) async {
    final removed = _sessions.remove(site);
    await _store.delete(_sessionKey(site));
    if (removed != null) {
      await _deleteAvatarFilesFor(site, removed.account.id);
    }
    _pendingTrustConfirmationId = null;
    _pendingTrustConfirmationAddress = null;
    final b = _binding;
    if (b != null && b.site == site) {
      _binding = null;
      _pendingConfirmations.clear();
      await _store.delete(bindingStoreKey);
      await _dropArchiveQueueForSite(site);
    }
    _syncAutoReport();
  }

  Future<void> _saveBinding(FnthinkAccountBinding binding) async {
    _binding = binding;
    await _store.write(bindingStoreKey, jsonEncode(binding.toJson()));
    _syncAutoReport();
  }

  Future<void> _clearBinding() async {
    final previous = _binding;
    _binding = null;
    _pendingConfirmations.clear();
    _pendingTrustConfirmationId = null;
    _pendingTrustConfirmationAddress = null;
    await _store.delete(bindingStoreKey);
    if (previous != null) {
      await _dropArchiveQueueForSite(previous.site);
    }
    _syncAutoReport();
  }

  /// 切换当前账号站点：不注销另一站会话，也不把 A 站的 Cookie 带到 B 站。
  Future<void> switchSite(FnthinkAccountSite site) async {
    if (site == FnthinkAccountSite.custom && !customSiteEnabled) return;
    if (_site == site) return;
    _site = site;
    await _persistSite();
    _syncAutoReport();
    notifyListeners();
  }

  /// 保存并启用自定义站点：校验并归一化地址，自动切到自定义站点。
  /// 地址变化时会清掉旧地址的会话、绑定与归档队列，避免旧 Cookie 发往新主机。
  Future<void> configureCustomSite(String rawUrl) async {
    final normalized = normalizeCustomSiteUrl(rawUrl);
    if (normalized == null) {
      throw const FnthinkAccountException('invalid_custom_site_url');
    }
    final previousUrl = _customSiteUrl;
    final endpointChanged = previousUrl != normalized;
    if (endpointChanged) {
      _customSiteEnabled = false;
      _baseUrls.remove(FnthinkAccountSite.custom);
      await _clearSession(FnthinkAccountSite.custom);
      await _dropArchiveQueueForSite(FnthinkAccountSite.custom);
    }
    _customSiteUrl = normalized;
    _customSiteEnabled = true;
    _baseUrls[FnthinkAccountSite.custom] =
        _baseUrlOverrides[FnthinkAccountSite.custom] ?? normalized;
    await _persistCustomSite();
    if (_site != FnthinkAccountSite.custom) {
      _site = FnthinkAccountSite.custom;
      await _persistSite();
    }
    _syncAutoReport();
    notifyListeners();
  }

  /// 停用自定义站点：若是当前站点则先回退到中国站，并清除该站会话与本机绑定；
  /// 已填写的地址保留（enabled=false），方便再次启用或修改。
  Future<void> disableCustomSite() async {
    if (!_customSiteEnabled) return;
    if (_site == FnthinkAccountSite.custom) {
      _site = FnthinkAccountSite.cn;
      await _persistSite();
    }
    _customSiteEnabled = false;
    _baseUrls.remove(FnthinkAccountSite.custom);
    await _clearSession(FnthinkAccountSite.custom);
    await _dropArchiveQueueForSite(FnthinkAccountSite.custom);
    await _persistCustomSite();
    _syncAutoReport();
    notifyListeners();
  }

  Future<http.Response> _sendRequest(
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

    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const FnthinkAccountException('network_timeout', message: '请求超时');
    } on SocketException {
      throw const FnthinkAccountException('network_error', message: '网络不可用');
    } on http.ClientException {
      throw const FnthinkAccountException('network_error', message: '网络请求失败');
    } catch (_) {
      throw const FnthinkAccountException('network_error', message: '网络请求失败');
    }
  }

  Map<String, String> _lowerHeaders(http.Response response) {
    final headers = <String, String>{};
    response.headers.forEach(
      (key, value) => headers[key.toLowerCase()] = value,
    );
    return headers;
  }

  Map<String, Object?> _decodeJsonObject(String text) {
    if (text.trim().isEmpty) return const {};
    try {
      final raw = jsonDecode(text);
      if (raw is Map) return raw.cast<String, Object?>();
    } catch (_) {
      // 非 JSON 响应（网关错误页等）按 HTTP 状态报错。
    }
    return const {};
  }

  Future<Never> _raiseResponseError(
    FnthinkAccountSite site,
    http.Response response, {
    required bool auth,
    required Map<String, Object?> decoded,
  }) async {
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

  Future<_ApiResponse> _request(
    FnthinkAccountSite site,
    String method,
    String path, {
    Map<String, Object?>? body,
    bool auth = true,
  }) async {
    final response = await _sendRequest(
      site,
      method,
      path,
      body: body,
      auth: auth,
    );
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
    final decoded = _decodeJsonObject(text);
    final headers = _lowerHeaders(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _ApiResponse(response.statusCode, headers, decoded, text);
    }
    return _raiseResponseError(site, response, auth: auth, decoded: decoded);
  }

  Future<_BinaryResponse> _requestBytes(
    FnthinkAccountSite site,
    String method,
    String path, {
    bool auth = true,
  }) async {
    final response = await _sendRequest(site, method, path, auth: auth);
    final headers = _lowerHeaders(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _BinaryResponse(response.statusCode, headers, response.bodyBytes);
    }
    String text;
    try {
      text = utf8.decode(response.bodyBytes);
    } on FormatException {
      text = '';
    }
    final decoded = _decodeJsonObject(text);
    return _raiseResponseError(site, response, auth: auth, decoded: decoded);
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
          reportIntervalSec: matched.reportIntervalSec,
          boundAtMs: matched.boundAtMs ?? existing?.boundAtMs ?? 0,
          trusted: matched.role == 'trusted',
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
        a.reportIntervalSec == b.reportIntervalSec &&
        a.trusted == b.trusted &&
        a.boundAtMs == b.boundAtMs;
  }

  /// 绑定本机到当前账号。`addressCodeInput` 可以来自扫码或手动输入，但必须等于本机地址码
  /// （绑定请求用本机私钥签名，别的设备的地址码本机签不出有效签名）。
  Future<FnthinkAccountBinding> bindDevice({
    required String addressCodeInput,
    required String alias,
    required bool statusVisible,
    bool sameAccountL1 = false,
    bool archiveEnabled = false,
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
    // 与服务端 normalizeAlias 完全一致：先对原文查控制字符，再按 Unicode 码点（非 UTF-16 code units）计长。
    if (trimmedAlias.runes.length > 40 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(alias)) {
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
      sameAccountL1: sameAccountL1,
      archiveEnabled: archiveEnabled,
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
        'sameAccountL1': sameAccountL1,
        'archiveEnabled': archiveEnabled,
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
      sameAccountL1: deviceMap['sameAccountL1'] is bool
          ? deviceMap['sameAccountL1'] as bool
          : sameAccountL1,
      archiveEnabled: deviceMap['archiveEnabled'] is bool
          ? deviceMap['archiveEnabled'] as bool
          : archiveEnabled,
      reportIntervalSec:
          validStatusReportIntervalSec(deviceMap['reportIntervalSec']) ??
          _binding?.reportIntervalSec ??
          defaultStatusReportIntervalSec,
      boundAtMs: (deviceMap['boundAt'] as num?)?.toInt() ?? nowMs,
      trusted: deviceMap['role'] == 'trusted',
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

  // ───────────────────────── 第三期：归档 / 可信设备确认 / 同账号快捷请求 ─────────────────────────

  Future<String?> _localAddressMatchingBinding(
    FnthinkAccountBinding currentBinding,
  ) async {
    final local = await _storedAddressCode();
    if (local == null || local.value != currentBinding.addressCode) return null;
    return local.value;
  }

  int _unixSeconds() => _now().toUtc().millisecondsSinceEpoch ~/ 1000;

  /// 把本机标记/取消「可信设备」。签名用本机身份私钥，服务端按地址码验签。
  /// 收紧规则：本机签名不能单独自提权为 trusted —— 首台须网页密码(+TOTP) 开通；
  /// 已有其他可信设备时返回 428 `trusted_confirmation_required`（带 confirmationId），
  /// 由已有可信手机批准后再次调用（默认带上暂存的 confirmationId）完成开通。
  Future<FnthinkAccountBinding> setTrustedDevice(
    bool trusted, {
    String? confirmationId,
  }) async {
    final current = session;
    final currentBinding = binding;
    if (current == null) throw const FnthinkAccountException('unauthorized');
    if (currentBinding == null) {
      throw const FnthinkAccountException('device_not_bound');
    }
    final localAddress = await _localAddressMatchingBinding(currentBinding);
    if (localAddress == null) {
      throw const FnthinkAccountException('local_address_mismatch');
    }
    final effectiveConfirmationId = trusted
        ? (confirmationId ?? pendingTrustConfirmationId)
        : null;
    final ts = _unixSeconds();
    final nonce = _nonceGenerator();
    final signedText = fnthinkAccountTrustSignedText(
      addressCode: localAddress,
      trusted: trusted,
      nonce: nonce,
      ts: ts,
    );
    final signature = await _signText(signedText);
    try {
      final response = await _request(
        current.site,
        'POST',
        '/devices/trust',
        auth: false,
        body: {
          'addressCode': localAddress,
          'trusted': trusted,
          'nonce': nonce,
          'ts': ts,
          'signature': signature,
          'confirmationId': ?effectiveConfirmationId,
        },
      );
      _pendingTrustConfirmationId = null;
      _pendingTrustConfirmationAddress = null;
      final nextTrusted = response.json['trusted'] is bool
          ? response.json['trusted'] as bool
          : response.json['role'] == 'trusted';
      final next = currentBinding.copyWith(trusted: nextTrusted);
      if (!nextTrusted) _pendingConfirmations.clear();
      _lastConfirmationError = null;
      await _saveBinding(next);
      notifyListeners();
      return next;
    } on FnthinkAccountException catch (e) {
      if (trusted &&
          e.code == 'trusted_confirmation_required' &&
          e.extra['confirmationId'] is String) {
        _pendingTrustConfirmationId = e.extra['confirmationId'] as String;
        _pendingTrustConfirmationAddress = localAddress;
      } else if (e.code == 'trusted_confirmation_invalid' ||
          e.code == 'trusted_confirmation_expired' ||
          e.code == 'trusted_confirmation_rejected') {
        _pendingTrustConfirmationId = null;
        _pendingTrustConfirmationAddress = null;
      }
      notifyListeners();
      rethrow;
    }
  }

  /// 可信设备拉取待签批的敏感操作（网页改密/换邮箱/关闭 TOTP/导出/注销）。
  Future<List<FnthinkTrustedConfirmation>> refreshConfirmations() async {
    final current = session;
    final currentBinding = binding;
    if (current == null) {
      throw const FnthinkAccountException('unauthorized');
    }
    if (currentBinding == null || !currentBinding.trusted) {
      _pendingConfirmations.clear();
      return const [];
    }
    final localAddress = await _localAddressMatchingBinding(currentBinding);
    if (localAddress == null) {
      throw const FnthinkAccountException('local_address_mismatch');
    }
    final ts = _unixSeconds();
    final nonce = _nonceGenerator();
    final signedText = fnthinkAccountConfirmPollSignedText(
      addressCode: localAddress,
      nonce: nonce,
      ts: ts,
    );
    final signature = await _signText(signedText);
    try {
      final response = await _request(
        current.site,
        'POST',
        '/devices/confirmations/poll',
        auth: false,
        body: {
          'addressCode': localAddress,
          'nonce': nonce,
          'ts': ts,
          'signature': signature,
        },
      );
      final list = <FnthinkTrustedConfirmation>[];
      final rawList = response.json['confirmations'];
      if (rawList is List) {
        for (final raw in rawList) {
          if (raw is Map) {
            list.add(
              FnthinkTrustedConfirmation.fromJson(raw.cast<String, Object?>()),
            );
          }
        }
      }
      _pendingConfirmations
        ..clear()
        ..addAll(list);
      _lastConfirmationError = null;
      notifyListeners();
      return List<FnthinkTrustedConfirmation>.unmodifiable(list);
    } on FnthinkAccountException catch (e) {
      if (e.code == 'trusted_device_required') {
        _pendingConfirmations.clear();
        await _saveBinding(currentBinding.copyWith(trusted: false));
      } else if (e.code == 'device_not_bound') {
        await _clearBinding();
      }
      _lastConfirmationError = e.code;
      notifyListeners();
      rethrow;
    }
  }

  /// 可信设备对一条待确认操作签批（approve）或拒绝（reject）。
  Future<void> decideConfirmation(
    String confirmationId, {
    required bool approve,
  }) async {
    final current = session;
    final currentBinding = binding;
    if (current == null) throw const FnthinkAccountException('unauthorized');
    if (currentBinding == null) {
      throw const FnthinkAccountException('device_not_bound');
    }
    if (!currentBinding.trusted) {
      throw const FnthinkAccountException('trusted_device_required');
    }
    final localAddress = await _localAddressMatchingBinding(currentBinding);
    if (localAddress == null) {
      throw const FnthinkAccountException('local_address_mismatch');
    }
    final ts = _unixSeconds();
    final nonce = _nonceGenerator();
    final signedText = fnthinkAccountConfirmDecideSignedText(
      addressCode: localAddress,
      confirmationId: confirmationId,
      approve: approve,
      nonce: nonce,
      ts: ts,
    );
    final signature = await _signText(signedText);
    await _request(
      current.site,
      'POST',
      '/devices/confirmations/$confirmationId/decide',
      auth: false,
      body: {
        'addressCode': localAddress,
        'decision': approve ? 'approve' : 'reject',
        'nonce': nonce,
        'ts': ts,
        'signature': signature,
      },
    );
    _pendingConfirmations.removeWhere((c) => c.id == confirmationId);
    _lastConfirmationError = null;
    notifyListeners();
    try {
      await refreshConfirmations();
    } catch (_) {
      // 签批已成功；列表刷新失败留给下一次轮询。
    }
  }

  /// 发送端设备轮询同账号快捷请求（message / L1），逐条交给注入的执行器并回传结果。
  Future<void> pollSameAccountRequestsOnce() async {
    final current = session;
    final currentBinding = binding;
    final executor = _requestExecutor;
    if (current == null || currentBinding == null || executor == null) return;
    if (_requestPollInFlight) return;
    final localAddress = await _localAddressMatchingBinding(currentBinding);
    if (localAddress == null) return;
    _requestPollInFlight = true;
    try {
      final ts = _unixSeconds();
      final nonce = _nonceGenerator();
      final signedText = fnthinkAccountRequestsPollSignedText(
        addressCode: localAddress,
        nonce: nonce,
        ts: ts,
      );
      final signature = await _signText(signedText);
      final response = await _request(
        current.site,
        'POST',
        '/devices/requests/poll',
        auth: false,
        body: {
          'addressCode': localAddress,
          'nonce': nonce,
          'ts': ts,
          'signature': signature,
        },
      );
      await _applyLocalReportIntervalSec(
        validStatusReportIntervalSec(response.json['reportIntervalSec']),
      );
      _lastRequestPollError = null;
      final rawList = response.json['requests'];
      if (rawList is! List) return;
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final request = FnthinkSameAccountRequest.fromJson(
          raw.cast<String, Object?>(),
        );
        if (request.id.isEmpty || _inFlightRequestIds.contains(request.id)) {
          continue;
        }
        _inFlightRequestIds.add(request.id);
        unawaited(_executeSameAccountRequest(current, localAddress, request));
      }
    } on FnthinkAccountException catch (e) {
      if (e.code == 'device_not_bound') {
        await _clearBinding();
      }
      _lastRequestPollError = e.code;
      notifyListeners();
    } catch (e) {
      _lastRequestPollError = _errorCodeOf(e);
      notifyListeners();
    } finally {
      _requestPollInFlight = false;
    }
  }

  Future<void> _executeSameAccountRequest(
    FnthinkAccountSession current,
    String localAddress,
    FnthinkSameAccountRequest request,
  ) async {
    final executor = _requestExecutor;
    if (executor == null) return;
    String status = 'completed';
    Map<String, Object?> result = const <String, Object?>{};
    String? errorCode;
    try {
      final out = await executor(request);
      if (out != null) result = out;
    } on FnthinkAccountException catch (e) {
      status = 'failed';
      errorCode = e.code;
    } catch (e) {
      status = 'failed';
      errorCode = _errorCodeOf(e);
    }
    try {
      final canonicalResult = fnthinkCanonicalizeRequestResult(result);
      final hash = crypto.sha256
          .convert(utf8.encode(canonicalResult))
          .toString();
      final ts = _unixSeconds();
      final nonce = _nonceGenerator();
      final signedText = fnthinkAccountRequestResultSignedText(
        addressCode: localAddress,
        requestId: request.id,
        status: status,
        resultHash: hash,
        nonce: nonce,
        ts: ts,
      );
      final signature = await _signText(signedText);
      await _request(
        current.site,
        'POST',
        '/devices/requests/${request.id}/result',
        auth: false,
        body: {
          'addressCode': localAddress,
          'status': status,
          'result': jsonDecode(canonicalResult),
          if (errorCode != null && errorCode.isNotEmpty)
            'errorCode': fnthinkClipAccountText(errorCode, 64),
          'nonce': nonce,
          'ts': ts,
          'signature': signature,
        },
      );
      _lastRequestPollError = null;
    } on FnthinkAccountException catch (e) {
      // 终态已被其他路径回传过 ⇒ 409 属于正常收尾，不记成错误。
      if (e.code != 'request_already_finished') {
        _lastRequestPollError = e.code;
      }
    } catch (e) {
      _lastRequestPollError = _errorCodeOf(e);
    } finally {
      _inFlightRequestIds.remove(request.id);
      notifyListeners();
    }
  }

  // ── 归档（网页只读收信） ──

  Future<void> _loadArchiveQueue() {
    if (_archiveQueueLoaded) return Future<void>.value();
    return _archiveQueueLoadFuture ??= _loadArchiveQueueFromStore()
        .whenComplete(() {
          _archiveQueueLoadFuture = null;
        });
  }

  Future<void> _loadArchiveQueueFromStore() async {
    final raw = await _store.read(archiveQueueStoreKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          // 读盘期间可能有新通知已加入内存队列：按业务键去重合并，不能覆盖或重复。
          final seen = <String>{
            for (final e in _archiveQueue)
              '${e.siteId}|${e.addressCode}|${e.archiveId}',
          };
          for (final item in decoded) {
            final parsed = FnthinkArchiveQueueItem.fromJson(item);
            if (parsed == null) continue;
            final key =
                '${parsed.siteId}|${parsed.addressCode}|${parsed.archiveId}';
            if (seen.add(key)) _archiveQueue.add(parsed);
          }
          if (_archiveQueue.length > 100) {
            _archiveQueue.removeRange(0, _archiveQueue.length - 100);
          }
        }
      } catch (_) {
        // 坏队列按空处理，不影响启动。
      }
    }
    _archiveQueueLoaded = true;
  }

  Future<void> _persistArchiveQueue() async {
    try {
      await _store.write(
        archiveQueueStoreKey,
        jsonEncode(_archiveQueue.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // 持久化失败不阻塞归档补传；内存队列仍会继续尝试。
    }
  }

  Future<void> _dropArchiveQueueForSite(FnthinkAccountSite site) async {
    final before = _archiveQueue.length;
    _archiveQueue.removeWhere((item) => item.siteId == site.id);
    if (_archiveQueue.length != before) await _persistArchiveQueue();
  }

  /// 通知入库成功后调用：仅在本机已登录、已绑定且开启「网页只读收信」时入队。
  ///
  /// 归档是**额外**能力，失败不回滚也不影响本地历史与通知转发。
  Future<void> archiveNotification(Map<String, dynamic> record) async {
    if (!_initialized) {
      // 冷启动时账号服务在 main.dart 里异步 init；首帧补库（离线缓存合并）的归档回调
      // 可能先到。这里按需初始化一次，不能因为竞态静默丢掉这条归档。
      try {
        await init();
      } catch (e) {
        debugPrint('[account] 归档前初始化账号服务失败：$e');
        return;
      }
    }
    final current = session;
    final currentBinding = binding;
    if (current == null ||
        currentBinding == null ||
        !currentBinding.archiveEnabled) {
      return;
    }
    final rawId = '${record['id'] ?? ''}'.trim();
    final postTimeMs =
        (record['postTime'] as num?)?.toInt() ??
        _now().toUtc().millisecondsSinceEpoch;
    // 服务端 archive_id 校验为 ^[A-Za-z0-9_.:-]{1,64}$；原生历史记录 id 是
    // "$packageName:$tag:$id:$now"，sbn.tag 可含 '/'、空格或中文，也常超过 64 字符。
    // 对不合规 id 用确定性 sha256（64 位小写十六进制）做映射：既必过服务端校验，
    // 又保证同一条通知在重试/补传时 archive_uid 不变（服务端按它幂等去重）。
    final archiveId =
        rawId.isNotEmpty && RegExp(r'^[A-Za-z0-9_.:-]{1,64}$').hasMatch(rawId)
        ? rawId
        : crypto.sha256
              .convert(
                utf8.encode(
                  rawId.isNotEmpty
                      ? rawId
                      : '${record['packageName'] ?? ''}|${record['title'] ?? ''}|${record['content'] ?? ''}|$postTimeMs',
                ),
              )
              .toString();
    await _loadArchiveQueue();
    final payloadJson = fnthinkCanonicalizeArchivePayload(
      title: '${record['title'] ?? ''}',
      body: '${record['content'] ?? ''}',
      appName: '${record['appName'] ?? ''}',
      packageName: '${record['packageName'] ?? ''}',
      postedAt: postTimeMs,
    );
    if (utf8.encode(payloadJson).length > 8192) return;
    final item = FnthinkArchiveQueueItem(
      siteId: current.site.id,
      addressCode: currentBinding.addressCode,
      archiveId: archiveId,
      payloadJson: payloadJson,
    );
    _archiveQueue.removeWhere(
      (e) =>
          e.siteId == item.siteId &&
          e.addressCode == item.addressCode &&
          e.archiveId == item.archiveId,
    );
    _archiveQueue.add(item);
    if (_archiveQueue.length > 100) {
      _archiveQueue.removeRange(0, _archiveQueue.length - 100);
    }
    await _persistArchiveQueue();
    _syncAutoReport();
    notifyListeners();
    unawaited(_flushArchiveQueue());
  }

  /// 把当前绑定下已入队的归档逐条签名上传；网络失败保留队列，等下一个周期重试。
  /// 并发触发复用同一趟上传（single-flight）：原实现在两个 await 之后才置 in-flight 标志，
  /// 通知连发时 N 个并发调用同时穿透守卫，把每条通知重复上传 N 次并刷爆服务端限流。
  Future<void> flushArchiveQueue() => _flushArchiveQueue();

  Future<void> _flushArchiveQueue() {
    return _archiveFlushFuture ??= _flushArchiveQueueImpl().whenComplete(() {
      _archiveFlushFuture = null;
    });
  }

  Future<void> _flushArchiveQueueImpl() async {
    if (!_initialized) return;
    await _loadArchiveQueue();
    var changed = false;
    var stopLoop = false;
    try {
      // 上传途中新入队的同站项在本轮接着补传；最多 10 轮兜底防高频写入退不出。
      for (var round = 0; round < 10 && !stopLoop; round++) {
        final current = session;
        final currentBinding = binding;
        if (current == null ||
            currentBinding == null ||
            !currentBinding.archiveEnabled) {
          break;
        }
        final localAddress = await _localAddressMatchingBinding(currentBinding);
        if (localAddress == null) break;
        final snapshot = List<FnthinkArchiveQueueItem>.from(_archiveQueue);
        var attempted = 0;
        for (final item in snapshot) {
          if (item.siteId != current.site.id ||
              item.addressCode != localAddress) {
            continue;
          }
          if (!_archiveQueue.contains(item)) continue;
          attempted++;
          final ts = _unixSeconds();
          final nonce = _nonceGenerator();
          final hash = crypto.sha256
              .convert(utf8.encode(item.payloadJson))
              .toString();
          final signedText = fnthinkAccountArchiveSignedText(
            addressCode: item.addressCode,
            archiveId: item.archiveId,
            payloadHash: hash,
            nonce: nonce,
            ts: ts,
          );
          final signature = await _signText(signedText);
          try {
            await _request(
              current.site,
              'POST',
              '/devices/archive',
              auth: false,
              body: {
                'addressCode': item.addressCode,
                'archiveId': item.archiveId,
                'payload': jsonDecode(item.payloadJson),
                'nonce': nonce,
                'ts': ts,
                'signature': signature,
              },
            );
            _archiveQueue.remove(item);
            changed = true;
            _lastArchiveError = null;
            _lastArchiveSentAt = _now();
          } on FnthinkAccountException catch (e) {
            if (e.code == 'archive_not_enabled') {
              _archiveQueue.removeWhere(
                (q) =>
                    q.siteId == current.site.id &&
                    q.addressCode == localAddress,
              );
              await _saveBinding(
                currentBinding.copyWith(archiveEnabled: false),
              );
              changed = true;
              _lastArchiveError = e.code;
              stopLoop = true;
              break;
            }
            if (e.code == 'device_not_bound') {
              await _clearBinding();
              _lastArchiveError = e.code;
              stopLoop = true;
              break;
            }
            if (e.code == 'invalid_archive') {
              // 服务端判坏项只丢当前这一条继续下一条，避免单条坏数据卡住整批。
              _archiveQueue.remove(item);
              changed = true;
              _lastArchiveError = e.code;
              continue;
            }
            _lastArchiveError = e.code;
            stopLoop = true;
            break;
          }
        }
        if (attempted == 0) break;
        // 每轮落盘一次，进程中途被杀也不会重发已完成上传的项。
        if (changed) {
          await _persistArchiveQueue();
          changed = false;
        }
      }
    } finally {
      if (changed) await _persistArchiveQueue();
      _syncAutoReport();
      notifyListeners();
    }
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
      await _applyLocalReportIntervalSec(
        validStatusReportIntervalSec(response.json['reportIntervalSec']),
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

  /// 设置本机状态上报间隔（秒，30–3600 整数）：先写云端设备记录，成功后更新本地定时器周期。
  Future<void> setStatusReportInterval(int seconds) async {
    if (validStatusReportIntervalSec(seconds) == null) {
      throw const FnthinkAccountException('invalid_report_interval');
    }
    final current = session;
    if (current == null) {
      throw const FnthinkAccountException('unauthorized');
    }
    final currentBinding = binding;
    if (currentBinding == null) {
      throw const FnthinkAccountException('device_not_bound');
    }
    await _request(
      current.site,
      'PATCH',
      '/devices/${currentBinding.addressCode}/report-interval',
      body: {'reportIntervalSec': seconds},
    );
    final latest = _binding;
    if (latest != null) {
      await _saveBinding(latest.copyWith(reportIntervalSec: seconds));
    }
  }

  Future<bool> _applyLocalReportIntervalSec(int? sec) async {
    if (sec == null ||
        sec < minStatusReportIntervalSec ||
        sec > maxStatusReportIntervalSec) {
      return false;
    }
    final current = _binding;
    if (current == null || current.reportIntervalSec == sec) return false;
    await _saveBinding(current.copyWith(reportIntervalSec: sec));
    return true;
  }

  void _syncAutoReport() {
    final shouldRun =
        _initialized && isLoggedIn && binding?.statusVisible == true;
    if (shouldRun) {
      final int sec = currentAutoReportIntervalSec;
      if (_reportTimer == null || _runningReportIntervalSec != sec) {
        _reportTimer?.cancel();
        _runningReportIntervalSec = sec;
        _reportTimer = Timer.periodic(Duration(seconds: sec), (_) {
          unawaited(_autoReportTick());
        });
      }
    } else {
      _reportTimer?.cancel();
      _reportTimer = null;
      _runningReportIntervalSec = null;
    }
    _syncPhase3Timers();
  }

  void _syncPhase3Timers() {
    final currentBinding = binding;
    // 可信设备确认轮询：只有本机被标成 trusted 才开，取消信任立即停。
    if (_initialized && isLoggedIn && currentBinding?.trusted == true) {
      _confirmationTimer ??= Timer.periodic(confirmationPollInterval, (_) {
        unawaited(_confirmationTick());
      });
    } else {
      _confirmationTimer?.cancel();
      _confirmationTimer = null;
    }
    // 同账号快捷请求轮询：只要已登录且已绑定，并且装配了执行器，就接单执行。
    if (_initialized &&
        isLoggedIn &&
        currentBinding != null &&
        _requestExecutor != null) {
      _requestPollTimer ??= Timer.periodic(requestPollInterval, (_) {
        unawaited(pollSameAccountRequestsOnce());
      });
    } else {
      _requestPollTimer?.cancel();
      _requestPollTimer = null;
    }
    // 归档补传：仅当开启网页只读收信且队列非空时才有必要周期重试。
    if (_initialized &&
        isLoggedIn &&
        currentBinding?.archiveEnabled == true &&
        _archiveQueue.isNotEmpty) {
      _archiveRetryTimer ??= Timer.periodic(archiveRetryInterval, (_) {
        unawaited(_flushArchiveQueue());
      });
    } else {
      _archiveRetryTimer?.cancel();
      _archiveRetryTimer = null;
    }
  }

  Future<void> _confirmationTick() async {
    if (_confirmationPollInFlight) return;
    _confirmationPollInFlight = true;
    try {
      await refreshConfirmations();
    } on FnthinkAccountException catch (e) {
      debugPrint('[account] 可信确认轮询失败：$e');
    } catch (e) {
      debugPrint('[account] 可信确认轮询异常：$e');
    } finally {
      _confirmationPollInFlight = false;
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
    _runningReportIntervalSec = null;
    _confirmationTimer?.cancel();
    _confirmationTimer = null;
    _requestPollTimer?.cancel();
    _requestPollTimer = null;
    _archiveRetryTimer?.cancel();
    _archiveRetryTimer = null;
    super.dispose();
  }
}

typedef FnthinkDeviceSnapshotReader = Future<DeviceSnapshot?> Function();
typedef FnthinkAccountSigner = Future<String?> Function(Uint8List bytes);
