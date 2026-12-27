'use strict';

// 设备状态上报间隔自定义：云端按设备存配置，网页/已登录 App 可改，设备上报与轮询响应下发新间隔；
// 数据库只向前兼容增量补列（老库不带 status_report_interval_sec 时自动补默认值 60，不丢历史行）。

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const { spawnSync } = require('child_process');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-report-interval-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-report-interval', 10);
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

function post(pathname, body, ip) {
  return request(app)
    .post(pathname)
    .set('X-Forwarded-For', ip || newIp())
    .send(body === undefined ? {} : body);
}

function tokenFromMail(entry, param) {
  const text = `${(entry && entry.message && entry.message.text) || ''}\n${(entry && entry.message && entry.message.html) || ''}`;
  const match = text.match(new RegExp(`account\\.html\\?${param}=([A-Za-z0-9_%.-]+)`));
  return match ? decodeURIComponent(match[1]) : null;
}

let userCounter = 0;
async function registerAccount(prefix = 'ri') {
  userCounter += 1;
  const tag = `${Date.now().toString(36)}${userCounter}`;
  const username = `${prefix}_${tag}`.slice(0, 24);
  const email = `${prefix}.${tag}@example.test`;
  const reg = await post('/api/account/register', { username, email, password: STRONG_PASSWORD });
  expect(reg.status).toBe(201);
  const mail = outbox[outbox.length - 1];
  const verifyToken = tokenFromMail(mail, 'verify');
  const agent = request.agent(app);
  const verified = await agent
    .post('/api/account/verify-email')
    .set('X-Forwarded-For', newIp())
    .send({ token: verifyToken });
  expect(verified.status).toBe(200);
  outbox = [];
  return { agent, account: verified.body.account };
}

function newDeviceCode() {
  const bytes = crypto.randomBytes(18);
  let code = '';
  for (let i = 0; i < 18; i += 1) code += CROCKFORD[bytes[i] % CROCKFORD.length];
  return code;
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

function registerDevice(name = '测试手机') {
  const addressCode = newDeviceCode();
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const der = publicKey.export({ type: 'spki', format: 'der' });
  const rawBase64 = der.subarray(der.length - 32).toString('base64');
  const devices = devicestore.loadDevices();
  devicestore.registerDevice(
    contract,
    devices,
    { addressCode, publicKey: rawBase64, name },
    Date.now(),
  );
  devicestore.saveDevices(devices);
  return { addressCode, privateKey };
}

async function bindDevice(agent, accountId, device) {
  const ts = nowSec();
  const n = nonce();
  const alias = '我的测试机';
  const signedText = [
    'fnthink-account-bind-v1',
    accountId,
    device.addressCode,
    '1',
    '0',
    '0',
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
      statusVisible: true,
      sameAccountL1: false,
      archiveEnabled: false,
      nonce: n,
      ts,
      signature: signText(signedText, device.privateKey),
    });
  expect(res.status).toBe(200);
  return res;
}

