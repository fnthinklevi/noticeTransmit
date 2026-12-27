'use strict';

// 账号头像：独立表与头像版本号、上传/读取/恢复默认、校验/隔离/限流、
// 导出与注销联动、老库幂等增量迁移。

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');
const { DatabaseSync } = require('node:sqlite');
const sharp = require('sharp');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-avatar-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-account-avatar', 10);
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
const { getDb, closeDb } = require('../lib/account/db');

const STRONG_PASSWORD = 'Str0ng!Passw0rd';
let PNG_BYTES;
let PNG_BASE64;
let JPEG_BYTES;
let JPEG_BASE64;

beforeAll(async () => {
  PNG_BYTES = await sharp({
    create: { width: 64, height: 64, channels: 4, background: { r: 32, g: 122, b: 218, alpha: 1 } },
  })
    .png()
    .toBuffer();
  JPEG_BYTES = await sharp({
    create: { width: 64, height: 64, channels: 3, background: { r: 32, g: 122, b: 218 } },
  })
    .jpeg({ quality: 90 })
    .toBuffer();
  PNG_BASE64 = PNG_BYTES.toString('base64');
  JPEG_BASE64 = JPEG_BYTES.toString('base64');
});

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
function nextIdentity(prefix = 'av') {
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
  return { agent, account: verified.body.account, username: id.username, email: id.email };
}

function upload(agent, imageBase64, mime, ip) {
  return agent
    .post('/api/account/me/avatar')
    .set('X-Forwarded-For', ip || newIp())
    .send({ imageBase64, mime });
}

function authGet(agent, pathname, ip) {
  return agent.get(pathname).set('X-Forwarded-For', ip || newIp());
}

