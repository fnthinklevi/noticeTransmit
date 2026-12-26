'use strict';

// 账号体系二期：账号数据导出、自助注销与清理范围、设备绑定撤销与重新绑定。
// mock SMTP 捕获外发邮件；设备使用临时生成的 Ed25519 密钥注册到 fnthink 设备表。

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-lifecycle-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-account-lifecycle', 10);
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
const { getDb } = require('../lib/account/db');
const { loadContract, assertSupported } = require('../lib/fnthink/contract');
const devicestore = require('../lib/fnthink/devicestore');

const contract = assertSupported(loadContract());
const STRONG_PASSWORD = 'Str0ng!Passw0rd';
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const usedDeviceCodes = new Set();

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
function nextIdentity(prefix = 'life') {
  userCounter += 1;
  const tag = `${Date.now().toString(36)}${userCounter}`;
  return {
    username: `${prefix}_${tag}`.slice(0, 24),
    email: `${prefix}.${tag}@example.test`,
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
    password: STRONG_PASSWORD,
  };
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
      out.push((value >>> (bits - 8)) & 0xff);
      bits -= 8;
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

async function enableTotp(user) {
  const setup = await user.agent
    .post('/api/account/totp/setup')
    .set('X-Forwarded-For', newIp())
    .send({});
  expect(setup.status).toBe(200);
  const secret = setup.body.secret;
  const enable = await user.agent
    .post('/api/account/totp/enable')
    .set('X-Forwarded-For', newIp())
    .send({ code: totpCode(secret) });
  expect(enable.status).toBe(200);
  expect(enable.body.recoveryCodes).toHaveLength(8);
  return { secret, recoveryCodes: enable.body.recoveryCodes };
}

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

function registerDevice(name) {
  const addressCode = newDeviceCode();
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const der = publicKey.export({ type: 'spki', format: 'der' });
  const rawBase64 = der.subarray(der.length - 32).toString('base64');
  const devices = devicestore.loadDevices();
  devicestore.registerDevice(
    contract,
    devices,
    { addressCode, publicKey: rawBase64, name: name || '测试设备' },
    Date.now(),
  );
  devicestore.saveDevices(devices);
  return { addressCode, privateKey };
}

function signBind(accountId, device, opts = {}) {
  const statusVisible = opts.statusVisible === undefined ? true : opts.statusVisible;
  const alias = opts.alias === undefined ? '' : opts.alias;
  const nonce = `n-${crypto.randomBytes(12).toString('hex')}`;
  const ts = Math.floor(Date.now() / 1000);
  const signedText = [
    'fnthink-account-bind-v1',
    accountId,
    device.addressCode,
    statusVisible ? '1' : '0',
    '0',
    '0',
    alias,
    nonce,
    String(ts),
  ].join('\n');
  return {
    body: {
      addressCode: device.addressCode,
      alias,
      statusVisible,
      sameAccountL1: false,
      archiveEnabled: false,
      nonce,
      ts,
      signature: crypto
        .sign(null, Buffer.from(signedText, 'utf8'), device.privateKey)
        .toString('base64'),
    },
  };
}

async function bindDevice(user, device, opts = {}) {
  const { body } = signBind(user.account.id, device, opts);
  return user.agent.post('/api/account/devices/bind').set('X-Forwarded-For', newIp()).send(body);
}

function signStatus(device, status) {
  const sorted = {};
  for (const key of Object.keys(status).sort()) sorted[key] = status[key];
  const json = JSON.stringify(sorted);
  const hash = crypto.createHash('sha256').update(json, 'utf8').digest('hex');
  const nonce = `s-${crypto.randomBytes(12).toString('hex')}`;
  const ts = Math.floor(Date.now() / 1000);
  const signedText = [
    'fnthink-account-status-v1',
    device.addressCode,
    hash,
    nonce,
    String(ts),
  ].join('\n');
  return {
    addressCode: device.addressCode,
    status,
    nonce,
    ts,
    signature: crypto
      .sign(null, Buffer.from(signedText, 'utf8'), device.privateKey)
      .toString('base64'),
  };
}

function rowCount(table, accountId) {
  const column = table === 'accounts' ? 'id' : 'account_id';
  return getDb().prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE ${column} = ?`).get(accountId).n;
}

beforeEach(() => {
  outbox = [];
});

describe('账号数据导出', () => {
  test('未登录 401；错误密码 400 invalid_credentials 并写失败审计', async () => {
    expect((await post('/api/account/export', { password: STRONG_PASSWORD })).status).toBe(401);
    const user = await registerAccount('expbad');
    const res = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: 'Wrong!Password1' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_credentials');
    const audits = getDb()
      .prepare('SELECT event FROM audit_log WHERE account_id = ?')
      .all(user.account.id)
      .map((r) => r.event);
    expect(audits).toContain('account_export_failed');
    expect(audits).not.toContain('account_exported');
  });

  test('密码校验通过后导出账号信息、绑定设备与必要审计；不含密钥/哈希/token；写导出审计与附件头', async () => {
    const user = await registerAccount('exp');
    const device = registerDevice('主力机');
    expect((await bindDevice(user, device, { alias: '书房手机' })).status).toBe(200);

    const res = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD });
    expect(res.status).toBe(200);
    expect(res.headers['content-disposition']).toMatch(
      /attachment; filename="fnthink-account-export-\d{8}\.json"/,
    );
    expect(res.headers['cache-control']).toMatch(/no-store/);
    expect(res.body.ok).toBe(true);
    expect(res.body.account).toMatchObject({
      id: user.account.id,
      username: user.username,
      email: user.email,
      totpEnabled: false,
    });
    expect(res.body.devices).toHaveLength(1);
    expect(res.body.devices[0]).toMatchObject({
      addressCode: device.addressCode,
      alias: '书房手机',
      statusVisible: true,
    });
    expect(res.body.auditEvents.some((e) => e.event === 'account_exported')).toBe(true);
    expect(res.body.auditEvents.some((e) => e.event === 'device_bound')).toBe(true);
    const auditText = JSON.stringify(res.body.auditEvents);
    expect(auditText).not.toMatch(/password_hash|totp_secret|token_hash|session_hash/i);
    // 审计导出字段不包含 IP / User-Agent
    const firstAuditKeys = Object.keys(res.body.auditEvents[0]).sort();
    expect(firstAuditKeys).toEqual(['createdAt', 'detail', 'event']);

    const raw = JSON.stringify(res.body);
    expect(raw).not.toMatch(/password_hash|totp_secret_enc|totp_pending_enc|token_hash|code_hash/);
    // 导出不应影响当前会话
    expect((await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      200,
    );
  });

  test('启用 TOTP 后导出需要动态码/恢复码；恢复码一次性消费；失效 TOTP 配置返回 503', async () => {
    const user = await registerAccount('exp2fa');
    const { secret, recoveryCodes } = await enableTotp(user);

    const missing = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD });
    expect(missing.status).toBe(400);
    expect(missing.body.error).toBe('invalid_2fa_code');

    const withTotp = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, code: totpCode(secret) });
    expect(withTotp.status).toBe(200);
    expect(withTotp.body.account.totpEnabled).toBe(true);

    const withRecovery = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, code: recoveryCodes[0] });
    expect(withRecovery.status).toBe(200);
    const reused = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, code: recoveryCodes[0] });
    expect(reused.status).toBe(400);
    expect(reused.body.error).toBe('invalid_2fa_code');

    process.env.ENCRYPTION_KEY = 'short';
    const noKey = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, code: totpCode(secret) });
    expect(noKey.status).toBe(503);
    expect(noKey.body.error).toBe('encryption_key_missing');
    process.env.ENCRYPTION_KEY = 'd'.repeat(64);
  });
});

describe('自助注销账号', () => {
  test('未登录 401；确认文案/密码/2FA 校验失败均不注销账号', async () => {
    expect(
      (await post('/api/account/delete', { password: STRONG_PASSWORD, confirm: 'nobody' })).status,
    ).toBe(401);
    const user = await registerAccount('delbad');
    const { secret } = await enableTotp(user);

    const badConfirm = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, code: totpCode(secret), confirm: 'wrong-name' });
    expect(badConfirm.status).toBe(400);
    expect(badConfirm.body.error).toBe('invalid_confirm');

    const badPassword = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: 'Wrong!Password1', code: totpCode(secret), confirm: user.username });
    expect(badPassword.status).toBe(400);
    expect(badPassword.body.error).toBe('invalid_credentials');

    const missing2fa = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, confirm: user.username });
    expect(missing2fa.status).toBe(400);
    expect(missing2fa.body.error).toBe('invalid_2fa_code');

    expect(rowCount('accounts', user.account.id)).toBe(1);
    expect((await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      200,
    );
  });

  test('注销成功：撤销设备绑定、删快照/会话/恢复码/邮箱 token/风控，保留审计；设备可被重新绑定；发注销通知邮件', async () => {
    const user = await registerAccount('del');
    const { secret } = await enableTotp(user);
    const device = registerDevice('待解绑设备');
    expect((await bindDevice(user, device, { statusVisible: true })).status).toBe(200);
    const statusRes = await post(
      '/api/account/devices/status',
      signStatus(device, { batteryLevel: 80 }),
    );
    expect(statusRes.status).toBe(200);
    expect(statusRes.body.stored).toBe(true);

    // 造一些附属记录：额外邮箱 token、登录风控、验证码消费记录、另一个 challenge
    const db = getDb();
    const now = Date.now();
    db.prepare(
      'INSERT INTO email_tokens (account_id, purpose, token_hash, expires_at, created_at) VALUES (?, ?, ?, ?, ?)',
    ).run(user.account.id, 'reset', `extra-${user.account.id}`, now + 60000, now);
    db.prepare(
      'INSERT INTO login_risk (bucket, failures, window_started_at, locked_until, updated_at) VALUES (?, ?, ?, ?, ?)',
    ).run(`id:${user.email}`, 2, now, null, now);
    db.prepare(
      'INSERT INTO login_risk (bucket, failures, window_started_at, locked_until, updated_at) VALUES (?, ?, ?, ?, ?)',
    ).run(`id:${user.username}`, 2, now, null, now);
    db.prepare(
      'INSERT INTO captcha_tokens (token_hash, kind, expires_at, created_at) VALUES (?, ?, ?, ?)',
    ).run(`captcha-${user.account.id}`, 'register', now + 60000, now);
    db.prepare('UPDATE captcha_tokens SET consumed_at = ? WHERE token_hash = ?').run(
      now,
      `captcha-${user.account.id}`,
    );
    db.prepare(
      'INSERT INTO login_challenges (account_id, token_hash, expires_at, created_at) VALUES (?, ?, ?, ?)',
    ).run(user.account.id, `challenge-${user.account.id}`, now + 60000, now);

    outbox = [];
    const res = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, code: totpCode(secret), confirm: user.username });
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ ok: true, deleted: true, devicesRevoked: 1 });
    const setCookie = String(res.headers['set-cookie'] || '');
    expect(setCookie).toMatch(/fn_account_sid=;/);
    expect(setCookie).toMatch(/Max-Age=0/i);

    for (const table of [
      'accounts',
      'sessions',
      'email_tokens',
      'login_challenges',
      'recovery_codes',
      'account_devices',
    ]) {
      expect(rowCount(table, user.account.id)).toBe(0);
    }
    expect(
      db
        .prepare('SELECT COUNT(*) AS n FROM device_status_latest WHERE account_id = ?')
        .get(user.account.id).n,
    ).toBe(0);
    expect(
      db
        .prepare('SELECT COUNT(*) AS n FROM login_risk WHERE bucket IN (?, ?)')
        .get(`id:${user.email}`, `id:${user.username}`).n,
    ).toBe(0);
    expect(
      db
        .prepare('SELECT COUNT(*) AS n FROM captcha_tokens WHERE token_hash = ?')
        .get(`captcha-${user.account.id}`).n,
    ).toBe(0);
    const audits = db
      .prepare('SELECT event FROM audit_log WHERE account_id = ?')
      .all(user.account.id)
      .map((r) => r.event);
    expect(audits).toContain('account_deleted');
    expect(audits).toContain('device_bound');

    // 会话已失效，旧密码无法再登录；重复注销统一 401
    const me = await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp());
    expect(me.status).toBe(401);
    const login = await post('/api/account/login', {
      identifier: user.email,
      password: STRONG_PASSWORD,
    });
    expect(login.status).toBe(401);
    expect(login.body.error).toBe('invalid_credentials');
    const again = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, confirm: user.username });
    expect(again.status).toBe(401);
    expect(again.body.error).toBe('unauthorized');

    // 注销通知邮件（best-effort）
    expect(outbox.some((m) => m.message.to === user.email && /注销/.test(m.message.subject))).toBe(
      true,
    );

    // 设备仍登记在设备表，解除绑定后可被另一个账号绑定
    const user2 = await registerAccount('del2');
    const rebind = await bindDevice(user2, device);
    expect(rebind.status).toBe(200);
    expect(rebind.body.device.addressCode).toBe(device.addressCode);
  });

  test('注销时设备绑定按未撤销数量计数；已解绑设备不计入 devicesRevoked', async () => {
    const user = await registerAccount('delcount');
    const device = registerDevice('已解绑设备');
    expect((await bindDevice(user, device)).status).toBe(200);
    expect(
      (
        await user.agent
          .delete(`/api/account/devices/${device.addressCode}`)
          .set('X-Forwarded-For', newIp())
      ).status,
    ).toBe(200);
    const res = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, confirm: user.username.toUpperCase() });
    expect(res.status).toBe(200);
    expect(res.body.devicesRevoked).toBe(0);
  });
});
