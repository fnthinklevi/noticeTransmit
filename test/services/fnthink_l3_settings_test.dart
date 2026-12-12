import 'dart:io';

import 'package:fnthink_push/fnthink_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/services/fnthink_l3_settings.dart';

/// T51：L3 能力表的**设备侧那一半**（设置项词表 + 纯解析 + 派发）。
///
/// 这一组钉的是五件事：
///  ① 词表来自契约，代码里不重复写一遍（两端各持一份映射是刻意的，名单**只能**在契约里）；
///  ② `grant` 与 `toggle` 两种形态分开 —— 原生侧至今**没有**静默改系统设置的能力，
///     那七项 `grant` 全部是「跳设置页请用户自己点」，混成一张没有 mode 的表，
///     界面上就会把两种承诺显示成同一种；
///  ③ 认不出的设置项一律拒，**不静默跳过**；
///  ④ 每次都要确认，且**没有免确认这条路**（契约 allowSkipConfirm: false）；
///  ⑤ 先有授权才谈得上翻的那两项：缺授权就是缺，**不自动去拿**。
class RecordingExecutor implements FnthinkL3Executor {
  final List<String> calls = [];
  bool failEverything = false;
  bool throwEverything = false;

  @override
  Future<bool> grant(FnthinkL3Setting setting) async {
    calls.add('grant(${setting.key})');
    if (throwEverything) throw StateError('bridge down');
    return !failEverything;
  }

  @override
  Future<bool> toggle(FnthinkL3Setting setting) async {
    calls.add('toggle(${setting.key})');
    if (throwEverything) throw StateError('bridge down');
    return !failEverything;
  }

  @override
  Future<bool> execute(FnthinkL3Setting setting) async {
    calls.add('execute(${setting.key})');
    if (throwEverything) throw StateError('bridge down');
    return !failEverything;
  }
}