describe('账号头像 API', () => {
  test('新账号 /me 的 avatarVersion 为 0，未设置头像时 GET 返回 404 avatar_not_set', async () => {
    const user = await registerAccount('av0');
    expect(user.account.avatarVersion).toBe(0);
    expect(user.account.hasAvatar).toBe(false);
    const me = await authGet(user.agent, '/api/account/me');
    expect(me.status).toBe(200);
    expect(me.body.account.avatarVersion).toBe(0);
    expect(me.body.account.hasAvatar).toBe(false);
    const get = await authGet(user.agent, '/api/account/me/avatar');
    expect(get.status).toBe(404);
    expect(get.body.error).toBe('avatar_not_set');
    expect(get.headers['cache-control']).toMatch(/no-store/);
  });

  test('上传 PNG/JPEG 后版本递增，服务端统一重编码为 256×256 JPEG 并用响应头返回', async () => {
    const user = await registerAccount('avup');

    const first = await upload(user.agent, PNG_BASE64, 'image/png');
    expect(first.status).toBe(200);
    expect(first.body).toMatchObject({
      ok: true,
      avatarVersion: 1,
      mime: 'image/jpeg',
    });
    expect(first.body.size).toBeGreaterThan(0);
    expect(first.body.size).toBeLessThanOrEqual(65536);

    const me = await authGet(user.agent, '/api/account/me');
    expect(me.body.account.avatarVersion).toBe(1);
    expect(me.body.account.hasAvatar).toBe(true);

    const login = await post('/api/account/login', {
      identifier: user.username,
      password: STRONG_PASSWORD,
    });
    expect(login.status).toBe(200);
    expect(login.body.account).toMatchObject({ avatarVersion: 1, hasAvatar: true });

    const getPng = await authGet(user.agent, '/api/account/me/avatar');
    expect(getPng.status).toBe(200);
    expect(getPng.headers['content-type']).toContain('image/jpeg');
    expect(getPng.headers['content-length']).toBe(String(getPng.body.length));
    expect(getPng.headers.etag).toBe('"1"');
    expect(getPng.headers['x-content-type-options']).toBe('nosniff');
    expect(getPng.headers['cache-control']).toMatch(/no-store/);
    expect(getPng.body.length).toBeLessThanOrEqual(65536);
    expect(Buffer.compare(getPng.body, PNG_BYTES)).not.toBe(0);
    const firstMeta = await sharp(getPng.body).metadata();
    expect(firstMeta.format).toBe('jpeg');
    expect(firstMeta.width).toBe(256);
    expect(firstMeta.height).toBe(256);

    const second = await upload(user.agent, JPEG_BASE64, 'image/jpeg');
    expect(second.status).toBe(200);
    expect(second.body).toMatchObject({
      ok: true,
      avatarVersion: 2,
      mime: 'image/jpeg',
    });
    expect(second.body.size).toBeLessThanOrEqual(65536);

    const getJpeg = await authGet(user.agent, '/api/account/me/avatar');
    expect(getJpeg.status).toBe(200);
    expect(getJpeg.headers['content-type']).toContain('image/jpeg');
    expect(getJpeg.headers.etag).toBe('"2"');
    expect(getJpeg.body.length).toBeLessThanOrEqual(65536);
    expect(Buffer.compare(getJpeg.body, JPEG_BYTES)).not.toBe(0);
    const secondMeta = await sharp(getJpeg.body).metadata();
    expect(secondMeta.format).toBe('jpeg');
    expect(secondMeta.width).toBe(256);
    expect(secondMeta.height).toBe(256);
  });

  test('非法输入、格式/MIME 不符与超限均被拒绝', async () => {
    const user = await registerAccount('avbad');

    const missing = await user.agent
      .post('/api/account/me/avatar')
      .set('X-Forwarded-For', newIp())
      .send({});
    expect(missing.status).toBe(400);
    expect(missing.body.error).toBe('invalid_request');

    const badBase64 = await upload(user.agent, 'abc', 'image/png');
    expect(badBase64.status).toBe(400);
    expect(badBase64.body.error).toBe('invalid_avatar');

    const emptyBase64 = await upload(user.agent, '', 'image/png');
    expect(emptyBase64.status).toBe(400);
    expect(emptyBase64.body.error).toBe('invalid_avatar');

    const badMime = await upload(user.agent, PNG_BASE64, 'image/gif');
    expect(badMime.status).toBe(400);
    expect(badMime.body.error).toBe('invalid_avatar');

    const mismatch = await upload(user.agent, PNG_BASE64, 'image/jpeg');
    expect(mismatch.status).toBe(400);
    expect(mismatch.body.error).toBe('invalid_avatar');

    const upperMime = await upload(user.agent, PNG_BASE64, 'IMAGE/PNG');
    expect(upperMime.status).toBe(400);
    expect(upperMime.body.error).toBe('invalid_avatar');

    const paddedMime = await upload(user.agent, PNG_BASE64, ' image/png ');
    expect(paddedMime.status).toBe(400);
    expect(paddedMime.body.error).toBe('invalid_avatar');

    const svgBase64 = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"></svg>').toString(
      'base64',
    );
    const svg = await upload(user.agent, svgBase64, 'image/png');
    expect(svg.status).toBe(400);
    expect(svg.body.error).toBe('invalid_avatar');

    const oversized = Buffer.alloc(65537, 0);
    PNG_BYTES.copy(oversized, 0, 0, 8);
    const tooBig = await upload(user.agent, oversized.toString('base64'), 'image/png');
    expect(tooBig.status).toBe(400);
    expect(tooBig.body.error).toBe('avatar_too_large');

    const hugeBase64 = await upload(user.agent, 'A'.repeat(98305), 'image/png');
    expect(hugeBase64.status).toBe(400);
    expect(hugeBase64.body.error).toBe('avatar_too_large');

    const truncatedPng = await upload(
      user.agent,
      PNG_BYTES.subarray(0, PNG_BYTES.length - 8).toString('base64'),
      'image/png',
    );
    expect(truncatedPng.status).toBe(400);
    expect(truncatedPng.body.error).toBe('invalid_avatar');

    const truncatedJpeg = await upload(
      user.agent,
      JPEG_BYTES.subarray(0, Math.floor(JPEG_BYTES.length / 2)).toString('base64'),
      'image/jpeg',
    );
    expect(truncatedJpeg.status).toBe(400);
    expect(truncatedJpeg.body.error).toBe('invalid_avatar');

    const tooWidePng = await sharp({
      create: { width: 1025, height: 1, channels: 3, background: { r: 0, g: 0, b: 0 } },
    })
      .png()
      .toBuffer();
    const tooWide = await upload(user.agent, tooWidePng.toString('base64'), 'image/png');
    expect(tooWide.status).toBe(400);
    expect(tooWide.body.error).toBe('invalid_avatar');

    const me = await authGet(user.agent, '/api/account/me');
    expect(me.body.account.avatarVersion).toBe(0);
  });

  test('重编码丢弃 EXIF 与尾随拼接内容，非正方形图片统一居中裁剪为 256×256', async () => {
    const user = await registerAccount('avsan');
    const source = await sharp({
      create: { width: 80, height: 40, channels: 3, background: { r: 220, g: 80, b: 40 } },
    })
      .jpeg()
      .withMetadata({ orientation: 6, exif: { IFD0: { Copyright: 'avatar-secret-marker' } } })
      .toBuffer();
    expect(source.includes(Buffer.from('Exif'))).toBe(true);
    expect(source.includes(Buffer.from('avatar-secret-marker'))).toBe(true);
    const withTrailingPayload = Buffer.concat([source, Buffer.from('<script>alert(1)</script>')]);

    const uploaded = await upload(user.agent, withTrailingPayload.toString('base64'), 'image/jpeg');
    expect(uploaded.status).toBe(200);
    expect(uploaded.body).toMatchObject({ ok: true, avatarVersion: 1, mime: 'image/jpeg' });

    const fetched = await authGet(user.agent, '/api/account/me/avatar');
    expect(fetched.status).toBe(200);
    expect(fetched.body.includes(Buffer.from('avatar-secret-marker'))).toBe(false);
    expect(fetched.body.includes(Buffer.from('<script>'))).toBe(false);
    const meta = await sharp(fetched.body).metadata();
    expect(meta.format).toBe('jpeg');
    expect(meta.width).toBe(256);
    expect(meta.height).toBe(256);
    expect(meta.exif).toBeUndefined();
    expect(meta.orientation).toBeUndefined();
  });

  test('历史原样保存的 PNG 头像仍按原 MIME 与原始字节读取（兼容旧数据）', async () => {
    const user = await registerAccount('avleg');
    getDb()
      .prepare(
        'INSERT INTO account_avatars (account_id, mime, data, version, updated_at) VALUES (?, ?, ?, ?, ?)',
      )
      .run(user.account.id, 'image/png', PNG_BYTES, 1, Date.now());
    getDb().prepare('UPDATE accounts SET avatar_version = ? WHERE id = ?').run(1, user.account.id);

    const fetched = await authGet(user.agent, '/api/account/me/avatar');
    expect(fetched.status).toBe(200);
    expect(fetched.headers['content-type']).toContain('image/png');
    expect(fetched.headers.etag).toBe('"1"');
    expect(Buffer.compare(fetched.body, PNG_BYTES)).toBe(0);
  });

  test('未登录 401、非同源 403，且账号之间头像隔离', async () => {
    const noAuth = await request(app)
      .post('/api/account/me/avatar')
      .set('X-Forwarded-For', newIp())
      .send({ imageBase64: PNG_BASE64, mime: 'image/png' });
    expect(noAuth.status).toBe(401);
    expect(noAuth.body.error).toBe('unauthorized');
    expect((await request(app).get('/api/account/me/avatar')).status).toBe(401);
    expect(
      (await request(app).delete('/api/account/me/avatar').set('X-Forwarded-For', newIp())).status,
    ).toBe(401);

    const alice = await registerAccount('ava');
    const bob = await registerAccount('avb');
    const badOrigin = await alice.agent
      .post('/api/account/me/avatar')
      .set('X-Forwarded-For', newIp())
      .set('Origin', 'https://evil.example')
      .send({ imageBase64: PNG_BASE64, mime: 'image/png' });
    expect(badOrigin.status).toBe(403);
    expect(badOrigin.body.error).toBe('bad_origin');

    const uploaded = await upload(alice.agent, PNG_BASE64, 'image/png');
    expect(uploaded.status).toBe(200);

    const bobGet = await authGet(bob.agent, '/api/account/me/avatar');
    expect(bobGet.status).toBe(404);
    expect(bobGet.body.error).toBe('avatar_not_set');
    const bobMe = await authGet(bob.agent, '/api/account/me');
    expect(bobMe.body.account.avatarVersion).toBe(0);
  });

  test('DELETE 恢复默认头像：幂等且版本递增，写 avatar_reset 审计', async () => {
    const user = await registerAccount('avdel');
    expect((await upload(user.agent, PNG_BASE64, 'image/png')).body.avatarVersion).toBe(1);
    expect((await authGet(user.agent, '/api/account/me/avatar')).status).toBe(200);

    const del1 = await user.agent.delete('/api/account/me/avatar').set('X-Forwarded-For', newIp());
    expect(del1.status).toBe(200);
    expect(del1.body).toMatchObject({ ok: true, avatarVersion: 2 });
    const getAfter = await authGet(user.agent, '/api/account/me/avatar');
    expect(getAfter.status).toBe(404);
    expect(getAfter.body.error).toBe('avatar_not_set');

    const del2 = await user.agent.delete('/api/account/me/avatar').set('X-Forwarded-For', newIp());
    expect(del2.status).toBe(200);
    expect(del2.body.avatarVersion).toBe(3);

    const me = await authGet(user.agent, '/api/account/me');
    expect(me.body.account.avatarVersion).toBe(3);
    expect(me.body.account.hasAvatar).toBe(false);

    const auditCount = getDb()
      .prepare(
        "SELECT COUNT(*) AS n FROM audit_log WHERE account_id = ? AND event = 'avatar_reset'",
      )
      .get(user.account.id).n;
    expect(auditCount).toBe(2);
  });

  test('头像上传/恢复接口按 IP 限流，超出后返回 429 too_many_attempts', async () => {
    const user = await registerAccount('avlim');
    const ip = newIp();
    for (let i = 0; i < 10; i += 1) {
      const res = await upload(user.agent, PNG_BASE64, 'image/png', ip);
      expect(res.status).toBe(200);
    }
    const blocked = await upload(user.agent, PNG_BASE64, 'image/png', ip);
    expect(blocked.status).toBe(429);
    expect(blocked.body.error).toBe('too_many_attempts');
    expect(Number(blocked.headers['retry-after'])).toBeGreaterThan(0);

    const me = await authGet(user.agent, '/api/account/me');
    expect(me.body.account.avatarVersion).toBe(10);
  });

  test('导出包含头像与版本；注销后头像行被清理', async () => {
    const user = await registerAccount('avexp');
    const uploaded = await upload(user.agent, PNG_BASE64, 'image/png');
    expect(uploaded.status).toBe(200);
    const fetched = await authGet(user.agent, '/api/account/me/avatar');
    expect(fetched.status).toBe(200);

    const exported = await user.agent
      .post('/api/account/export')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD });
    expect(exported.status).toBe(200);
    expect(exported.body.account.avatarVersion).toBe(1);
    expect(exported.body.account.avatar).toEqual({
      mime: 'image/jpeg',
      dataBase64: fetched.body.toString('base64'),
    });
    expect(exported.body.auditEvents.some((e) => e.event === 'avatar_updated')).toBe(true);
    expect(JSON.stringify(exported.body)).not.toMatch(
      /password_hash|totp_secret_enc|totp_pending_enc|token_hash|code_hash/,
    );

    const deleted = await user.agent
      .post('/api/account/delete')
      .set('X-Forwarded-For', newIp())
      .send({ password: STRONG_PASSWORD, confirm: user.username });
    expect(deleted.status).toBe(200);
    expect(deleted.body.deleted).toBe(true);
    const remaining = getDb()
      .prepare('SELECT 1 FROM account_avatars WHERE account_id = ?')
      .get(user.account.id);
    expect(remaining).toBeUndefined();
  });

  test('老库缺少 avatar_version 列时启动自动增量迁移且保留已有账号', () => {
    const legacyFile = path.join(process.env.DATA_DIR, 'legacy-account.sqlite');
    const legacy = new DatabaseSync(legacyFile);
    legacy.exec(`
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        email_verified_at INTEGER,
        totp_secret_enc TEXT,
        totp_pending_enc TEXT,
        totp_enabled_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
      INSERT INTO accounts (id, username, email, password_hash, status, created_at, updated_at)
      VALUES ('legacy-id', 'legacy', 'legacy@example.test', 'hash', 'active', 1, 2);
    `);
    legacy.close();

    const previousFile = process.env.ACCOUNT_DB_FILE;
    process.env.ACCOUNT_DB_FILE = legacyFile;
    closeDb();
    try {
      const migrated = getDb();
      const columns = migrated.prepare('PRAGMA table_info(accounts)').all();
      expect(columns.some((c) => c.name === 'avatar_version')).toBe(true);
      const row = migrated
        .prepare('SELECT username, avatar_version FROM accounts WHERE id = ?')
        .get('legacy-id');
      expect(row).toEqual({ username: 'legacy', avatar_version: 0 });
      const avatarTables = migrated
        .prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'account_avatars'")
        .all();
      expect(avatarTables).toHaveLength(1);

      // 重复初始化应幂等：再次打开同一文件不报错、数据不变。
      closeDb();
      const reopened = getDb();
      const again = reopened
        .prepare('SELECT username, avatar_version FROM accounts WHERE id = ?')
        .get('legacy-id');
      expect(again).toEqual({ username: 'legacy', avatar_version: 0 });
    } finally {
      closeDb();
      if (previousFile === undefined) delete process.env.ACCOUNT_DB_FILE;
      else process.env.ACCOUNT_DB_FILE = previousFile;
      getDb();
    }
  });
});
