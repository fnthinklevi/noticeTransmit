'use strict';

// 幻念推送协议契约（T71）· 服务端这一半的契约测试。
// Dart 那一半在 packages/fnthink_push/test/contract_test.dart。
// 两边读同一个 server/protocol/fnthink-v1.json，各自钉一遍同样的事：
// 任何一侧把常量或路径改掉，这里就红 —— 而不是等到线上两端行为不一致才发现。

const fs = require('fs');
const path = require('path');

const {
  SUPPORTED_MAJOR,
  REQUIRED_STATUS_CODES,
  CONTRACT_FILE,
  CONTRACT_SHAPE,
  loadContract,
  assertSupported,
  isContractAvailabilityError,
  statusCodes,
  statusCode,
  isReceipt,
  canonicalOrder,
  selfOnlyRules,
  aliasesFor,
  pickField,
} = require('../lib/fnthink/contract');

describe('fnthink 协议契约（服务端侧）', () => {
  const c = loadContract();

  test('读的是 server/protocol 那一份契约，不在 lib/ 里另存副本', () => {
    expect(fs.existsSync(CONTRACT_FILE)).toBe(true);
    expect(CONTRACT_FILE).not.toContain(path.join('server', 'lib'));
    expect(CONTRACT_FILE.endsWith(path.join('server', 'protocol', 'fnthink-v1.json'))).toBe(true);
  });

  test('版本闸门：名字里的 v 号、contractVersion、本模块 major 三者一致', () => {
    expect(c.protocol).toBe('fnthink-v1');
    expect(c.contractVersion).toBe(SUPPORTED_MAJOR);
    expect(() => assertSupported(c)).not.toThrow();
  });

  test('版本不一致时拒绝解释，而不是半懂不懂地跑', () => {
    expect(() => assertSupported({ ...c, contractVersion: 2 })).toThrow(/contractVersion/);
    expect(() => assertSupported({ ...c, protocol: 'fnthinkV1' })).toThrow(/fnthink-v<N>/);
    // v2 的表交给 v2 的实现去解释：这里只允许"原样返回"或"抛错"，不许半懂不懂地跑通
    const v2 = { ...c, protocol: 'fnthink-v2', contractVersion: 2 };
    expect(() => assertSupported(v2)).toThrow(/只实现到 v/);
  });

  test('心跳与 longPoll hold 严格小于边缘回源超时（EdgeOne 60s / CF 100s）', () => {
    const stream = c.presence.stream || {};
    const longPoll = c.presence.longPoll || {};
    const gateway = c.presence.gatewayTimeouts || {};
    expect(gateway.edgeoneSeconds).toBe(60);
    expect(gateway.cloudflareSeconds).toBe(100);
    for (const [name, value] of [
      ['presence.stream.heartbeatSeconds', stream.heartbeatSeconds],
      ['presence.longPoll.waitSeconds', longPoll.waitSeconds],
      ['presence.longPoll.maxWaitSeconds', longPoll.maxWaitSeconds],
    ]) {
      expect(typeof value).toBe('number');
      expect(value).toBeLessThan(gateway.edgeoneSeconds);
      expect(value).toBeLessThan(gateway.cloudflareSeconds);
    }
    const bad = JSON.parse(JSON.stringify(c));
    bad.presence.stream.heartbeatSeconds = gateway.edgeoneSeconds;
    expect(() => assertSupported(bad)).toThrow(/heartbeatSeconds/);
  });

  test('首次投递短窗必须存在、盖住最长 hold，且严格小于长窗（T217-B）', () => {
    const delivery = c.delivery;
    const first = delivery.firstDeliveryAckDeadlineSeconds;
    expect(Number.isInteger(first)).toBe(true);
    expect(first).toBeGreaterThan(0);
    expect(first).toBeLessThan(delivery.ackDeadlineSeconds);
    expect(first).toBeGreaterThanOrEqual(c.presence.longPoll.maxWaitSeconds + 10);
    expect(first).toBeGreaterThanOrEqual(c.presence.longPoll.waitSeconds * 2);

    const missing = JSON.parse(JSON.stringify(c));
    delete missing.delivery.firstDeliveryAckDeadlineSeconds;
    expect(() => assertSupported(missing)).toThrow(/firstDeliveryAckDeadlineSeconds/);

    const tooShort = JSON.parse(JSON.stringify(c));
    tooShort.delivery.firstDeliveryAckDeadlineSeconds = c.presence.longPoll.maxWaitSeconds;
    expect(() => assertSupported(tooShort)).toThrow(/firstDeliveryAckDeadlineSeconds/);

    const tooLong = JSON.parse(JSON.stringify(c));
    tooLong.delivery.firstDeliveryAckDeadlineSeconds = c.delivery.ackDeadlineSeconds;
    expect(() => assertSupported(tooLong)).toThrow(/firstDeliveryAckDeadlineSeconds/);
  });

  test('签名规范化顺序与 Dart 侧逐字段相同（换序就是换签名）', () => {
    expect(canonicalOrder(c)).toEqual(['version', 'type', 'target', 'ts', 'nonce', 'body']);
    expect(c.signature.timestampSource).toBe('serverTime');
    expect(c.signature.trustLocalClock).toBe(false);
  });

  // B38：这些格子坏掉时，运行期的表现是 403 `rejected_unsigned` —— 与「你的钥匙不对」同形，
  // 现场只会去查设备证书。启动闸必须在契约这一层就说清楚是哪一格坏了。
  test('签名段坏掉时启动就降级，而不是让运行时伪装成「钥匙不对」（B38）', () => {
    const mutate = (fn) => {
      const bad = JSON.parse(JSON.stringify(c));
      fn(bad.signature);
      return bad;
    };

    // ① 规范化顺序：空 / 重复 / 缺必备字段
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.canonicalOrder = [];
        }),
      ),
    ).toThrow(/canonicalOrder/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.canonicalOrder = [...s.canonicalOrder, 'body'];
        }),
      ),
    ).toThrow(/重复/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.canonicalOrder = s.canonicalOrder.filter((f) => f !== 'nonce');
        }),
      ),
    ).toThrow(/nonce/);

    // ② 分隔符：缺省 / 空串（`canonicalBytes` 见到它就抛，抛在运行期等于这一路发不出去）
    expect(() =>
      assertSupported(
        mutate((s) => {
          delete s.separator;
        }),
      ),
    ).toThrow(/separator/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.separator = '';
        }),
      ),
    ).toThrow(/separator/);

    // ③ 四枚布尔口径
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.trustLocalClock = true;
        }),
      ),
    ).toThrow(/trustLocalClock/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.timestampSource = 'deviceTime';
        }),
      ),
    ).toThrow(/timestampSource/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.nonceDedupe = false;
        }),
      ),
    ).toThrow(/nonceDedupe/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.verifyOnlyForWhitelistedKeys = false;
        }),
      ),
    ).toThrow(/verifyOnlyForWhitelistedKeys/);

    // ④ 时间窗两枚 + 它们的关系（去重窗必须 ≥ 2× 容差窗）
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.maxSkewSeconds = 0;
        }),
      ),
    ).toThrow(/maxSkewSeconds/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.nonceDedupeSeconds = s.maxSkewSeconds;
        }),
      ),
    ).toThrow(/nonceDedupeSeconds/);

    // ⑤ 一根轴只许一个旋钮：再塞一个 skew 类数值键就红
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.clockSkewSeconds = 120;
        }),
      ),
    ).toThrow(/skew 类/);

    // ⑥ 公钥编码：头必须 12 字节且以 302a 开头、裸长必须 32
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.publicKeyEncoding.spkiPrefixHex = '302a';
        }),
      ),
    ).toThrow(/spkiPrefixHex/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.publicKeyEncoding.rawLength = 31;
        }),
      ),
    ).toThrow(/rawLength/);

    // ⑦ 拒收计数（契约 `signature.onFailure.count` 的「拒了要留数」）
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.onFailure.count = false;
        }),
      ),
    ).toThrow(/onFailure/);

    // ⑧ 拒收回执的词必须在 receipts 表里（B38 回执①）：routes.js 在**模块加载时**就读它，
    //   缺省会被拼成字面量 "undefined"，写错词则把错词直接发给设备。
    expect(() =>
      assertSupported(
        mutate((s) => {
          delete s.onFailure.receipt;
        }),
      ),
    ).toThrow(/onFailure\.receipt/);
    expect(() =>
      assertSupported(
        mutate((s) => {
          s.onFailure.receipt = 'not_a_receipt';
        }),
      ),
    ).toThrow(/onFailure\.receipt/);

    // 正向：真契约深拷贝后照原样通过（守卫不能把正常契约也拦掉）
    expect(() => assertSupported(JSON.parse(JSON.stringify(c)))).not.toThrow();
  });

  test('同步状态码表；未知名字要抛而不是回 500', () => {
    expect(statusCodes(c)).toEqual({
      queued: 202,
      unauthorized: 401,
      forbidden: 403,
      duplicate: 409,
      expired: 410,
      rateLimited: 429,
      // #130-A3：载荷读不出来时的两种协议形状（太大 / 畸形），都是空 body、都不带 receipt
      requestTooLarge: 413,
      badRequest: 400,
    });
    expect(statusCode(c, 'queued')).toBe(202);
    expect(() => statusCode(c, 'teapot')).toThrow(/契约文件/);
    // 口令错误与端点不存在必须同形：否则响应码本身能枚举端点
    expect(c.statusCodes.indistinguishable).toEqual(
      expect.arrayContaining(['unauthorized', 'notFoundEndpoint']),
    );
  });

  test('八种异步回执都在表里，表外的一律不认', () => {
    for (const name of [
      'delivered',
      'displayed',
      'waiting_online',
      'expired',
      'dropped',
      'rejected_unsigned',
      'rejected_capability',
      'failed_action',
    ]) {
      expect(isReceipt(c, name)).toBe(true);
    }
    expect(isReceipt(c, 'delivered_but_maybe')).toBe(false);
  });

  test('字段容错：按别名顺序取第一个非空，多余字段忽略', () => {
    expect(aliasesFor(c, 'title')[0]).toBe('title');
    expect(pickField(c, 'title', { title: '甲', message: '乙' })).toBe('甲');
    expect(pickField(c, 'title', { message: '乙', text: '丙' })).toBe('乙');
    expect(pickField(c, 'title', { title: '   ', msg: '丁' })).toBe('丁');
    expect(pickField(c, 'body', { content: '正文', description: '另一段' })).toBe('正文');
    expect(pickField(c, 'title', { unrelated: 'x' })).toBe('');
    expect(pickField(c, 'title', {})).toBe('');
    expect(pickField(c, 'title', null)).toBe('');
  });

  // T99：别名表扩到"嵌一层的形状"，配套那条实现判据（对象/数组值跳过）在这里钉住。
  // 旧实现把顶层那个 `text` 对象 `String()` 成 `[object Object]`，而 intake 那道闸是
  // "标题正文都空才拒" ⇒ 粘钉钉/企业微信形状会发出一条标题是乱码的通知，且不报错。
  test('字段容错：别名支持点分路径，对象与数组值一律跳过而不是变成 [object Object]', () => {
    expect(pickField(c, 'body', { msgtype: 'text', text: { content: 'CPU 92%' } })).toBe('CPU 92%');
    expect(pickField(c, 'body', { msg_type: 'text', content: { text: '构建失败' } })).toBe(
      '构建失败',
    );
    expect(pickField(c, 'body', { title: 'NAS', data: { content: '备份完成' } })).toBe('备份完成');
    // 标题位上是个对象 ⇒ 跳过它继续往下找别名，不把容器当值。
    expect(pickField(c, 'title', { title: { x: 1 }, message: '甲' })).toBe('甲');
    for (const payload of [
      { msgtype: 'text', text: { content: '甲' } },
      { msg_type: 'text', content: { text: '乙' } },
      { title: { x: 1 }, body: '丙' },
      { title: ['丁'], body: '戊' },
    ]) {
      const wire = pickField(c, 'title', payload) + pickField(c, 'body', payload);
      expect(wire).not.toContain('object Object');
    }
    // own property 纪律：载荷里出现 constructor 也不许顺着原型链摸值。
    expect(pickField(c, 'title', JSON.parse('{"text":{"constructor":{}}}'))).toBe('');
    // 同一纪律的**可观察**那一半：把别名换成原型链上的键（真实别名表里不会，但
    // readAliasPath 的写法对任何别名表都成立），弱写法会摸到 Object.prototype 上去。
    expect(pickField({ fieldTolerance: { title: ['constructor', 'toString'] } }, 'title', {})).toBe(
      '',
    );
    // 数字与布尔照旧转字符串 —— 它们不是容器，这一档行为与改动前一致。
    expect(pickField(c, 'title', { subject: 404 })).toBe('404');
  });

  test('poll 即心跳；提频档不许比常态更慢（在线阈值换算只在 devicestore）', () => {
    expect(c.presence.separateHeartbeatProtocol).toBe(false);
    // T88：常态下界被压到 5s、与提频档同值 ⇒ 这里判的是"不许比常态更慢"，等号放行。
    // 真正要拦住的是倒挂（提频比常态还快不起来），而不是相等；Dart 侧 contract.dart 的
    // 两处校验同一口径。
    expect(c.presence.burstWhenPending.intervalSeconds).toBeLessThanOrEqual(
      c.presence.pollIntervalSeconds.min,
    );
  });

  test('红线：端点只产 L1、L3 默认全关且不可免确认、私钥不可导出', () => {
    expect(c.capabilities.levels[0]).toBe('L1');
    expect(c.capabilities.endpointMaxLevel).toBe('L1');
    expect(c.capabilities.l3.default).toBe('off');
    expect(c.capabilities.l3.allowSkipConfirm).toBe(false);
    expect(c.capabilities.l3.unknownAction).toBe('reject');
    expect(c.capabilities.l3.noKeyValueGenericWrite).toBe(true);
    expect(c.identity.identityKey.privateKeyExportable).toBe(false);
    expect(c.identity.identityKey.neverIn).toEqual(expect.arrayContaining(['url', 'log']));
    expect(c.identity.pairingCode.singleUse).toBe(true);
    expect(c.identity.pairingCode.derivedFromDeviceIdentity).toBe(false);
  });

  test('红线：端点长期口令是秘密、可比配对口令更长、可轮换（T27 存储按此校验）', () => {
    const ep = c.identity.endpointSecret;
    expect(ep.public).toBe(false);
    expect(ep.singleUse).toBe(false);
    expect(ep.rotatable).toBe(true);
    expect(ep.derivedFromDeviceIdentity).toBe(false);
    expect(ep.length).toBeGreaterThanOrEqual(c.identity.pairingCode.length);
  });

  test('留存与投递：delivered 与 expired 都删正文；ack 是唯一送达依据', () => {
    expect(c.retention.deleteBodyOn).toEqual(expect.arrayContaining(['delivered', 'expired']));
    expect(c.retention.whilePending).toBe('static_encrypted');
    expect(c.delivery.ackIsOnlyProof).toBe(true);
    expect(c.delivery.senderPollsStatusEndpoint).toBe(false);
    expect(c.waitingOnline.mutuallyExclusive).toBe(true);
    expect(c.transport.httpsOnly).toBe(true);
    expect(c.transport.secretPlacement).toBe('path_segment');
  });

  test('取数口缺格抛的是可降级的 SHAPE，不是裸 Error（B33）', () => {
    // 契约层面的失败必须能按种类判（见 contract.js 头块第 39–51 行）：裸 Error 会让
    // app.js 的 `isContractAvailabilityError` 判 false ⇒ `throw e` 把「契约缺一格」
    // 变成整站崩，连带拖死与幻念推送无关的 `/api/version` 与管理后台。
    const brokenCode = JSON.parse(JSON.stringify(c));
    delete brokenCode.statusCodes.queued;
    let err = null;
    try {
      statusCode(brokenCode, 'queued');
    } catch (e) {
      err = e;
    }
    expect(err).not.toBeNull();
    expect(err.code).toBe(CONTRACT_SHAPE);
    expect(isContractAvailabilityError(err)).toBe(true);

    // 同一条纪律的另一处（B33 未点名，同文件同形状）：契约缺 selfOnlyRules 时，
    // events.js 的两个调用点也必须是降级而不是 500 崩。
    const brokenRules = JSON.parse(JSON.stringify(c));
    brokenRules.clientEvents.selfOnlyRules = [];
    let err2 = null;
    try {
      selfOnlyRules(brokenRules);
    } catch (e) {
      err2 = e;
    }
    expect(err2).not.toBeNull();
    expect(err2.code).toBe(CONTRACT_SHAPE);
    expect(isContractAvailabilityError(err2)).toBe(true);

    // 正向：真契约两处都不抛（不许为修分类而误伤正常契约）
    expect(statusCode(c, 'queued')).toBe(202);
    expect(selfOnlyRules(c).length).toBeGreaterThan(0);
  });

  test('receipts 表本身的形状：非数组不许崩成未打标签的 TypeError，字符串不许退化成子串匹配（B38 回执①）', () => {
    // `isReceipt` 直接吃这张表：`{}` ⇒ `includes is not a function`（未打标签 ⇒ app.js 抛 ⇒
    // 启动崩而不是 503 降级）；字符串 ⇒ `.includes` 退化成子串匹配
    // （`"rejected_unsigned"` 让表外的 `unsigned` 过闸、对外回执就是那个词）。
    for (const bad of [{}, 'rejected_unsigned', [], ['delivered', 'delivered'], [1]]) {
      const broken = JSON.parse(JSON.stringify(c));
      broken.receipts = bad;
      let err = null;
      try {
        assertSupported(broken);
      } catch (e) {
        err = e;
      }
      expect({ bad, code: err && err.code }).toEqual({ bad, code: CONTRACT_SHAPE });
      expect(isContractAvailabilityError(err)).toBe(true);
    }

    // 子串匹配那一格单独钉：字符串表 + 表外词 `unsigned` 必须被拒（而不是被 includes 成 true）
    const substring = JSON.parse(JSON.stringify(c));
    substring.receipts = 'rejected_unsigned';
    substring.signature.onFailure.receipt = 'unsigned';
    expect(() => assertSupported(substring)).toThrow(/receipts/);

    // 正向：真契约通过
    expect(() => assertSupported(c)).not.toThrow();
  });

  test('statusCodes 表进启动闸：缺名字与非法值都在启动期拒（B33 回执①）', () => {
    // 以前这张表一格不验：缺一个只在请求期读的名字（forbidden/unauthorized/duplicate/
    // expired/badRequest）时服务照常起来，协议面每个走到那一格的请求回 500。
    const missing = JSON.parse(JSON.stringify(c));
    delete missing.statusCodes.forbidden;
    let err = null;
    try {
      assertSupported(missing);
    } catch (e) {
      err = e;
    }
    expect(err).not.toBeNull();
    expect(err.message).toContain('forbidden');
    expect(err.code).toBe(CONTRACT_SHAPE);
    expect(isContractAvailabilityError(err)).toBe(true);

    // 值必须是 100–599 的整数：数字串 / 越界 / 小数都拒
    for (const [name, value] of [
      ['forbidden', '403'],
      ['forbidden', 99],
      ['queued', 600],
      ['badRequest', 400.5],
    ]) {
      const broken = JSON.parse(JSON.stringify(c));
      broken.statusCodes[name] = value;
      expect(() => assertSupported(broken)).toThrow(/100–599/);
    }

    const notObject = JSON.parse(JSON.stringify(c));
    notObject.statusCodes = [];
    expect(() => assertSupported(notObject)).toThrow(/statusCodes 必须是对象/);

    // 说明键（`_` 开头）与 indistinguishable 名单不是码，不参与数值校验
    expect(() => assertSupported(c)).not.toThrow();
  });

  test('启动闸的必需名字清单与生产调用点一一对应（新增调用点必须同步）', () => {
    // 清单在 contract.js 里，但"协议面会读哪些名字"的事实散在调用点上：
    // 扫一遍 `statusCode(contract, 'x')` 源码，两边的集合必须相等。
    const dir = path.join(__dirname, '../lib/fnthink');
    const found = new Set();
    const walk = (d) => {
      for (const entry of fs.readdirSync(d, { withFileTypes: true })) {
        const full = path.join(d, entry.name);
        if (entry.isDirectory()) {
          if (entry.name === 'node_modules') continue;
          walk(full);
          continue;
        }
        if (!entry.name.endsWith('.js') || entry.name === 'contract.js') continue;
        const src = fs.readFileSync(full, 'utf8');
        for (const m of src.matchAll(/statusCode\(\s*contract\s*,\s*'([^']+)'/g)) found.add(m[1]);
      }
    };
    walk(dir);
    expect([...found].sort()).toEqual([...REQUIRED_STATUS_CODES].sort());
  });

  test('selfOnlyRules 的元素形状也进启动闸（B33 回执②）', () => {
    // 两个读点都在验签之后的事件处理里，启动期原先没人读 —— 缺这一格/形状坏的契约
    // 服务照常起来，带签名的事件请求才炸。现在一并提前到启动闸。
    for (const bad of [[], ['a', 'a'], ['a', ''], ['a', 1]]) {
      const broken = JSON.parse(JSON.stringify(c));
      broken.clientEvents.selfOnlyRules = bad;
      expect(() => assertSupported(broken)).toThrow(/selfOnlyRules/);
    }
    // 正向：真契约通过
    expect(() => assertSupported(c)).not.toThrow();
  });

  test('在线阈值换算只有一份实现（B32）：contract 不再导出第二份，启动闸覆盖它的两个输入', () => {
    // 契约 presence 段明文：三态的唯一作者是 devicestore.devicePresence
    // （在线 = onlineThresholdMultiplier × 拉取间隔 内 poll 过）。
    // 这里钉住「第二份不许回来」：contract 模块不再有 onlineThresholdMs。
    const contractModule = require('../lib/fnthink/contract');
    expect(contractModule.onlineThresholdMs).toBeUndefined();
    // 正向：真契约两格都合法
    expect(c.presence.pollIntervalSeconds.default).toBe(20);
    expect(c.presence.onlineThresholdMultiplier).toBe(3);
    // 缺格 / 类型错 / 非正整数 ⇒ 启动闸按 SHAPE 拒（以前要等第一个读在线状态的请求才炸）
    for (const patch of [
      (x) => {
        delete x.presence.pollIntervalSeconds.default;
      },
      (x) => {
        x.presence.pollIntervalSeconds.default = '20';
      },
      (x) => {
        delete x.presence.onlineThresholdMultiplier;
      },
      (x) => {
        x.presence.onlineThresholdMultiplier = 3.5;
      },
      (x) => {
        x.presence.onlineThresholdMultiplier = 0;
      },
    ]) {
      const broken = JSON.parse(JSON.stringify(c));
      patch(broken);
      let err = null;
      try {
        assertSupported(broken);
      } catch (e) {
        err = e;
      }
      expect(err && err.code).toBe(CONTRACT_SHAPE);
      expect(isContractAvailabilityError(err)).toBe(true);
    }
  });

  test('SSE 心跳间隔必须存在且是正整数，routes 不再兜底（B46）', () => {
    // 以前这一格「缺席也放行」，routes.js 再用 Math.max(5, Number(…) || 20) 补硬下界与默认值：
    // 契约给 1 时服务端 5s 才 ping，而端侧 isStreamStale 用 heartbeatSeconds × 2500ms 判死
    // ⇒ 每条流都被误判 degraded；缺格时两端一个用 20、一个（Dart streamSpec 不补默认值）直接拒。
    for (const patch of [
      (x) => {
        delete x.presence.stream.heartbeatSeconds;
      },
      (x) => {
        x.presence.stream.heartbeatSeconds = 0;
      },
      (x) => {
        x.presence.stream.heartbeatSeconds = '20';
      },
      (x) => {
        x.presence.stream.heartbeatSeconds = 1.5;
      },
    ]) {
      const broken = JSON.parse(JSON.stringify(c));
      patch(broken);
      let err = null;
      try {
        assertSupported(broken);
      } catch (e) {
        err = e;
      }
      expect(err && err.code).toBe(CONTRACT_SHAPE);
      expect(isContractAvailabilityError(err)).toBe(true);
    }
    // 下界与 Dart 同口径：正整数（1 合法，不偷偷抬到 2）
    const one = JSON.parse(JSON.stringify(c));
    one.presence.stream.heartbeatSeconds = 1;
    expect(() => assertSupported(one)).not.toThrow();
    // 正向：真契约通过
    expect(c.presence.stream.heartbeatSeconds).toBe(20);
    expect(() => assertSupported(c)).not.toThrow();
    // routes.js 直接取契约值，不许再出现 Math.max 硬下界 / || 20 兜底
    const src = fs.readFileSync(path.join(__dirname, '../lib/fnthink/routes.js'), 'utf8');
    const line = src.split('\n').find((l) => l.includes('const heartbeatSeconds ='));
    expect(line).toBe('  const heartbeatSeconds = STREAM.heartbeatSeconds;');
  });

  test('L2 回传参数的上下界进启动闸：非整数 / 缺格 / 自相矛盾都在启动期拒（B38 补充）', () => {
    // 以前这一段只有 Dart 侧 `validate()` 校验：上下界不是整数时服务照常起来，
    // 请求期把「契约坏」判成「用户填错」——`events` 在写表之前回 400 `rejected_capability`
    // （R87 在写表闸新加的 `contract-shape:` 信号因此在生产里到不了）。
    const reports = c.capabilities.l2.reports;
    const countBase = Object.keys(reports).find((k) => reports[k].argumentKind === 'count');
    const keywordBase = Object.keys(reports).find((k) => reports[k].argumentKind === 'keyword');
    expect(countBase).toBeTruthy();
    expect(keywordBase).toBeTruthy();

    for (const [base, key, value] of [
      [countBase, 'minItems', 2.5],
      [countBase, 'minItems', '2'],
      [countBase, 'minItems', true],
      [countBase, 'minItems', null],
      [countBase, 'minItems', 0],
      [countBase, 'minItems', -1],
      [countBase, 'maxItems', 2.5],
      [countBase, 'maxItems', 0],
      [keywordBase, 'minChars', 2.5],
      [keywordBase, 'minChars', 0],
      [keywordBase, 'maxChars', '32'],
      [keywordBase, 'maxChars', 0],
    ]) {
      const broken = JSON.parse(JSON.stringify(c));
      broken.capabilities.l2.reports[base][key] = value;
      let err = null;
      try {
        assertSupported(broken);
      } catch (e) {
        err = e;
      }
      expect({ base, key, value, code: err && err.code }).toEqual({
        base,
        key,
        value,
        code: CONTRACT_SHAPE,
      });
      expect(isContractAvailabilityError(err)).toBe(true);
      expect(err.message).toContain(`capabilities.l2.reports.${base}.${key}`);
    }

    // 缺格同样拒：请求期那一格是 fail-closed（没声明上下界一律不认），启动闸不能比它宽
    for (const [base, key] of [
      [countBase, 'minItems'],
      [countBase, 'maxItems'],
      [keywordBase, 'minChars'],
      [keywordBase, 'maxChars'],
    ]) {
      const broken = JSON.parse(JSON.stringify(c));
      delete broken.capabilities.l2.reports[base][key];
      let err = null;
      try {
        assertSupported(broken);
      } catch (e) {
        err = e;
      }
      expect(err && err.code).toBe(CONTRACT_SHAPE);
      expect(isContractAvailabilityError(err)).toBe(true);
      expect(err.message).toContain(`capabilities.l2.reports.${base}.${key}`);
    }

    // 自相矛盾（max < min）与拼错的 argumentKind 都要拒 —— 后者会让这一格整条绕过
    const contradictory = JSON.parse(JSON.stringify(c));
    contradictory.capabilities.l2.reports[countBase].minItems = 20;
    contradictory.capabilities.l2.reports[countBase].maxItems = 1;
    expect(() => assertSupported(contradictory)).toThrow(/maxItems/);
    const typo = JSON.parse(JSON.stringify(c));
    typo.capabilities.l2.reports[countBase].argumentKind = 'countt';
    expect(() => assertSupported(typo)).toThrow(/argumentKind/);

    // reports 整张表缺格 / 不是对象也要拒
    const noReports = JSON.parse(JSON.stringify(c));
    delete noReports.capabilities.l2.reports;
    expect(() => assertSupported(noReports)).toThrow(/capabilities\.l2\.reports/);
    const arrayReports = JSON.parse(JSON.stringify(c));
    arrayReports.capabilities.l2.reports = [];
    expect(() => assertSupported(arrayReports)).toThrow(/capabilities\.l2\.reports/);

    // none / channelTarget 不带上下界，不受这一格影响；真契约通过
    expect(reports['location:get'].argumentKind).toBe('none');
    expect(reports['channel:toggle'].argumentKind).toBe('channelTarget');
    expect(() => assertSupported(c)).not.toThrow();
  });
});

