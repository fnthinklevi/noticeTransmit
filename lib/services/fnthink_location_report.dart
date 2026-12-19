// 「收到指令后立刻定位」回传载荷的组装（T124 片C 的 `location:get`）。
//
// 纯函数：输入是原生交回来的一条当前定位
// （`{lat, lon, altitudeMeters, accuracyMeters, provider, timeMillis, address, live}`），
// 输出是**结构化 JSON 正文**。发送端拿到后按当前语言格式化成可读文本
// （见 `fnthink_report_display.dart`），原始载荷仍按消息正文入库，便于追溯。
//
// 口径：
//  - 坐标必须是数值；缺 lat/lon 回空串（调用方读成 `location-failed`），不编；
//  - 缺失的可选字段不写（高度/精度/地址取不到就不出现，发送端按缺省处理）；
//  - `live=false` 表示实时定位没拿到、回退到了最近一次已知定位，由发送端明确标注。
library;

import 'dart:convert';

/// [fix] 必须至少有数值型 lat/lon；两者缺一或非数时回空串。
String formatFnthinkLocationReport(Map<String, Object?> fix) {
  final lat = _number(fix['lat']);
  final lon = _number(fix['lon']);
  if (lat == null || lon == null) return '';
  final payload = <String, Object?>{
    'lat': lat,
    'lon': lon,
    if (_number(fix['altitudeMeters']) != null)
      'altitudeMeters': _number(fix['altitudeMeters']),
    if (_number(fix['accuracyMeters']) != null &&
        _number(fix['accuracyMeters'])! > 0)
      'accuracyMeters': _number(fix['accuracyMeters']),
    if ('${fix['provider'] ?? ''}'.trim().isNotEmpty)
      'provider': '${fix['provider']}'.trim(),
    if (_number(fix['timeMillis']) != null && _number(fix['timeMillis'])! > 0)
      'timeMillis': _number(fix['timeMillis'])!.round(),
    if ('${fix['address'] ?? ''}'.trim().isNotEmpty)
      'address': '${fix['address']}'.trim(),
    if (fix['live'] is bool) 'live': fix['live'],
  };
  return jsonEncode(payload);
}

num? _number(Object? v) {
  if (v is num) return v;
  if (v is String) return num.tryParse(v.trim());
  return null;
}
