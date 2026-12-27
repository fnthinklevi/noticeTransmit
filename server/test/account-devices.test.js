'use strict';

// 账号体系一期：设备签名绑定、状态快照、改名/解绑、一设备只绑一个有效账号。
// 这里不通过网页添加设备，全部走设备 Ed25519 签名；状态上报同样按设备签名校验。

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-devices-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-account-devices', 10);
process.env.ENCRYPTION_KEY = 'c'.repeat(64);
process.env.RATE_LIMIT_GENERAL_MAX = '100000';
process.env.RATE_LIMIT_AUTH_MAX = '100000';
process.env.TRUST_PROXY = '1';
process.env.ACCOUNT_SITE_URL = 'https://notice.example.test';
process.env.ACCOUNT_REGISTRATION_MODE = 'open';
process.env.CAPTCHA_PROVIDER = 'off';
process.env.SMTP_HOST = 'smtp.example.test';
process.env.SMTP_PORT = '465';
process.env.SMTP_SECURE = 'true';
process.env.SMTP_USER = 'sender@example.test';
process.env.SMTP_PASSWORD = 'smtp-secret';
process.env.SMTP_FROM = 'sender@example.test';
process.env.SMTP_FROM_NAME = '通知推送助手';

const request = require('supertest');
const app = require('../lib/app');
const mailer = require('../lib/account/mailer');
const { loadContract, assertSupported } = require('../lib/fnthink/contract');
const devicestore = require('../lib/fnthink/devicestore');

const contract = assertSupported(loadContract());
const { getDb } = require('../lib/account/db');
const STRONG_PASSWORD = 'Str0ng!Passw0rd';
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const usedDeviceCodes = new Set();

beforeEach(() => {
  const db = getDb();
  db.exec(
    'DELETE FROM account_devices; DELETE FROM device_status_latest; DELETE FROM bind_nonces;',
  );
});

function newDeviceCode() {
  for (;;) {
    const bytes = crypto.randomBytes(18);
    let code = '';
    for (let i = 0; i < 18; i += 1) code += CROCKFORD[bytes[i] % CROCKFORD.length];
    if (!usedDeviceCodes.has(code)) {
      usedDeviceCodes.add(code);
      return code;
    }
  }
}

let outbox = [];
mailer._setTransportFactoryForTests(() => ({
  sendMail: async (message) => {
    outbox.push({ message });
    return { messageId: 'mock-' + outbox.length };
  },
}));

let ipCounter = 0;
function newIp() {
  ipCounter += 1;
  return `10.${Math.floor(ipCounter / 62500)}.${Math.floor(ipCounter / 250) % 250}.${(ipCounter % 250) + 1}`;
}

let userCounter = 0;
function nextIdentity(prefix = 'dev') {
  userCounter += 1;
  const tag = `${Date.now().toString(36)}${userCounter}`;
  const p = String(prefix).toLowerCase();
  return {
    username: `${p}_${tag}`.slice(0, 24),
    email: `${p}.${tag}@example.test`,
  };
}

function post(pathname, body, ip) {
  return request(app)
    .post(pathname)
    .set('X-Forwarded-For', ip || newIp())
    .send(body === undefined ? {} : body);
}

function tokenFromMail(entry, param) {
  if (!entry) return null;
  const text = `${entry.message.text || ''}\n${entry.message.html || ''}`;
  const match = text.match(new RegExp(`account\\.html\\?${param}=([A-Za-z0-9_%.-]+)`));
  return match ? decodeURIComponent(match[1]) : null;
}

