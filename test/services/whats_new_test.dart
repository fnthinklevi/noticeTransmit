import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/update_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// T203：升级后首启那一句「这次更新带来了什么」。
///
/// 钉的是四件事（都在数据层，弹层那半份排版与守卫各自在别处）：
/// ① 每次真正升级都算：patch（1.6.9→1.6.10）与 build 级（1.6.10+188→+189）都落盘；
/// ② 写入点只落那一次，且两份日志都空白时什么都不落；
/// ③ 读的那三条判据少一条都不弹（侧载／装的不是那一版／已经弹过／空壳）；
/// ④ 语言裁决沿用 `pickUpdateChangelog` —— 英文没写就回退中文，不混排。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  const zh = Locale('zh');
  const en = Locale('en');

  VersionCheckResult checkResult({
    required String version,
    int build = 200,
    String notes = '修掉了数据库锁死\n门铃降级后改用短轮询',
    String notesEn = '',
    bool hasUpdate = true,
  }) => VersionCheckResult(
    hasUpdate: hasUpdate,
    latestVersion: version,
    latestBuild: build,
    forceUpdate: false,
    changelog: notes,
    changelogEn: notesEn,
    downloadUrl: 'https://example.invalid/app.apk',
    fileSize: 1,
    minSupportedVersion: '1.0.0',
  );

  group('版本身份：versionName+build（每次升级都换一个）', () {
    test('带 build；build 缺失时退回 versionName（兼容旧服务端）', () {
      expect(whatsNewIdentity('1.6.10', 188), '1.6.10+188');
      expect(whatsNewIdentity(' 1.6.10 ', 188), '1.6.10+188');
      expect(whatsNewIdentity('1.6.10', 0), '1.6.10');
    });
  });

  group('落盘：唯一写入点（确认安装那一刻）', () {
    test('大版本升级 ⇒ 三枚键都落，落的是版本身份', () async {
      final prefs = await SharedPreferences.getInstance();
      final staged = await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '1.6.4',
        fromBuild: 170,
        update: checkResult(version: '1.7.0', build: 200),
      );
      expect(staged, isTrue);
      expect(prefs.getString(kWhatsNewVersionKey), '1.7.0+200');
      expect(prefs.getString(kWhatsNewZhKey), contains('数据库锁死'));
      expect(prefs.getString(kWhatsNewEnKey), '');
    });

    test('patch 升级也落（1.6.9→1.6.10）', () async {
      final prefs = await SharedPreferences.getInstance();
      final staged = await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '1.6.9',
        fromBuild: 171,
        update: checkResult(version: '1.6.10', build: 188),
      );
      expect(staged, isTrue);
      expect(prefs.getString(kWhatsNewVersionKey), '1.6.10+188');
    });

    test('同 versionName、build 级升级也落（1.6.10+188→+189）', () async {
      final prefs = await SharedPreferences.getInstance();
      final staged = await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '1.6.10',
        fromBuild: 188,
        update: checkResult(version: '1.6.10', build: 189),
      );
      expect(staged, isTrue);
      expect(prefs.getString(kWhatsNewVersionKey), '1.6.10+189');
    });

    test('同版本同 build / hasUpdate=false ⇒ 什么都不落', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(
        await stageWhatsNewChangelog(
          prefs: prefs,
          fromVersion: '1.6.10',
          fromBuild: 188,
          update: checkResult(version: '1.6.10', build: 188),
        ),
        isFalse,
      );
      expect(
        await stageWhatsNewChangelog(
          prefs: prefs,
          fromVersion: '1.6.10',
          fromBuild: 188,
          update: checkResult(version: '1.6.10', build: 189, hasUpdate: false),
        ),
        isFalse,
      );
      expect(prefs.getString(kWhatsNewVersionKey), isNull);
    });

    test('不是从「检查更新→确认安装」来的（侧载，update 为 null）⇒ 不落', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(
        await stageWhatsNewChangelog(
          prefs: prefs,
          fromVersion: '1.6.4',
          fromBuild: 170,
          update: null,
        ),
        isFalse,
      );
      expect(prefs.getString(kWhatsNewVersionKey), isNull);
    });

    test('两份日志都是空白 ⇒ 不落（落进去首启就弹成空壳）', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(
        await stageWhatsNewChangelog(
          prefs: prefs,
          fromVersion: '1.6.4',
          fromBuild: 170,
          update: checkResult(version: '1.7.0', notes: '  \n  ', notesEn: '\n'),
        ),
        isFalse,
      );
      expect(prefs.getString(kWhatsNewZhKey), isNull);
    });
  });

  group('读：三条判据少一条都不弹', () {
    test('正常一份 ⇒ 出中文那一条，字面量 `\\n` 归一化成真换行', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.7.0',
          changelogZh: r'第一条\n第二条',
          changelogEn: 'one\\ntwo',
          shownVersion: null,
          currentVersion: '1.7.0',
          locale: zh,
        ),
        '第一条\n第二条',
      );
    });

    test('没有待读日志（侧载／没走过那次确认安装）⇒ null', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: null,
          changelogZh: null,
          changelogEn: null,
          shownVersion: null,
          currentVersion: '1.7.0',
          locale: zh,
        ),
        isNull,
        reason: '没走过那条路就是无话可说；弹空壳或拿旧日志凑一句都是不实陈述',
      );
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '   ',
          changelogZh: '有内容',
          changelogEn: '',
          shownVersion: null,
          currentVersion: '1.7.0',
          locale: zh,
        ),
        isNull,
      );
    });

    test('装上的并不是落盘那一版 ⇒ null（那份日志说的不是这次更新）', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.7.0',
          changelogZh: '1.7 的新功能',
          changelogEn: '',
          shownVersion: null,
          currentVersion: '1.8.0',
          locale: zh,
        ),
        isNull,
      );
    });

    test('这一版已经弹过 ⇒ null（一次性，不是每次启动）', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.7.0',
          changelogZh: '1.7 的新功能',
          changelogEn: '',
          shownVersion: '1.7.0',
          currentVersion: '1.7.0',
          locale: zh,
        ),
        isNull,
      );
    });

    test('两份日志全空白 ⇒ null（不许弹空壳）', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.7.0',
          changelogZh: '  \n\n ',
          changelogEn: '',
          shownVersion: null,
          currentVersion: '1.7.0',
          locale: zh,
        ),
        isNull,
      );
    });

    test('语言裁决只有一处：英文没写就回退中文，写了就用英文', () {
      String? picked(Locale locale, String notesEn) => pickWhatsNewChangelog(
        pendingVersion: '1.7.0',
        changelogZh: '中文那一份',
        changelogEn: notesEn,
        shownVersion: null,
        currentVersion: '1.7.0',
        locale: locale,
      );
      expect(picked(en, ''), '中文那一份');
      expect(picked(en, 'English copy'), 'English copy');
      expect(picked(zh, 'English copy'), '中文那一份');
    });
  });

  group('管理器的读口与"弹过"记号（首启弹一次、二启不弹）', () {
    test('落盘 ⇒ 读到一次；记过这一版身份之后读不到', () async {
      final manager = AppUpdateManager.instance;
      final prefs = await SharedPreferences.getInstance();
      // 拿本机这版的身份当目标造；from 用更早的一版，保证 stage 一定落盘。
      final staged = await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '0.1.0',
        fromBuild: 0,
        update: checkResult(
          version: manager.currentVersion,
          build: manager.currentBuild,
          notes: '这一版的说明',
        ),
      );
      expect(staged, isTrue);

      expect(
        await manager.readWhatsNewChangelog(locale: zh),
        pickWhatsNewPopupText('这一版的说明', locale: zh),
        reason: '首启必须读到弹窗文案，否则"落盘"那一半就白做了',
      );

      await manager.markWhatsNewShown(manager.currentIdentity);
      expect(
        await manager.readWhatsNewChangelog(locale: zh),
        isNull,
        reason: '二启再弹就等于每次启动都打断用户一次',
      );
    });
  });

  group('1.6.10 及更早客户端落盘的形态（只有 versionName）也认', () {
    // 落盘那一发跑在**旧版本**上：1.6.10 的 stageWhatsNewChangelog 写的是
    // `update.latestVersion.trim()`（没有 build）。1.6.10 → 1.6.11 那一次升级，
    // 待读值是 `1.6.11`、本机身份是 `1.6.11+190` —— 只按身份逐字比就永远对不上，
    // 「1.6.11 必须弹」会静默落空。这一组就是钉住那一条。
    test('待读只有版本号、本机身份带 build ⇒ 照样弹', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.6.11',
          changelogZh: '1.6.11 的内容',
          changelogEn: '',
          shownVersion: null,
          currentVersion: '1.6.11+190',
          currentVersionName: '1.6.11',
          locale: zh,
        ),
        '1.6.11 的内容',
      );
    });

    test('「已弹」那一枚只有版本号 ⇒ 不再弹（一次性仍然成立）', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.6.11',
          changelogZh: '1.6.11 的内容',
          changelogEn: '',
          shownVersion: '1.6.11',
          currentVersion: '1.6.11+190',
          currentVersionName: '1.6.11',
          locale: zh,
        ),
        isNull,
      );
    });

    test('兼容不等于放水：待读是别的版本 ⇒ 仍然什么都不弹', () {
      expect(
        pickWhatsNewChangelog(
          pendingVersion: '1.6.10',
          changelogZh: '1.6.10 的内容',
          changelogEn: '',
          shownVersion: null,
          currentVersion: '1.6.11+190',
          currentVersionName: '1.6.11',
          locale: zh,
        ),
        isNull,
        reason: '拿上一版的日志当"这次更新"就是一句不实陈述',
      );
    });

    test('whatsNewSameVersion：身份 / 版本号两种形态都认，空与别的版本不认', () {
      expect(
        whatsNewSameVersion(
          '1.6.11+190',
          currentIdentity: '1.6.11+190',
          currentVersionName: '1.6.11',
        ),
        isTrue,
      );
      expect(
        whatsNewSameVersion(
          '1.6.11',
          currentIdentity: '1.6.11+190',
          currentVersionName: '1.6.11',
        ),
        isTrue,
      );
      expect(
        whatsNewSameVersion(
          ' 1.6.11 ',
          currentIdentity: '1.6.11+190',
          currentVersionName: '1.6.11',
        ),
        isTrue,
      );
      expect(
        whatsNewSameVersion(
          null,
          currentIdentity: '1.6.11+190',
          currentVersionName: '1.6.11',
        ),
        isFalse,
      );
      expect(
        whatsNewSameVersion(
          '1.6.10+188',
          currentIdentity: '1.6.11+190',
          currentVersionName: '1.6.11',
        ),
        isFalse,
      );
      // 没给 versionName 时只认身份（老用例与老调用点不必被迫补参数）
      expect(
        whatsNewSameVersion('1.6.11', currentIdentity: '1.6.11+190'),
        isFalse,
      );
    });
  });

  group('「更多 → 更新内容」那一行：同源同判据，只少"弹过没有"这一条闸', () {
    test('弹过之后仍然读得到；首启那一枚已经读不到', () async {
      final manager = AppUpdateManager.instance;
      final prefs = await SharedPreferences.getInstance();
      await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '0.1.0',
        fromBuild: 0,
        update: checkResult(
          version: manager.currentVersion,
          build: manager.currentBuild,
          notes: '这一版的说明',
        ),
      );
      await manager.markWhatsNewShown(manager.currentIdentity);

      expect(
        await manager.readWhatsNewChangelog(locale: zh),
        isNull,
        reason: '首启那一枚是一次性的',
      );
      expect(
        await manager.readWhatsNewEntry(locale: zh),
        '这一版的说明',
        reason: '这一行是常驻入口，弹过之后还得能看',
      );
    });

    test('没走过应用内升级（侧载）⇒ 那一行也读不到，不弹空壳', () async {
      final manager = AppUpdateManager.instance;
      expect(await manager.readWhatsNewEntry(locale: zh), isNull);
    });

    test('装的不是落盘那一版 ⇒ 那一行同样读不到（不拿别的版本凑数）', () async {
      final manager = AppUpdateManager.instance;
      final prefs = await SharedPreferences.getInstance();
      await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '0.1.0',
        fromBuild: 0,
        update: checkResult(version: '9.9.9', build: 999, notes: '别的版本的内容'),
      );
      expect(await manager.readWhatsNewEntry(locale: zh), isNull);
    });
  });

  group('本版首启弹窗：一句话文案 vs 完整更新内容', () {
    test('弹窗只展示认可的一句话，中英各自成句；「更新内容」仍是完整条目', () async {
      final manager = AppUpdateManager.instance;
      final prefs = await SharedPreferences.getInstance();
      await stageWhatsNewChangelog(
        prefs: prefs,
        fromVersion: '0.1.0',
        fromBuild: 0,
        update: checkResult(
          version: manager.currentVersion,
          build: manager.currentBuild,
          notes: '完整中文更新内容',
          notesEn: 'Full English changelog',
        ),
      );

      expect(
        await manager.readWhatsNewChangelog(locale: zh),
        '新增 L1/L2/L3 远程控制与旁路唤醒，并修复通知转发稳定性问题；升级后请将位置开关关闭再重新打开，完成「始终允许」后台定位授权。',
      );
      expect(
        await manager.readWhatsNewChangelog(locale: en),
        'Added L1/L2/L3 remote control and bypass wake, with notification forwarding stability fixes; after upgrading, toggle Location off and on again to grant background location ("Allow all the time").',
      );
      expect(await manager.readWhatsNewEntry(locale: zh), '完整中文更新内容');
      expect(
        await manager.readWhatsNewEntry(locale: en),
        'Full English changelog',
      );
    });

    test('一句话文案留空时回落完整日志（保持旧版默认行为）', () {
      expect(
        pickWhatsNewPopupText('完整内容', locale: zh, briefZh: '', briefEn: ''),
        '完整内容',
      );
      expect(
        pickWhatsNewPopupText('完整内容', locale: en, briefZh: '', briefEn: ''),
        '完整内容',
      );
    });
  });
}
