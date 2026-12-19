import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_location_report.dart';

/// 「收到指令后立刻定位」回传载荷的组装（T124 片C-2 的 `location:get`）。
///
/// 2026-12-19 起回传的是**结构化 JSON 正文**（发送端再按界面语言格式化）：
///  ① 经纬度、高度、精度、来源、时间、地址、是否实时定位都要如实带上；
///  ② 缺失的可选字段不写（不编 0、不编"刚刚"）；
///  ③ 连坐标都没有 ⇒ 回空串（调用方读成 `location-failed`）；
///  ④ 这一层不含界面语言（纯 JSON 机器字段，读的人在另一台上由发送端翻译）。
void main() {
  group('定位回传结构化载荷', () {
    test('经纬度 + 高度 + 精度 + 来源 + 时间 + 地址 + live 都在', () {
      final text = formatFnthinkLocationReport({
        'lat': 31.2304161,
        'lon': 121.4737014,
        'altitudeMeters': 12.5,
        'accuracyMeters': 25.0,
        'provider': 'gps',
        'timeMillis': 1752205200000,
        'address': '上海市黄浦区人民大道',
        'live': true,
      });
      final map = jsonDecode(text) as Map<String, dynamic>;
      expect(map['lat'], 31.2304161);
      expect(map['lon'], 121.4737014);
      expect(map['altitudeMeters'], 12.5);
      expect(map['accuracyMeters'], 25.0);
      expect(map['provider'], 'gps');
      expect(map['timeMillis'], 1752205200000);
      expect(map['address'], '上海市黄浦区人民大道');
      expect(map['live'], true);
    });

    test('实时定位失败回退的标记原样带上（live=false）', () {
      final map = jsonDecode(
        formatFnthinkLocationReport({'lat': 1.0, 'lon': 2.0, 'live': false}),
      ) as Map<String, dynamic>;
      expect(map['live'], false);
    });

    test('缺失不编：高度/精度/来源/时间/地址缺了就各自不写', () {
      final map = jsonDecode(
        formatFnthinkLocationReport({'lat': 1.5, 'lon': 2.5}),
      ) as Map<String, dynamic>;
      expect(map, {'lat': 1.5, 'lon': 2.5});
      expect(map.containsKey('altitudeMeters'), isFalse);
      expect(map.containsKey('accuracyMeters'), isFalse);
      expect(map.containsKey('provider'), isFalse);
      expect(map.containsKey('timeMillis'), isFalse);
      expect(map.containsKey('address'), isFalse);
      expect(map.containsKey('live'), isFalse);
    });

    test('连坐标都没有 ⇒ 空串（调用方读成没成，不许拿空话冒充）', () {
      expect(formatFnthinkLocationReport(const {}), '');
      expect(formatFnthinkLocationReport(const {'accuracyMeters': 5.0}), '');
      // 只有一半更糟：报了半个坐标比"没有"更容易被读成一条真读数
      expect(formatFnthinkLocationReport(const {'lat': 1.0}), '');
      expect(formatFnthinkLocationReport(const {'lon': 2.0}), '');
    });

    test('精度非正不带那格；空字符串的可选字段不写', () {
      final map = jsonDecode(
        formatFnthinkLocationReport({
          'lat': 1.0,
          'lon': 2.0,
          'accuracyMeters': 0.0,
          'provider': '  ',
          'address': '',
        }),
      ) as Map<String, dynamic>;
      expect(map.containsKey('accuracyMeters'), isFalse);
      expect(map.containsKey('provider'), isFalse);
      expect(map.containsKey('address'), isFalse);
    });

    test('这一层是机器字段，不带界面语言', () {
      final text = formatFnthinkLocationReport({
        'lat': 1.0,
        'lon': 2.0,
        'provider': 'network',
        'timeMillis': 1752205200000,
      });
      expect(RegExp(r'[\u4e00-\u9fff]').hasMatch(text), isFalse);
    });
  });
}
