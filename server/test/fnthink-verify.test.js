'use strict';

// 幻念推送验签（T29-B）· 服务端侧。
//
// 这里的判据分两类，都是"改坏了不会报错、只会静默出错"的那类：
//  ① 公钥必须来自设备表（请求自带的公钥一概不信）；
//  ② 身份没被证明之前的四种失败必须**一模一样**（未知设备 / 冻结 / 公钥形状 / 验签失败），
//     证明之后的两种反而必须能分辨（过期、重复）—— 方向反了就变成枚举器或瞎重试。

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-verify', 10);
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-fnthink-verify-'));

const { loadContract, assertSupported, canonicalOrder } = require('../lib/fnthink/contract');
const store = require('../lib/fnthink/devicestore');
const verify = require('../lib/fnthink/verify');

const contract = assertSupported(loadContract());
const NOW = 1_800_000_000_000; // 毫秒；字段里的 ts 是秒
const SENDER = '8K3FJ6QPTM9WZ4VHNS';
const OTHER = '7YD4RKQPBM8XZ3VHNT';
const PUBKEY = Buffer.alloc(32, 7).toString('base64');
const PUBKEY2 = Buffer.alloc(32, 8).toString('base64');

function keypair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const der = publicKey.export({ type: 'spki', format: 'der' });
  return {
    rawBase64: der.subarray(der.length - 32).toString('base64'),
    privateKey,
    derLength: der.length,
  };
}

function fields(over) {
  return Object.assign(
    {
      version: '1',
      type: 'notice',
      target: SENDER,
      ts: String(Math.floor(NOW / 1000)),
      nonce: 'n-1',
      body: '机箱温度 63℃',
    },
    over || {},
  );
}

// 契约的字段名是 v/type/target/ts/nonce/body；这里用 canonicalOrder 驱动，
// 免得测试自己变成第二份"顺序与字段名"的拷贝。
// `useContract` 只给"钉坏契约"的用例用：那时必须按**那份契约**签，否则先撞验签失败、
// 根本走不到被测的那一段（看着红，红的却不是它）。
function signable(kp, f, nowMs, useContract) {
  const c = useContract || contract;
  const map = {};
  for (const key of canonicalOrder(c)) map[key] = f[key]; // 字段名就用契约那一套，不在测试里改名
  const canonical = verify.canonicalBytes(c, map);
  const signature = crypto.sign(null, canonical, kp.privateKey).toString('base64');
  return { fields: map, signature, canonical, now: nowMs === undefined ? NOW : nowMs };
}

/// 收单要过的两道：① 签名者是谁（设备表 + 状态 + 验签）② **被投那台允许它吗**（grantsBy）。
/// 这份夹具把两道都摆好：本文件的 target 就是 SENDER 自己，所以那一行既是发送方也是收件方，
/// 关系写在它自己的 grantsBy 里（契约 pairing.relationshipStoredOn=target-device-record）。
function stateFor(kp, over) {
  const defaultGrant = {
    maxLevel: contract.capabilities.grantDefaults.maxLevel,
    items: [],
    revision: 1,
    grantedAt: NOW,
  };
  return Object.assign(
    {
      devices: {
        [SENDER]: {
          publicKey: kp.rawBase64,
          status: 'active',
          grantsBy: { [SENDER]: defaultGrant },
        },
      },
      nonces: {},
    },
    over || {},
  );
}

