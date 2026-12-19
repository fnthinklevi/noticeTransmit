// 发送端把接收到的**回传消息**整理成可读文本（2026-12-19 补）。
//
// 接收端回传的标题是协议机器词（`location-report` / `device-state` / `notif-report` …），
// 正文也可能是设备快照或定位 JSON。直接把这些原样丢给用户，屏幕上就是英文键名与花括号。
// 本文件只做**展示层转换**：数据库里的原始标题与正文一个字节都不改；解析失败/旧格式
// 一律回退原文，不让一条旧消息因为新界面解析不了而变空。
//
// 发送端界面语言可能是中文或英文，所以格式化的标签全部走 [AppLocalizations]。
library;

import 'dart:convert';

import 'package:fnthink_push/fnthink_push.dart';

import '../l10n/app_localizations.dart';
import '../models/device_snapshot.dart';

const Map<String, String> _machineReportActions = {
  'battery-report': 'battery:get',
  'temperature-report': 'temperature:get',
  'signal-report': 'signal:get',
  'network-report': 'network:get',
  'device-info': 'device:info',
  'storage-report': 'storage:get',
  'notif-report': 'notifications:report',
  'sms-search': 'sms:search',
  'call-log-search': 'calls:search',
  'contacts-search': 'contacts:search',
  'location-report': 'location:get',
  'camera-snap': 'camera:snap',
};

String? _reportAction(FnthinkContract? contract, String title) {
  if (title.isEmpty) return null;
  if (title == 'device-state') return 'device_state:push';
  return contract?.l2ReportActionByTitle(title) ??
      contract?.l1ReportActionByTitle(title) ??
      _machineReportActions[title];
}

/// 把协议里的回传标题翻成当前语言的可读标题；不认识的标题原样返回。
String fnthinkReportTitle(
  AppLocalizations l10n,
  FnthinkContract? contract,
  String title,
) {
  if (title.isEmpty) return title;
  final action = _reportAction(contract, title);
  return switch (action) {
    'device_state:push' => l10n.fnthinkReportTitleDeviceState,
    'battery:get' => l10n.fnthinkReportTitleBattery,
    'temperature:get' => l10n.fnthinkReportTitleTemperature,
    'signal:get' => l10n.fnthinkReportTitleSignal,
    'network:get' => l10n.fnthinkReportTitleNetwork,
    'device:info' => l10n.fnthinkReportTitleDeviceState,
    'storage:get' => l10n.fnthinkReportTitleStorage,
    'notifications:report' => l10n.fnthinkReportTitleNotifications,
    'sms:search' => l10n.fnthinkReportTitleSms,
    'calls:search' => l10n.fnthinkReportTitleCalls,
    'contacts:search' => l10n.fnthinkReportTitleContacts,
    'location:get' => l10n.fnthinkReportTitleLocation,
    'camera:snap' => l10n.fnthinkReportTitleCamera,
    _ => title,
  };
}

/// 把回传正文整理成可读文本；未知形态/解析失败回退 [body]。
///
/// [body] 应当是已经从图像 JSON 中拆出的事实文字（调用方先用
/// `parseFnthinkReportPayload` 拆图），本函数只处理纯文本/结构化文本。
String fnthinkReportDisplayBody({
  required AppLocalizations l10n,
  FnthinkContract? contract,
  required String title,
  required String body,
}) {
  if (body.trim().isEmpty) return body;
  final action = _reportAction(contract, title);
  final byAction = switch (action) {
    'device_state:push' => _formatDeviceState(l10n, body),
    'battery:get' => _formatBattery(l10n, body),
    'temperature:get' => _formatTemperature(l10n, body),
    'signal:get' => _formatSignal(l10n, body),
    'network:get' => _formatNetwork(l10n, body),
    'device:info' => _formatDeviceInfo(l10n, body),
    'storage:get' => _formatStorage(l10n, body),
    'location:get' => _formatLocation(l10n, body),
    'camera:snap' => _formatPhoto(l10n, body),
    _ => null,
  };
  if (byAction != null) return byAction;
  return _formatGenericJson(l10n, body) ?? body;
}

String _line(AppLocalizations l10n, String label, String value) =>
    l10n.fnthinkReportLine(label, value);

Object? _decodeJson(String body) {
  final trimmed = body.trim();
  if (!trimmed.startsWith('{')) return null;
  try {
    return jsonDecode(trimmed);
  } catch (_) {
    return null;
  }
}