// B31 / B52 / B54：三条「留实现、改口径」的契约文句守卫。
//
// 这三条都是**零行为变化**：实现留着，注释与契约文本改成与实现一致。行为没法测，但口径会漂
// —— 下一位读代码的人看到「服务端不解析」会以为能力闸也不走，看到「两端各持一份枚举映射」
// 会以为服务端那份真的在生产里跑。所以把三句口径钉在契约测试里：谁把口径改回去，这里就红。
describe('B31 / B52 / B54：死镜像与口径的契约文句守卫（零行为变化）', () => {
  const c = loadContract();

  test('B31：服务端那份 l2actions / l3settings 是纯镜像、零生产调用方（不许改回「两端各持一份」）', () => {
    const why = c.capabilities.l2.actionsWhy;
    expect(why).toContain('零生产调用方');
    expect(why).toContain('decideCapability');
    expect(why).toContain('B31');
  });

  test('B52：opaque 端点仍走 ⑤ 能力闸 ——「服务端不解析」指的只是载荷（不许改回「不走进那两道」）', () => {
    const why = c.endpoint._kindWhy;
    expect(why).toContain('不是能力闸');
    expect(why).toContain('decideCapability');
    expect(why).toContain('B52');
  });

  test('B54：waitingOnline 那一整套词双端零生产调用方，hasBackupChannel 生产恒假', () => {
    const why = c.waitingOnline._deadMirrorWhy;
    expect(why).toContain('零生产调用方');
    expect(why).toContain('hasBackupChannel');
    expect(why).toContain('B54');
    // 口径改了，那一整套词本身一个都不许跟着消失。
    expect(c.waitingOnline.withBackupChannel).toBe('backup_replay');
    expect(c.waitingOnline.withoutBackupChannel).toBe('queue_resend');
    expect(c.waitingOnline.backupReplayIdempotencyKey).toBe('message_id');
  });
});