/// 「身份没被证明」的几条走法。同一条表既用来断"对外一模一样"，也用来断
/// "对内每一类都留了自己的原因" —— 两处判据共用一份输入，才不会一边改了另一边还绿。
function preAuthRejections(kp) {
  const good = signable(kp, fields());
  const forged = keypair();
  const broken = (() => {
    const p = signable(kp, fields());
    const copy = Object.assign({}, p.fields);
    delete copy[canonicalOrder(contract)[0]];
    return { senderAddress: SENDER, signature: p.signature, fields: copy, now: NOW };
  })();
  const byForged = (() => {
    const p = signable(forged, fields());
    return { senderAddress: SENDER, signature: p.signature, fields: p.fields, now: NOW };
  })();
  return [
    [
      '未知设备',
      stateFor(kp, { devices: {} }),
      { senderAddress: OTHER, signature: good.signature, fields: good.fields, now: NOW },
    ],
    [
      '已冻结',
      stateFor(kp, { devices: { [SENDER]: { publicKey: kp.rawBase64, status: 'frozen' } } }),
      { senderAddress: SENDER, signature: good.signature, fields: good.fields, now: NOW },
    ],
    [
      '公钥形状不对',
      stateFor(kp, { devices: { [SENDER]: { publicKey: 'aGk=', status: 'active' } } }),
      { senderAddress: SENDER, signature: good.signature, fields: good.fields, now: NOW },
    ],
    ['签名是别人签的', stateFor(kp), byForged],
    ['字段缺一整项', stateFor(kp), broken],
  ];
}