/// 设备快照 JSON → 逐项可读文本（复用设备状态页的本地化标签与格式化函数）。
String? _formatDeviceState(AppLocalizations l10n, String body) {
  final decoded = _decodeJson(body);
  if (decoded is! Map) return null;
  final s = DeviceSnapshot.fromMap(decoded);
  final lines = <String>[];
  void add(String label, String? value) {
    if (value != null && value.trim().isNotEmpty) {
      lines.add(_line(l10n, label, value.trim()));
    }
  }

  add(l10n.snapshotModel, s.model);
  add(l10n.snapshotBrand, s.brand);
  add(l10n.snapshotManufacturer, s.manufacturer);
  if (s.osVersion != null) {
    add(
      l10n.snapshotSystemVersion,
      s.sdkInt == null
          ? 'Android ${s.osVersion}'
          : l10n.snapshotSystemVersionValue(s.osVersion!, s.sdkInt!),
    );
  }
  add(l10n.snapshotNetwork, _networkLabel(l10n, s.network));
  if (s.batteryLevel != null) {
    add(
      l10n.snapshotBattery,
      l10n.snapshotBatteryValue(
        s.batteryLevel!,
        s.batteryCharging == null
            ? l10n.unreadableField
            : (s.batteryCharging!
                  ? l10n.batteryChargingState
                  : l10n.batteryDischargingState),
      ),
    );
  }
  if (s.batteryTemperatureC != null) {
    add(
      l10n.snapshotBatteryTemp,
      l10n.snapshotBatteryTempValue(s.batteryTemperatureC!.toStringAsFixed(1)),
    );
  }
  if (s.storageUsedMb != null && s.storageTotalMb != null) {
    add(
      l10n.snapshotStorage,
      l10n.snapshotStorageValue(_gb(s.storageUsedMb!), _gb(s.storageTotalMb!)),
    );
  }
  if (s.memoryAvailableMb != null && s.memoryTotalMb != null) {
    add(
      l10n.snapshotMemory,
      l10n.snapshotMemoryValue(
        _gb(s.memoryAvailableMb!),
        _gb(s.memoryTotalMb!),
      ),
    );
  }
  if (s.brightnessPercent != null) {
    add(
      l10n.snapshotBrightness,
      l10n.snapshotBrightnessValue(
        s.brightnessPercent!,
        switch (s.brightnessMode) {
          'auto' => l10n.brightnessModeAuto,
          'manual' => l10n.brightnessModeManual,
          _ => l10n.unreadableField,
        },
      ),
    );
  }
  if (s.uptimeSeconds != null) {
    add(
      l10n.snapshotUptime,
      l10n.snapshotUptimeValue(
        s.uptimeSeconds! ~/ 86400,
        (s.uptimeSeconds! % 86400) ~/ 3600,
        (s.uptimeSeconds! % 3600) ~/ 60,
      ),
    );
  }
  if (s.capturedAtMs > 0) {
    lines.add(l10n.snapshotCapturedAt(_formatDateTime(s.capturedAtMs)));
  }
  if (lines.isEmpty) return null;
  return lines.join('\n');
}

String? _networkLabel(AppLocalizations l10n, String? network) {
  if (network == null || network.isEmpty) return null;
  return switch (network) {
    'wifi' => l10n.netWifi,
    'cellular' => l10n.netCellular,
    'vpn' => l10n.netVpn,
    'ethernet' => l10n.netEthernet,
    'none' => l10n.netNone,
    'other' => l10n.netOther,
    _ => network,
  };
}

String _gb(double mb) => (mb / 1024).toStringAsFixed(1);

void _addCaptured(AppLocalizations l10n, List<String> lines, int millis) {
  if (millis > 0) {
    lines.add(l10n.snapshotCapturedAt(_formatDateTime(millis)));
  }
}

DeviceSnapshot? _snapshotOf(String body) {
  final decoded = _decodeJson(body);
  if (decoded is! Map) return null;
  return DeviceSnapshot.fromMap(decoded);
}