async function registerAccount(prefix) {
  const id = nextIdentity(prefix);
  const reg = await post('/api/account/register', {
    username: id.username,
    email: id.email,
    password: STRONG_PASSWORD,
  });
  expect(reg.status).toBe(201);
  const mail = outbox[outbox.length - 1];
  expect(mail.message.to).toBe(id.email);
  const verifyToken = tokenFromMail(mail, 'verify');
  expect(verifyToken).toBeTruthy();
  const agent = request.agent(app);
  const verified = await agent
    .post('/api/account/verify-email')
    .set('X-Forwarded-For', newIp())
    .send({ token: verifyToken });
  expect(verified.status).toBe(200);
  outbox.length = 0;
  return {
    agent,
    account: verified.body.account,
    username: id.username,
    email: id.email,
  };
}

function keypair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const der = publicKey.export({ type: 'spki', format: 'der' });
  return {
    rawBase64: der.subarray(der.length - 32).toString('base64'),
    privateKey,
  };
}

function registerDevice(name) {
  const addressCode = newDeviceCode();
  const kp = keypair();
  const devices = devicestore.loadDevices();
  devicestore.registerDevice(
    contract,
    devices,
    { addressCode, publicKey: kp.rawBase64, name: name || '测试设备' },
    Date.now(),
  );
  devicestore.saveDevices(devices);
  return { addressCode, ...kp, name: name || '测试设备' };
}

function nowSec() {
  return Math.floor(Date.now() / 1000);
}

function nonce() {
  return 'n-' + crypto.randomBytes(12).toString('hex');
}

function signText(text, privateKey) {
  return crypto.sign(null, Buffer.from(text, 'utf8'), privateKey).toString('base64');
}

function signBind(accountId, device, opts = {}) {
  const addressCode = opts.addressCode || device.addressCode;
  const statusVisible = opts.statusVisible === undefined ? true : opts.statusVisible;
  const sameAccountL1 = opts.sameAccountL1 === undefined ? false : opts.sameAccountL1;
  const archiveEnabled = opts.archiveEnabled === undefined ? false : opts.archiveEnabled;
  const alias = opts.alias === undefined ? '' : opts.alias;
  const n = opts.nonce || nonce();
  const ts = opts.ts === undefined ? nowSec() : opts.ts;
  const signedText = [
    'fnthink-account-bind-v1',
    opts.accountId || accountId,
    addressCode,
    statusVisible ? '1' : '0',
    sameAccountL1 ? '1' : '0',
    archiveEnabled ? '1' : '0',
    alias,
    n,
    String(ts),
  ].join('\n');
  const signingKey = opts.signingKey || device.privateKey;
  return {
    addressCode,
    alias,
    statusVisible,
    sameAccountL1,
    archiveEnabled,
    nonce: n,
    ts,
    signature: signText(signedText, signingKey),
    signedText,
  };
}

function canonicalStatusJson(status) {
  const sorted = {};
  for (const key of Object.keys(status).sort()) sorted[key] = status[key];
  return JSON.stringify(sorted);
}

function signStatus(device, status, opts = {}) {
  const addressCode = opts.addressCode || device.addressCode;
  const json = canonicalStatusJson(status);
  const hash = crypto.createHash('sha256').update(json, 'utf8').digest('hex');
  const n = opts.nonce || nonce();
  const ts = opts.ts === undefined ? nowSec() : opts.ts;
  const signedText = ['fnthink-account-status-v1', addressCode, hash, n, String(ts)].join('\n');
  const signingKey = opts.signingKey || device.privateKey;
  return {
    addressCode,
    status,
    nonce: n,
    ts,
    signature: signText(signedText, signingKey),
  };
}

async function bindDevice(agent, accountId, device, opts = {}) {
  const body = signBind(accountId, device, opts);
  const res = await agent
    .post('/api/account/devices/bind')
    .set('X-Forwarded-For', newIp())
    .send(body);
  return { res, body };
}