describe('fnthink 验签与裁决（T29-B）', () => {
  const kp = keypair();

  test('公钥是 32 字节裸串，SPKI 头由契约给', () => {
    expect(kp.derLength).toBe(44);
    expect(Buffer.from(kp.rawBase64, 'base64')).toHaveLength(32);
    const key = verify.publicKeyFromRaw(contract, kp.rawBase64);
    expect(key.export({ type: 'spki', format: 'der' }).length).toBe(44);
    expect(() => verify.publicKeyFromRaw(contract, 'aGk=')).toThrow(/应为 32/);
  });

  test('规范化字节按契约顺序、用契约分隔符；缺字段抛并点名', () => {
    const map = {};
    for (const key of canonicalOrder(contract)) map[key] = key === 'ts' ? '1760000000' : 'x';
    const bytes = verify.canonicalBytes(contract, map);
    const parts = bytes.toString('utf8').split(String.fromCharCode(0));
    expect(parts).toHaveLength(canonicalOrder(contract).length);
    expect(() => verify.canonicalBytes(contract, { ...map, nonce: undefined })).toThrow(/nonce/);
    expect(() =>
      verify.canonicalBytes(contract, { ...map, body: 'a' + String.fromCharCode(0) + 'b' }),
    ).toThrow(/分隔符/);
  });

  test('正常一条 ⇒ 202 queued', () => {
    const pack = signable(kp, fields());
    const out = verify.acceptIncoming(contract, stateFor(kp), {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      now: pack.now,
    });
    expect(out).toEqual({ ok: true, status: 202, receipt: 'queued' });
  });

  test('⚠ 五种"身份没被证明"的失败返回完全一样的东西', () => {
    const shapes = preAuthRejections(kp).map(([label, state, input]) => {
      const got = verify.acceptIncoming(contract, state, input);
      expect([label, got]).toEqual([
        label,
        { ok: false, status: 403, receipt: 'rejected_unsigned' },
      ]);
      // 响应里不许夹带任何"为什么被拒"或"拒了几次"的东西
      expect(Object.keys(got).sort()).toEqual(['ok', 'receipt', 'status']);
      return JSON.stringify(got);
    });
    expect(new Set(shapes).size).toBe(1);
    expect(shapes).toHaveLength(5);
  });

  test('对外同形，对内必须可分辨：每类拒绝各留一个原因并计一次数', () => {
    const seen = {};
    for (const [label, state, input] of preAuthRejections(kp)) {
      verify.acceptIncoming(contract, state, input);
      verify.acceptIncoming(contract, state, Object.assign({}, input, { now: input.now + 1000 }));
      const entries = Object.values(state.rejects);
      // 每一条都记在**指名的那个地址码**下（合法形状的），且计了两次
      expect(entries).toHaveLength(1);
      expect(entries[0].count).toBe(2);
      seen[label] = entries[0].lastReason;
    }
    // 这四类必须各有自己的原因；把它塌成一个"reject"是退步（现场就看不出是被人枚举还是在重放旧包）
    // 状态那一类的原因带上了状态名（`status:frozen`）：判定是白名单式的，
    // 新状态自动有一条自己的留痕原因，不必再改这段代码。
    expect(new Set(Object.values(seen))).toEqual(
      new Set(['fields', 'unknown_device', 'signature', 'status:frozen']),
    );
    expect(seen.未知设备).not.toBe(seen.已冻结);
    expect(seen.未知设备).not.toBe(seen.签名是别人签的);
    // 公钥形状不对与签名不对**故意**同一个原因：两者都只说明"这把钥匙签不出这一条"，
    // 分成两类等于把"表里存了把坏钥匙"这种服务端自伤信息递给探测者。
    expect(seen.公钥形状不对).toBe(seen.签名是别人签的);
  });

  test('留痕只写内存：来路不明的包不许变成"一个请求 ⇒ 一次磁盘写"', () => {
    const state = stateFor(kp);
    const pack = signable(kp, fields());
    for (let i = 0; i < 30; i += 1) {
      verify.acceptIncoming(contract, state, {
        senderAddress: 'NOT-A-CODE-' + i,
        signature: pack.signature,
        fields: pack.fields,
        now: NOW + i,
      });
    }
    // 30 次乱造的形状不对的输入 ⇒ 只挤进一个桶，不是一本 30 行的名册
    expect(Object.keys(state.rejects)).toEqual([store.REJECT_INVALID_KEY]);
    expect(state.rejects[store.REJECT_INVALID_KEY].count).toBe(30);
    expect(fs.readdirSync(process.env.DATA_DIR).some((f) => /reject/i.test(f))).toBe(false);
  });

  test('留痕键数封顶（不封顶=拿随机地址码免费涨内存）', () => {
    const map = {};
    const cap = store.REJECT_KEY_CAP;
    for (let i = 0; i < cap + 5; i += 1)
      store.rememberReject(map, 'k' + i, NOW + i * 1000, 'signature');
    expect(Object.keys(map)).toHaveLength(cap);
    // 丢的是最久没动静的，留下的是最近那批
    expect(map['k' + (cap - 1)]).toBeDefined();
    expect(map.k0).toBeUndefined();
    expect(map['k' + (cap + 4)]).toBeDefined();
  });

  test('过期与重放也各计一次（这两类已经证明身份，原因照实记）', () => {
    const state = stateFor(kp);
    const pack = signable(kp, fields());
    const base = { senderAddress: SENDER, signature: pack.signature, fields: pack.fields };
    expect(
      verify.acceptIncoming(contract, state, Object.assign({ now: NOW + 900_000 }, base)).status,
    ).toBe(410);
    expect(state.rejects[SENDER].lastReason).toBe('expired');
    verify.acceptIncoming(contract, state, Object.assign({ now: NOW }, base));
    verify.acceptIncoming(contract, state, Object.assign({ now: NOW + 1000 }, base));
    expect(state.rejects[SENDER].lastReason).toBe('duplicate');
    // 1 次过期 + 1 次重放；中间那条成功的不计数（成功不是"拒收"）
    expect(state.rejects[SENDER].count).toBe(2);
  });

  test('请求自带公钥一概不信：只认设备表里那把', () => {
    const attacker = keypair();
    const pack = signable(attacker, fields());
    const out = verify.acceptIncoming(contract, stateFor(kp), {
      senderAddress: SENDER,
      signature: pack.signature,
      publicKey: attacker.rawBase64, // 就算调用方递过来，也不进判决
      fields: pack.fields,
      now: NOW,
    });
    expect(out.ok).toBe(false);
    expect(out.receipt).toBe('rejected_unsigned');
  });

  test('验签通过之后才允许分辨：时间超容差 ⇒ 410', () => {
    const skew = contract.signature.maxSkewSeconds;
    const onEdge = signable(kp, fields(), NOW);
    expect(
      verify.acceptIncoming(contract, stateFor(kp), {
        senderAddress: SENDER,
        signature: onEdge.signature,
        fields: onEdge.fields,
        now: onEdge.now + (skew - 1) * 1000,
      }).ok,
    ).toBe(true);
    const late = signable(kp, fields(), NOW);
    const out = verify.acceptIncoming(contract, stateFor(kp), {
      senderAddress: SENDER,
      signature: late.signature,
      fields: late.fields,
      now: late.now + (skew + 1) * 1000,
    });
    expect(out).toEqual({ ok: false, status: 410, receipt: 'expired' });
  });

  test('重放同一条 ⇒ 409，且去重表落盘后重启还记得', () => {
    const pack = signable(kp, fields());
    const state = stateFor(kp);
    const first = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      now: NOW,
    });
    expect(first.ok).toBe(true);
    const second = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      now: NOW + 1000,
    });
    expect(second).toEqual({ ok: false, status: 409, receipt: 'duplicate' });

    // 换一个新 state（模拟重启），但 nonce 文件已经在 ⇒ 仍然拦得住
    const reloaded = { devices: state.devices, nonces: store.loadNonces() };
    expect(
      verify.acceptIncoming(contract, reloaded, {
        senderAddress: SENDER,
        signature: pack.signature,
        fields: pack.fields,
        now: NOW + 2000,
      }),
    ).toEqual({ ok: false, status: 409, receipt: 'duplicate' });
    expect(fs.existsSync(store.NONCE_FILE)).toBe(true);
  });

  test('去重窗口到期后可以再用同一个 nonce（不是永久拉黑）', () => {
    const pack = signable(kp, fields());
    const state = stateFor(kp);
    const base = { senderAddress: SENDER, signature: pack.signature, fields: pack.fields };
    verify.acceptIncoming(contract, state, Object.assign({ now: NOW }, base));
    const after = verify.acceptIncoming(
      contract,
      state,
      Object.assign({ now: NOW + (contract.signature.nonceDedupeSeconds + 1) * 1000 }, base),
    );
    // 注意：这一步先被时间容差挡掉（ts 太旧），所以只看"不再是 duplicate"
    expect(after.receipt).not.toBe('duplicate');
  });

  test('nonce 表会剪掉到期项（不靠重启瘦身）', () => {
    const map = {};
    store.rememberNonce(map, 'a|n1', NOW, 60);
    store.rememberNonce(map, 'a|n2', NOW, 60);
    expect(Object.keys(map)).toHaveLength(2);
    store.rememberNonce(map, 'a|n3', NOW + 61_000, 60);
    expect(Object.keys(map).sort()).toEqual(['a|n3']);
    expect(() => store.rememberNonce(map, 'a|n4', NOW, 0)).toThrow(/正数/);
  });

  // ── T30-A：验签通过之后，还要按"这台设备被允许到哪一档"判一次（#131 第三片：那份授权
  //    住在**被投那台**的 grantsBy 里，不再在发送方自己那一行上）──
  function deviceState(grant) {
    const devices = {
      [SENDER]: { publicKey: kp.rawBase64, status: 'active', grantsBy: {} },
    };
    // 有 grant ⇒ 关系存在且按它判；grant=null ⇒ 关系存在但**项是空的**（测缺省档那条），
    // 与"根本没配过对"是两种世界（后者见下面那组 not-paired 用例）。
    devices[SENDER].grantsBy[SENDER] = grant || {};
    return stateFor(kp, { devices });
  }

  test('记录里没写授权 ⇒ 按契约缺省档（L1）：通知收，动作拒', () => {
    const notice = signable(kp, fields());
    expect(
      verify.acceptIncoming(contract, deviceState(null), {
        senderAddress: SENDER,
        signature: notice.signature,
        fields: notice.fields,
        now: notice.now,
      }).ok,
    ).toBe(true);

    const action = signable(kp, fields({ type: 'action', body: '执行 app:a/b' }));
    const state = deviceState(null);
    const out = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: action.signature,
      fields: action.fields,
      item: 'app:a/b',
      now: action.now,
    });
    expect(out).toEqual({ ok: false, status: 403, receipt: 'rejected_capability' });
    // 拒了一定要留痕（契约 signature.onFailure.count = true），且记的是**差在哪一档**
    expect(state.rejects[SENDER].lastReason).toBe('capability:level:L2');
  });

  test('勾过的那条才放行；没勾的点名是哪条', () => {
    const state = deviceState({ maxLevel: 'L2', items: ['app:a/b'] });
    const pack = signable(kp, fields({ type: 'action', body: '执行 app:a/b' }));
    const base = {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      now: pack.now,
    };
    expect(
      verify.acceptIncoming(contract, state, Object.assign({ item: 'app:a/b' }, base)).ok,
    ).toBe(true);
    const other = signable(kp, fields({ type: 'action', body: '执行 app:a/c' }));
    expect(
      verify.acceptIncoming(contract, state, {
        senderAddress: SENDER,
        signature: other.signature,
        fields: other.fields,
        item: 'app:a/c',
        now: other.now,
      }),
    ).toEqual({ ok: false, status: 403, receipt: 'rejected_capability' });
    expect(state.rejects[SENDER].lastReason).toBe('capability:item:app:a/c');
  });

  test('⚠ item 必须出现在**已签字节**里：不然是借一条已签通知去触发一个没签过的动作', () => {
    const state = deviceState({ maxLevel: 'L2', items: ['app:a/b', 'app:a/evil'] });
    const pack = signable(kp, fields({ type: 'action', body: '执行 app:a/b' }));
    // 载荷签的是 app:a/b，调用方却递进一个清单里也存在的 app:a/evil
    const out = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      item: 'app:a/evil',
      now: pack.now,
    });
    expect(out).toEqual({ ok: false, status: 403, receipt: 'rejected_capability' });
    expect(state.rejects[SENDER].lastReason).toBe('unsigned-item');
    // 同一条包，item 与签过的一致就能过（证明拦的不是"action 一律拒"）
    const again = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      item: 'app:a/b',
      now: pack.now,
    });
    expect([again, state.rejects[SENDER].count]).toEqual([
      { ok: true, status: 202, receipt: 'queued' },
      1, // 只留过那一次痕：放行不算拒收
    ]);
  });

  test('能力裁决排在时间/重放之前：一条越权的老包报"越权"，不是报"过期"', () => {
    const skew = contract.signature.maxSkewSeconds;
    const state = deviceState(null);
    const pack = signable(kp, fields({ type: 'setting', body: '改设置 setting:x' }));
    const out = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      item: 'setting:x',
      now: pack.now + (skew + 10) * 1000,
    });
    expect(out.receipt).toBe('rejected_capability');
  });

  test('B39：item 只有落在 `body` 段里才算「签过」—— 其余五段一律拒', () => {
    // type='notice' 是 L1 ⇒ 能力裁决根本不看 item，所以这里"拒"只可能来自 unsigned-item 那道闸。
    // 改造前 item 会命中待签字节里的**任意一段**（子串匹配搜的是整串），因而放行。
    const state = deviceState({ maxLevel: 'L2', items: [] });
    const base = fields({ type: 'notice', body: '机箱温度 63℃' });
    const segments = canonicalOrder(contract).filter((key) => key !== 'body');
    // 循环是按"其余各段"写的：契约的六键若增删改名，这条先红，别让循环静默少跑几段。
    expect(segments).toEqual(['version', 'type', 'target', 'ts', 'nonce']);
    for (const key of segments) {
      const seg = String(base[key]);
      // 前提：正文里不出现这一段的值 —— 否则"拒"可能只是巧合（其实是没命中 body）
      expect(base.body.indexOf(seg)).toBe(-1);
      const pack = signable(kp, base);
      const out = verify.acceptIncoming(contract, state, {
        senderAddress: SENDER,
        signature: pack.signature,
        fields: pack.fields,
        item: seg,
        now: pack.now,
      });
      expect([key, out]).toEqual([key, { ok: false, status: 403, receipt: 'rejected_capability' }]);
      expect(state.rejects[SENDER].lastReason).toBe('unsigned-item');
    }

    // 对照：同一段字节，item 是 body 里的一个**片段** ⇒ 放行。
    // 断言"片段"这一格是故意的：item 不是待签的独立字段，它本来就是正文里的一段动作名，
    // 所以这里不许被改成 title 那种整段比对。
    const pack = signable(kp, base);
    const ok = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      item: '机箱温度',
      now: pack.now,
    });
    expect(ok).toEqual({ ok: true, status: 202, receipt: 'queued' });
  });

  test('B39：判据是「item 在不在这段正文里」，不是「item 不许等于 type」', () => {
    // 正文里真的点了那个词 ⇒ 算签过。这一格是片段语义的自然结果，**故意钉住**：
    // 下一位若把它读成"item 等于 type 就该拒"，会顺手加一条与片段语义冲突的判据。
    const state = deviceState({ maxLevel: 'L2', items: [] });
    const pack = signable(kp, fields({ type: 'notice', body: '执行 notice 动作' }));
    const out = verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      item: 'notice',
      now: pack.now,
    });
    expect(out).toEqual({ ok: true, status: 202, receipt: 'queued' });
  });

  test('B39：契约的 canonicalOrder 没有正文段 ⇒ 当场红，不静默拿字面量 `undefined` 去比', () => {
    // 失效模式：`String((input.fields || {}).body)` 对缺段会得到 'undefined'，于是
    // item='undefined' 反而放行 —— 改了契约、什么都没变红。这条钉的是"段名必须来自契约"。
    const broken = JSON.parse(JSON.stringify(contract));
    broken.signature.canonicalOrder = broken.signature.canonicalOrder.filter((k) => k !== 'body');
    const pack = signable(kp, fields(), NOW, broken); // 按**坏契约**签：否则先撞验签、走不到这道闸
    expect(() =>
      verify.acceptIncoming(broken, stateFor(kp), {
        senderAddress: SENDER,
        signature: pack.signature,
        fields: pack.fields,
        item: 'undefined',
        now: pack.now,
      }),
    ).toThrow(/canonicalOrder/);
    // 直接问函数也一样：坏契约上没有"正文段"这个答案，不许返回一个字符串糊过去
    expect(() => verify.signedBodyText(broken, pack.fields)).toThrow(/canonicalOrder/);
    // 好契约上它必须真的返回那一段正文（不是另造一份、也不是别的段）
    const good = {};
    for (const key of canonicalOrder(contract)) good[key] = fields()[key];
    expect(verify.signedBodyText(contract, good)).toBe('机箱温度 63℃');
  });

  test('L3 设置：收单段放行（确认留给设备），请求自称"已确认"不改变结果', () => {
    const state = deviceState({ maxLevel: 'L3', items: ['setting:x'] });
    const results = [false, true].map((claim) => {
      const pack = signable(
        kp,
        fields({ type: 'setting', body: '改 setting:x', nonce: claim ? 's-2' : 's-1' }),
      );
      return verify.acceptIncoming(contract, state, {
        senderAddress: SENDER,
        signature: pack.signature,
        fields: pack.fields,
        item: 'setting:x',
        now: pack.now,
        confirmedThisTime: claim, // 未来路由若把它从请求里取出来，这里也必须毫无反应
      });
    });
    expect(results).toEqual([
      { ok: true, status: 202, receipt: 'queued' },
      { ok: true, status: 202, receipt: 'queued' },
    ]);
  });

  test('⚠ 状态判定是白名单式的：表里任何一个非 active 状态都拒，且与"未知设备"同形', () => {
    const statuses = Object.keys(contract.revocation.deviceStatuses).filter((s) => s !== 'active');
    expect(statuses.length).toBeGreaterThan(0);
    // 将来有人往 deviceStatuses 里加一档而忘了投递判定 —— 这条用例会自动把它算进来，
    // 因为这里读的是契约，不是代码里的一份枚举表。
    const good = signable(kp, fields());
    expect(contract.revocation.deliveryAllowedStatuses).toEqual(['active']);
    for (const status of statuses.concat(['一个契约里根本没有的状态名'])) {
      const state = stateFor(kp, {
        devices: { [SENDER]: { publicKey: kp.rawBase64, status } },
      });
      const out = verify.acceptIncoming(contract, state, {
        senderAddress: SENDER,
        signature: good.signature,
        fields: good.fields,
        now: good.now,
      });
      expect([status, out]).toEqual([
        status,
        { ok: false, status: 403, receipt: 'rejected_unsigned' },
      ]);
    }
  });

  test('吊销/冻结/重建身份各有自己的入口，且都不删记录', () => {
    const devices = {};
    store.registerDevice(contract, devices, { addressCode: SENDER, publicKey: PUBKEY }, NOW);
    store.registerDevice(contract, devices, { addressCode: OTHER, publicKey: PUBKEY2 }, NOW);
    expect(Object.keys(devices)).toHaveLength(2);

    expect(store.revokeDevice(contract, devices, SENDER, NOW).status).toBe('revoked');
    expect(devices[SENDER].revokedAt).toBe(NOW);
    expect(store.freezeDevice(contract, devices, OTHER, NOW).status).toBe('frozen');
    // 一键全部失效：只动还没吊销的那台（返回台数，按纽的人要能知道影响了谁）
    expect(store.revokeAllDevices(contract, devices, NOW + 1)).toBe(1);
    expect(devices[SENDER].revokedAt).toBe(NOW); // 旧的 revokedAt 没被覆盖
    // 三件事都不删历史：记录与公钥仍在册
    expect(Object.keys(devices)).toHaveLength(2);
    expect(devices[SENDER].publicKey).toBe(PUBKEY);
  });

  test('身份重建：只有当时 active 的发送方被置为待重配，已吊销的不动', () => {
    const devices = {};
    store.registerDevice(contract, devices, { addressCode: SENDER, publicKey: PUBKEY }, NOW);
    store.registerDevice(contract, devices, { addressCode: OTHER, publicKey: PUBKEY2 }, NOW);
    store.revokeDevice(contract, devices, OTHER, NOW);
    expect(store.invalidatePeersAfterRebuild(contract, devices, NOW + 5)).toBe(1);
    expect(devices[SENDER].status).toBe('awaitingRepair');
    expect(devices[OTHER].status).toBe('revoked');
    expect(devices[OTHER].revokedAt).toBe(NOW);
  });

  test('状态名打错字 ⇒ 抛并点名可取的状态（写进去以后没人认得才是真麻烦）', () => {
    const devices = {};
    store.registerDevice(contract, devices, { addressCode: SENDER, publicKey: PUBKEY }, NOW);
    expect(() => store.setDeviceStatus(contract, devices, SENDER, 'actve', NOW)).toThrow(
      /不在契约的 revocation.deviceStatuses/,
    );
    expect(() =>
      store.setDeviceStatus(contract, devices, '8K3FJ6QPTM9WZ4VHR0', 'frozen', NOW),
    ).toThrow(/未登记/);
    expect(devices[SENDER].status).toBe('active'); // 抛之前不落盘
  });

  test('契约自己把这组关系钉住了（dedupe ≥ 2×skew）', () => {
    expect(contract.signature.nonceDedupeSeconds).toBeGreaterThanOrEqual(
      contract.signature.maxSkewSeconds * 2,
    );
    expect(contract.signature.verifyOnlyForWhitelistedKeys).toBe(true);
  });
});

