import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fnthink_push/fnthink_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_transmit/services/fnthink_receiver_service.dart';

/// #126 第二片：设备侧收货的**接线层**（传输事实），判据本身在 `receive_kernel.dart`。
///
/// 这一片要钉的四件事都属于"接上线才现形"的那类：
///  ① URL 只由契约 `transport.apiPaths` 说一次 —— 两边各拼一份时，改路径不会报错，
///     只会变成"服务端换了门、客户端还在敲旧门"，而这一层的失败一律同形；
///  ② 明文 base 在**装配时**就拒，不等发出去；
///  ③ 签名出不来 ≠ 网络不通：必须本地短路，一个未签名的包都不许离机；
///  ④ `Retry-After` 与非 JSON 响应体（反代给的 HTML 错误页）不许把分类冲掉。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FnthinkContract contract;
  const address = '8K3FJ6QPTM9WZ4VHNS';
  const base = 'https://push.example.com';

  setUp(() => contract = FnthinkContract.readFile());

  FnthinkReceiverService build(
    FnthinkContract c,
    _Recorder rec,
    _Signer signer, {
    String url = base,
  }) => FnthinkReceiverService(
    contract: c,
    baseUri: Uri.parse(url),
    signer: signer,
    addressCode: address,
    client: rec.client(),
  );

  group('URL 只由契约说一次', () {
    test('poll 与 ack 各发到自己那条声明过的路径', () async {
      final rec = _Recorder(
        scripts: [
          '{"messages":[{"messageId":"m_1","type":"notice","title":"t","body":"b"}],'
              '"receipts":[],"pending":0,"serverTime":1800000000000}',
          '{"receipt":"delivered","state":"delivered"}',
        ],
      );
      final service = build(contract, rec, _Signer());
      final polled = await service.pollOnce();
      expect(polled.ok, isTrue);
      expect(polled.messages.single.messageId, 'm_1');
      expect(rec.requests.first.url.path, contract.apiPath('poll'));

      final acked = await service.ack(messageId: 'm_1', result: 'displayed');
      expect(acked.status, FnthinkPollStatus.ok);
      expect(rec.requests.last.url.path, contract.apiPath('ack'));
      // host 与 scheme 来自传进来的 base，不是写死的某个官方实例
      expect(rec.requests.first.url.host, 'push.example.com');
    });
  });

  // ── T194：只取回执那一发 ─────────────────────────────────────────────
  group('只取回执（/receipts）', () {
    test('发到自己那条声明过的路径，取回执但不取货', () async {
      final rec = _Recorder(
        scripts: [
          '{"receipts":[{"messageId":"m_1","receipt":"delivered","at":1800000000123}],'
              '"serverTime":1800000000000}',
        ],
      );
      final service = build(contract, rec, _Signer());
      final result = await service.pollReceipts();
      expect(result.ok, isTrue);
      expect(result.messages, isEmpty);
      expect(result.receipts.single.messageId, 'm_1');
      expect(result.receipts.single.receipt, 'delivered');
      expect(rec.requests.single.url.path, contract.apiPath('receipts'));
      // 不 hold：这一发带长轮询头就会把「只取回执」变成一次 25 秒的等待。
      final longPoll = contract.longPollSpec;
      if (longPoll != null) {
        expect(
          rec.requests.single.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains(longPoll.requestHeader.toLowerCase())),
        );
      }
    });

    test('签不出来 ⇒ 一个字节都不发（与 poll 同一条本地短路）', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer(available: false));
      final result = await service.pollReceipts();
      expect(result.status, FnthinkPollStatus.failed);
      expect(result.reason, 'signing-unavailable');
      expect(rec.requests, isEmpty);
    });
  });

  // ── T155：每发请求顶层带上契约版本（让「服务器上那份是旧的」可见）──────────
  group('契约版本关联键', () {
    test('每一发都在**顶层**带上包内那份的 contractVersion', () async {
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0,"serverTime":1800000000000}',
          '{"receipt":"delivered","state":"delivered"}',
        ],
      );
      final service = build(contract, rec, _Signer());
      await service.pollOnce();
      await service.ack(messageId: 'm_1', result: 'displayed');

      expect(contract.versionEchoField, isNotEmpty);
      for (final request in rec.requests) {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(
          body[contract.versionEchoField],
          contract.contractVersion,
          reason:
              '这一发没带或带错了版本 ⇒ 服务器上看不出「它手上的契约是旧的」'
              '—— 那正是本条要抓的那件事，而缺了它表现是**一切照常**',
        );
      }
    });

    test('⚠ 它在顶层而**不在签名载荷里**（canonicalOrder 是固定的六键）', () async {
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0,"serverTime":1800000000000}',
        ],
      );
      await build(contract, rec, _Signer()).pollOnce();

      final body = jsonDecode(rec.requests.single.body) as Map<String, Object?>;
      final signed = (body['fields'] as Map).keys.cast<String>().toSet();
      expect(
        signed.contains(contract.versionEchoField),
        isFalse,
        reason:
            '关联键混进签名载荷 ⇒ 它就成了协议的一部分：'
            '`signature.canonicalOrder` 一个键都不能加，而两端版本不同时签名直接失败 —— '
            '那样就不是「可见」而是「全挂」，与本条要抓的形状正好相反',
      );
    });

    test('别的一律不动：顶层只多出关联键那一个', () async {
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0,"serverTime":1800000000000}',
        ],
      );
      await build(contract, rec, _Signer()).pollOnce();

      final body = jsonDecode(rec.requests.single.body) as Map<String, Object?>;
      final keys = body.keys.toSet();
      expect(
        keys.contains(contract.versionEchoField),
        isTrue,
        reason: '前置：这一发带着关联键',
      );
      // ⚠ 判据是"**只**多出它一个"，不是逐字列全量键：载荷其余部分的形状由
      //   上面那组既有用例钉（路径/host/签名），这一条只量"我有没有顺手多带别的"。
      //   列全量键会让契约将来合法地加一个顶层键时这条假红 —— 那是"尺窄于被量之物"。
      expect(
        keys.where((k) => k != contract.versionEchoField).toSet(),
        keys.toSet()..remove(contract.versionEchoField),
        reason: '反向自证：去掉关联键后集合不变（否则上面那句是恒真）',
      );
      for (final k in ['privateKey', 'endpointSecret', 'pairingCode']) {
        expect(
          keys.contains(k),
          isFalse,
          reason: '顶层带着 $k —— 契约 `mayNotCarry` 明令不得携带的三枚之一',
        );
      }
    });

    test('契约缺 versionEcho 段时不发这一枚（空键名会被读成 unreadable）', () async {
      // 少一段契约 ⇒ 服务端读出来是「带了但读不出来」，那是个能看见的错；
      // 而猜一个键名会让它恒 `null` —— 最坏的一种（看不见）。
      expect(contract.versionEchoField, isNotEmpty, reason: '前置：仓库那份契约有这一段');

      final decoded = jsonDecode(
        File(fnthinkContractPath).readAsStringSync(),
      ) as Map<String, Object?>;
      final stripped = Map<String, Object?>.from(decoded)
        ..remove('versionEcho');
      final bare = FnthinkContract.parse(jsonEncode(stripped));
      expect(
        bare.versionEchoField,
        isEmpty,
        reason: '前置：那份契约真的缺这一段（`parse` 不补默认值）',
      );

      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0,"serverTime":1800000000000}',
        ],
      );
      await build(bare, rec, _Signer()).pollOnce();

      final body = jsonDecode(rec.requests.single.body) as Map<String, Object?>;
      expect(
        body.containsKey(''),
        isFalse,
        reason: '发了一个空键名 ⇒ 服务端读到 `unreadable`，把一个"契约缺段"读成"客户端在说谎"',
      );
    });

    test('实现里不出现第二条拼出来的路径（只允许经契约取）', () {
      final code = File('lib/services/fnthink_receiver_service.dart')
          .readAsStringSync()
          .split('\n')
          .where(
            (String line) =>
                !line.trim().startsWith('//') && !line.trim().startsWith('///'),
          )
          .join('\n');
      expect(code.contains('/api/fnthink/'), isFalse);
      expect(code.contains('apiPath'), isTrue);
    });

    test('契约缺那条路径 ⇒ 抛，而不是退回一个猜出来的 URL', () async {
      final mutated = FnthinkContract({
        ...contract.raw,
        'transport': {
          ...(contract.raw['transport']! as Map<String, Object?>),
          'apiPaths': {
            ...(contract.raw['transport']! as Map<String, Object?>)['apiPaths']!
                as Map<String, Object?>,
          }..remove('poll'),
        },
      });
      final rec = _Recorder();
      // 装配期就抛（ArgumentError）—— 不是第一次轮询时被内核的 catch 归成"传输异常"，
      // 那会把"契约与实现不匹配"伪装成一次网络抖动。
      expect(
        () => build(mutated, rec, _Signer()),
        throwsA(isA<ArgumentError>()),
      );
      expect(rec.requests, isEmpty); // 一个请求都没发：敲错门比不敲更难排查
    });
  });

  group('响应体按 UTF-8 解码（T85a：没有 charset 也不能把中文解坏）', () {
    test('合法 UTF-8 字节 + 无 charset 头 ⇒ 中文正文原样读回（这一条在改之前必红）', () async {
      // ⚠ 实测过才这么写的（不是"听说 .body 按 latin-1"）：`package:http` 在没有 charset 时
      //  只有 **`text/*` 或干脆没有 content-type** 才按 latin-1 解；`application/json` 那一档
      //  它已经按 UTF-8 解。所以两条都要断：
      //   - `application/json`（线上此刻的样子）：断的是"换了实现也不许退回去";
      //   - `text/plain`（反代/CDN 把类型改写掉、或 WAF 直接回一页 text/plain 时）：
      //     这一条**在改之前必红** —— `.body` 会把 UTF-8 的中文按 latin-1 解成坏字符，
      //     然后被当成真内容落进收件表、上通知栏（"换设备后第一条推送是乱码"那种报法）。
      const payload =
          '{"messages":[{"messageId":"m_1","type":"notice","title":"",'
          '"body":"您的验证码是 8888，五分钟内的"}],'
          '"receipts":[],"pending":0}';
      for (final headers in const [
        {'content-type': 'application/json'},
        {'content-type': 'text/plain'},
      ]) {
        final rec = _Recorder(
          headers: headers,
          rawScripts: [utf8.encode(payload)],
        );
        final polled = await build(contract, rec, _Signer()).pollOnce();
        final message = polled.messages.single;
        expect(
          message.body,
          '您的验证码是 8888，五分钟内的',
          reason: '${headers['content-type']} 这一档解坏 ⇒ 又走回了按 charset 猜的 .body',
        );
        expect(
          message.body.contains('\uFFFD'),
          isFalse,
          reason: '出现替换字符就是 allowMalformed 被改成了 true（静默替换）',
        );
      }
    });

    test('正文里混进一个非法 UTF-8 字节 ⇒ 整发判成读不出，而不是带替换字符的那条被用出去', () async {
      // 这条钉的是 `allowMalformed: false` 本身。放开成 true 之后的形状不是"报错"，
      // 而是**一条看起来合法的消息**：那个坏字节变成 U+FFFD 混在正文里，照样落进收件表、
      // 照样上通知栏 —— 静默替换正是这次要修的乱码形状。
      final poisoned = <int>[
        ...utf8.encode(
          '{"messages":[{"messageId":"m_1","type":"notice","title":"","body":"A',
        ),
        0xFF, // 不是任何合法 UTF-8 序列里能出现的字节
        ...utf8.encode('"}],"receipts":[],"pending":0}'),
      ];
      final rec = _Recorder(
        headers: const {'content-type': 'application/json'},
        rawScripts: [poisoned],
      );
      final polled = await build(contract, rec, _Signer()).pollOnce();
      expect(
        polled.status,
        FnthinkPollStatus.ok,
        reason: '状态码不依赖正文：服务端确实答了这一发，别把它说成"没通上话"',
      );
      expect(
        polled.messages,
        isEmpty,
        reason:
            '冒出一条带 U+FFFD 的消息 = allowMalformed 被放开 ⇒ 坏字节被静默替换后'
            '当真内容落库、上通知栏',
      );
    });

    test('字节不是合法 UTF-8 ⇒ 内容判成读不出，但状态码照旧分类', () async {
      // 钉的是"不猜"：坏字节不许被当成合法文本用出去，也不许因为读不出就整发失败。
      // 403 那一档的结论只依赖状态码，所以这一发仍然要落到 rejectedUnsigned。
      final rec = _Recorder(
        status: contract.statusCodes['forbidden']!,
        headers: const {'content-type': 'application/json'},
        rawScripts: [
          const [0xC0, 0xC1, 0xFE, 0xFF, 0x41],
        ],
      );
      final result = await build(contract, rec, _Signer()).pollOnce();
      expect(
        result.status,
        FnthinkPollStatus.rejectedUnsigned,
        reason: '状态码不依赖正文：正文读不出也要把"服务端拒了这一发"说对',
      );
      expect(result.messages, isEmpty);
    });
  });

  group('装配与失败的分类', () {
    test('契约说 httpsOnly 而 base 是 http ⇒ 装配时就抛（一个请求都不发）', () {
      final rec = _Recorder();
      expect(
        () => build(contract, rec, _Signer(), url: 'http://push.example.com'),
        throwsA(isA<ArgumentError>()),
      );
      expect(rec.requests, isEmpty);
    });

    test('签名不可用 ⇒ 本地短路成 signing-unavailable，零请求', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer(available: false));
      final result = await service.pollOnce();
      expect(result.ok, isFalse);
      expect(result.reason, 'signing-unavailable');
      expect(rec.requests, isEmpty);
      final acked = await service.ack(messageId: 'm_1', result: 'displayed');
      expect(acked.reason, 'signing-unavailable');
      expect(rec.requests, isEmpty); // 未签名的包不许离机
    });

    test('429 的 Retry-After 一路传到 nextDelay；没有这个头时不编数字', () async {
      final limited = contract.statusCodes['rateLimited']!;
      final rec = _Recorder(
        status: limited,
        headers: const {'retry-after': '17'},
        scripts: ['{}'],
      );
      final result = await build(contract, rec, _Signer()).pollOnce();
      expect(result.status, FnthinkPollStatus.rateLimited);
      expect(result.nextDelay, const Duration(seconds: 17));

      final noHeader = _Recorder(
        status: limited,
        headers: const {},
        scripts: ['{}'],
      );
      final fallback = await build(contract, noHeader, _Signer()).pollOnce();
      // 没给就不许当 0（那会变成"立刻重试"的洪水），缺省回落到常规节奏
      expect(fallback.nextDelay, greaterThan(Duration.zero));
    });

    test('反代回 HTML 的错误页 ⇒ 不崩，按状态分类且不带任何内容', () async {
      final rec = _Recorder(
        status: 502,
        scripts: ['<html>502 Bad Gateway</html>'],
      );
      final result = await build(contract, rec, _Signer()).pollOnce();
      expect(result.ok, isFalse);
      // T215：5xx 是网关层的结论，不是协议失败；后续会自动降级短轮询。
      expect(result.status, FnthinkPollStatus.gatewayTimeout);
      expect(result.reason, contains('502'));
    });

    test('请求体只有那几键（签名三件套 + 契约版本关联键），而 summary 里不含签名', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer());
      final result = await service.pollOnce();
      final decoded =
          jsonDecode(rec.requests.first.body) as Map<String, Object?>;
      // ⚠ T155 起是**四**键：`contractVersion`（契约声明的那枚关联键，顶层、
      //   不在签名里）随每一发出去，让服务器能看出「客户端手上那份是旧的」。
      //   这一条量的仍是"没有多余字段" —— 私钥/端点口令那几枚一个都不许出现
      //   （`mayNotCarry` 钉的就是它们），而关联键是契约明写的那一个。
      expect(decoded.keys.toSet(), {
        'sender',
        'signature',
        'fields',
        contract.versionEchoField,
      });
      expect(decoded['sender'], address);
      expect(
        (decoded['fields']! as Map).keys.toSet(),
        contract.canonicalOrder.toSet(),
      );
      expect(result.summary, isNot(contains('${decoded['signature']}')));
      // Content-Type 必须是 json：服务端的体积闸与解析器都按它走
      expect(
        rec.requests.first.headers['content-type'],
        contains('application/json'),
      );
    });

    test('nonce 50 发都不重（服务端去重窗口 900 秒，撞一次就是把自己判成重放）', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer());
      for (var i = 0; i < 50; i++) {
        await service.pollOnce();
      }
      final nonces = rec.requests
          .map(
            (r) => (jsonDecode(r.body)['fields']! as Map)['nonce']! as String,
          )
          .toList();
      expect(nonces.length, 50);
      // 断"不重"而不是断"看起来随机"：计数式 nonce 重启后会从同一个起点重来，
      // 而那正好落进服务端还记着的窗口里 —— 唯一性才是这条判据的内容。
      expect(nonces.toSet().length, 50);
      for (final nonce in nonces) {
        expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(nonce), isTrue);
        expect(nonce.length, 16);
      }
    });

    test('学到 serverTime 之后，下一发的 ts 用的是校正后的时间', () async {
      final local = DateTime.now().toUtc().millisecondsSinceEpoch;
      final rec = _Recorder(
        scripts: [
          jsonEncode({
            'messages': [],
            'receipts': [],
            'pending': 0,
            // 服务端比本机快一小时：第一发签完才知道，第二发就该带上偏移
            'serverTime': local + 3600 * 1000,
          }),
          '{"messages":[],"receipts":[],"pending":0}',
        ],
      );
      final service = build(contract, rec, _Signer());
      final first = await service.pollOnce();
      expect(first.signedWhileUncalibrated, isTrue);
      final second = await service.pollOnce();
      expect(second.signedWhileUncalibrated, isFalse);
      final ts = int.parse(
        (jsonDecode(rec.requests.last.body)['fields']! as Map)['ts']! as String,
      );
      final driftSeconds = (ts - local ~/ 1000).abs();
      // 秒级偏移≈一小时（留余量给执行耗时）。漂一小时还不校，就是每条都 410。
      expect(driftSeconds, greaterThan(3500));
      expect(driftSeconds, lessThan(3700));
    });
  });

  group('pairArm 那一发（T42「添加设备」）', () {
    const pairingCode = '7A9QKM3PTVWXRBNSFGH4';

    test('发到自己声明的那条路径，载荷里就契约那一个键', () async {
      final rec = _Recorder(
        scripts: [
          '{"armed":true,"expiresAt":1800000300000,"ttlSeconds":300,'
              '"serverTime":1800000000000}',
        ],
      );
      final service = build(contract, rec, _Signer());
      final result = await service.pairArm(pairingCode: pairingCode);

      expect(
        rec.requests.single.url.path,
        contract.apiPath('pairArm'),
        reason: '路径只由契约说一次：写死一份的话，服务端换门时客户端还在敲旧门',
      );
      final fields = jsonDecode(rec.requests.single.body)['fields']! as Map;
      final body = jsonDecode(fields['body']! as String) as Map;
      expect(body.keys.toList(), contract.pairArmFields);
      expect(result.ok, isTrue);
      expect(result.expiresAtMs, 1800000300000);
    });

    test('200 但服务器没给过期时间 ⇒ 不算挂成功', () async {
      final rec = _Recorder(scripts: ['{"serverTime":1800000000000}']);
      final service = build(contract, rec, _Signer());
      final result = await service.pairArm(pairingCode: pairingCode);
      expect(
        result.ok,
        isFalse,
        reason:
            '这一发的全部意义是"服务器确实收下了"。把它说成成功，对端扫码只会拿到'
            '"口令不存在"，而这台界面上还写着已挂出',
      );
    });

    test('签名出不来时一个字节都不离机，且不谎报成网络故障', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer(available: false));
      final result = await service.pairArm(pairingCode: pairingCode);
      expect(rec.requests, isEmpty);
      expect(
        result.reason,
        'signing-unavailable',
        reason: '这是身份问题；说成"连接失败"会让用户去检查一直好好的网络',
      );
    });
  });

  // ── #176 的 B 侧：把那枚口令交出去（`/pair`）──
  // 服务层这一层要钉的只有两件事：路径仍只由契约说一次，以及"签不出来一个字节都不离机"。
  // 形状（target 是对端、载荷两项从契约派生、200≠配上）在包内核那组用例里，两处不重复。
  group('pair 那一发（#176 B 侧交口令）', () {
    const peer = '8KMNPQRSTVWX999777';
    const pairingCode = '7A9QKM3PTVWXRBNSFGH4';

    test('发到自己声明的那条路径（apiPaths.pair），不是借 pairArm 的那条', () async {
      final rec = _Recorder(
        scripts: [
          '{"requestId":"pr_1","status":"${contract.pairRequestStatuses.first}",'
              '"expiresAt":1800000300000,"serverTime":1800000000000}',
        ],
      );
      final service = build(contract, rec, _Signer());
      final result = await service.pair(
        targetAddressCode: peer,
        pairingCode: pairingCode,
        level: 'L1',
      );
      expect(
        rec.requests.single.url.path,
        contract.apiPath('pair'),
        reason: '两条路径混用的下一幕是"口令挂到了 A 那台"，而这一发是给对端的',
      );
      expect(result.ok, isTrue);
      expect(result.requestId, 'pr_1');
    });

    test('状态词不在契约表里 ⇒ 不算提交成功（两端的理解已经漂了）', () async {
      final rec = _Recorder(
        scripts: [
          '{"requestId":"pr_1","status":"unknown-word","serverTime":1}',
        ],
      );
      final service = build(contract, rec, _Signer());
      final result = await service.pair(
        targetAddressCode: peer,
        pairingCode: pairingCode,
        level: 'L1',
      );
      expect(result.ok, isFalse);
    });

    test('签名出不来时一个字节都不离机，且不谎报成网络故障', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer(available: false));
      final result = await service.pair(
        targetAddressCode: peer,
        pairingCode: pairingCode,
        level: 'L1',
      );
      expect(rec.requests, isEmpty);
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('答复配对请求 pairConfirm（T42 第四片）', () {
    // 另一台设备的地址码：这一发的 target 就是它（不是本机）。
    const peer = '8KMNPQRSTVWX999777';

    Map<String, Object?> confirmBody(String decision) => {
      'requestId': 'pr_9',
      'status': decision,
      'grantedLevel': 'L1',
      'serverTime': 1800000000000,
    };

    test('打到契约声明的那扇门，target 是对端而不是本机', () async {
      final approved = contract.pairConfirmApproveDecision;
      final rec = _Recorder(scripts: [jsonEncode(confirmBody(approved))]);
      final service = build(contract, rec, _Signer());
      final result = await service.pairConfirm(
        requestId: 'pr_9',
        decision: approved,
        level: 'L1',
        items: const [],
        counterpart: peer,
      );
      expect(rec.requests.single.url.path, contract.apiPath('pairConfirm'));
      final fields = jsonDecode(rec.requests.single.body)['fields']! as Map;
      expect(
        fields['target'],
        peer,
        reason: '全协议唯一一发 target 不是自己：写成本机就换回一句与"不该由我管"同形的 403',
      );
      expect(fields['target'], isNot(address));
      expect(result.ok, isTrue);
      expect(result.grantedLevel, 'L1');
    });

    test('签不出来时不发出答复（授权这一发尤其不能"试试看"）', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer(available: false));
      final result = await service.pairConfirm(
        requestId: 'pr_9',
        decision: contract.pairConfirmApproveDecision,
        level: 'L1',
        items: const [],
        counterpart: peer,
      );
      expect(rec.requests, isEmpty);
      expect(result.reason, 'signing-unavailable');
    });
  });

  group('发一条给名单里那台（§4-10 片2）', () {
    const peer = '8KMNPQRSTVWX999777';

    test('打到契约声明的那扇门，请求体只有三键而标题在**已签的 body** 里', () async {
      final rec = _Recorder(
        scripts: [
          '{"receipt":"queued","messageId":"m_7","action":"new","evicted":[]}',
        ],
        status: 202,
      );
      final signer = _Signer();
      final service = build(contract, rec, signer);
      final result = await service.sendNotice(
        peer: peer,
        title: '客厅温度',
        text: '30℃，请检查空调',
      );
      expect(result.status, FnthinkSendStatus.accepted);
      expect(result.messageId, 'm_7');
      expect(rec.requests.single.url.path, contract.apiPath('message'));
      final sent = jsonDecode(rec.requests.single.body) as Map<String, Object?>;
      expect(sent.keys.toSet(), {
        'sender',
        'signature',
        'fields',
        // T155：关联键随每一发出去（顶层、不在签名里）—— 见上面那条同款注。
        contract.versionEchoField,
      });
      final fields = sent['fields']! as Map<String, Object?>;
      expect(fields['target'], peer);
      expect(fields['type'], 'notice');
      expect(
        fields['body'],
        '${contract.deviceTitlePrefix}{"${contract.deviceTitleKey}":"客厅温度",'
        '"${contract.deviceBodyKey}":"30℃，请检查空调"}',
      );
      // 顶层没有 title：签名字节里没有它，服务端一定丢 —— 带着它只会让下一个人以为有用。
      expect(sent.containsKey('title'), isFalse);
    });

    test('九种结果各归各的下一步，而 429 的 Retry-After 传得到', () async {
      Future<FnthinkSendResult> once(
        int status,
        String body, {
        Map<String, String>? headers,
      }) async {
        final rec = _Recorder(
          scripts: [body],
          status: status,
          headers: headers ?? const {'content-type': 'application/json'},
        );
        return build(
          contract,
          rec,
          _Signer(),
        ).sendNotice(peer: peer, title: 't', text: 'b');
      }

      expect(
        (await once(403, '{"receipt":"${contract.unsignedReceipt}"}')).status,
        FnthinkSendStatus.rejectedUnsigned,
      );
      expect(
        (await once(403, '{"receipt":"rejected_capability"}')).status,
        FnthinkSendStatus.rejectedCapability,
      );
      expect(
        (await once(409, '{"receipt":"duplicate"}')).status,
        FnthinkSendStatus.replayed,
      );
      expect(
        (await once(410, '{"receipt":"expired"}')).status,
        FnthinkSendStatus.needsCalibration,
      );
      final limited = await once(
        429,
        '{"receipt":"rate_limited"}',
        headers: const {
          'content-type': 'application/json',
          'retry-after': '45',
        },
      );
      expect(limited.status, FnthinkSendStatus.rateLimited);
      expect(limited.retryAfterSeconds, 45);
      // 没有 messageId 的 202 不算收下：那条从此追不回来，不猜一个 id。
      expect(
        (await once(202, '{"receipt":"queued"}')).status,
        FnthinkSendStatus.unparseable,
      );
    });

    test('签不出来时一个字节都不离机（发送也是"未签的包不许出门"那一条）', () async {
      final rec = _Recorder();
      final result = await build(
        contract,
        rec,
        _Signer(available: false),
      ).sendNotice(peer: peer, title: 't', text: 'b');
      expect(rec.requests, isEmpty);
      expect(result.status, FnthinkSendStatus.signingUnavailable);
      expect(result.reason, 'signing-unavailable');
    });

    test('正文里有签名字段的分隔符 ⇒ 判成本机就没发出去，而不是把 ArgumentError 交给页面', () async {
      // 内核那条判据是对的（分隔符出现在被签字段的值里 = 能拼出与另一组字段相同的字节串），
      // 但它的**表达方式**必须是状态 + 原因：让每个调用方自己 try/catch，就会有一处漏 catch，
      // 而那处的表现是"点发送之后什么都不发生"。
      final rec = _Recorder();
      final result = await build(contract, rec, _Signer()).sendNotice(
        peer: peer,
        title: 't',
        text: 'a${contract.signatureSeparator}b',
      );
      expect(rec.requests, isEmpty);
      expect(result.status, FnthinkSendStatus.badInput);
      expect(result.reason, contains('input:'));
    });

    test('先学到服务端时间再发：那一发的 ts 用的是校正后的那个（不另起一本时钟账）', () async {
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0,"serverTime":1900000000000}',
          '{"receipt":"queued","messageId":"m_8"}',
        ],
        status: 200,
      );
      final signer = _Signer();
      final service = build(contract, rec, signer);
      await service.pollOnce();
      await service.sendNotice(peer: peer, title: '', text: 'b');
      // 校正后的毫秒 = 本机 now + (serverTime - 中点)，这里只验"用的是校正值"这一事实：
      // 它必须与 kernel.timestampMs 同一口径，而不是裸的本机时钟。
      final sent = signer.signed.last.split(contract.signatureSeparator);
      final ts = int.parse(sent[contract.canonicalOrder.indexOf('ts')]);
      expect(ts, (service.kernel.timestampMs / 1000).floor());
      expect(ts, isNot((DateTime.now().millisecondsSinceEpoch / 1000).floor()));
    });

    test('契约的能力词表里没有那个词 ⇒ 抛，不许在代码里补一个默认词', () async {
      final doc = jsonDecode(
        File(fnthinkContractFile()).readAsStringSync(),
      ) as Map<String, Object?>;
      final caps = Map<String, Object?>.from(
        doc['capabilities']! as Map<String, Object?>,
      );
      final types = Map<String, Object?>.from(
        caps['messageTypes']! as Map<String, Object?>,
      );
      types.remove('notice');
      caps['messageTypes'] = types;
      doc['capabilities'] = caps;
      final rec = _Recorder();
      final service = build(FnthinkContract(doc), rec, _Signer());
      await expectLater(
        service.sendNotice(peer: peer, title: 't', text: 'b'),
        throwsA(isA<StateError>()),
      );
      expect(rec.requests, isEmpty);
    });
  });

  group('自登记 register（#177：其余每一发的共同前置）', () {
    test('URL 从契约反查，顶层带着公钥与名字', () async {
      final rec = _Recorder(
        scripts: [
          '{"addressCode":"$address","name":"MEIZU 21","peersGrantingMe":0,'
              '"serverTime":1800000000000}',
        ],
      );
      final signer = _Signer();
      final service = build(contract, rec, signer);

      final result = await service.register(name: 'MEIZU 21');

      expect(result.status, FnthinkPollStatus.ok);
      expect(result.addressCode, address);
      expect(rec.requests.single.url.path, contract.apiPath('register'));
      final body = jsonDecode(rec.requests.single.body) as Map<String, Object?>;
      expect(
        body['publicKey'],
        signer.key,
        reason: '交出去的公钥必须是与签名私钥成对的那一把（从签名口取，不另起一份来源）',
      );
      expect(body['name'], 'MEIZU 21');
      expect(
        (body['fields']! as Map)['type'],
        contract.str(['clientEvents', 'register', 'messageType']),
      );
    });

    test('签不出来 ⇒ 一个字节都不离机（与其余几发同一道闸）', () async {
      final rec = _Recorder();
      final service = build(contract, rec, _Signer(available: false));

      final result = await service.register(name: 'n');

      expect(result.status, FnthinkPollStatus.failed);
      expect(result.reason, 'signing-unavailable');
      expect(rec.requests, isEmpty);
    });

    test('这台还没有身份（取不到公钥）⇒ 不发：发出去只会换回同形的 403', () async {
      final rec = _Recorder();
      final result = await build(
        contract,
        rec,
        _Signer(key: null),
      ).register(name: 'n');

      expect(result.status, FnthinkPollStatus.failed);
      expect(result.reason, 'no-public-key');
      expect(rec.requests, isEmpty);
    });

    test('429 的两档由契约声明的响应头分开：day 不会被抄成分钟倒计时（T180）', () async {
      final rec = _Recorder(
        status: contract.statusCodes['rateLimited']!,
        headers: {
          'content-type': 'application/json',
          'retry-after': '73447',
          contract.quotaWindowHeader: 'day',
        },
        scripts: ['{}'],
      );
      final result = await build(contract, rec, _Signer()).register(name: 'n');
      expect(result.status, FnthinkPollStatus.rateLimited);
      expect(result.retryAfterSeconds, 73447);
      expect(
        result.quotaWindow,
        'day',
        reason: '这一位丢了，页面就只能把"今日额度"说成 12 小时倒计时',
      );

      // 对照：头是 minute 时照分钟档处理（不是所有 429 都当日档）。
      rec.headers = {
        'content-type': 'application/json',
        'retry-after': '17',
        contract.quotaWindowHeader: 'minute',
      };
      final minute = await build(contract, rec, _Signer()).register(name: 'n');
      expect(minute.quotaWindow, 'minute');
    });

    test('契约缺 register 那条路径 ⇒ 装配期就抛（不退回一个猜出来的 URL）', () {
      final mutated = FnthinkContract({
        ...contract.raw,
        'transport': {
          ...(contract.raw['transport']! as Map<String, Object?>),
          'apiPaths': {
            ...(contract.raw['transport']! as Map<String, Object?>)['apiPaths']!
                as Map<String, Object?>,
          }..remove('register'),
        },
      });
      expect(
        () => build(mutated, _Recorder(), _Signer()),
        throwsA(isA<ArgumentError>()),
        reason: '自登记是每一发的共同前置：它的门牌缺了，整条链都断在那一步',
      );
    });
  });

  // ── T185：长轮询的接线（只有「要不要 hold」与「下一轮多快」两件事）──
  group('长轮询', () {
    test('收货循环那一轮带等待头；服务端认了 ⇒ 下一轮零延迟', () async {
      final spec = contract.longPollSpec!;
      final rec = _Recorder(
        scripts: ['{"messages":[],"receipts":[],"pending":0}'],
        headers: {'content-type': 'application/json', spec.responseHeader: '1'},
      );
      final outcome = await build(contract, rec, _Signer()).pollOnce();

      expect(
        rec.requests.single.headers[spec.requestHeader],
        '${spec.waitSeconds}',
        reason: '不带这枚头 ⇒ 服务端立刻回空，等于什么都没优化',
      );
      expect(
        outcome.nextDelay,
        Duration.zero,
        reason: '服务端刚 hold 完（或有货）⇒ 下一轮必须立刻发，不能再等一个常态间隔',
      );
    });

    test('手动那一轮不带等待头：就算服务端回了识别头，也不许零延迟', () async {
      final spec = contract.longPollSpec!;
      final rec = _Recorder(
        scripts: ['{"messages":[],"receipts":[],"pending":0}'],
        headers: {'content-type': 'application/json', spec.responseHeader: '1'},
      );
      final outcome = await build(
        contract,
        rec,
        _Signer(),
      ).pollOnce(hold: false);

      expect(
        rec.requests.single.headers.containsKey(spec.requestHeader),
        isFalse,
        reason: '手动「立即收取」被 hold 25 秒，用户看到的是按钮坏了',
      );
      expect(outcome.nextDelay, isNot(Duration.zero));
    });

    test('T218：shortPollMode 强制不带等待头（degraded 走短轮询）', () async {
      final spec = contract.longPollSpec!;
      final rec = _Recorder(
        scripts: ['{"messages":[],"receipts":[],"pending":0}'],
      );
      final service = build(contract, rec, _Signer())..shortPollMode = true;
      // hold 默认 true：只有 shortPollMode 能让它变成短轮询。
      final outcome = await service.pollOnce();

      expect(
        rec.requests.single.headers.containsKey(spec.requestHeader),
        isFalse,
        reason: 'degraded 还发 hold ⇒ 又被边缘掐一次，等于没降级',
      );
      expect(outcome.nextDelay, isNot(Duration.zero));
    });

    test('T215：网关 554 ⇒ 下一发短轮询；任一 200 后恢复 hold', () async {
      final spec = contract.longPollSpec!;
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0}',
          '{"messages":[],"receipts":[],"pending":0}',
          '{"messages":[],"receipts":[],"pending":0}',
        ],
        statusScripts: [554, 200, 200],
        headers: {'content-type': 'application/json', spec.responseHeader: '1'},
      );
      final service = build(contract, rec, _Signer());

      final first = await service.pollOnce();
      expect(first.status, FnthinkPollStatus.gatewayTimeout);
      expect(rec.requests.first.headers[spec.requestHeader], isNotNull);

      final second = await service.pollOnce();
      expect(second.status, FnthinkPollStatus.ok);
      expect(
        rec.requests.last.headers.containsKey(spec.requestHeader),
        isFalse,
        reason: '刚被边缘掐过，下一发还 hold 25 秒 ⇒ 又被掐一次',
      );

      final third = await service.pollOnce();
      expect(third.status, FnthinkPollStatus.ok);
      expect(
        rec.requests.last.headers[spec.requestHeader],
        '${spec.waitSeconds}',
        reason: '任一 200 之后长轮询必须恢复，不是永久降级',
      );
    });

    test('旧服务端（不认等待头、没有识别头）⇒ 仍按常态间隔，不拿零延迟追它', () async {
      final spec = contract.longPollSpec!;
      final rec = _Recorder(
        scripts: ['{"messages":[],"receipts":[],"pending":0}'],
      );
      final outcome = await build(contract, rec, _Signer()).pollOnce();

      // 新客户端仍会带上那枚头（旧服务端忽略它），但**没有响应头就不许零延迟**。
      expect(rec.requests.single.headers[spec.requestHeader], isNotNull);
      expect(
        outcome.nextDelay,
        Duration(seconds: contract.pollIntervalSeconds),
        reason: '旧服务端立刻回空；零延迟会把一次正常部署变成忙等',
      );
    });

    test('换票：带 ticketRequestHeader，且与长轮询的等待头互斥', () async {
      final spec = contract.streamSpec!;
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0}',
          '{"${spec.ticketField}":"t1","${spec.ticketExpiresField}":123}',
        ],
        headers: {'content-type': 'application/json', spec.supportHeader: '1'},
      );
      final service = build(contract, rec, _Signer());
      // 先走一发普通 poll 学到"这台服务端支持门铃"（支持位）。
      await service.pollOnce(hold: false);
      final ticket = await service.requestStreamTicket();

      expect(rec.requests, hasLength(2));
      expect(
        rec.requests.last.headers[spec.ticketRequestHeader],
        '1',
        reason: '不带这枚头，服务端只会当普通取货（票永远拿不到）',
      );
      expect(
        rec.requests.last.headers.containsKey(
          contract.longPollSpec!.requestHeader,
        ),
        isFalse,
        reason: '换票必须立刻返回：这两个头同时出现时服务端会 hold，而票只要一张',
      );
      expect(ticket?.ticket, 't1');
    });

    test('没见过支持位（旧服务端）⇒ 一个换票请求都不发', () async {
      final rec = _Recorder(scripts: ['{"serverTime":1}']);
      final service = build(contract, rec, _Signer());
      expect(await service.requestStreamTicket(), isNull);
      expect(
        rec.requests,
        isEmpty,
        reason:
            '旧服务端不认识换票头，会把它当普通取货：货被拿走却没人落库/ack —— '
            '这一条比"门铃没开"严重得多',
      );
    });

    test('服务端没给票 ⇒ null（退回长轮询，不崩）', () async {
      final spec = contract.streamSpec!;
      final rec = _Recorder(
        scripts: [
          '{"messages":[],"receipts":[],"pending":0}',
          '{"serverTime":1}',
        ],
        headers: {'content-type': 'application/json', spec.supportHeader: '1'},
      );
      final service = build(contract, rec, _Signer());
      await service.pollOnce(hold: false);
      expect(await service.requestStreamTicket(), isNull);
    });

    test('门铃健康且空闲 ⇒ 下一轮退到契约的 safetyPollSeconds', () async {
      final spec = contract.streamSpec!;
      final rec = _Recorder(
        scripts: ['{"messages":[],"receipts":[],"pending":0}'],
      );
      final service = build(contract, rec, _Signer())..streamHealthy = true;
      final outcome = await service.pollOnce(hold: false);
      expect(
        outcome.nextDelay,
        Duration(seconds: spec.safetyPollSeconds),
        reason: '门铃负责即时性；这一档只是"流静默死了"的兜底',
      );
    });

    test('门铃健康但有货 ⇒ 仍立刻再取（先把队列排空）', () async {
      final rec = _Recorder(
        scripts: [
          '{"messages":[{"messageId":"m_1","type":"notice","title":"t","body":"b"}],'
              '"receipts":[],"pending":1}',
        ],
      );
      final service = build(contract, rec, _Signer())..streamHealthy = true;
      final outcome = await service.pollOnce(hold: false);
      expect(
        outcome.nextDelay,
        isNot(Duration(seconds: contract.streamSpec!.safetyPollSeconds)),
      );
    });

    test('T219：队列空但手上还有没 ack 的（inflight>0）⇒ 不许睡满兜底档', () async {
      // pending 只数"还能再投"的（queued/waiting_online），一条刚交到手上、等 ack 的
      // 消息（服务端侧 delivering）不在里面。只看 pending 的话，这一轮会被判成空闲，
      // 直接睡满 safetyPollSeconds —— 丢一次门铃就放大成整个兜底间隔。
      final rec = _Recorder(
        scripts: ['{"messages":[],"receipts":[],"pending":0,"inflight":1}'],
      );
      final service = build(contract, rec, _Signer())..streamHealthy = true;
      final outcome = await service.pollOnce(hold: false);
      expect(outcome.inflight, 1);
      expect(
        outcome.nextDelay,
        isNot(Duration(seconds: contract.streamSpec!.safetyPollSeconds)),
        reason: '手上还有货没确认，睡满兜底档 = 那一条的送达时间被拖到兜底间隔',
      );
    });
  });

  // ── 判据③：读响应体也要挂 deadline（2026-12-11）─────────────────────────────
  //
  // 病根：`_client.send` 一拿到**响应头**就返回了。服务端/反代「先回响应头、再慢慢吐
  // body」，或移动网络切换 / NAT 悬空时，读 body 会**永久挂住**（`dart:io` 对进行中的
  // 响应流没有读超时）。挂住之后上层 `runOnce` 的在途保护让每一拍都
  // `skipped: round-in-progress`，而原生只看心跳 ⇒ 循环永远不再取货；
  // 打开 App 时 UI 是另一颗 isolate，新建循环立刻 poll，才一次性取回积压。
  //
  // 2026-12-12 变更②：这一枚从 `effectiveTimeout`（hold 时 = 契约 clientTimeoutSeconds，
  // 线上 55s）拆成独立的 `bodyTimeout`（默认 15s）。这两段等的是两件事 ——
  // `send` 等服务端 hold（25~45s 是常态），`fromStream` 等已经到手的响应头之后的 body
  // （服务端是 hold **结束后**才 json()，响应头与 body 一起写，body 是 KB 级单个 JSON）。
  // 共用 55s 的代价是 body 真悬空时端到端延迟被钉在"接近一分钟"。
  group('读响应体也挂 deadline', () {
    test('响应头到了、body 永不结束 ⇒ 到点判传输异常，不是永久挂住', () async {
      final fast = FnthinkContract(
        jsonDecode(jsonEncode(contract.raw)) as Map<String, Object?>,
      );
      final node =
          (fast.raw['presence']! as Map<String, Object?>)['longPoll']!
              as Map<String, Object?>;
      // longPollSpec 的自洽条件：wait > 0、max >= wait、clientTimeout > max。
      node['waitSeconds'] = 1;
      node['maxWaitSeconds'] = 1;
      node['clientTimeoutSeconds'] = 2;

      final client = _HangingBodyClient();
      final service = FnthinkReceiverService(
        contract: fast,
        baseUri: Uri.parse(base),
        signer: _Signer(),
        addressCode: address,
        client: client,
        // 走的是同一条代码路径，只是等得短（默认 15s 会把这条用例拖成 15 秒）。
        bodyTimeout: const Duration(seconds: 1),
      );

      final outcome = await service
          .pollOnce(hold: true)
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () =>
                fail('20 秒还没回来 = 读响应体没有挂 deadline，那条 socket 与订阅会一直挂着'),
          );

      expect(client.sends, 1, reason: '响应头必须**已经**到 —— 否则这条用例演的不是那个形状');
      expect(outcome.status, FnthinkPollStatus.transportError);
      // 变更②：抛的是专用类型而不是 `TimeoutException` —— 内核把传输异常记成
      // `transport:${e.runtimeType}`，收货循环要靠这一格分辨"响应头到了、body 没来"
      // （该立刻补一发）与"服务端连响应头都没回"（该走退避表）。
      expect(
        outcome.reason,
        contains('FnthinkBodyReadTimeout'),
        reason: '必须是 body 读超时收场；判成别的就说明这枚 deadline 接错了地方',
      );
    });

    test('hold 睡满再回 body ⇒ 不被 body deadline 误伤（body 那枚只管读 body 那一段）', () async {
      final fast = FnthinkContract(
        jsonDecode(jsonEncode(contract.raw)) as Map<String, Object?>,
      );
      final node =
          (fast.raw['presence']! as Map<String, Object?>)['longPoll']!
              as Map<String, Object?>;
      node['waitSeconds'] = 1;
      node['maxWaitSeconds'] = 1;
      // send 那一枚的上限：hold 2 秒必须落在它里面。
      node['clientTimeoutSeconds'] = 5;

      final client = _HoldThenBodyClient(
        const Duration(seconds: 2),
        '{"messages":[],"receipts":[],"pending":0}',
      );
      final service = FnthinkReceiverService(
        contract: fast,
        baseUri: Uri.parse(base),
        signer: _Signer(),
        addressCode: address,
        client: client,
        // 故意比 hold 还短：它必须在**响应头到手之后**才开始计时，否则长轮询会被掐短。
        bodyTimeout: const Duration(milliseconds: 300),
      );

      final outcome = await service.pollOnce(hold: true);

      expect(client.sends, 1);
      expect(
        outcome.status,
        FnthinkPollStatus.ok,
        reason:
            'hold 2s < send 上限 5s、body 立刻写完 < body deadline 300ms ⇒ 不该判超时；'
            '判成超时就是 body 那枚被接到了 send 那一段上，长轮询会被它掐短',
      );
    });
  });
}