describe('设备签名绑定与账号设备列表', () => {
  test('未登录不能访问设备接口；设备列表初始为空', async () => {
    expect((await request(app).get('/api/account/devices')).status).toBe(401);
    const user = await registerAccount('empty');
    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.status).toBe(200);
    expect(list.body.ok).toBe(true);
    expect(list.body.devices).toEqual([]);
    expect(typeof list.body.serverTime).toBe('number');
  });

  test('设备签名绑定成功；返回设备视图；重复绑定按更新处理；列表可见', async () => {
    const user = await registerAccount('bind');
    const device = registerDevice('我的主力机');
    const { res } = await bindDevice(user.agent, user.account.id, device, {
      alias: '书房手机',
      statusVisible: true,
      sameAccountL1: true,
      archiveEnabled: true,
    });
    expect(res.status).toBe(200);
    expect(res.body.ok).toBe(true);
    expect(res.body.device).toMatchObject({
      addressCode: device.addressCode,
      displayName: '书房手机',
      alias: '书房手机',
      registeredName: '我的主力机',
      name: '书房手机',
      role: 'owner',
      statusVisible: true,
      sameAccountL1: true,
      archiveEnabled: true,
      status: null,
    });
    expect(['online', 'offline', 'unknown']).toContain(res.body.device.presence);
    expect(res.body.device.boundAt).toBeGreaterThan(0);

    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices.length).toBe(1);
    expect(list.body.devices[0].addressCode).toBe(device.addressCode);
    expect(list.body.devices[0].displayName).toBe('书房手机');

    // 同一账号再次签名绑定同一设备：更新备注/开关，不新增记录
    const second = await bindDevice(user.agent, user.account.id, device, {
      alias: '新备注',
      statusVisible: false,
      sameAccountL1: false,
      archiveEnabled: false,
    });
    expect(second.res.status).toBe(200);
    expect(second.res.body.device).toMatchObject({
      displayName: '新备注',
      statusVisible: false,
      sameAccountL1: false,
      archiveEnabled: false,
    });
    const list2 = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list2.body.devices.length).toBe(1);
    expect(list2.body.devices[0].alias).toBe('新备注');
  });

  test('绑定参数校验：地址码/时间戳/nonce/签名/布尔字段/备注', async () => {
    const user = await registerAccount('bindval');
    const device = registerDevice();
    let res = await post('/api/account/devices/bind', { addressCode: 'bad' });
    expect(res.status).toBe(401); // 未登录优先于参数校验

    const badCode = await bindDevice(user.agent, user.account.id, device, {
      addressCode: 'bad-code',
    });
    expect(badCode.res.status).toBe(400);
    expect(badCode.res.body.error).toBe('invalid_address_code');

    const expired = await bindDevice(user.agent, user.account.id, device, { ts: nowSec() - 400 });
    expect(expired.res.status).toBe(400);
    expect(expired.res.body.error).toBe('signature_expired');

    const badNonce = await bindDevice(user.agent, user.account.id, device, { nonce: 'short' });
    expect(badNonce.res.status).toBe(400);
    expect(badNonce.res.body.error).toBe('invalid_nonce');

    const missingSig = signBind(user.account.id, device);
    delete missingSig.signature;
    res = await user.agent
      .post('/api/account/devices/bind')
      .set('X-Forwarded-For', newIp())
      .send(missingSig);
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_signature');

    // 签名后篡改 alias → 验签失败
    const tampered = signBind(user.account.id, device, { alias: '原备注' });
    tampered.alias = '被篡改的备注';
    res = await user.agent
      .post('/api/account/devices/bind')
      .set('X-Forwarded-For', newIp())
      .send(tampered);
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_signature');

    // 别的私钥签名 → 验签失败
    const wrongKey = keypair();
    const wrongSigned = await bindDevice(user.agent, user.account.id, device, {
      signingKey: wrongKey.privateKey,
    });
    expect(wrongSigned.res.status).toBe(401);
    expect(wrongSigned.res.body.error).toBe('invalid_signature');

    // 未在设备表登记的地址码 → 统一 invalid_signature
    const unknownCode = newDeviceCode();
    const ghostDevice = { addressCode: unknownCode, privateKey: keypair().privateKey };
    const ghost = await bindDevice(user.agent, user.account.id, ghostDevice, {
      addressCode: unknownCode,
    });
    expect(ghost.res.status).toBe(401);
    expect(ghost.res.body.error).toBe('invalid_signature');

    // 非法布尔字段
    const invalidBool = signBind(user.account.id, device, { statusVisible: true });
    invalidBool.statusVisible = 'yes';
    res = await user.agent
      .post('/api/account/devices/bind')
      .set('X-Forwarded-For', newIp())
      .send(invalidBool);
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_request');

    // 超长备注
    const tooLongAlias = await bindDevice(user.agent, user.account.id, device, {
      alias: 'a'.repeat(41),
    });
    expect(tooLongAlias.res.status).toBe(400);
    expect(tooLongAlias.res.body.error).toBe('invalid_alias');

    // 以上失败均未绑定设备
    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices).toEqual([]);
  });

  test('nonce 重放返回 409；同账号一次绑定后重放被拒', async () => {
    const user = await registerAccount('nonce');
    const device = registerDevice();
    const body = signBind(user.account.id, device, { alias: '防重放' });
    const first = await user.agent
      .post('/api/account/devices/bind')
      .set('X-Forwarded-For', newIp())
      .send(body);
    expect(first.status).toBe(200);
    const replay = await user.agent
      .post('/api/account/devices/bind')
      .set('X-Forwarded-For', newIp())
      .send(body);
    expect(replay.status).toBe(409);
    expect(replay.body.error).toBe('nonce_reused');
  });

  test('一设备同一时刻只绑一个有效账号：B 绑定被拒；A 解绑后 B 可绑定且 A 列表清空', async () => {
    const userA = await registerAccount('ownerA');
    const userB = await registerAccount('ownerB');
    const device = registerDevice('共享手机');

    const first = await bindDevice(userA.agent, userA.account.id, device, { alias: 'A 的备注' });
    expect(first.res.status).toBe(200);

    const conflict = await bindDevice(userB.agent, userB.account.id, device, { alias: 'B 的备注' });
    expect(conflict.res.status).toBe(409);
    expect(conflict.res.body.error).toBe('device_bound_elsewhere');
    const bList0 = await userB.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(bList0.body.devices).toEqual([]);

    const unbind = await userA.agent
      .delete(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp());
    expect(unbind.status).toBe(200);
    const aList = await userA.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(aList.body.devices).toEqual([]);

    // 已解绑设备再解绑返回 404
    const again = await userA.agent
      .delete(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp());
    expect(again.status).toBe(404);
    expect(again.body.error).toBe('device_not_bound');

    const second = await bindDevice(userB.agent, userB.account.id, device, { alias: 'B 的备注' });
    expect(second.res.status).toBe(200);
    const bList = await userB.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(bList.body.devices.length).toBe(1);
    expect(bList.body.devices[0].alias).toBe('B 的备注');

    const aList2 = await userA.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(aList2.body.devices).toEqual([]);
  });

  test('备注修改：可更新、可清空回退设备名、非法/越界校验、未绑定 404', async () => {
    const user = await registerAccount('alias');
    const device = registerDevice('设备原名');
    const unboundCode = newDeviceCode();
    await bindDevice(user.agent, user.account.id, device, { alias: '初始备注' });

    let res = await user.agent
      .patch(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp())
      .send({ alias: '  新备注  ' });
    expect(res.status).toBe(200);
    expect(res.body.alias).toBe('新备注');

    res = await user.agent
      .patch(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp())
      .send({ alias: '   ' });
    expect(res.status).toBe(200);
    expect(res.body.alias).toBe('');

    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].alias).toBe('');
    expect(list.body.devices[0].displayName).toBe('设备原名');

    res = await user.agent
      .patch(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp())
      .send({ alias: 'a'.repeat(41) });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_alias');

    res = await user.agent
      .patch(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp())
      .send({ alias: 'bad\u0001alias' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_alias');

    res = await user.agent
      .patch('/api/account/devices/NOT-A-CODE')
      .set('X-Forwarded-For', newIp())
      .send({ alias: 'x' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_address_code');

    res = await user.agent
      .patch(`/api/account/devices/${unboundCode}`)
      .set('X-Forwarded-For', newIp())
      .send({ alias: 'x' });
    expect(res.status).toBe(404);
    expect(res.body.error).toBe('device_not_bound');
  });
});

