import 'dart:convert';

import 'package:fnthink_push/fnthink_push.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/l10n/app_localizations.dart';
import 'package:notice_transmit/services/fnthink_report_display.dart';

/// 发送端把回传消息整理成人话（2026-12-19 补）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final contract = FnthinkContract.readFile();
  late AppLocalizations zh;
  late AppLocalizations en;

  setUpAll(() async {
    zh = await AppLocalizations.delegate.load(const Locale('zh'));
    en = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('回传标题', () {
    test('协议机器词按当前语言换成可读标题', () {
      expect(
        fnthinkReportTitle(zh, contract, 'device-state'),
        zh.fnthinkReportTitleDeviceState,
      );
      expect(
        fnthinkReportTitle(zh, contract, 'location-report'),
        zh.fnthinkReportTitleLocation,
      );
      expect(
        fnthinkReportTitle(en, contract, 'location-report'),
        'Current location',
      );
      expect(
        fnthinkReportTitle(zh, contract, 'notif-report'),
        zh.fnthinkReportTitleNotifications,
      );
      expect(
        fnthinkReportTitle(zh, contract, 'camera-snap'),
        zh.fnthinkReportTitleCamera,
      );
    });

    test('契约不可用也能靠稳定机器词兜底；不认识的标题原样返回', () {
      expect(
        fnthinkReportTitle(zh, null, 'location-report'),
        zh.fnthinkReportTitleLocation,
      );
      expect(fnthinkReportTitle(zh, contract, 'hello'), 'hello');
      expect(fnthinkReportTitle(zh, contract, ''), '');
    });
  });

  group('设备信息回传可读化', () {
    test('把快照 JSON 转成逐项标签，不暴露英文键名与花括号', () {
      final body = jsonEncode({
        'model': 'Pixel 9 Pro',
        'brand': 'Google',
        'osVersion': '16',
        'sdkInt': 36,
        'network': 'wifi',
        'batteryLevel': 85,
        'batteryCharging': true,
        'storageTotalMb': 102400.0,
        'storageFreeMb': 51200.0,
        'memoryTotalMb': 8192.0,
        'memoryAvailableMb': 4096.0,
        'brightnessPercent': 60,
        'brightnessMode': 'auto',
        'capturedAtMs': 1752205200000,
      });
      final text = fnthinkReportDisplayBody(
        l10n: zh,
        contract: contract,
        title: 'device-state',
        body: body,
      );
      expect(text, contains('${zh.snapshotModel}：Pixel 9 Pro'));
      expect(text, contains('${zh.snapshotSystemVersion}：'));
      expect(text, contains('16'));
      expect(text, contains('${zh.snapshotBattery}：85%'));
      expect(text, contains('${zh.snapshotStorage}：'));
      expect(text, contains('50.0 GB'));
      expect(text, contains('100.0 GB'));
      expect(text, contains('${zh.snapshotMemory}：'));
      expect(text, contains('4.0 GB'));
      expect(text, contains('${zh.snapshotBrightness}：60%'));
      expect(text, isNot(contains('"model"')));
      expect(text, isNot(contains('{')));
      // 英文界面同一份载荷换成英文标签与分隔符。
      final enText = fnthinkReportDisplayBody(
        l10n: en,
        contract: contract,
        title: 'device-state',
        body: body,
      );
      expect(enText, contains('Model: Pixel 9 Pro'));
      expect(enText, isNot(contains('型号')));
    });

    test('坏载荷/空对象回退原文，不把消息显示变空', () {
      const broken = '{"model": "x", ';
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'device-state',
          body: broken,
        ),
        broken,
      );
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'device-state',
          body: '{}',
        ),
        '{}',
      );
    });
  });

  group('定位回传可读化', () {
    test('结构化当前定位：经纬度、高度、精度、地址、来源、时间与实时标记', () {
      final body = jsonEncode({
        'lat': 31.2304161,
        'lon': 121.4737014,
        'altitudeMeters': 12.5,
        'accuracyMeters': 25.0,
        'provider': 'gps',
        'timeMillis': 1752205200000,
        'address': '上海市黄浦区人民大道',
        'live': true,
      });
      final text = fnthinkReportDisplayBody(
        l10n: zh,
        contract: contract,
        title: 'location-report',
        body: body,
      );
      expect(text, contains('${zh.fnthinkReportLocationLat}：31.230416'));
      expect(text, contains('${zh.fnthinkReportLocationLon}：121.473701'));
      expect(text, contains('${zh.fnthinkReportLocationAltitude}：12.5 米'));
      expect(text, contains('${zh.fnthinkReportLocationAccuracy}：±25 米'));
      expect(text, contains('${zh.fnthinkReportLocationAddress}：上海市黄浦区人民大道'));
      expect(text, contains('${zh.fnthinkReportLocationProvider}：GPS'));
      expect(text, contains('${zh.fnthinkReportLocationLive}：'));
      expect(text, contains(zh.fnthinkReportLocationLiveCurrent));
      expect(text, isNot(contains('"')));
    });

    test('高度缺失写未提供；回退的最近定位明确标注', () {
      final text = fnthinkReportDisplayBody(
        l10n: zh,
        contract: contract,
        title: 'location-report',
        body: jsonEncode({'lat': 1.0, 'lon': 2.0, 'live': false}),
      );
      expect(text, contains('${zh.fnthinkReportLocationAltitude}：未提供'));
      expect(text, contains('${zh.fnthinkReportLocationLive}：'));
      expect(text, contains(zh.fnthinkReportLocationLiveLastKnown));
    });

    test('兼容旧版纯文本坐标回传，也整理成可读文本', () {
      final text = fnthinkReportDisplayBody(
        l10n: zh,
        contract: contract,
        title: 'location-report',
        body: '31.230416,121.473701 ±25m gps 07-12 09:31',
      );
      expect(text, contains('${zh.fnthinkReportLocationLat}：31.230416'));
      expect(text, contains('${zh.fnthinkReportLocationLon}：121.473701'));
      expect(text, contains('${zh.fnthinkReportLocationAccuracy}：±25 米'));
      expect(text, contains('${zh.fnthinkReportLocationProvider}：GPS'));
      expect(text, contains('07-12 09:31'));
    });

    test('旧文案解析不了就回退原文', () {
      const raw = '一台看不懂的定位回传';
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'location-report',
          body: raw,
        ),
        raw,
      );
    });
  });

  group('其它回传与隐私', () {
    test('普通文本回传（短信/通话/联系人）保持原文', () {
      const text = '09-01 10:00 10086 验证码 123456';
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'sms-search',
          body: text,
        ),
        text,
      );
    });

    test('未知 JSON 对象转逐行键值，含图片 base64 的不把 base64 糊出来', () {
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'custom-report',
          body: '{"alpha":"一","beta":2}',
        ),
        'alpha：一\nbeta：2',
      );
      const imagePayload = '{"imageBase64":"QUJDREVGRw=="}';
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'camera-snap',
          body: imagePayload,
        ),
        imagePayload,
      );
      expect(
        fnthinkReportDisplayBody(
          l10n: zh,
          contract: contract,
          title: 'camera-snap',
          body: '{"text":"拍照成功","imageBase64":"QUJD"}',
        ),
        '拍照成功',
      );
    });
  });
}