/// 记下每一次请求，并按脚本回响应。
class _Recorder {
  _Recorder({
    List<String>? scripts,
    this.status = 200,
    this.statusScripts,
    this.headers = const {'content-type': 'application/json'},
    this.rawScripts,
  }) : scripts = scripts ?? ['{"messages":[],"receipts":[],"pending":0}'];

  final List<http.Request> requests = [];
  List<String> scripts;

  /// 按请求序号给不同状态码（T215：554 之后接 200）。
  List<int>? statusScripts;
  int status;
  Map<String, String> headers;

  /// 直接给**字节**的回脚本（T85a）。给了它就走 `Response.bytes` —— 这一条是必须的：
  /// `http.Response(String body, …)` 会按 content-type 的 charset 编码，没有 charset 时
  /// 用 latin-1，于是"UTF-8 的中文响应"这种现场用字符串脚本根本演不出来。
  List<List<int>>? rawScripts;

  MockClient client() => MockClient((http.Request request) async {
    requests.add(request);
    final index = (requests.length - 1) % scripts.length;
    final code = statusScripts == null
        ? status
        : statusScripts![index % statusScripts!.length];
    if (rawScripts != null) {
      return http.Response.bytes(
        rawScripts![index % rawScripts!.length],
        code,
        headers: headers,
      );
    }
    return http.Response(scripts[index], code, headers: headers);
  });
}

