'use strict';

// 账号体系第三期：网页只读收信归档（加密/MFA/保留期/导出注销清理）、
// 同账号快捷发信与快捷 L1 队列、可信设备确认。

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-phase3-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-account-phase3', 10);
process.env.ENCRYPTION_KEY = 'd'.repeat(64);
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
const { getDb } = require('../lib/account/db');

const contract = assertSupported(loadContract());
const STRONG_PASSWORD = 'Str0ng!Passw0rd';
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const usedDeviceCodes = new Set();

beforeEach(() => {
  const db = getDb();
  db.exec(
    `DELETE FROM trusted_confirmations;
     DELETE FROM same_account_requests;
     DELETE FROM device_archives;
     DELETE FROM archive_access;
     DELETE FROM archive_code_guards;
     DELETE FROM account_devices;
     DELETE FROM device_status_latest;
     DELETE FROM bind_nonces;`,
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
function nextIdentity(prefix = 'p3') {
  userCounter += 1;
  const tag = `${Date.now().toString(36)}${userCounter}`;
  const p = String(prefix).toLowerCase();
  return { username: `${p}_${tag}`.slice(0, 24), email: `${p}.${tag}@example.test` };
}

function post(pathname, body, ip) {
  return request(app)
    .post(pathname)
    .set('X-Forwarded-For', ip || newIp())
    .send(body === undefined ? {} : body);
}

function postAgent(agent, pathname, body) {
  return agent
    .post(pathname)
    .set('X-Forwarded-For', newIp())
    .send(body === undefined ? {} : body);
}

function tokenFromMail(entry, param) {
  if (!entry) return null;
  const text = `${entry.message.text || ''}\n${entry.message.html || ''}`;
  const match = text.match(new RegExp(`account\\.html\\?${param}=([A-Za-z0-9_%.-]+)`));
  return match ? decodeURIComponent(match[1]) : null;
}

function codeFromMail(entry) {
  if (!entry) return null;
  const text = `${entry.message.text || ''}\n${entry.message.html || ''}`;
  const match = text.match(/(?:验证码是：|验证码：)\s*(\d{6})/);
  return match ? match[1] : null;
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
  return { rawBase64: der.subarray(der.length - 32).toString('base64'), privateKey };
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

function sha256(value) {
  return crypto.createHash('sha256').update(String(value), 'utf8').digest('hex');
}

function signText(text, privateKey) {
  return crypto.sign(null, Buffer.from(text, 'utf8'), privateKey).toString('base64');
}

function signBind(accountId, device, opts = {}) {
  const addressCode = device.addressCode;
  const statusVisible = opts.statusVisible === undefined ? true : opts.statusVisible;
  const sameAccountL1 = opts.sameAccountL1 === undefined ? false : opts.sameAccountL1;
  const archiveEnabled = opts.archiveEnabled === undefined ? false : opts.archiveEnabled;
  const alias = opts.alias === undefined ? '' : opts.alias;
  const n = opts.nonce || nonce();
  const ts = opts.ts === undefined ? nowSec() : opts.ts;
  const signedText = [
    'fnthink-account-bind-v1',
    accountId,
    addressCode,
    statusVisible ? '1' : '0',
    sameAccountL1 ? '1' : '0',
    archiveEnabled ? '1' : '0',
    alias,
    n,
    String(ts),
  ].join('\n');
  return {
    addressCode,
    alias,
    statusVisible,
    sameAccountL1,
    archiveEnabled,
    nonce: n,
    ts,
    signature: signText(signedText, opts.signingKey || device.privateKey),
  };
}

async function bindDevice(agent, accountId, device, opts = {}) {
  const res = await postAgent(
    agent,
    '/api/account/devices/bind',
    signBind(accountId, device, opts),
  );
  expect(res.status).toBe(200);
  return res.body.device;
}

function canonicalArchiveJson(payload) {
  const sorted = {
    appName: payload.appName === undefined ? '' : payload.appName,
    body: payload.body === undefined ? '' : payload.body,
    packageName: payload.packageName === undefined ? '' : payload.packageName,
    postedAt: payload.postedAt,
    title: payload.title === undefined ? '' : payload.title,
  };
  return JSON.stringify(sorted);
}

function signArchive(device, archiveId, payload, opts = {}) {
  const addressCode = opts.addressCode || device.addressCode;
  const json = canonicalArchiveJson(payload);
  const hash = sha256(json);
  const n = opts.nonce || nonce();
  const ts = opts.ts === undefined ? nowSec() : opts.ts;
  const signedText = [
    'fnthink-account-archive-v1',
    addressCode,
    archiveId,
    hash,
    n,
    String(ts),
  ].join('\n');
  return {
    addressCode,
    archiveId,
    payload,
    nonce: n,
    ts,
    signature: signText(signedText, opts.signingKey || device.privateKey),
  };
}

function signDevice(prefix, device, middle, opts = {}) {
  const addressCode = opts.addressCode || device.addressCode;
  const n = opts.nonce || nonce();
  const ts = opts.ts === undefined ? nowSec() : opts.ts;
  const signedText = [prefix, addressCode, ...middle, n, String(ts)].join('\n');
  return {
    addressCode,
    nonce: n,
    ts,
    signature: signText(signedText, opts.signingKey || device.privateKey),
  };
}

function signTrust(device, trusted, opts = {}) {
  const body = signDevice('fnthink-account-trust-v1', device, [trusted ? '1' : '0'], opts);
  body.trusted = trusted;
  return body;
}

function signPoll(device, prefix = 'fnthink-account-confirm-poll-v1', opts = {}) {
  return signDevice(prefix, device, [], opts);
}

function signResult(device, requestId, status, result, errorCode, opts = {}) {
  const canonical = JSON.stringify(result || {});
  const body = signDevice(
    'fnthink-account-request-result-v1',
    device,
    [requestId, status, sha256(canonical)],
    opts,
  );
  body.status = status;
  body.result = result || {};
  if (errorCode !== undefined) body.errorCode = errorCode;
  return body;
}

function signDecision(device, confirmationId, decision) {
  const body = signDevice('fnthink-account-confirm-decide-v1', device, [confirmationId, decision]);
  body.decision = decision;
  return body;
}

function base32Decode(input) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = 0;
  let value = 0;
  const out = [];
  for (const ch of String(input).replace(/=+$/, '').toUpperCase()) {
    const idx = alphabet.indexOf(ch);
    if (idx < 0) continue;
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.push((value >>> bits) & 0xff);
    }
  }
  return Buffer.from(out);
}

function totpCode(secret, timestamp = Date.now()) {
  const counter = Math.floor(timestamp / 1000 / 30);
  const buf = Buffer.alloc(8);
  buf.writeBigUInt64BE(BigInt(counter));
  const hmac = crypto.createHmac('sha1', base32Decode(secret)).update(buf).digest();
  const offset = hmac[hmac.length - 1] & 0x0f;
  const binary =
    ((hmac[offset] & 0x7f) << 24) |
    ((hmac[offset + 1] & 0xff) << 16) |
    ((hmac[offset + 2] & 0xff) << 8) |
    (hmac[offset + 3] & 0xff);
  return String(binary % 1000000).padStart(6, '0');
}

async function enableTotp(agent) {
  const setup = await postAgent(agent, '/api/account/totp/setup', {});
  expect(setup.status).toBe(200);
  const enabled = await postAgent(agent, '/api/account/totp/enable', {
    code: totpCode(setup.body.secret),
  });
  expect(enabled.status).toBe(200);
  return { secret: setup.body.secret, recoveryCodes: enabled.body.recoveryCodes };
}

function approveGrant(targetDevice, senderDevice, level = 'L1') {
  const devices = devicestore.loadDevices();
  devicestore.approvePeer(
    contract,
    devices,
    targetDevice.addressCode,
    senderDevice.addressCode,
    level,
    [],
    Date.now(),
  );
  devicestore.saveDevices(devices);
}

describe('网页只读收信（归档）', () => {
  test('设备签名上传：静态加密、幂等、关闭开关拒绝，保留期与容量裁剪', async () => {
    const user = await registerAccount('arch');
    const device = registerDevice('归档手机');
    await bindDevice(user.agent, user.account.id, device, {
      archiveEnabled: true,
      alias: '主力机',
    });

    const payload = {
      title: '秘密标题',
      body: '正文内容-不应明文落库',
      appName: '微信',
      packageName: 'com.tencent.mm',
      postedAt: 1766700000000,
    };
    const uploaded = await post(
      '/api/account/devices/archive',
      signArchive(device, 'msg-1', payload),
    );
    expect(uploaded.status).toBe(200);
    expect(uploaded.body).toMatchObject({ stored: true, duplicate: false, retentionDays: 7 });
    const firstExpiresAt = uploaded.body.expiresAt;

    const db = getDb();
    const rows = db.prepare('SELECT * FROM device_archives').all();
    expect(rows).toHaveLength(1);
    expect(rows[0].payload_enc).not.toContain('秘密标题');
    expect(rows[0].payload_enc).not.toContain('正文内容');
    expect(rows[0].occurred_at).toBe(payload.postedAt);

    const dup = await post('/api/account/devices/archive', signArchive(device, 'msg-1', payload));
    expect(dup.status).toBe(200);
    expect(dup.body).toMatchObject({ stored: true, duplicate: true, expiresAt: firstExpiresAt });
    expect(db.prepare('SELECT COUNT(*) AS n FROM device_archives').get().n).toBe(1);

    const badSig = signArchive(device, 'msg-2', payload);
    badSig.signature = signArchive(device, 'msg-3', payload).signature;
    expect((await post('/api/account/devices/archive', badSig)).status).toBe(401);
    const badItem = await post(
      '/api/account/devices/archive',
      signArchive(device, 'msg-4', { ...payload, dangerous: 'x' }),
    );
    expect(badItem.status).toBe(400);

    // 容量：默认上限改为 2 时，第三条上传后最旧一条被裁剪。
    process.env.ACCOUNT_ARCHIVE_MAX_RECORDS = '2';
    try {
      for (const id of ['msg-2', 'msg-3']) {
        const r = await post(
          '/api/account/devices/archive',
          signArchive(device, id, { ...payload, title: id }),
        );
        expect(r.status).toBe(200);
      }
      const ids = db.prepare('SELECT archive_uid FROM device_archives ORDER BY id ASC').all();
      expect(ids.map((r) => r.archive_uid)).toEqual(['msg-2', 'msg-3']);
    } finally {
      delete process.env.ACCOUNT_ARCHIVE_MAX_RECORDS;
    }

    // 关闭 archive_enabled 的重新绑定应清掉旧归档，后续上传 403。
    const other = registerDevice('未开归档');
    const noArchive = await bindDevice(user.agent, user.account.id, other, {
      archiveEnabled: false,
    });
    expect(noArchive.archiveEnabled).toBe(false);
    const denied = await post('/api/account/devices/archive', signArchive(other, 'msg-1', payload));
    expect(denied.status).toBe(403);
    expect(denied.body.error).toBe('archive_not_enabled');
  });

  test('MFA 邮箱验证码解锁：冷却、错误尝试、只读列表详情与单条删除、重新锁定', async () => {
    const user = await registerAccount('unlock');
    const device = registerDevice('归档机');
    await bindDevice(user.agent, user.account.id, device, { archiveEnabled: true });
    const signed = signArchive(device, 'a-1', {
      title: '推送一',
      body: '正文一',
      appName: '钉钉',
      packageName: 'com.alibaba.android.rimet',
      postedAt: 1766700001000,
    });
    expect((await post('/api/account/devices/archive', signed)).status).toBe(200);

    const status0 = await user.agent
      .get('/api/account/archive/status')
      .set('X-Forwarded-For', newIp());
    expect(status0.status).toBe(200);
    expect(status0.body).toMatchObject({
      unlocked: false,
      totpEnabled: false,
      mailConfigured: true,
      retentionDays: 7,
      total: 1,
    });
    expect(status0.body.devicesWithArchive).toHaveLength(1);

    const locked = await user.agent.get('/api/account/archive').set('X-Forwarded-For', newIp());
    expect(locked.status).toBe(403);
    expect(locked.body.error).toBe('archive_locked');

    const sent = await postAgent(user.agent, '/api/account/archive/unlock', { method: 'email' });
    expect(sent.status).toBe(200);
    expect(sent.body.sent).toBe(true);
    const code = codeFromMail(outbox[outbox.length - 1]);
    expect(code).toMatch(/^\d{6}$/);
    expect(`${outbox[outbox.length - 1].message.text}`).not.toContain('archive');
    const cooldown = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'email',
    });
    expect(cooldown.status).toBe(429);
    expect(cooldown.body.error).toBe('cooldown');

    const wrongCode = code === '000000' ? '111111' : '000000';
    const wrong = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'email',
      code: wrongCode,
    });
    expect(wrong.status).toBe(400);
    expect(wrong.body.error).toBe('invalid_archive_code');

    const ok = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'email',
      code,
    });
    expect(ok.status).toBe(200);
    expect(ok.body.unlocked).toBe(true);
    const replay = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'email',
      code,
    });
    expect(replay.status).toBe(400);

    const list = await user.agent
      .get('/api/account/archive?limit=10')
      .set('X-Forwarded-For', newIp());
    expect(list.status).toBe(200);
    expect(list.body.items).toHaveLength(1);
    expect(list.body.items[0]).toMatchObject({
      archiveId: 'a-1',
      title: '推送一',
      body: '正文一',
      appName: '钉钉',
      packageName: 'com.alibaba.android.rimet',
      deviceName: device.addressCode,
    });
    const id = list.body.items[0].id;
    const detail = await user.agent
      .get(`/api/account/archive/${id}`)
      .set('X-Forwarded-For', newIp());
    expect(detail.status).toBe(200);
    expect(detail.body.item.title).toBe('推送一');

    const del = await user.agent
      .delete(`/api/account/archive/${id}`)
      .set('X-Forwarded-For', newIp());
    expect(del.status).toBe(200);
    expect(
      (await user.agent.get(`/api/account/archive/${id}`).set('X-Forwarded-For', newIp())).status,
    ).toBe(404);

    const lockedAgain = await postAgent(user.agent, '/api/account/archive/lock', {});
    expect(lockedAgain.status).toBe(200);
    const afterLock = await user.agent.get('/api/account/archive').set('X-Forwarded-For', newIp());
    expect(afterLock.status).toBe(403);

    // 跨账号隔离：另一账号看不到、也删不到本账号归档。
    const secondUpload = await post(
      '/api/account/devices/archive',
      signArchive(device, 'a-2', {
        title: '只给甲',
        body: '隔离正文',
        appName: '微信',
        packageName: 'com.tencent.mm',
        postedAt: 1766700003000,
      }),
    );
    expect(secondUpload.status).toBe(200);
    const userArchiveId = getDb()
      .prepare('SELECT id FROM device_archives WHERE archive_uid = ?')
      .get('a-2').id;
    const other = await registerAccount('other');
    const otherDevice = registerDevice('别家归档机');
    await bindDevice(other.agent, other.account.id, otherDevice, { archiveEnabled: true });
    const otherSent = await postAgent(other.agent, '/api/account/archive/unlock', {
      method: 'email',
    });
    expect(otherSent.status).toBe(200);
    const otherCode = codeFromMail(outbox[outbox.length - 1]);
    expect(
      (
        await postAgent(other.agent, '/api/account/archive/unlock', {
          method: 'email',
          code: otherCode,
        })
      ).status,
    ).toBe(200);
    const otherList = await other.agent.get('/api/account/archive').set('X-Forwarded-For', newIp());
    expect(otherList.status).toBe(200);
    expect(otherList.body.items).toEqual([]);
    expect(
      (
        await other.agent
          .get(`/api/account/archive/${userArchiveId}`)
          .set('X-Forwarded-For', newIp())
      ).status,
    ).toBe(404);
    expect(
      (
        await other.agent
          .delete(`/api/account/archive/${userArchiveId}`)
          .set('X-Forwarded-For', newIp())
      ).status,
    ).toBe(404);
  });

  test('TOTP 解锁归档；未启用 TOTP 时明确报错；导出包含归档，注销清理全部三期表', async () => {
    const user = await registerAccount('totparch');
    const device = registerDevice('TOTP 机');
    await bindDevice(user.agent, user.account.id, device, { archiveEnabled: true });
    const uploaded = await post(
      '/api/account/devices/archive',
      signArchive(device, 't-1', {
        title: '验证码通知',
        body: '内容',
        appName: '短信',
        packageName: 'com.android.mms',
        postedAt: 1766700002000,
      }),
    );
    expect(uploaded.status).toBe(200);

    const noTotp = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'totp',
      code: '123456',
    });
    expect(noTotp.status).toBe(400);
    expect(noTotp.body.error).toBe('totp_not_enabled');

    const { secret } = await enableTotp(user.agent);
    const bad = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'totp',
      code: '000000',
    });
    expect(bad.status).toBe(400);
    const good = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'totp',
      code: totpCode(secret),
    });
    expect(good.status).toBe(200);

    const list = await user.agent.get('/api/account/archive').set('X-Forwarded-For', newIp());
    expect(list.body.items).toHaveLength(1);

    const exported = await postAgent(user.agent, '/api/account/export', {
      password: STRONG_PASSWORD,
      code: totpCode(secret),
    });
    expect(exported.status).toBe(200);
    expect(exported.body.archives).toHaveLength(1);
    expect(exported.body.archives[0].title).toBe('验证码通知');

    // 再插一条快捷请求与可信确认记录，验证注销清理。
    const db = getDb();
    db.prepare(
      "INSERT INTO same_account_requests (id, account_id, sender_address_code, target_address_code, kind, payload_json, status, created_at, updated_at, expires_at) VALUES ('req-del', ?, ?, ?, 'message', '{\"text\":\"x\"}', 'pending', ?, ?, ?)",
    ).run(
      user.account.id,
      device.addressCode,
      newDeviceCode(),
      Date.now(),
      Date.now(),
      Date.now() + 600000,
    );
    db.prepare(
      "INSERT INTO trusted_confirmations (id, account_id, action, summary, status, created_at, expires_at) VALUES ('conf-del', ?, 'account_delete', 'x', 'pending', ?, ?)",
    ).run(user.account.id, Date.now(), Date.now() + 300000);
    const deleted = await postAgent(user.agent, '/api/account/delete', {
      password: STRONG_PASSWORD,
      code: totpCode(secret),
      confirm: user.username,
    });
    expect(deleted.status).toBe(200);
    expect(deleted.body.deleted).toBe(true);
    for (const table of [
      'device_archives',
      'archive_access',
      'archive_code_guards',
      'same_account_requests',
      'trusted_confirmations',
    ]) {
      const row = db
        .prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE account_id = ?`)
        .get(user.account.id);
      expect(row.n).toBe(0);
    }
  });
  test('列表按 postedAt 倒序并用 id 游标分页；过期归档同 id 重传会重新落库', async () => {
    const user = await registerAccount('archorder');
    const device = registerDevice('归档排序机');
    await bindDevice(user.agent, user.account.id, device, { archiveEnabled: true });
    for (const [id, postedAt, title] of [
      ['order-a', 1766700002000, '中间'],
      ['order-b', 1766700003000, '最新'],
      ['order-c', 1766700001000, '最旧'],
    ]) {
      const r = await post(
        '/api/account/devices/archive',
        signArchive(device, id, {
          title,
          body: title,
          appName: '微信',
          packageName: 'com.tencent.mm',
          postedAt,
        }),
      );
      expect(r.status).toBe(200);
      expect(r.body.duplicate).toBe(false);
    }
    const sent = await postAgent(user.agent, '/api/account/archive/unlock', { method: 'email' });
    expect(sent.status).toBe(200);
    const unlocked = await postAgent(user.agent, '/api/account/archive/unlock', {
      method: 'email',
      code: codeFromMail(outbox[outbox.length - 1]),
    });
    expect(unlocked.status).toBe(200);

    const page1 = await user.agent
      .get('/api/account/archive?limit=2')
      .set('X-Forwarded-For', newIp());
    expect(page1.status).toBe(200);
    expect(page1.body.items.map((i) => i.archiveId)).toEqual(['order-b', 'order-a']);
    expect(page1.body.hasMore).toBe(true);
    const cursorId = page1.body.items[1].id;
    const page2 = await user.agent
      .get(`/api/account/archive?limit=2&before=${cursorId}`)
      .set('X-Forwarded-For', newIp());
    expect(page2.status).toBe(200);
    expect(page2.body.items.map((i) => i.archiveId)).toEqual(['order-c']);
    expect(page2.body.hasMore).toBe(false);

    // 过期后同 archiveId 重传：先清过期行再插入，不应误判 duplicate 并丢掉新内容。
    await post(
      '/api/account/devices/archive',
      signArchive(device, 'order-exp', {
        title: '旧内容',
        body: '旧内容',
        appName: '微信',
        packageName: 'com.tencent.mm',
        postedAt: 1766700000500,
      }),
    );
    getDb()
      .prepare("UPDATE device_archives SET expires_at = ? WHERE archive_uid = 'order-exp'")
      .run(Date.now() - 1000);
    const reupload = await post(
      '/api/account/devices/archive',
      signArchive(device, 'order-exp', {
        title: '新内容',
        body: '新内容',
        appName: '微信',
        packageName: 'com.tencent.mm',
        postedAt: 1766700004000,
      }),
    );
    expect(reupload.status).toBe(200);
    expect(reupload.body).toMatchObject({ stored: true, duplicate: false });
    expect(reupload.body.expiresAt).toBeGreaterThan(Date.now());
    const row = getDb()
      .prepare("SELECT payload_enc FROM device_archives WHERE archive_uid = 'order-exp'")
      .get();
    expect(row).toBeTruthy();
  });
});

describe('同账号快捷发信 / 快捷 L1', () => {
  test('message 需目标授权发送端；设备轮询/回传结果、幂等终态与跨账号隔离', async () => {
    const user = await registerAccount('quick');
    const sender = registerDevice('发送机');
    const target = registerDevice('目标机');
    await bindDevice(user.agent, user.account.id, sender);
    await bindDevice(user.agent, user.account.id, target);

    const denied = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'message',
      text: '你好',
    });
    expect(denied.status).toBe(403);
    expect(denied.body.error).toBe('target_not_authorized');

    approveGrant(target, sender, 'L1');
    const created = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'message',
      text: '你好，目标机',
    });
    expect(created.status).toBe(200);
    const reqId = created.body.request.id;
    expect(created.body.request).toMatchObject({
      kind: 'message',
      payload: { text: '你好，目标机' },
      status: 'pending',
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
    });

    const poll = await post(
      '/api/account/devices/requests/poll',
      signPoll(sender, 'fnthink-account-requests-poll-v1'),
    );
    expect(poll.status).toBe(200);
    expect(poll.body.requests).toHaveLength(1);
    expect(poll.body.requests[0]).toMatchObject({
      id: reqId,
      kind: 'message',
      targetAddressCode: target.addressCode,
      payload: { text: '你好，目标机' },
    });
    const emptyPoll = await post(
      '/api/account/devices/requests/poll',
      signPoll(target, 'fnthink-account-requests-poll-v1'),
    );
    expect(emptyPoll.body.requests).toHaveLength(0);

    const result = await post(
      `/api/account/devices/requests/${reqId}/result`,
      signResult(sender, reqId, 'completed', { delivered: true }),
    );
    expect(result.status).toBe(200);
    expect(result.body.request).toMatchObject({ status: 'completed', result: { delivered: true } });
    const duplicate = await post(
      `/api/account/devices/requests/${reqId}/result`,
      signResult(sender, reqId, 'completed', { delivered: true }),
    );
    expect(duplicate.status).toBe(409);
    expect(duplicate.body.error).toBe('request_already_finished');

    const list = await user.agent.get('/api/account/requests').set('X-Forwarded-For', newIp());
    expect(list.status).toBe(200);
    expect(list.body.requests[0]).toMatchObject({ id: reqId, status: 'completed' });

    // 另一账号无法使用别人的设备发起，也看不到请求。
    const other = await registerAccount('quickother');
    const otherDevice = registerDevice('别家机');
    await bindDevice(other.agent, other.account.id, otherDevice);
    const cross = await postAgent(other.agent, '/api/account/requests', {
      senderAddressCode: otherDevice.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'message',
      text: 'x',
    });
    expect(cross.status).toBe(404);
    const otherList = await other.agent
      .get('/api/account/requests')
      .set('X-Forwarded-For', newIp());
    expect(otherList.body.requests).toHaveLength(0);
    expect(
      (
        await post(
          '/api/account/devices/requests/poll',
          signPoll(otherDevice, 'fnthink-account-requests-poll-v1'),
        )
      ).body.requests,
    ).toHaveLength(0);
  });

  test('l1 仅接受契约 L1 词表；须先配对授权且目标开启 sameAccountL1 附加开关（不豁免配对）；失败回传带 errorCode', async () => {
    const user = await registerAccount('quickl1');
    const sender = registerDevice('L1 发送机');
    const target = registerDevice('L1 目标机');
    await bindDevice(user.agent, user.account.id, sender);
    await bindDevice(user.agent, user.account.id, target, { sameAccountL1: false });

    // 未配对 + 附加开关关：403
    const denied = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'l1',
      item: 'battery:get',
    });
    expect(denied.status).toBe(403);
    expect(denied.body.error).toBe('target_not_authorized');
    const badItem = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'l1',
      item: 'app:launch',
    });
    expect(badItem.status).toBe(400);
    expect(badItem.body.error).toBe('invalid_request_payload');

    // 未配对 + 附加开关开：仍 403（S7 选项 A：sameAccountL1 绝不豁免配对）
    await bindDevice(user.agent, user.account.id, target, { sameAccountL1: true });
    const unpairedQuickOn = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'l1',
      item: 'battery:get',
    });
    expect(unpairedQuickOn.status).toBe(403);
    expect(unpairedQuickOn.body.error).toBe('target_not_authorized');

    // 已配对授权但附加开关关闭：403（证明 sameAccountL1 仍是有效的附加开关）
    approveGrant(target, sender, 'L1');
    await bindDevice(user.agent, user.account.id, target, { sameAccountL1: false });
    const pairedSwitchOff = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'l1',
      item: 'battery:get',
    });
    expect(pairedSwitchOff.status).toBe(403);
    expect(pairedSwitchOff.body.error).toBe('target_not_authorized');

    // 已配对授权 + 附加开关开启：200 放行
    await bindDevice(user.agent, user.account.id, target, { sameAccountL1: true });
    const allowed = await postAgent(user.agent, '/api/account/requests', {
      senderAddressCode: sender.addressCode,
      targetAddressCode: target.addressCode,
      kind: 'l1',
      item: 'battery:get',
    });
    expect(allowed.status).toBe(200);
    expect(allowed.body.request.payload).toEqual({ item: 'battery:get' });

    const poll = await post(
      '/api/account/devices/requests/poll',
      signPoll(sender, 'fnthink-account-requests-poll-v1'),
    );
    expect(poll.body.requests[0].payload).toEqual({ item: 'battery:get' });
    const failed = await post(
      `/api/account/devices/requests/${allowed.body.request.id}/result`,
      signResult(sender, allowed.body.request.id, 'failed', {}, 'target_offline'),
    );
    expect(failed.status).toBe(200);
    expect(failed.body.request).toMatchObject({ status: 'failed', errorCode: 'target_offline' });
  });
});

describe('可信设备确认', () => {
  test('可信设备登记签名校验；非可信设备不能轮询；敏感操作 428→设备批准→消费重试；拒绝与无设备回退', async () => {
    const user = await registerAccount('trust');
    const device = registerDevice('可信手机');
    await bindDevice(user.agent, user.account.id, device);

    const badSig = signTrust(device, true);
    badSig.signature = signTrust(device, false).signature;
    expect((await post('/api/account/devices/trust', badSig)).status).toBe(401);
    const notTrustedPoll = await post('/api/account/devices/confirmations/poll', signPoll(device));
    expect(notTrustedPoll.status).toBe(403);
    expect(notTrustedPoll.body.error).toBe('trusted_device_required');

    const trusted = await post('/api/account/devices/trust', signTrust(device, true));
    expect(trusted.status).toBe(200);
    expect(trusted.body).toMatchObject({ role: 'trusted', trusted: true });
    const devices = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(devices.body.devices[0].role).toBe('trusted');

    // 已绑定可信设备更新绑定开关（如开归档 / 改别名）不得把 trusted 悄悄降回 owner。
    const rebound = await bindDevice(user.agent, user.account.id, device, {
      alias: '改名后的可信手机',
      archiveEnabled: true,
    });
    expect(rebound.role).toBe('trusted');
    expect(rebound.archiveEnabled).toBe(true);
    const devicesAfterRebind = await user.agent
      .get('/api/account/devices')
      .set('X-Forwarded-For', newIp());
    expect(devicesAfterRebind.body.devices[0].role).toBe('trusted');

    // 密码修改触发 428
    const first = await postAgent(user.agent, '/api/account/password/change', {
      currentPassword: STRONG_PASSWORD,
      newPassword: 'N3w!Passw0rd',
    });
    expect(first.status).toBe(428);
    expect(first.body.error).toBe('trusted_confirmation_required');
    const confirmId = first.body.confirmationId;
    expect(typeof confirmId).toBe('string');
    const status = await user.agent
      .get(`/api/account/confirmations/${confirmId}`)
      .set('X-Forwarded-For', newIp());
    expect(status.status).toBe(200);
    expect(status.body.confirmation.status).toBe('pending');

    const pending = await post('/api/account/devices/confirmations/poll', signPoll(device));
    expect(pending.status).toBe(200);
    expect(pending.body.confirmations).toHaveLength(1);
    expect(pending.body.confirmations[0]).toMatchObject({
      id: confirmId,
      action: 'password_change',
      summary: '修改账号密码',
    });
    const rejected = await post(
      `/api/account/devices/confirmations/${confirmId}/decide`,
      signDecision(device, confirmId, 'reject'),
    );
    expect(rejected.status).toBe(200);
    expect(rejected.body.confirmation.status).toBe('rejected');
    const retryRejected = await postAgent(user.agent, '/api/account/password/change', {
      currentPassword: STRONG_PASSWORD,
      newPassword: 'N3w!Passw0rd',
      confirmationId: confirmId,
    });
    expect(retryRejected.status).toBe(403);
    expect(retryRejected.body.error).toBe('trusted_confirmation_rejected');

    // 再发起一次，设备批准后带 confirmationId 重试成功；同一确认不能复用。
    const second = await postAgent(user.agent, '/api/account/password/change', {
      currentPassword: STRONG_PASSWORD,
      newPassword: 'N3w!Passw0rd',
    });
    expect(second.status).toBe(428);
    const secondId = second.body.confirmationId;
    const poll2 = await post('/api/account/devices/confirmations/poll', signPoll(device));
    expect(poll2.body.confirmations.map((c) => c.id)).toContain(secondId);
    const approved = await post(
      `/api/account/devices/confirmations/${secondId}/decide`,
      signDecision(device, secondId, 'approve'),
    );
    expect(approved.status).toBe(200);
    expect(approved.body.confirmation.status).toBe('approved');
    const retryOk = await postAgent(user.agent, '/api/account/password/change', {
      currentPassword: STRONG_PASSWORD,
      newPassword: 'N3w!Passw0rd',
      confirmationId: secondId,
    });
    expect(retryOk.status).toBe(200);
    const reused = await postAgent(user.agent, '/api/account/password/change', {
      currentPassword: 'N3w!Passw0rd',
      newPassword: 'Th1rd!Passw0rd',
      confirmationId: secondId,
    });
    expect(reused.status).toBe(400);
    expect(reused.body.error).toBe('trusted_confirmation_invalid');

    // 取消可信设备后，账号回到无 trusted 设备模式，敏感操作直接执行。
    const untrust = await post('/api/account/devices/trust', signTrust(device, false));
    expect(untrust.status).toBe(200);
    expect(untrust.body.role).toBe('owner');
    const direct = await postAgent(user.agent, '/api/account/export', {
      password: 'N3w!Passw0rd',
    });
    expect(direct.status).toBe(200);
    expect(direct.body.ok).toBe(true);
  });

  test('导出/注销等其他敏感操作也走可信确认；确认跨账号不可查', async () => {
    const user = await registerAccount('trustexp');
    const device = registerDevice('可信二机');
    await bindDevice(user.agent, user.account.id, device);
    await post('/api/account/devices/trust', signTrust(device, true));

    const exp = await postAgent(user.agent, '/api/account/export', { password: STRONG_PASSWORD });
    expect(exp.status).toBe(428);
    expect(exp.body.action).toBe('account_export');
    expect(exp.body.summary).toBe('导出账号数据');
    const id = exp.body.confirmationId;
    const other = await registerAccount('trustother');
    const peek = await other.agent
      .get(`/api/account/confirmations/${id}`)
      .set('X-Forwarded-For', newIp());
    expect(peek.status).toBe(404);

    const otherDevice = registerDevice('别家可信');
    await bindDevice(other.agent, other.account.id, otherDevice);
    await post('/api/account/devices/trust', signTrust(otherDevice, true));
    const crossDecide = await post(
      `/api/account/devices/confirmations/${id}/decide`,
      signDecision(otherDevice, id, 'approve'),
    );
    expect(crossDecide.status).toBe(404);

    const del = await postAgent(user.agent, '/api/account/delete', {
      password: STRONG_PASSWORD,
      confirm: user.username,
    });
    expect(del.status).toBe(428);
    expect(del.body.action).toBe('account_delete');
    expect(del.body.summary).toBe(`注销账号 ${user.username}`);
  });
});

describe('登录通知', () => {
  test('密码登录与 2FA 登录成功发登录提醒邮件，失败不发', async () => {
    const user = await registerAccount('loginmail');
    outbox.length = 0;

    const bad = await request(app)
      .post('/api/account/login')
      .set('X-Forwarded-For', newIp())
      .set('User-Agent', 'NoticeTest/1.0')
      .send({ identifier: user.email, password: 'WrongPassw0rd!' });
    expect(bad.status).toBe(401);
    expect(outbox.length).toBe(0);

    const ok = await request(app)
      .post('/api/account/login')
      .set('X-Forwarded-For', newIp())
      .set('User-Agent', 'NoticeTest/1.0')
      .send({ identifier: user.email, password: STRONG_PASSWORD });
    expect(ok.status).toBe(200);
    expect(outbox.length).toBe(1);
    expect(outbox[0].message.to).toBe(user.email);
    expect(outbox[0].message.subject).toContain('登录提醒');
    expect(outbox[0].message.text).toContain('IP：');
    expect(outbox[0].message.text).toContain('NoticeTest/1.0');

    const { secret } = await enableTotp(user.agent);
    outbox.length = 0;
    const challenge = await post('/api/account/login', {
      identifier: user.email,
      password: STRONG_PASSWORD,
    });
    expect(challenge.status).toBe(200);
    expect(challenge.body.twoFactorRequired).toBe(true);
    expect(outbox.length).toBe(0);
    const login2fa = await post('/api/account/login/2fa', {
      challengeToken: challenge.body.challengeToken,
      code: totpCode(secret),
    });
    expect(login2fa.status).toBe(200);
    expect(outbox.length).toBe(1);
    expect(outbox[0].message.subject).toContain('登录提醒');
  });
});
