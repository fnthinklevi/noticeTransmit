// R95：容量类拒绝的三档读数（设备表满 / 配对请求满 / 端点满）。
//
// 为什么单独一个文件：点名用的 `capLogged` / `capSaturated` 是**模块级**状态（按 kind 分桶），
// 而"封顶值是 64"这条只能靠真打满 64 个地址码来钉 —— 与已有那条 cap 用例共用一个模块实例的话，
// 它先点过名，这里就永远数不到 64。同一份夹具另起一个进程实例是最省事的隔离。
//
// 夹具只改三个数（devicesMax / pairRequest.perDeviceLimit / endpoint.perDeviceMax），
// 其余逐字取自真契约 —— 它是一次夹具，不是第二份协议。
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

const TMP = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-fnthink-caplog-'));
const REAL_CONTRACT = path.resolve(__dirname, '..', 'protocol', 'fnthink-v1.json');
const real = JSON.parse(fs.readFileSync(REAL_CONTRACT, 'utf8'));

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = path.join(TMP, 'data');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-caplog', 10);
process.env.ENCRYPTION_KEY = 'a'.repeat(64);
process.env.RATE_LIMIT_GENERAL_MAX = '100000';
process.env.RATE_LIMIT_AUTH_MAX = '100000';
process.env.RATE_LIMIT_FNTHINK_MAX = '100000'; // 本文件测的是**容量上限**，不是 IP 额度
process.env.TRUST_PROXY = '1';

const capped = JSON.parse(JSON.stringify(real));
capped.limits.devicesMax = 5;
capped.pairRequest.perDeviceLimit = 1;
capped.endpoint.perDeviceMax = 1;
const CONTRACT_COPY = path.join(TMP, 'fnthink-v1-caplog.json');
fs.writeFileSync(CONTRACT_COPY, JSON.stringify(capped, null, 2), 'utf8');
process.env.FNTHINK_CONTRACT = CONTRACT_COPY;

const request = require('supertest');
const app = require('../lib/app');
const metrics = require('../lib/metrics');
const devicestore = require('../lib/fnthink/devicestore');
const {
  loadContract,
  assertSupported,
  canonicalOrder,
  statusCode,
} = require('../lib/fnthink/contract');
const verify = require('../lib/fnthink/verify');
const { alphabetFromContract } = require('../lib/fnthink/credentials');
const { quotaWindowHeaderName } = require('../lib/fnthink/ratelimit');

const contract = assertSupported(loadContract());
const ALPHABET = alphabetFromContract(contract);
const CODE_LEN = contract.identity.addressCode.length;
const WINDOW_HEADER = quotaWindowHeaderName(contract).toLowerCase();
const RATE_LIMITED = statusCode(contract, 'rateLimited');

// 地址码一律避开 I L O U（字母表里没有那四个，写了整条链会红在"身份没证明"那一步）。
const ENDER = 'ENDE7RABQKPZ3STVWX'; // 自己建端点的那台
const NEIGHBOR = 'MNPQRSTVWX2KJH4G7D'; // 另一台也建端点
const HOST = '8K3FJ6QPTM9WZ4VHNS'; // 被请求配对的那台（A）
const MINE = '7YD4RKQPBM8XZ3VHNT'; // 发起配对的那台（B）
const OTHER = '8TQVWZ3XKR5B6YD4HM'; // 另一个发起方

function keypair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const der = publicKey.export({ type: 'spki', format: 'der' });
  return { rawBase64: der.subarray(der.length - 32).toString('base64'), privateKey };
}

function sign(kp, fields) {
  const map = {};
  for (const key of canonicalOrder(contract)) map[key] = fields[key];
  const canonical = verify.canonicalBytes(contract, map);
  return { map, signature: crypto.sign(null, canonical, kp.privateKey).toString('base64') };
}

function evBody(kind, kp, sender, target, payloadObj) {
  const spec = contract.clientEvents[kind];
  const signed = sign(kp, {
    version: '1',
    type: spec.messageType,
    target,
    ts: String(Math.floor(Date.now() / 1000)),
    nonce: 'cl-' + crypto.randomBytes(6).toString('hex'),
    body: payloadObj === undefined ? '' : JSON.stringify(payloadObj),
  });
  return { sender, signature: signed.signature, fields: signed.map };
}