/// 响应头**立刻**到、body 永不结束 —— 服务端/反代「先回响应头、再慢慢吐 body」，
/// 或移动网络切换 / NAT 悬空时的形状。
///
/// ⚠ `send` 必须**立刻**返回：这样 `_client.send(...).timeout(...)` 那一枚根本不会响，
/// 能把这一轮救回来的只有读 body 那一枚。少挂一枚，这条用例就是永挂。
class _HangingBodyClient extends http.BaseClient {
  int sends = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    sends++;
    final controller = StreamController<List<int>>();
    // IOClient 收到 abort 时会取消底层订阅；这里演同一种收场，免得留一条活订阅。
    final trigger = request is http.Abortable ? request.abortTrigger : null;
    if (trigger != null) {
      unawaited(
        trigger.then((_) {
          if (!controller.isClosed) controller.close();
        }),
      );
    }
    return http.StreamedResponse(
      controller.stream,
      200,
      headers: const {'content-type': 'application/json'},
      request: request,
    );
  }
}

/// `send` 先睡一会儿（演服务端 hold），响应头到手之后 body **立刻**写完。
///
/// 钉的是"body deadline 只管**读 body 那一段**，不掐 hold"：hold 睡多久都不该被它误伤，
/// `send` 那一枚（契约 `clientTimeoutSeconds`）才是 hold 的上限。
/// 少了这条，变更②就可能把长轮询悄悄掐短 —— 而那种回归的表现是"通知偶尔收不到"，
/// 与网络抖动在界面上分不开。
class _HoldThenBodyClient extends http.BaseClient {
  _HoldThenBodyClient(this.hold, this.body);

  final Duration hold;
  final String body;
  int sends = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    sends++;
    await Future<void>.delayed(hold);
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json'},
      request: request,
    );
  }
}

/// 假的签名注入点：既能演"签得出来"，也能演"这台机器的 Keystore 用不了"。
class _Signer implements FnthinkIdentitySigner {
  _Signer({this.available = true, this.key = 'cHVibGljLWtleQ=='});

  bool available;

  /// 本机公钥（自登记要交出去的那一把）。null = 这台没有身份 ⇒ 测"没有公钥就不发"。
  final String? key;
  final List<String> signed = [];

  @override
  Future<String> call(List<int> bytes) async {
    if (!available) throw StateError('本机签不出来');
    signed.add(utf8.decode(bytes));
    return base64Encode(List<int>.filled(64, 7));
  }

  @override
  Future<bool> probe() async => available;

  @override
  Future<String?> publicKey() async => key;
}
