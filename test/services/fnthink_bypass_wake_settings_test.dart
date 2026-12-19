import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_bypass_wake_settings.dart';
import 'package:notice_transmit/services/fnthink_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 幻念旁路唤醒（通知门铃）三把新键：默认全关 / 全空，且与接收总开关互不派生。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const settings = FnthinkBypassWakeSettings();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('没写过 ⇒ 默认关 / 空包名 / 空关键词', () async {
    expect(await settings.enabled, isFalse);
    expect(await settings.package, '');
    expect(await settings.keyword, '');
  });

  test('写入后读回同一份，且存的是三把独立键', () async {
    await settings.setEnabled(true);
    await settings.setPackage(' com.example.doorbell ');
    await settings.setKeyword(' ping ');

    expect(await settings.enabled, isTrue);
    expect(await settings.package, 'com.example.doorbell');
    expect(await settings.keyword, 'ping');

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getBool(FnthinkBypassWakeSettings.keyBypassWakeEnabled),
      isTrue,
    );
    expect(
      prefs.getString(FnthinkBypassWakeSettings.keyBypassWakePackage),
      'com.example.doorbell',
    );
    expect(
      prefs.getString(FnthinkBypassWakeSettings.keyBypassWakeKeyword),
      'ping',
    );
  });

  test('翻门铃开关不碰接收总开关（互不派生）', () async {
    await settings.setEnabled(true);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(FnthinkSettings.keyReceiveEnabled), isNull);

    await settings.setEnabled(false);
    expect(prefs.getBool(FnthinkSettings.keyReceiveEnabled), isNull);
  });
}