function signStatus(device, status) {
  const sorted = {};
  for (const key of Object.keys(status).sort()) sorted[key] = status[key];
  const hash = crypto.createHash('sha256').update(JSON.stringify(sorted), 'utf8').digest('hex');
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

function signPoll(device) {
  const n = nonce();
  const ts = nowSec();
  const signedText = ['fnthink-account-requests-poll-v1', device.addressCode, n, String(ts)].join(
    '\n',
  );
  return {
    addressCode: device.addressCode,
    nonce: n,
    ts,
    signature: signText(signedText, device.privateKey),
  };
}

describe('设备状态上报间隔自定义', () => {
  test('默认 60 秒；PATCH 合法间隔生效并在列表、状态上报与快捷轮询响应中下发', async () => {
    const user = await registerAccount();
    const device = registerDevice();
    const bound = await bindDevice(user.agent, user.account.id, device);
    expect(bound.body.device.reportIntervalSec).toBe(60);

    // 未登录拒绝
    expect(
      (
        await request(app)
          .patch(`/api/account/devices/${device.addressCode}/report-interval`)
          .set('X-Forwarded-For', newIp())
          .send({ reportIntervalSec: 300 })
      ).status,
    ).toBe(401);

    for (const sec of [30, 45, 300, 1800, 3600, 60]) {
      const res = await user.agent
        .patch(`/api/account/devices/${device.addressCode}/report-interval`)
        .set('X-Forwarded-For', newIp())
        .send({ reportIntervalSec: sec });
      expect(res.status).toBe(200);
      expect(res.body).toMatchObject({
        ok: true,
        addressCode: device.addressCode,
        reportIntervalSec: sec,
      });
    }

    // 非整分钟间隔原样保留；别名改名不影响间隔
    await user.agent
      .patch(`/api/account/devices/${device.addressCode}/report-interval`)
      .set('X-Forwarded-For', newIp())
      .send({ reportIntervalSec: 45 });
    const aliasRes = await user.agent
      .patch(`/api/account/devices/${device.addressCode}`)
      .set('X-Forwarded-For', newIp())
      .send({ alias: '改名后备注' });
    expect(aliasRes.status).toBe(200);

    const list = await user.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].reportIntervalSec).toBe(45);
    expect(list.body.devices[0].alias).toBe('改名后备注');

    const statusRes = await post(
      '/api/account/devices/status',
      signStatus(device, { batteryLevel: 77 }),
    );
    expect(statusRes.status).toBe(200);
    expect(statusRes.body).toMatchObject({ ok: true, stored: true, reportIntervalSec: 45 });

    const pollRes = await post('/api/account/devices/requests/poll', signPoll(device));
    expect(pollRes.status).toBe(200);
    expect(pollRes.body.reportIntervalSec).toBe(45);

    // 重新绑定保留原间隔
    await bindDevice(user.agent, user.account.id, device);
    const afterRebind = await user.agent
      .get('/api/account/devices')
      .set('X-Forwarded-For', newIp());
    expect(afterRebind.body.devices[0].reportIntervalSec).toBe(45);

    // 低频用户设置写入审计
    const auditRow = getDb()
      .prepare(
        "SELECT detail FROM audit_log WHERE account_id = ? AND event = 'device_report_interval_updated' ORDER BY id DESC LIMIT 1",
      )
      .get(user.account.id);
    expect(auditRow).toBeTruthy();
    expect(JSON.parse(auditRow.detail).reportIntervalSec).toBe(45);
  });

  test('非法间隔（越界、非整数、类型错误）统一 400 invalid_report_interval，不影响原值；他人设备返回 404', async () => {
    const userA = await registerAccount('a');
    const userB = await registerAccount('b');
    const device = registerDevice();
    await bindDevice(userA.agent, userA.account.id, device);

    for (const bad of [0, 29, 3601, -30, 60.5, '60', 'abc', null, undefined, true, {}]) {
      const res = await userA.agent
        .patch(`/api/account/devices/${device.addressCode}/report-interval`)
        .set('X-Forwarded-For', newIp())
        .send({ reportIntervalSec: bad });
      expect(res.status).toBe(400);
      expect(res.body.error).toBe('invalid_report_interval');
      expect(res.body.message).toBe('上报间隔需为 30 到 3600 秒之间的整数');
    }

    const other = await userB.agent
      .patch(`/api/account/devices/${device.addressCode}/report-interval`)
      .set('X-Forwarded-For', newIp())
      .send({ reportIntervalSec: 120 });
    expect(other.status).toBe(404);
    expect(other.body.error).toBe('device_not_bound');

    const list = await userA.agent.get('/api/account/devices').set('X-Forwarded-For', newIp());
    expect(list.body.devices[0].reportIntervalSec).toBe(60);
  });

  test('老库增量迁移：缺列的老表自动补 status_report_interval_sec=60，历史行与数据保留', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-ri-migrate-'));
    try {
      const seed = new (require('node:sqlite').DatabaseSync)(path.join(tmpDir, 'account.sqlite'));
      // 建全 SCHEMA 再删掉该列模拟旧版本库太绕，直接跑 SCHEMA 前先建同名表即可跳过建表。
      seed.exec(`CREATE TABLE account_devices (
        account_id TEXT NOT NULL, address_code TEXT NOT NULL, display_name TEXT NOT NULL DEFAULT '',
        role TEXT NOT NULL DEFAULT 'owner', status_visible INTEGER NOT NULL DEFAULT 1,
        same_account_l1 INTEGER NOT NULL DEFAULT 0, archive_enabled INTEGER NOT NULL DEFAULT 0,
        bound_at INTEGER NOT NULL, bound_by TEXT, revoked_at INTEGER, PRIMARY KEY (account_id, address_code)
      );`);
      seed.exec(
        "INSERT INTO account_devices (account_id, address_code, display_name, bound_at) VALUES ('acct-old', 'CODEOLD123456789A', '旧手机', 1700000000000)",
      );
      seed.close();

      const script = [
        "const { getDb, closeDb } = require('./lib/account/db');",
        'const db = getDb();',
        "const cols = db.prepare('PRAGMA table_info(account_devices)').all().map(c => c.name);",
        "const row = db.prepare('SELECT * FROM account_devices WHERE address_code = ?').get('CODEOLD123456789A');",
        "process.stdout.write(JSON.stringify({ has: cols.includes('status_report_interval_sec'), val: row.status_report_interval_sec, alias: row.display_name }));",
        'closeDb();',
      ].join('\n');
      const out = spawnSync(process.execPath, ['-e', script], {
        cwd: path.join(__dirname, '..'),
        env: {
          ...process.env,
          ACCOUNT_DATA_DIR: tmpDir,
          ACCOUNT_DB_FILE: path.join(tmpDir, 'account.sqlite'),
          DATA_DIR: tmpDir,
        },
        encoding: 'utf8',
      });
      expect(out.status).toBe(0);
      expect(JSON.parse(out.stdout)).toEqual({ has: true, val: 60, alias: '旧手机' });
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });
});