// ── 配对关系这道闸（#131 第三片）──
// 这片之前的世界是"登记即许可"：任何一台自登记成功的设备都能把消息投给任何地址码，
// 而收件端只能靠 poll 拿到什么才看得见什么。下面这几条钉的是"关系才是许可"。
describe('收单要判配对关系（不是判"这台设备存不存在"）', () => {
  const kp = keypair();
  const TARGET_OF_MSG = SENDER; // 本文件的夹具里 target 就是 SENDER 自己

  const send = (state, over) => {
    const pack = signable(kp, fields(over));
    return verify.acceptIncoming(contract, state, {
      senderAddress: SENDER,
      signature: pack.signature,
      fields: pack.fields,
      now: pack.now,
    });
  };

  test('没配对 ⇒ 拒（回执 rejected_capability，原因只进留痕）', () => {
    const state = stateFor(kp, {
      devices: { [SENDER]: { publicKey: kp.rawBase64, status: 'active', grantsBy: {} } },
    });
    const out = send(state);
    expect(out).toEqual({ ok: false, status: 403, receipt: 'rejected_capability' });
    expect(state.rejects[SENDER].lastReason).toBe('not-paired');
  });

  test('目标设备不存在 ⇒ 与"没配对"逐字节同形（收单不许是地址码枚举器）', () => {
    // 夹具里发送方必须在册（否则先撞"未知设备"那条同形），差别只放在**目标**那一侧：
    // ① 目标那台压根不在表里；② 目标在册但没给这段关系。
    const stateA = stateFor(kp, {
      devices: { [SENDER]: { publicKey: kp.rawBase64, status: 'active', grantsBy: {} } },
    });
    const stateB = stateFor(kp, {
      devices: { [SENDER]: { publicKey: kp.rawBase64, status: 'active', grantsBy: {} } },
    });
    const a = send(stateA, { target: '3D4GHJKMNPQRSTVWX9' }); // 表里没有这台
    const b = send(stateB); // 有这台（就是 SENDER 自己），但 grantsBy 是空的
    expect(JSON.stringify(a)).toBe(JSON.stringify(b));
    expect(a).toEqual({ ok: false, status: 403, receipt: 'rejected_capability' });
    // 内部留痕两者都是 not-paired：这里**故意不留**"那台存不存在"的差别，
    // 因为登记一把密钥只要几微秒，能分辨就是送出一台地址码枚举器。
    expect(stateA.rejects[SENDER].lastReason).toBe('not-paired');
    expect(stateB.rejects[SENDER].lastReason).toBe('not-paired');
  });

  test('A 只给到 L1 时，B 的动作档进不来 —— 档位读的是这一段关系', () => {
    const state = stateFor(kp, {
      devices: {
        [SENDER]: {
          publicKey: kp.rawBase64,
          status: 'active',
          grantsBy: { [SENDER]: { maxLevel: 'L1', items: ['app:a/b'], revision: 1 } },
        },
      },
    });
    // items 里有那条，但档位只到 L1 ⇒ 卡的是 level 不是 item（顺序即判据，见 capabilities.js）。
    const out = send(state, { type: 'action', body: '执行 app:a/b' });
    expect(out.receipt).toBe('rejected_capability');
    expect(state.rejects[SENDER].lastReason).toBe('capability:level:L2');
    expect(out.ok).toBe(false);
  });

  test('确认过一次就能投；把关系划掉之后签名再对也进不来', () => {
    const devices = { [SENDER]: { publicKey: kp.rawBase64, status: 'active', grantsBy: {} } };
    expect(send(stateFor(kp, { devices })).ok).toBe(false);
    const store = require('../lib/fnthink/devicestore');
    store.approvePeer(contract, devices, TARGET_OF_MSG, SENDER, 'L1', [], NOW);
    const granted = stateFor(kp, { devices });
    expect(send(granted).ok).toBe(true);
    delete devices[SENDER].grantsBy[SENDER];
    expect(send(stateFor(kp, { devices })).ok).toBe(false);
  });

  test('契约把执行点改成设备侧判 ⇒ 抛，不"照旧放行"（声明了没人执行的闸必须红）', () => {
    const broken = JSON.parse(JSON.stringify(contract));
    broken.pairing.enforcedAt = 'device-only';
    const state = stateFor(kp);
    const pack = signable(kp, fields());
    expect(() =>
      verify.acceptIncoming(broken, state, {
        senderAddress: SENDER,
        signature: pack.signature,
        fields: pack.fields,
        now: pack.now,
      }),
    ).toThrow(/enforcedAt/);
  });

  test('关系列的名字来自契约：换个列名就找不到关系，而不是回落到"全都允许"', () => {
    const renamed = JSON.parse(JSON.stringify(contract));
    renamed.pairing.relationshipField = 'grantsTo';
    const devices = { [SENDER]: { publicKey: kp.rawBase64, status: 'active', grantsBy: {} } };
    const store = require('../lib/fnthink/devicestore');
    // 用真契约把关系写进 grantsBy，再用"列名改了"的契约去读：读不到 ⇒ 拒。
    store.approvePeer(contract, devices, TARGET_OF_MSG, SENDER, 'L1', [], NOW);
    const out = verify.acceptIncoming(renamed, stateFor(kp, { devices }), {
      senderAddress: SENDER,
      ...signable(kp, fields()),
    });
    expect(out.ok).toBe(false);
    expect(out.receipt).toBe('rejected_capability');
  });
});