/// L1 电量回传：只显示电量与充电状态。
String? _formatBattery(AppLocalizations l10n, String body) {
  final s = _snapshotOf(body);
  if (s == null) return null;
  final lines = <String>[];
  final value = s.batteryLevel == null
      ? l10n.unreadableField
      : l10n.snapshotBatteryValue(
          s.batteryLevel!,
          s.batteryCharging == null
              ? l10n.unreadableField
              : (s.batteryCharging!
                    ? l10n.batteryChargingState
                    : l10n.batteryDischargingState),
        );
  lines.add(_line(l10n, l10n.snapshotBattery, value));
  _addCaptured(l10n, lines, s.capturedAtMs);
  return lines.join('\n');
}

/// L1 温度回传：当前快照只有电池温度这一项。
String? _formatTemperature(AppLocalizations l10n, String body) {
  final s = _snapshotOf(body);
  if (s == null) return null;
  final lines = <String>[
    _line(
      l10n,
      l10n.snapshotBatteryTemp,
      s.batteryTemperatureC == null
          ? l10n.unreadableField
          : l10n.snapshotBatteryTempValue(
              s.batteryTemperatureC!.toStringAsFixed(1),
            ),
    ),
  ];
  _addCaptured(l10n, lines, s.capturedAtMs);
  return lines.join('\n');
}

String _cellularSignalValue(AppLocalizations l10n, int? dbm, int? level) {
  if (dbm == null && level == null) return l10n.unreadableField;
  if (dbm != null && level != null) {
    return l10n.fnthinkReportSignalValue(dbm, level);
  }
  if (dbm != null) return '$dbm dBm';
  return '$level/4';
}

int _wifiBars(int rssi) {
  if (rssi >= -55) return 4;
  if (rssi >= -65) return 3;
  if (rssi >= -75) return 2;
  if (rssi >= -85) return 1;
  return 0;
}

/// L1 信号回传：当前网络类型 + 蜂窝信号（dBm/档位）+ Wi-Fi RSSI（换算 0–4 格）。
String? _formatSignal(AppLocalizations l10n, String body) {
  final s = _snapshotOf(body);
  if (s == null) return null;
  final lines = <String>[
    _line(
      l10n,
      l10n.snapshotNetwork,
      _networkLabel(l10n, s.network) ?? l10n.unreadableField,
    ),
    _line(
      l10n,
      l10n.fnthinkReportSignalCellular,
      _cellularSignalValue(l10n, s.cellularSignalDbm, s.cellularSignalLevel),
    ),
    _line(
      l10n,
      l10n.fnthinkReportSignalWifi,
      s.wifiRssiDbm == null
          ? l10n.unreadableField
          : l10n.fnthinkReportSignalValue(
              s.wifiRssiDbm!,
              _wifiBars(s.wifiRssiDbm!),
            ),
    ),
  ];
  _addCaptured(l10n, lines, s.capturedAtMs);
  return lines.join('\n');
}

/// L1 网络回传：类型、互联网连通验证、计费状态、上下行带宽。
String? _formatNetwork(AppLocalizations l10n, String body) {
  final s = _snapshotOf(body);
  if (s == null) return null;
  String yesNo(bool? value, String yes, String no) =>
      value == null ? l10n.unreadableField : (value ? yes : no);
  final lines = <String>[
    _line(
      l10n,
      l10n.snapshotNetwork,
      _networkLabel(l10n, s.network) ?? l10n.unreadableField,
    ),
    _line(
      l10n,
      l10n.fnthinkReportNetworkValidated,
      yesNo(
        s.networkValidated,
        l10n.fnthinkReportNetworkYes,
        l10n.fnthinkReportNetworkNo,
      ),
    ),
    _line(
      l10n,
      l10n.fnthinkReportNetworkMetered,
      yesNo(
        s.networkMetered,
        l10n.fnthinkReportNetworkMeteredYes,
        l10n.fnthinkReportNetworkMeteredNo,
      ),
    ),
    _line(
      l10n,
      l10n.fnthinkReportNetworkDown,
      s.networkDownKbps == null
          ? l10n.unreadableField
          : l10n.fnthinkReportKbps(s.networkDownKbps!),
    ),
    _line(
      l10n,
      l10n.fnthinkReportNetworkUp,
      s.networkUpKbps == null
          ? l10n.unreadableField
          : l10n.fnthinkReportKbps(s.networkUpKbps!),
    ),
  ];
  _addCaptured(l10n, lines, s.capturedAtMs);
  return lines.join('\n');
}

