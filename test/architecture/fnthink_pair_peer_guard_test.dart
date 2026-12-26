import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/source_guards.dart';

/// #176 片3 的形状守卫：B 侧「配对另一台设备」那一格不许长出第二个作者。
///
/// 钉的全是"错了不报错、只是慢慢说假话"或"只在真点过一次时才现形"的那几处：
///  ① **档位名单只有契约那一份作者** —— 界面里写死 `'L3'` 的下场不是编译错误，而是用户点下去
///     换回一句与"口令错"同形的 403（服务端对请求超档是整条拒，不压封顶）；
///  ② **结论只有一个作者** —— 页面自己 `switch (result.status)` 一遍，就会出现"同一个状态在
///     两个页面说两句话"，而用户看哪一句取决于他当时在哪一页；
///  ③ **口令不留副本** —— 一次性凭证被人存起来的那一刻起就不再是一次性的
///     （与 T87 端点口令、[_pairSubmit] 只存结论是同一条红线）；
///  ④ **弹层自持 controller** —— 调用方在 `await` 返回时 dispose 会打在还在跑退场动画的
///     TextField 上，那条崩溃只在真点一次时现形，写页面时完全看不出问题。
void main() {
  final root = projectRoot();
  String read(String rel) =>
      File('$root/$rel').readAsStringSync().replaceAll('\r\n', '\n');

  const dialog = 'lib/widgets/fnthink_pair_dialog.dart';
  // ⚠ T94：绑定那两张卡搬到独立页了（守卫的主语随之迁移，
  //   路径不改就等于监督的是另一个文件。
  const page = 'lib/pages/fnthink_peers_page.dart';
  const contract = 'packages/fnthink_push/lib/src/contract.dart';
  const coordinator = 'lib/services/fnthink_receive_coordinator.dart';

  /// 切出**一个成员**的正文（从签名那一行到下一个成员的文档注释之前）。
  ///
  /// 不用 `blockAfter`：它会停在**命名参数表**那个 `{` 上，取到的是参数表而不是函数体
  /// （T06 那批守卫砸过一次，页面里 `_answer`/`_revoke` 因此改成位置式签名 ——
  /// `_pairWithPeer` 这里要的是"可以不预填"那个命名参数，所以换成这种切法）。
  /// ⚠ 必须读**带注释**的原文来切（`stripComments` 会把 `///` 抹掉，刀口就没了），切完再剥。
  String sliceFn(String raw, String signature) {
    final start = raw.indexOf(signature);
    if (start < 0) throw StateError('未找到签名：$signature');
    final next = raw.indexOf('\n  ///', start);
    return stripComments(raw.substring(start, next < 0 ? raw.length : next));
  }

  test('档位词表不许抄进界面：弹层里没有一枚 L? 字面量', () {
    final src = stripComments(read(dialog));
    for (final literal in ["'L1'", "'L2'", "'L3'"]) {
      expect(
        src,
        isNot(contains(literal)),
        reason:
            '弹层里写死 $literal ⇒ 改契约那一档时界面不会跟着变，而请求超档在服务端是整条拒：'
            '用户点开的是一句必被拒的话',
      );
    }
    expect(
      RegExp(r'pairRequestableLevels').allMatches(src).length,
      2,
      reason: '两枚 = 初值（最低那一档）+ build 里那一份名单；多一枚就要问是不是自己又数了一遍档位',
    );
  });

  test('够得着哪几档只有契约那一个算法，且它读的是 pair 那条路径', () {
    final src = stripComments(read(contract));
    expect(
      RegExp(r"List<String> get pairRequestableLevels").allMatches(src).length,
      1,
      reason: '读口长出第二个 ⇒ "界面摆出一发必被拒的档位"就没人拦了',
    );
    final block = blockAfter(src, 'List<String> get pairRequestableLevels');
    expect(
      block,
      contains("'clientEvents', 'pair', 'levelCeilingFrom'"),
      reason:
          '必须走 pair 那条路径：复用 pairConfirm 的封顶就等于把"请求能请求到哪"和'
          '"本机答应得到哪"合成一个旋钮，而服务端对这两件事的处理不同（一个整条拒、一个压到封顶）',
    );
    expect(block, isNot(contains("'L2'")), reason: '补一个默认档位 = 在代码里发明一种授权');
  });

  test('那一发只有一个调用点，结论只有一个作者', () {
    final raw = read(page);
    final src = stripComments(raw);
    expect(
      RegExp(r'_coordinator\.pairWithDevice\(').allMatches(src).length,
      1,
      reason: '第二个调用点意味着有人绕过了前置那五句原话（没同意 / 签不出来 / 没登记…）',
    );
    // T126 之后这一句有**两个表面**（格子里的小字 + 当场弹层），但**作者仍只有一个**：
    // 第二处必须是把同一个函数的返回值交出去，不许就地另拼 —— 所以这里既数次数、
    // 也钉那一处的写法（只放宽"几个表面"，不放宽"谁措辞"）。
    expect(
      RegExp(r'fnthinkPairSubmitText\(').allMatches(src).length,
      2,
      reason: '页面自己 switch 一遍 status ⇒ 同一个状态在两个页面说两句话',
    );
    expect(
      src,
      contains('detail: fnthinkPairSubmitText('),
      reason: '弹层那一份的正文必须来自同一个作者，另拼一句就是第二个词表',
    );
    final submit = sliceFn(raw, 'Future<void> _pairWithPeer({');
    expect(
      submit,
      isNot(anyOf([contains('FnthinkPollStatus'), contains('.status ==')])),
      reason: '页面判状态 = 第二份判据；判据在内核（200 还要 requestId + 认识的状态词）',
    );
  });

  test('口令没有第二份副本：弹层与页面都不落盘、不打印', () {
    for (final rel in [dialog, page]) {
      final src = stripComments(read(rel));
      expect(
        src,
        isNot(anyOf([contains('SharedPreferences'), contains('setString')])),
        reason: '$rel 里出现持久化写入 ⇒ "这一把只出现一次"那条红线破了',
      );
      expect(
        RegExp(r'\bprint\(').hasMatch(src),
        isFalse,
        reason: '$rel 里打印 ⇒ 一次性口令进日志，而本站日志脱敏（T89）还没配',
      );
      expect(
        RegExp(r'\bdebugPrint\(').hasMatch(src),
        isFalse,
        reason: '$rel 里打印 ⇒ 一次性口令进日志，而本站日志脱敏（T89）还没配',
      );
    }
    // 页面留的是结论，不是输入：口令/地址码都必须**就地**交出去。
    final raw = read(page);
    final pageSrc = stripComments(raw);
    final submit = sliceFn(raw, 'Future<void> _pairWithPeer({');
    expect(submit, contains('pairingCode: input.code'));
    expect(
      RegExp(r'String\??\s*_pair\w*(Code|Target|Pairing)\s*[=;]')
          .allMatches(pageSrc)
          .length,
      0,
      reason: '页面里出现"装着口令/地址码的字段"= 那份一次性的东西开始有副本',
    );
  });

  test('弹层自己持有 controller，两枚都在 dispose 里释放', () {
    final src = stripComments(read(dialog));
    expect(
      RegExp(r'TextEditingController\(').allMatches(src).length,
      2,
      reason: '地址码 + 口令两枚归弹层（调用方建的话，await 返回那一刻就打在退场动画上）',
    );
    final dispose = blockAfter(src, 'void dispose()');
    expect(dispose, contains('_target.dispose()'));
    expect(dispose, contains('_code.dispose()'));
  });

  test('内核离机前拦下的那一发由协调者接住，页面不会崩', () {
    final raw = read(coordinator);
    final start = raw.indexOf('Future<FnthinkPairResult> pairWithDevice(');
    expect(start, isNonNegative, reason: '协调者那一发不见了：页面唯一的入口就悬在半空');
    // 不用 `blockAfter`：它会停在**命名参数表**那个 `{` 上，取到的是参数表而不是函数体
    // （这条在 T06 那批守卫上砸过，页面里 `_answer`/`_revoke` 因此都改成了位置式签名）。
    // 这里的签名要的是读起来清楚，所以按"下一个成员的文档注释"切。
    // ⚠ 先切再剥注释：`stripComments` 会把 `///` 一起抹掉，先剥就没有刀口了。
    final next = raw.indexOf('\n  ///', start);
    final block = stripComments(
      raw.substring(start, next < 0 ? raw.length : next),
    );
    expect(
      block,
      contains('on ArgumentError catch'),
      reason:
          '`pairFields` 对"target 空 / 填了自己"是当场抛。让它穿透到页面，症状是'
          '"点了配对以后屏幕上什么都没有"，而用户其实只是把本机地址码粘错了格子',
    );
    expect(
      RegExp(r'if \(target.isEmpty').allMatches(block).length,
      0,
      reason: '这里只接住它抛的那一句，不重判一遍（重判 = 第二个作者）',
    );
    expect(block, contains('requireEnabled: false'));
  });

  // ── 扫码配对（`docs/todo/roadmap.md`）────────────────────────────────────
  const scanPage = 'lib/pages/fnthink_qr_scan_page.dart';
  const cardRel = 'widgets/fnthink_identity_card.dart';
  const qrRel = 'services/fnthink_pairing_qr.dart';

  test('扫码页只做「把原文交给包层那一个判据」：不自己拆 query、不打印、不抄前缀', () {
    final src = stripComments(read(scanPage));
    expect(
      RegExp(r'FnthinkPairingRequest\.parse\(').allMatches(src).length,
      1,
      reason:
          '判据只有包层那一份（配对链接走同一个函数）：这里再拆一遍 query ⇒ 两条入口对'
          '"什么算合法载荷"各说各话，而其中一条迟早放宽成"看着像就行"',
    );
    expect(
      src,
      isNot(
        anyOf([
          contains("split('&')"),
          contains("split('=')"),
          contains('Uri.parse'),
        ]),
      ),
      reason: '自己拆载荷 = 第二个解析作者',
    );
    for (final bad in [
      'print(',
      'debugPrint(',
      'SharedPreferences',
      'setString',
    ]) {
      expect(
        src.contains(bad),
        isFalse,
        reason: '扫到的原文里带着一次性口令：不许落盘、不许进日志（$bad）',
      );
    }
    expect(
      src,
      isNot(contains('fnthink-push')),
      reason: '二维码前缀只许来自契约（pairing.qrPrefix）：页面里写死一个前缀就是抄了一份协议',
    );
    expect(
      RegExp(r'String\??\s*_\w*(raw|payload|scanned|text)\b')
          .allMatches(src)
          .length,
      0,
      reason: '把扫到的原文/口令存进字段 ⇒ 一次性的东西开始有副本（只许是一次性的局部变量）',
    );
  });

  test('弹层的扫码入口由宿主递进来：widgets 层不认识扫码页，没有出口就不画那一枚', () {
    final src = stripComments(read(dialog));
    expect(
      src,
      isNot(contains('FnthinkQrScanPage')),
      reason: '弹层直接推扫码页 = widgets 反向依赖 pages；入口应是宿主从 onScan 递进来的',
    );
    expect(
      src,
      contains('if (widget.onScan != null)'),
      reason: 'onScan 为 null 时仍画按钮 = 一枚按下去什么都不发生的假按钮',
    );
    expect(
      src,
      contains('if (open == null) return;'),
      reason: 'onScan 为 null 时 _scan 不许硬往下走',
    );
    final pageSrc = stripComments(read(page));
    expect(
      RegExp(r'onScan: _openPairScan,').allMatches(pageSrc).length,
      1,
      reason: '弹层那一枚扫码入口的出口在配对页只有一处',
    );
    expect(
      RegExp(r'FnthinkQrScanPage\(').allMatches(pageSrc).length,
      1,
      reason: '扫码页只推一次（唯一入口）',
    );
    expect(
      pageSrc,
      isNot(contains('MaterialPageRoute')),
      reason: '页面推入一律 AppPageRoute（ui_style_guards 的总闸也在数这条）',
    );
  });

  test('本机那张配对二维码的载荷只许有 qrText 一个作者（与配对链接同一条）', () {
    final all = libCodeByRel(root);
    final callers = all.entries
        .where((e) => e.value.contains('qrText('))
        .map((e) => e.key)
        .toList();
    expect(
      callers,
      [qrRel],
      reason:
          '载荷只许从 FnthinkPairingRequest.qrText 出来：另拼一遍 ⇒ 某天改载荷拼法时'
          '这一处还印着旧写法、界面却看不出任何异常',
    );
    // 身份卡与配对弹层的「展示自己二维码」共用这唯一作者；两边各自不碰明文拼装/封套。
    final service = stripComments(all[qrRel]!);
    expect(
      RegExp(r'qrText\(').allMatches(service).length,
      1,
      reason: '封套里的明文载荷也只许拼一次',
    );
    expect(service, isNot(contains('fnthink-push')), reason: '前缀来自契约，不抄字面量');
    // 二维码不许直接印明文载荷：必须过封套再交给二维码渲染，且封套前缀
    // 只许住在包层那一个文件里（界面里抄字面量 = 改封套版本/算法时漏改一处就印废码）。
    expect(
      RegExp(r'FnthinkPairingQrEnvelope\.seal\(').allMatches(service).length,
      1,
      reason: '把 qrText 明文直接印进二维码 = 普通扫码器一眼读出协议与口令',
    );
    expect(
      service,
      isNot(contains('fnp1:')),
      reason: '封套前缀只在 FnthinkPairingQrEnvelope 里（包层单一作者），界面不抄',
    );
    final src = stripComments(all[cardRel]!);
    expect(
      RegExp(r'fnthinkPairingQrText\(').allMatches(src).length,
      1,
      reason: '身份卡画码的载荷只许从唯一作者取一次',
    );
    expect(
      src,
      isNot(anyOf([contains('FnthinkPairingQrEnvelope'), contains('fnp1:')])),
      reason: '身份卡自己碰封套 = 绕开唯一作者，另一处展示码的入口迟早印出另一套',
    );
    expect(
      RegExp(r'final FnthinkContract\? contract;').allMatches(src).length,
      1,
      reason: '契约由宿主交进来（可空）：没有契约就不画码，卡不自己编一份载荷',
    );
  });

  test('弹层里的「展示自己二维码／新建口令」也由宿主递回调：不传就不画，不在 widgets 里拼码', () {
    final src = stripComments(read(dialog));
    // 两个回调缺一不画：只给读不给建（或反过来）会画出一枚按下去走不通的死按钮。
    expect(
      src,
      contains('if (widget.onLoadSelfQr != null &&'),
      reason: '两个出口缺一不画，与 onScan 同一条规矩（读口）',
    );
    expect(
      src,
      contains('widget.onIssueNewCode != null'),
      reason: '两个出口缺一不画，与 onScan 同一条规矩（写口）',
    );
    expect(
      RegExp(r"fnthink-pair-peer-own-qr").allMatches(src).length,
      2,
      reason: '有码（展示二维码）/ 无码（挂新口令）两态共用同一个 key，切换只换动作与文案',
    );
    expect(
      src,
      contains('showFnthinkOwnQrDialog('),
      reason: '展示二维码走共用弹层（白底板由 FnthinkPairingQrPlate 单独作者）',
    );
    expect(
      src,
      isNot(
        anyOf([
          contains('qrText('),
          contains('FnthinkPairingQrEnvelope'),
          contains('PrettyQrView'),
        ]),
      ),
      reason: '弹层自己拼码/画码 = 第二个作者；码只从宿主注入的 loader 拿来',
    );
    final pageSrc = stripComments(read(page));
    expect(
      RegExp(r'onLoadSelfQr: _loadSelfPairingQrForDialog,')
          .allMatches(pageSrc)
          .length,
      1,
    );
    expect(
      RegExp(r'onIssueNewCode: _issuePairingForDialog,')
          .allMatches(pageSrc)
          .length,
      1,
    );
    expect(
      RegExp(r'fnthinkIssuePairingCode\(').allMatches(pageSrc).length,
      1,
      reason: '「新建」与身份卡共用 fnthinkIssuePairingCode 唯一流程，不在页面另写一遍',
    );
  });

  test('扫码页拆封套只走包层那一个作者：不自己 base64 解码、不抄封套前缀', () {
    final src = stripComments(read(scanPage));
    expect(
      RegExp(r'FnthinkPairingQrEnvelope\.open\(').allMatches(src).length,
      1,
      reason: '拆信封也只有包层那一个作者：页面自己解 base64 = 第二个解码器',
    );
    expect(
      src,
      isNot(anyOf([contains('base64'), contains('fnp1:')])),
      reason: '封套前缀/编码细节只许住在包层（改版本时页面不用跟着改）',
    );
  });

  test(
    '扫码只走 zxing-cpp：不把 mobile_scanner / ML Kit / Google Play services 带回来',
    () {
      final src = stripComments(read(scanPage));
      final pubspec = read('pubspec.yaml');
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(
        src,
        contains("import 'package:flutter_zxing/flutter_zxing.dart';"),
        reason: '配对扫码页必须走 flutter_zxing（zxing-cpp）',
      );
      expect(
        src,
        isNot(contains('mobile_scanner')),
        reason:
            'mobile_scanner 会把 ML Kit / Barhopper / Google Play services 一起带进包',
      );
      expect(
        pubspec,
        contains('flutter_zxing: ^4.2.0'),
        reason: '配对扫码已迁到 flutter_zxing 4.x（zxing-cpp 3.2.x + build hook）',
      );
      expect(
        src,
        isNot(contains('ReaderWidget')),
        reason: '3.x 的 ReaderWidget 已废弃，配对扫码页走 4.x 的 BarcodeScanner/ScannerController',
      );
      expect(
        pubspec,
        isNot(
          anyOf([
            contains('mobile_scanner:'),
            contains('third_party/mobile_scanner'),
          ]),
        ),
        reason: 'mobile_scanner 与 vendored ProGuard 补丁已随换引擎删除，不许回潮',
      );
      expect(
        manifest,
        contains(
          'android:name="com.google.android.gms.metadata.ModuleDependencies"',
        ),
        reason: 'image_picker_android 会往合并清单塞 Google Play services 服务，必须 tools:node="remove"',
      );
      expect(
        RegExp(
          r'android:name="com\.google\.android\.gms\.metadata\.ModuleDependencies"\s+tools:node="remove"',
        ).hasMatch(
          manifest.replaceAll('\r\n', '\n').replaceAll(RegExp(r'\s+'), ' '),
        ),
        isTrue,
        reason: '漏写 tools:node="remove" 会让 Google Play services 组件重新出现在清单里',
      );
    },
  );
}