function regBody(addressCode, kp, name) {
  const signed = sign(kp, {
    version: '1',
    type: contract.clientEvents.register.messageType,
    target: addressCode,
    ts: String(Math.floor(Date.now() / 1000)),
    nonce: 'cl-rg-' + crypto.randomBytes(6).toString('hex'),
    body: '',
  });
  return {
    sender: addressCode,
    publicKey: kp.rawBase64,
    name: name || '容量用例',
    signature: signed.signature,
    fields: signed.map,
  };
}

const enderKey = keypair();
const neighborKey = keypair();
const hostKey = keypair();
const mineKey = keypair();
const otherKey = keypair();

/** 造第 i 个"没登记过"的合法地址码（前 16 位固定，后 2 位在字母表里走 ⇒ 1024 个互不相同）。 */
function floodCode(i) {
  const tail =
    ALPHABET[i % ALPHABET.length] + ALPHABET[Math.floor(i / ALPHABET.length) % ALPHABET.length];
  return ALPHABET[0].repeat(CODE_LEN - 2) + tail;
}

const counterValue = (name) => {
  const line = metrics.render().match(new RegExp(`^${name} (\\d+)$`, 'm'));
  return line ? Number(line[1]) : null;
};

function captureWarns() {
  const warns = [];
  const spy = jest.spyOn(console, 'warn').mockImplementation((...args) => {
    warns.push(args.join(' '));
  });
  return { warns, restore: () => spy.mockRestore() };
}

beforeAll(async () => {
  // 五台正好把表填满（devicesMax=5）：后面那条"封顶 64"的用例要的就是满表。
  for (const [code, kp] of [
    [ENDER, enderKey],
    [NEIGHBOR, neighborKey],
    [HOST, hostKey],
    [MINE, mineKey],
    [OTHER, otherKey],
  ]) {
    await request(app).post('/api/fnthink/register').send(regBody(code, kp)).expect(200);
  }
  expect(Object.keys(devicestore.loadDevices())).toHaveLength(5);
});

test('这份夹具是真契约的副本，只改了三个数', () => {
  expect(contract.limits.devicesMax).toBe(5);
  expect(contract.pairRequest.perDeviceLimit).toBe(1);
  expect(contract.endpoint.perDeviceMax).toBe(1);
  const restored = JSON.parse(JSON.stringify(capped));
  restored.limits.devicesMax = real.limits.devicesMax;
  restored.pairRequest.perDeviceLimit = real.pairRequest.perDeviceLimit;
  restored.endpoint.perDeviceMax = real.endpoint.perDeviceMax;
  expect(JSON.stringify(restored)).toBe(JSON.stringify(real));
});