/// L1 设备信息回传：型号/品牌/厂商/系统/亮度/运行时长。
String? _formatDeviceInfo(AppLocalizations l10n, String body) {
  final s = _snapshotOf(body);
  if (s == null) return null;
  final system = s.osVersion == null
      ? l10n.unreadableField
      : (s.sdkInt == null
            ? 'Android ${s.osVersion}'
            : l10n.snapshotSystemVersionValue(s.osVersion!, s.sdkInt!));
  final brightness = s.brightnessPercent == null
      ? l10n.unreadableField
      : l10n.snapshotBrightnessValue(
          s.brightnessPercent!,
          switch (s.brightnessMode) {
            'auto' => l10n.brightnessModeAuto,
            'manual' => l10n.brightnessModeManual,
            _ => l10n.unreadableField,
          },
        );
  final uptime = s.uptimeSeconds == null
      ? l10n.unreadableField
      : l10n.snapshotUptimeValue(
          s.uptimeSeconds! ~/ 86400,
          (s.uptimeSeconds! % 86400) ~/ 3600,
          (s.uptimeSeconds! % 3600) ~/ 60,
        );
  final lines = <String>[
    _line(l10n, l10n.snapshotModel, s.model ?? l10n.unreadableField),
    _line(l10n, l10n.snapshotBrand, s.brand ?? l10n.unreadableField),
    _line(
      l10n,
      l10n.snapshotManufacturer,
      s.manufacturer ?? l10n.unreadableField,
    ),
    _line(l10n, l10n.snapshotSystemVersion, system),
    _line(l10n, l10n.snapshotBrightness, brightness),
    _line(l10n, l10n.snapshotUptime, uptime),
  ];
  _addCaptured(l10n, lines, s.capturedAtMs);
  return lines.join('\n');
}

/// L1 存储与内存回传。
String? _formatStorage(AppLocalizations l10n, String body) {
  final s = _snapshotOf(body);
  if (s == null) return null;
  final used = s.storageUsedMb;
  final totalStorage = s.storageTotalMb;
  final totalMemory = s.memoryTotalMb;
  final availableMemory = s.memoryAvailableMb;
  final lines = <String>[
    _line(
      l10n,
      l10n.snapshotStorage,
      used == null || totalStorage == null
          ? l10n.unreadableField
          : l10n.snapshotStorageValue(_gb(used), _gb(totalStorage)),
    ),
    _line(
      l10n,
      l10n.snapshotMemory,
      availableMemory == null || totalMemory == null
          ? l10n.unreadableField
          : l10n.snapshotMemoryValue(_gb(availableMemory), _gb(totalMemory)),
    ),
  ];
  _addCaptured(l10n, lines, s.capturedAtMs);
  return lines.join('\n');
}

/// 当前定位 JSON → 可读文本；同时兼容旧版接收端回传的单行坐标文本。
String? _formatLocation(AppLocalizations l10n, String body) {
  final decoded = _decodeJson(body);
  if (decoded is Map) {
    final lat = _num(decoded['lat']);
    final lon = _num(decoded['lon']);
    if (lat == null || lon == null) return null;
    final lines = <String>[
      _line(l10n, l10n.fnthinkReportLocationLat, lat.toStringAsFixed(6)),
      _line(l10n, l10n.fnthinkReportLocationLon, lon.toStringAsFixed(6)),
    ];
    final altitude = _num(decoded['altitudeMeters']);
    lines.add(
      _line(
        l10n,
        l10n.fnthinkReportLocationAltitude,
        altitude == null
            ? l10n.fnthinkReportLocationUnavailableValue
            : l10n.fnthinkReportLocationAltitudeValue(
                altitude.toStringAsFixed(1),
              ),
      ),
    );
    final accuracy = _num(decoded['accuracyMeters']);
    if (accuracy != null && accuracy > 0) {
      lines.add(
        _line(
          l10n,
          l10n.fnthinkReportLocationAccuracy,
          l10n.fnthinkReportLocationAccuracyValue('${accuracy.round()}'),
        ),
      );
    }
    final address = '${decoded['address'] ?? ''}'.trim();
    lines.add(
      _line(
        l10n,
        l10n.fnthinkReportLocationAddress,
        address.isEmpty ? l10n.fnthinkReportLocationUnavailableValue : address,
      ),
    );
    final provider = '${decoded['provider'] ?? ''}'.trim();
    if (provider.isNotEmpty) {
      lines.add(
        _line(
          l10n,
          l10n.fnthinkReportLocationProvider,
          _providerLabel(l10n, provider),
        ),
      );
    }
    final timeMs = _num(decoded['timeMillis']);
    if (timeMs != null && timeMs > 0) {
      lines.add(
        _line(
          l10n,
          l10n.fnthinkReportLocationTime,
          _formatDateTime(timeMs.round()),
        ),
      );
    }
    final live = decoded['live'];
    if (live is bool) {
      lines.add(
        _line(
          l10n,
          l10n.fnthinkReportLocationLive,
          live
              ? l10n.fnthinkReportLocationLiveCurrent
              : l10n.fnthinkReportLocationLiveLastKnown,
        ),
      );
    }
    return lines.join('\n');
  }
  // 兼容旧版（纯文本单行坐标）回传：解析不了就回退原文，不丢内容。
  return _formatLegacyLocationText(l10n, body);
}

