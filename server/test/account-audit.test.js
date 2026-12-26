'use strict';

// 账号审计账本卫生：周期心跳不刷 audit_log、归档幂等不重复记审计、
// 导出 100 条安全审计窗口不被例行遥测挤出、audit_log 90 天滚动清理。

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-audit-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-account-audit', 10);
process.env.ENCRYPTION_KEY = 'e'.repeat(64);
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
const { getDb, pruneExpired } = require('../lib/account/db');

const contract = assertSupported(loadContract());
const STRONG_PASSWORD = 'Str0ng!Passw0rd';
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const usedDeviceCodes = new Set();

beforeEach(() => {
  const db = getDb();
  db.exec(
    'DELETE FROM audit_log; DELETE FROM device_archives; DELETE FROM device_status_latest; DELETE FROM bind_nonces;',
  );
  outbox.length = 0;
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
function nextIdentity(prefix = 'aud') {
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
  const verifyToken = tokenFromMail(outbox[outbox.length - 1], 'verify');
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
    { addressCode, publicKey: kp.rawBase64, name: name || '审计测试设备' },
    Date.now(),
  );
  devicestore.saveDevices(devices);
  return { addressCode, ...kp, name: name || '审计测试设备' };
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

async function bindDevice(agent, accountId, device, opts = {}) {
  const statusVisible = opts.statusVisible === undefined ? true : opts.statusVisible;
  const sameAccountL1 = false;
  const archiveEnabled = Boolean(opts.archiveEnabled);
  const alias = opts.alias === undefined ? '主力机' : opts.alias;
  const n = nonce();
  const ts = nowSec();
  const signedText = [
    'fnthink-account-bind-v1',
    accountId,
    device.addressCode,
    statusVisible ? '1' : '0',
    sameAccountL1 ? '1' : '0',
    archiveEnabled ? '1' : '0',
    alias,
    n,
    String(ts),
  ].join('\n');
  const res = await agent
    .post('/api/account/devices/bind')
    .set('X-Forwarded-For', newIp())
    .send({
      addressCode: device.addressCode,
      alias,
      statusVisible,
      sameAccountL1,
      archiveEnabled,
      nonce: n,
      ts,
      signature: signText(signedText, device.privateKey),
    });
  expect(res.status).toBe(200);
}

function signStatus(device, status) {
  const sorted = {};
  for (const key of Object.keys(status).sort()) sorted[key] = status[key];
  const json = JSON.stringify(sorted);
  const hash = crypto.createHash('sha256').update(json, 'utf8').digest('hex');
  const n = nonce();
  const ts = nowSec();
  const signedText = ['fnthink-account-status-v1', device.addressCode, hash, n, String(ts)].join(
    '\n',
  );
  return {
    addressCode: device.addressCode,
    status,
    nonce: n,
    ts,
    signature: signText(signedText, device.privateKey),
  };
}

function signArchive(device, archiveId, payload) {
  const json = JSON.stringify({
    appName: payload.appName || '',
    body: payload.body || '',
    packageName: payload.packageName || '',
    postedAt: payload.postedAt,
    title: payload.title || '',
  });
  const hash = crypto.createHash('sha256').update(json, 'utf8').digest('hex');
  const n = nonce();
  const ts = nowSec();
  const signedText = [
    'fnthink-account-archive-v1',
    device.addressCode,
    archiveId,
    hash,
    n,
    String(ts),
  ].join('\n');
  return {
    addressCode: device.addressCode,
    archiveId,
    payload,
    nonce: n,
    ts,
    signature: signText(signedText, device.privateKey),
  };
}

function auditCount(accountId) {
  return getDb().prepare('SELECT COUNT(*) AS n FROM audit_log WHERE account_id = ?').get(accountId)
    .n;
}

describe('账号审计账本卫生与导出窗口', () => {
  test('周期状态上报不写 device_status_reported 噪音，最新状态快照照常入库更新', async () => {
    const user = await registerAccount('st');
    const device = registerDevice('状态机');
    await bindDevice(user.agent, user.account.id, device, { statusVisible: true });
    const before = auditCount(user.account.id);

    const r1 = await post('/api/account/devices/status', signStatus(device, { battery: 80 }));
    const r2 = await post('/api/account/devices/status', signStatus(device, { battery: 79 }));
    expect(r1.status).toBe(200);
    expect(r2.status).toBe(200);
    expect(r2.body.stored).toBe(true);

    expect(auditCount(user.account.id)).toBe(before);
    const row = getDb()
      .prepare('SELECT status_json FROM device_status_latest WHERE address_code = ?')
      .get(device.addressCode);
    expect(row).toBeTruthy();
    expect(JSON.parse(row.status_json).battery).toBe(79);
  });

  test('归档只在非重复入库时写一条 archive_uploaded，幂等重传不重复记审计', async () => {
    const user = await registerAccount('ar');
    const device = registerDevice('归档机');
    await bindDevice(user.agent, user.account.id, device, {
      statusVisible: true,
      archiveEnabled: true,
    });
    const payload = {
      title: '标题',
      body: '正文',
      packageName: 'com.example.app',
      postedAt: Date.now(),
    };
    const first = await post(
      '/api/account/devices/archive',
      signArchive(device, 'arch-001', payload),
    );
    const second = await post(
      '/api/account/devices/archive',
      signArchive(device, 'arch-001', payload),
    );
    expect(first.status).toBe(200);
    expect(first.body.duplicate).toBe(false);
    expect(second.status).toBe(200);
    expect(second.body.duplicate).toBe(true);

    const rows = getDb()
      .prepare("SELECT event FROM audit_log WHERE account_id = ? AND event = 'archive_uploaded'")
      .all(user.account.id);
    expect(rows).toHaveLength(1);
  });

  test('/export 排除例行遥测（含历史遗留行），安全事件不被 100 条窗口挤出', async () => {
    const user = await registerAccount('ex');
    const device = registerDevice('导出机');
    await bindDevice(user.agent, user.account.id, device, { statusVisible: true });

    // 模拟旧版本库中已积累大量比安全事件更新的例行上报记录（最坏情况排在最前）。
    const db = getDb();
    const insert = db.prepare(
      'INSERT INTO audit_log (account_id, event, detail, created_at) VALUES (?, ?, ?, ?)',
    );
    const base = Date.now() + 100000;
    for (let i = 0; i < 300; i += 1) {
      insert.run(
        user.account.id,
        i % 2 === 0 ? 'device_status_reported' : 'archive_uploaded',
        '{}',
        base + i,
      );
    }

    const res = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD });
    expect(res.status).toBe(200);
    const events = res.body.auditEvents.map((e) => e.event);
    expect(events).not.toContain('device_status_reported');
    expect(events).not.toContain('archive_uploaded');
    expect(events).toContain('device_bound');
    expect(events).toContain('account_exported');
    expect(res.body.auditEvents.length).toBeLessThanOrEqual(100);
  });

  test('pruneExpired 清理 90 天前的 audit_log，保留窗口内的审计记录', () => {
    const now = Date.now();
    const db = getDb();
    const insert = db.prepare(
      'INSERT INTO audit_log (account_id, event, detail, created_at) VALUES (?, ?, ?, ?)',
    );
    insert.run('audit-keep', 'login_success', '{}', now - 10 * 24 * 60 * 60 * 1000);
    insert.run('audit-drop-91', 'login_success', '{}', now - 91 * 24 * 60 * 60 * 1000);
    insert.run('audit-drop-200', 'login_success', '{}', now - 200 * 24 * 60 * 60 * 1000);

    pruneExpired(now);

    const events = db
      .prepare('SELECT account_id FROM audit_log')
      .all()
      .map((r) => r.account_id);
    expect(events).toContain('audit-keep');
    expect(events).not.toContain('audit-drop-91');
    expect(events).not.toContain('audit-drop-200');
  });
});