test('两枚新计数器在建表时就以 0 出现，且都没有被塞进 ratelimit_denied 的窗口词表', () => {
  const text = metrics.render();
  expect(text).toMatch(/^# HELP notice_fnthink_pair_cap_denied_total /m);
  expect(text).toMatch(/^notice_fnthink_pair_cap_denied_total 0$/m);
  expect(text).toMatch(/^# HELP notice_fnthink_endpoint_cap_denied_total /m);
  expect(text).toMatch(/^notice_fnthink_endpoint_cap_denied_total 0$/m);
  expect(text).not.toMatch(/notice_fnthink_ratelimit_denied_total\{[^}]*window="cap"/);
});

test('端点到上限 ⇒ 429 空正文无头；计数器 +1；点名按地址码去重；换一台 ⇒ 第二条', async () => {
  const { warns, restore } = captureWarns();
  try {
    await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(evBody('endpointCreate', enderKey, ENDER, ENDER, { name: '第一把' }))
      .expect(200);
    const over = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(evBody('endpointCreate', enderKey, ENDER, ENDER, { name: '不该进日志的名字' }));
    expect(over.status).toBe(RATE_LIMITED);
    expect(over.body).toEqual({});
    // 容量档与限流档靠头区分：这一档两枚头都没有（没有可承诺的恢复时间）。
    expect(over.headers['retry-after']).toBeUndefined();
    expect(over.headers[WINDOW_HEADER]).toBeUndefined();
    expect(counterValue('notice_fnthink_endpoint_cap_denied_total')).toBe(1);

    const named = () => warns.filter((w) => w.includes('拒绝新建端点'));
    expect(named()).toHaveLength(1);
    expect(named()[0]).toBe(
      `[fnthink:ratelimit] 拒绝新建端点（这台设备的可用端点已达上限 1）：device:${ENDER}`,
    );

    // 同一台再来一次：不重复点名，但计数器照旧 +1。
    const again = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(evBody('endpointCreate', enderKey, ENDER, ENDER, { name: '第三把' }));
    expect(again.status).toBe(RATE_LIMITED);
    expect(named()).toHaveLength(1);
    expect(counterValue('notice_fnthink_endpoint_cap_denied_total')).toBe(2);

    // 换一台：它的每台上限同样到了 ⇒ 第二条点名。
    await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(evBody('endpointCreate', neighborKey, NEIGHBOR, NEIGHBOR, { name: '邻居那一把' }))
      .expect(200);
    const neighborOver = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(evBody('endpointCreate', neighborKey, NEIGHBOR, NEIGHBOR, { name: '多出来的' }));
    expect(neighborOver.status).toBe(RATE_LIMITED);
    expect(named()).toHaveLength(2);
    expect(named()[1]).toContain(`device:${NEIGHBOR}`);
    expect(counterValue('notice_fnthink_endpoint_cap_denied_total')).toBe(3);

    // 点名只带地址码：名字、口令、公钥一个都不进日志。
    const all = warns.join('\n');
    expect(all).not.toContain('不该进日志的名字');
    expect(all).not.toContain('第三把');
  } finally {
    restore();
  }
  // 到上限只拒新的：已有的那两把一把都没被挤掉。
  const usable = Object.values(devicestore.loadEndpoints()).filter(
    (r) => r.status === contract.endpoint.usableStatus,
  );
  expect(usable).toHaveLength(2);
});

test('配对请求到上限 ⇒ 429；计数器 +1；点名的是发起方（不是被请求的那台）；换发起方 ⇒ 第二条', async () => {
  const { warns, restore } = captureWarns();
  // 口令长度按契约 `identity.pairingCode.length`（20），且每发各带一枚没用过的（singleUse）。
  const CODE_1 = 'ABCDEFGHJKMNPQRSTVWX';
  const CODE_2 = 'BCDEFGHJKMNPQRSTVWX1';
  const CODE_3 = 'CDEFGHJKMNPQRSTVWX12';
  const CODE_4 = 'DEFGHJKMNPQRSTVWX123';
  for (const code of [CODE_1, CODE_2, CODE_3, CODE_4]) {
    expect(code).toHaveLength(contract.identity.pairingCode.length);
  }
  const arm = (code) =>
    request(app)
      .post('/api/fnthink/pair-arm')
      .send(evBody('pairArm', hostKey, HOST, HOST, { pairingCode: code }))
      .expect(200);
  try {
    await arm(CODE_1);
    await request(app)
      .post('/api/fnthink/pair')
      .send(evBody('pair', mineKey, MINE, HOST, { pairingCode: CODE_1, level: 'L1' }))
      .expect(statusCode(contract, 'queued'));

    await arm(CODE_2);
    const over = await request(app)
      .post('/api/fnthink/pair')
      .send(evBody('pair', mineKey, MINE, HOST, { pairingCode: CODE_2, level: 'L1' }));
    expect(over.status).toBe(RATE_LIMITED);
    expect(over.body).toEqual({});
    expect(over.headers['retry-after']).toBeUndefined();
    expect(over.headers[WINDOW_HEADER]).toBeUndefined();
    expect(counterValue('notice_fnthink_pair_cap_denied_total')).toBe(1);

    const named = () => warns.filter((w) => w.includes('拒绝新配对请求'));
    expect(named()).toHaveLength(1);
    expect(named()[0]).toBe(`[fnthink:ratelimit] 拒绝新配对请求（每台上限 1）：device:${MINE}`);
    // 主语不许串：被请求的那台（A）是"表被占满的那一侧"，点名的是想占位置的那台。
    expect(named()[0]).not.toContain(HOST);

    // 同一发起方再来：不重复点名，计数器照旧 +1。
    await arm(CODE_3);
    const again = await request(app)
      .post('/api/fnthink/pair')
      .send(evBody('pair', mineKey, MINE, HOST, { pairingCode: CODE_3, level: 'L1' }));
    expect(again.status).toBe(RATE_LIMITED);
    expect(named()).toHaveLength(1);
    expect(counterValue('notice_fnthink_pair_cap_denied_total')).toBe(2);

    // 换发起方 ⇒ 第二条点名。
    await arm(CODE_4);
    const other = await request(app)
      .post('/api/fnthink/pair')
      .send(evBody('pair', otherKey, OTHER, HOST, { pairingCode: CODE_4, level: 'L1' }));
    expect(other.status).toBe(RATE_LIMITED);
    expect(named()).toHaveLength(2);
    expect(named()[1]).toContain(`device:${OTHER}`);
    expect(counterValue('notice_fnthink_pair_cap_denied_total')).toBe(3);

    // 口令与摘要都不进日志（点名只带地址码）。
    const all = warns.join('\n');
    for (const code of [CODE_1, CODE_2, CODE_3, CODE_4]) {
      expect(all).not.toContain(code);
    }
  } finally {
    restore();
  }
});

test('设备表满：66 个不同地址码各被拒一次 ⇒ 点名恰好 64 条 + 1 条「已封顶」，计数器 66，面板仍空', async () => {
  const { warns, restore } = captureWarns();
  const codes = [];
  for (let i = 0; i < 66; i += 1) codes.push(floodCode(i));
  expect(new Set(codes).size).toBe(66);
  try {
    for (const [i, code] of codes.entries()) {
      const res = await request(app)
        .post('/api/fnthink/register')
        // 每发换一个来源 IP：这一条测的是容量上限，不是任何一档 IP 额度。
        .set('x-forwarded-for', `203.0.113.${(i % 250) + 1}`)
        .send(regBody(code, keypair(), '不该进日志的名字'));
      expect(res.status).toBe(RATE_LIMITED);
      expect(res.body).toEqual({});
      expect(res.headers['retry-after']).toBeUndefined();
      expect(res.headers[WINDOW_HEADER]).toBeUndefined();
    }

    const named = warns.filter((w) => w.includes('设备表已满'));
    const saturated = warns.filter((w) => w.includes('容量点名已封顶'));
    // 封顶值 64 被钉死在这里：改大、改小都会红。
    expect(named).toHaveLength(64);
    expect(new Set(named.map((l) => l.match(/device:(\S+)$/)[1])).size).toBe(64);
    expect(named[0]).toBe(`[fnthink:ratelimit] 设备表已满（5），拒绝新登记：device:${codes[0]}`);
    // 先到先得：前 64 个码各一条，第 65、66 个不再点名 —— 但计数器照旧累加。
    const all = named.join('\n');
    expect(all).not.toContain(codes[64]);
    expect(all).not.toContain(codes[65]);
    // 静默不能被读成「没人在试」：封顶那一句只打一次。
    expect(saturated).toHaveLength(1);
    expect(saturated[0]).toBe(
      '[fnthink:ratelimit] 容量点名已封顶（device，64 个地址码）：后续不再点名，计数器照旧累加',
    );
    expect(counterValue('notice_fnthink_device_cap_denied_total')).toBe(66);
    // 点名只带地址码。
    expect(warns.join('\n')).not.toContain('不该进日志的名字');
  } finally {
    restore();
  }

  // 面板（告警）仍无读数：容量档没有可归因的主体，刻意不 observe。
  const alerts = await request(app)
    .get('/api/admin/fnthink/alerts')
    .set('x-admin-token', 'test-admin-token-for-caplog')
    .expect(200);
  expect(JSON.parse(alerts.text).data.count).toBe(0);

  // 表里仍是那五台：到上限只拒新的，绝不覆盖已有记录。
  expect(Object.keys(devicestore.loadDevices())).toHaveLength(5);
});