// B39：item 那道闸的口径 —— 只认已签 `body` 段里的**片段**。
//
// 与 B31/B52/B54 同一个形状（"实现是对的，契约字面比实现松"）：文本只说「item 必须来自
// 签过名的载荷」，读者会以为落在 `target` / `ts` 段也算，而实现是拒的。这一句没有行为可测，
// 只能钉文本 —— 谁把口径改回宽的那一版，这里就红。
describe('B39：item 只认已签 `body` 段里的片段（契约文句守卫）', () => {
  const c = loadContract();

  test('itemRequiredFromLevelWhy 说清三件事：body 段、片段、不整串搜索', () => {
    const why = c.capabilities.itemRequiredFromLevelWhy;
    expect(why).toContain('B39');
    expect(why).toContain('已签');
    expect(why).toContain('`body` 段');
    expect(why).toContain('片段');
    expect(why).toContain('unsigned-item');
    // 段名只许有一个去处：这一句点名的实现函数，改名要两边一起改
    expect(why).toContain('signedBodyText');
  });

  test('l2.itemFormatWhy 指向同一处，不留第二份口径', () => {
    expect(c.capabilities.l2.itemFormatWhy).toContain('B39');
    expect(c.capabilities.l2.itemFormatWhy).toContain('itemRequiredFromLevelWhy');
  });
});