String? _formatLegacyLocationText(AppLocalizations l10n, String body) {
  final match = RegExp(
    r'^\s*([+-]?\d+(?:\.\d+)?)\s*,\s*([+-]?\d+(?:\.\d+)?)'
    r'(?:\s+±(\d+)m)?(?:\s+([A-Za-z0-9_]+))?(?:\s+(\d{2}-\d{2}\s+\d{2}:\d{2}))?\s*$',
  ).firstMatch(body);
  if (match == null) return null;
  final lat = double.tryParse(match.group(1)!);
  final lon = double.tryParse(match.group(2)!);
  if (lat == null || lon == null) return null;
  final lines = <String>[
    _line(l10n, l10n.fnthinkReportLocationLat, lat.toStringAsFixed(6)),
    _line(l10n, l10n.fnthinkReportLocationLon, lon.toStringAsFixed(6)),
  ];
  final accuracy = match.group(3);
  if (accuracy != null) {
    lines.add(
      _line(
        l10n,
        l10n.fnthinkReportLocationAccuracy,
        l10n.fnthinkReportLocationAccuracyValue(accuracy),
      ),
    );
  }
  final provider = match.group(4);
  if (provider != null) {
    lines.add(
      _line(
        l10n,
        l10n.fnthinkReportLocationProvider,
        _providerLabel(l10n, provider),
      ),
    );
  }
  final stamp = match.group(5);
  if (stamp != null) {
    lines.add(_line(l10n, l10n.fnthinkReportLocationTime, stamp));
  }
  return lines.join('\n');
}

String _providerLabel(AppLocalizations l10n, String provider) {
  return switch (provider) {
    'gps' => 'GPS',
    'network' => l10n.fnthinkReportLocationProviderNetwork,
    'passive' => l10n.fnthinkReportLocationProviderPassive,
    'fused' => l10n.fnthinkReportLocationProviderFused,
    _ => provider,
  };
}

/// 图像回传如果带着原始 JSON 进来，只取事实文字，绝不把 base64 糊到界面。
String? _formatPhoto(AppLocalizations l10n, String body) {
  final decoded = _decodeJson(body);
  if (decoded is! Map) return null;
  final text = '${decoded['text'] ?? ''}'.trim();
  if (text.isNotEmpty) return text;
  if (decoded['imageOmitted'] == true) return l10n.fnthinkPhotoOmitted;
  return null;
}

/// 其它回传若恰好是 JSON 对象：转成逐行 `键: 值`，跳过空的与巨大的 base64。
String? _formatGenericJson(AppLocalizations l10n, String body) {
  final decoded = _decodeJson(body);
  if (decoded is! Map) return null;
  if (decoded.containsKey('imageBase64')) return null;
  final lines = <String>[];
  for (final entry in decoded.entries) {
    final value = entry.value;
    if (value == null) continue;
    if (value is String && value.trim().isEmpty) continue;
    if (value is List && value.isEmpty) continue;
    if (value is Map && value.isEmpty) continue;
    final text = switch (value) {
      String s => s,
      num n => n.toString(),
      bool b => b.toString(),
      _ => jsonEncode(value),
    };
    lines.add(_line(l10n, '${entry.key}', text));
  }
  if (lines.isEmpty) return null;
  return lines.join('\n');
}

num? _num(Object? v) {
  if (v is num) return v;
  if (v is String) return num.tryParse(v.trim());
  return null;
}

String _formatDateTime(int millis) {
  final t = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int v) => v < 10 ? '0$v' : '$v';
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}