void main() {
  final contract = FnthinkContract.readFile();

  group('契约词表（唯一出处）', () {
    test('读得到设置项，且每一项都有形态与落点（项数不在这里写死）', () {
      final settings = contract.l3Settings;
      expect(settings, isNotEmpty);
      expect(
        l3SettingsCoveredByDevice(contract),
        isTrue,
        reason: '契约加了设置项而设备侧没接 ⇒ 对端能发一个这台机器做不了的动作',
      );
      for (final entry in settings.entries) {
        expect(
          entry.value.native,
          isNotEmpty,
          reason: '${entry.key} 没写落点 = 契约说有、设备上找不到',
        );
        expect(contract.l3SettingModes, contains(entry.value.mode));
      }
    });

    test('三种形态都有实例（grant/toggle/execute — T189 加了 execute）', () {
      expect(contract.l3SettingModes, ['grant', 'toggle', 'execute']);
      final settings = contract.l3Settings.values;
      expect(settings.where((s) => s.isGrant), isNotEmpty);
      expect(settings.where((s) => s.isToggle), isNotEmpty);
      expect(settings.where((s) => s.isExecute), isNotEmpty);
    });

    test('先有授权才谈得上翻的那两项，都是 toggle', () {
      final needs = contract.l3SettingsRequiringExistingGrant;
      expect(needs, isNotEmpty);
      for (final key in needs) {
        expect(
          contract.l3Settings[key]!.isToggle,
          isTrue,
          reason: '$key 不是 toggle：要求「先有授权才翻」的只可能是 toggle',
        );
      }
    });

    test('执行失败回的那一个词在顶层 receipts 词表里', () {
      expect(contract.l3SettingsReceipt, 'failed_action');
    });
  });

  group('parseL3Item：四种拒的理由各不相同', () {
    test('认得出的两项各解析成设置项（确认过之后）', () {
      expect(
        parseL3Item(contract, 'exact_alarm', confirmedThisTime: true),
        FnthinkL3Ok(contract.l3Settings['exact_alarm']!),
      );
      expect(
        parseL3Item(contract, 'monitoring', confirmedThisTime: true),
        FnthinkL3Ok(contract.l3Settings['monitoring']!),
      );
    });

    test('item 为空或 null ⇒ missing-item（不猜一个设置项出来）', () {
      for (final given in [null, '']) {
        expect(
          parseL3Item(contract, given),
          const FnthinkL3Rejected('missing-item'),
        );
      }
    });

    test('词表外的项 ⇒ unknown-setting:<名>，不静默跳过', () {
      expect(
        parseL3Item(contract, 'wipe_everything', confirmedThisTime: true),
        const FnthinkL3Rejected('unknown-setting:wipe_everything'),
      );
      expect(
        parseL3Item(contract, 'wipe_everything'),
        isA<FnthinkL3Rejected>(),
      );
    });

    test('没确认 ⇒ confirm-required（且没有免确认这条路）', () {
      // ⚠ 本组最要紧的一条：跳过它 = L3 这一档变成"发一次就生效"，
      // 而这一档的全部意义就是每次都要用户自己点一下
      expect(
        parseL3Item(contract, 'exact_alarm'),
        const FnthinkL3Rejected('confirm-required'),
      );
      expect(
        contract.boolOf(const ['capabilities', 'l3', 'allowSkipConfirm']),
        isFalse,
        reason: '契约里没有免确认这条路',
      );
    });

    test('T134 尾巴：missing-grant 改指本机状态，纯函数不再判授权', () {
      // 旧判据（grantedKeys 缺 ⇒ missing-grant）已随对端清单读法退役；
      // 新家：判定层 `_rejectL3Item` 与执行前 pre-check（runner），
      // 读口唯一作者 `FnthinkL3LocalState`，两处行为各有用例钉。
      expect(
        parseL3Item(contract, 'monitoring', confirmedThisTime: true),
        isA<FnthinkL3Ok>(),
        reason: '纯函数不再读授权 —— 在这里拒它会让「本机在不在位」没有出处',
      );
    });

    test('不需要预授权的 grant 项不查已授权清单（去拿授权正是它要做的事）', () {
      expect(
        parseL3Item(contract, 'battery_optimization', confirmedThisTime: true),
        isA<FnthinkL3Ok>(),
      );
    });
  });

  group('派发：grant 与 toggle 走两个不同的方法', () {
    test('两种形态各落到该落的方法上', () async {
      final exec = RecordingExecutor();
      for (final key in ['exact_alarm', 'monitoring']) {
        final parsed = parseL3Item(contract, key, confirmedThisTime: true);
        expect(parsed, isA<FnthinkL3Ok>());
        await dispatchL3Setting(
          contract,
          exec,
          (parsed as FnthinkL3Ok).setting,
        );
      }
      expect(exec.calls, ['grant(exact_alarm)', 'toggle(monitoring)']);
    });

    test('做不到 ⇒ failed（不是"已开"：grant 的成功只是把人送到那一页）', () async {
      final exec = RecordingExecutor()..failEverything = true;
      final r = await dispatchL3Setting(
        contract,
        exec,
        contract.l3Settings['exact_alarm']!,
      );
      expect(r.ok, isFalse);
      expect(r.reason, 'not-applied:exact_alarm');
      expect(r.receipt(contract), contract.l3SettingsReceipt);
    });

    test('抛异常也记成"做失败了"，不往上抛（别让一次失败拖垮整轮收货）', () async {
      final exec = RecordingExecutor()..throwEverything = true;
      final r = await dispatchL3Setting(
        contract,
        exec,
        contract.l3Settings['autostart']!,
      );
      expect(r.ok, isFalse);
      expect(r.reason, 'threw:autostart');
    });
  });

  group('回执与留痕的分工', () {
    test('成功 ⇒ delivered，失败 ⇒ 契约那一个词', () async {
      final exec = RecordingExecutor();
      final ok = await dispatchL3Setting(
        contract,
        exec,
        contract.l3Settings['exact_alarm']!,
      );
      expect(ok.receipt(contract), 'delivered');

      const bad = FnthinkL3Result.failed('not-applied:exact_alarm');
      expect(bad.receipt(contract), 'failed_action');
    });

    test('本地细节只进 reason，不进对外那个词', () {
      const r = FnthinkL3Result.failed('not-applied:exact_alarm');
      expect(r.receipt(contract), isNot(contains('exact_alarm')));
    });
  });

  group('真实契约而不是夹具', () {
    test('这些用例读的是仓库那份契约（它自洽，否则本文件在测空气）', () {
      expect(contract.validate(), isEmpty);
      expect(File(fnthinkContractFile()).existsSync(), isTrue);
    });
  });

  group('L3 item 目标值（契约 l3.itemMayCarryTarget）', () {
    // ⚠ 与 `server/test/fnthink-l3target.test.js` **逐条对应**：两端各拆一次同一个 item，
    //   两份都改或都不改 —— 否则漂了只有真发一次才看得见。

    // ⚠ `missing-grant` 已改指本机状态（T134 尾巴），判在判定层与执行前两处；
    //   本函数只管拆 item 与确认，所以这里不再传清单。
    FnthinkL3Ok ok(String item) =>
        parseL3Item(contract, item, confirmedThisTime: true) as FnthinkL3Ok;

    test('裸 key 收，且目标值是 null（沿用旧语义：读当前再翻，不幂等）', () {
      expect(ok('monitoring').setting.targetValue, isNull);
    });

    test('<key>/on ⇒ 目标值 true（幂等那一档）', () {
      expect(ok('monitoring/on').setting.targetValue, isTrue);
      expect(ok('monitoring/on').setting.key, 'monitoring');
    });

    test('<key>/off ⇒ 目标值 false', () {
      expect(ok('collect_inbox/off').setting.targetValue, isFalse);
    });

    test('⚠ 大小写不同 ⇒ 不拆（unknown-setting 带整串，不是猜）', () {
      final r = parseL3Item(contract, 'monitoring/ON', confirmedThisTime: true);
      expect(r, isA<FnthinkL3Rejected>());
      expect((r as FnthinkL3Rejected).reason, 'unknown-setting:monitoring/ON');
    });

    test('尾部不是目标值词 ⇒ 不拆，仍按整串查词表', () {
      expect(
        parseL3Item(contract, 'monitoring/enabled', confirmedThisTime: true),
        isA<FnthinkL3Rejected>(),
      );
    });

    test('不存在的 key 带目标值 ⇒ 拒的理由说的是拆出来的那个 key', () {
      final r = parseL3Item(contract, 'nope/off', confirmedThisTime: true);
      expect((r as FnthinkL3Rejected).reason, 'unknown-setting:nope');
    });

    test('grant 项也能带目标值（协议不按 mode 限制；设备侧忽略它）', () {
      final setting = ok('exact_alarm/on').setting;
      expect(setting.mode, 'grant');
      expect(setting.targetValue, isTrue);
    });

    test('词从契约读：契约里去掉 itemTargetWords ⇒ 目标值不再被拆', () {
      // 这一条钉住「那两个词**不写死**」——它们经服务端透传回执、两端各拆一次，
      // 写死等于第三份，而第三份不会随契约一起改。
      final stripped = Map<String, Object?>.from(contract.raw);
      final caps = Map<String, Object?>.from(stripped['capabilities']! as Map);
      final l3 = Map<String, Object?>.from(caps['l3']! as Map)
        ..remove('itemTargetWords');
      caps['l3'] = l3;
      stripped['capabilities'] = caps;
      final bare = FnthinkContract(stripped);

      expect(
        parseL3Item(bare, 'monitoring/on', confirmedThisTime: true),
        isA<FnthinkL3Rejected>(),
        reason: '契约没给那两个字 ⇒ 不该再拆（写死的话这里会拆开并放行）',
      );
    });
  });

  // ── T189：execute 形态的 argument 解析（判据⑤ 的 Dart 那一半） ───────────────
  //
  // 这一格以前**零用例**：`fnthink_l3_settings_test.dart` 只断言过「三种形态都有实例」
  // （`isExecute` 非空），没有一条钉过 argument 的解析。而 `notification:reply` 是 L3
  // 七项里唯一一条**替用户往别的应用里打字**的动作 —— 这一格写错的表现不是报错，
  // 而是「参数被吞掉之后执行器拿到一个空 sbnKey」。
  group('parseL3Item：execute 形态的 argument（T189）', () {
    const key = 'notification:reply';

    test('契约里确实有这一项，且它是 execute 形态', () {
      final s = contract.l3Settings[key];
      expect(s, isNotNull, reason: '契约里没有 $key');
      expect(s!.isExecute, isTrue);
    });

    test('正常：JSON 对象 ⇒ executeArgs 原样解出来', () {
      final r = parseL3Item(
        contract,
        key,
        confirmedThisTime: true,
        argument: '{"sbnKey":"0|com.tencent.mm|1|null|10123","text":"好的"}',
      );
      expect(r, isA<FnthinkL3Ok>());
      expect((r as FnthinkL3Ok).setting.executeArgs, {
        'sbnKey': '0|com.tencent.mm|1|null|10123',
        'text': '好的',
      });
    });

    test('没带 argument / 空串 ⇒ missing-argument:<名>（不是"参数为空也算过"）', () {
      for (final given in [null, '']) {
        expect(
          parseL3Item(contract, key, confirmedThisTime: true, argument: given),
          const FnthinkL3Rejected('missing-argument:$key'),
        );
      }
    });

    test('不是合法 JSON ⇒ bad-argument-json:<名>', () {
      for (final bad in ['{', 'not json', '{"sbnKey":}']) {
        expect(
          parseL3Item(contract, key, confirmedThisTime: true, argument: bad),
          const FnthinkL3Rejected('bad-argument-json:$key'),
          reason: '坏 JSON 必须被看见，不许吞成"没参数"或"没这一项"',
        );
      }
    });

    test('合法 JSON 但不是对象 ⇒ bad-argument-format:<名>', () {
      for (final notObject in ['[]', '123', '"text"', 'null', 'true']) {
        expect(
          parseL3Item(
            contract,
            key,
            confirmedThisTime: true,
            argument: notObject,
          ),
          const FnthinkL3Rejected('bad-argument-format:$key'),
        );
      }
    });

    test('值不是字符串的键被**丢掉**（fail-closed，不是当成空串）', () {
      // ⚠ 这一格要防的是「非 String 值被悄悄转成 'null' / ''」——
      //   那会让执行器拿着一个看起来合法的 sbnKey 去原生问，
      //   而原生只会回一句与真因无关的 no_active_notification。
      final r = parseL3Item(
        contract,
        key,
        confirmedThisTime: true,
        argument: '{"sbnKey":"k","text":123,"n":1,"b":true,"z":null}',
      );
      expect(r, isA<FnthinkL3Ok>());
      expect((r as FnthinkL3Ok).setting.executeArgs, {'sbnKey': 'k'});
    });

    test('grant / toggle 形态**忽略** argument（不带参数的那些项照旧）', () {
      for (final other in ['exact_alarm', 'monitoring']) {
        final r = parseL3Item(
          contract,
          other,
          confirmedThisTime: true,
          argument: '{"sbnKey":"k","text":"t"}',
        );
        expect(r, isA<FnthinkL3Ok>());
        expect(
          (r as FnthinkL3Ok).setting.executeArgs,
          isNull,
          reason: '$other 不是 execute 形态 ⇒ 那个 argument 不该挂到它身上',
        );
      }
    });

    test('execute 形态也要过 confirm-required（参数齐了也不能免确认）', () {
      expect(
        parseL3Item(contract, key, argument: '{"sbnKey":"k","text":"t"}'),
        const FnthinkL3Rejected('confirm-required'),
      );
    });

    test('词表外的 execute 项 ⇒ unknown-setting（不因为带了 argument 就放行）', () {
      expect(
        parseL3Item(
          contract,
          'wipe_everything',
          confirmedThisTime: true,
          argument: '{"sbnKey":"k","text":"t"}',
        ),
        const FnthinkL3Rejected('unknown-setting:wipe_everything'),
      );
    });
  });
}