describe('设备状态上报与快照', () => {
  test('绑定后设备无需 Cookie 签名上报状态；账号设备列表看到最新快照；再次上报覆盖', async () => {
    const user = await registerAccount('status');
    const device = registerDevice('状态机');
    await bindDevice(user.agent, user.account.id, device, { alias: '状态机' });

    const status1 = {
      z_last: '最后一项',
      battery: 87,
      charging: false,
      temperature: 36.5,
      note: null,
    };
    let res = await post('/api/account/devices/status', signStatus(device, status1));
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ ok: true, stored: true, reportIntervalSec: 60 });

    let list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].status).toBeTruthy();
    expect(list.body.devices[0].status.data).toEqual(status1);
    expect(Object.keys(list.body.devices[0].status.data)).toEqual([
      'battery',
      'charging',
      'note',
      'temperature',
      'z_last',
    ]);
    expect(list.body.devices[0].status.updatedAt).toBeGreaterThan(0);

    const status2 = { battery: 85, charging: true };
    res = await post('/api/account/devices/status', signStatus(device, status2));
    expect(res.status).toBe(200);
    expect(res.body.stored).toBe(true);
    list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].status.data).toEqual({ battery: 85, charging: true });
  });

  test('statusVisible=false 时上报不落快照（stored=false），改回可见并重新绑定会清掉旧快照', async () => {
    const user = await registerAccount('hidden');
    const device = registerDevice();
    await bindDevice(user.agent, user.account.id, device, { statusVisible: true });
    let res = await post('/api/account/devices/status', signStatus(device, { battery: 50 }));
    expect(res.body.stored).toBe(true);

    // 重新绑定关闭状态可见 → 旧快照被删，后续上报 stored=false
    const rebind = await bindDevice(user.agent, user.account.id, device, { statusVisible: false });
    expect(rebind.res.status).toBe(200);
    let list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].status).toBeNull();

    res = await post('/api/account/devices/status', signStatus(device, { battery: 49 }));
    expect(res.status).toBe(200);
    expect(res.body.stored).toBe(false);
    list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].status).toBeNull();
  });

  test('状态上报校验：签名/篡改/过期/nonce 重放/非法状态/未绑定', async () => {
    const user = await registerAccount('statusval');
    const device = registerDevice();

    // 未绑定：签名正确也返回 404 device_not_bound
    let res = await post('/api/account/devices/status', signStatus(device, { battery: 10 }));
    expect(res.status).toBe(404);
    expect(res.body.error).toBe('device_not_bound');

    await bindDevice(user.agent, user.account.id, device, { statusVisible: true });

    const wrongKey = keypair();
    res = await post(
      '/api/account/devices/status',
      signStatus(device, { battery: 10 }, { signingKey: wrongKey.privateKey }),
    );
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_signature');

    const tampered = signStatus(device, { battery: 10 });
    tampered.status.battery = 99;
    res = await post('/api/account/devices/status', tampered);
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_signature');

    res = await post(
      '/api/account/devices/status',
      signStatus(device, { battery: 10 }, { ts: nowSec() - 400 }),
    );
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('signature_expired');

    res = await post(
      '/api/account/devices/status',
      signStatus(device, { battery: 10 }, { nonce: 'tiny' }),
    );
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_nonce');

    // 非法的状态快照：嵌套对象 / 数组 / 非法 key / 控制字符 / 键过多
    const invalidPayloads = [
      { nested: { a: 1 } },
      { arr: [1, 2] },
      { 'bad-key': 1 },
      { ctrl: 'bad\nline' },
      { huge: 'x'.repeat(201) },
      Object.fromEntries(Array.from({ length: 25 }, (_, i) => [`k${i}`, i])),
    ];
    for (const payload of invalidPayloads) {
      const body = signStatus(device, payload);
      // 注意：signStatus 用 canonicalStatusJson 生成的 hash 仅用于能通过 canonicalize 的对象；
      // 非法对象会在 canonicalize 阶段直接 400 invalid_status。
      res = await post('/api/account/devices/status', body);
      expect(res.status).toBe(400);
      expect(res.body.error).toBe('invalid_status');
    }

    // 正常上报后，原样重放 → 409 nonce_reused
    const good = signStatus(device, { battery: 11, ok: true });
    res = await post('/api/account/devices/status', good);
    expect(res.status).toBe(200);
    const replay = await post('/api/account/devices/status', good);
    expect(replay.status).toBe(409);
    expect(replay.body.error).toBe('nonce_reused');

    // 账号列表里仍是第一次成功上报（重放不会改写）
    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].status.data).toEqual({ battery: 11, ok: true });
  });

  test('解绑会删除快照；重新绑定到另一账号后看不到旧账号快照', async () => {
    const userA = await registerAccount('snapA');
    const userB = await registerAccount('snapB');
    const device = registerDevice();
    await bindDevice(userA.agent, userA.account.id, device, { statusVisible: true });
    let res = await post('/api/account/devices/status', signStatus(device, { secret: 'A 的快照' }));
    expect(res.body.stored).toBe(true);

    // B 此时看不到 A 的设备与快照
    let bList = await userB.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(bList.body.devices).toEqual([]);

    // A 解绑 → 快照删除
    const unbind = await userA.agent
      .delete(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp());
    expect(unbind.status).toBe(200);
    res = await post('/api/account/devices/status', signStatus(device, { secret: 'after unbind' }));
    expect(res.status).toBe(404);
    expect(res.body.error).toBe('device_not_bound');

    // B 绑定 → 快照为 null（不继承 A 的快照）
    await bindDevice(userB.agent, userB.account.id, device, { statusVisible: true });
    bList = await userB.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(bList.body.devices[0].status).toBeNull();
    res = await post('/api/account/devices/status', signStatus(device, { secret: 'B 的新快照' }));
    expect(res.body.stored).toBe(true);
    bList = await userB.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(bList.body.devices[0].status.data).toEqual({ secret: 'B 的新快照' });
  });

  test('不同设备快照相互独立，可按地址码分辨', async () => {
    const user = await registerAccount('multi');
    const devA = registerDevice('设备 A');
    const devB = registerDevice('设备 B');
    const devC = registerDevice('设备 C');
    await bindDevice(user.agent, user.account.id, devA, { alias: 'A' });
    await bindDevice(user.agent, user.account.id, devB, { alias: 'B' });
    await bindDevice(user.agent, user.account.id, devC, { alias: 'C' });

    await post('/api/account/devices/status', signStatus(devA, { which: 'A', battery: 10 }));
    await post('/api/account/devices/status', signStatus(devB, { which: 'B', battery: 20 }));
    // C 不上报

    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices.length).toBe(3);
    const byCode = Object.fromEntries(list.body.devices.map((d) => [d.addressCode, d]));
    expect(byCode[devA.addressCode].status.data).toEqual({ which: 'A', battery: 10 });
    expect(byCode[devB.addressCode].status.data).toEqual({ which: 'B', battery: 20 });
    expect(byCode[devC.addressCode].status).toBeNull();
    expect(byCode[devA.addressCode].alias).toBe('A');
    expect(byCode[devB.addressCode].alias).toBe('B');
    expect(byCode[devC.addressCode].alias).toBe('C');
  });
});
