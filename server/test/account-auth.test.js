'use strict';

// 账号体系一期：注册 / 邮箱验证 / 登录风控 / 验证码 / 密码与邮箱安全 / TOTP 二步验证。
// 整个文件用 mock SMTP transport 捕获外发邮件并从中提取链接 token；不发真实邮件。

const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-auth-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-account-auth', 10);
process.env.ENCRYPTION_KEY = 'b'.repeat(64);
process.env.RATE_LIMIT_GENERAL_MAX = '100000';
process.env.RATE_LIMIT_AUTH_MAX = '100000';
process.env.TRUST_PROXY = '1';

const request = require('supertest');
const app = require('../lib/app');
const mailer = require('../lib/account/mailer');
const config = require('../lib/account/config');
const security = require('../lib/account/security');

const STRONG_PASSWORD = 'Str0ng!Passw0rd';
const INVITE_CODE = 'invite-secret-123';

let outbox = [];
let failMail = false;
mailer._setTransportFactoryForTests((options) => ({
  sendMail: async (message) => {
    if (failMail) throw new Error('mock smtp failure');
    outbox.push({ options, message });
    return { messageId: 'mock-' + outbox.length };
  },
}));

let ipCounter = 0;
function newIp() {
  ipCounter += 1;
  return `10.${Math.floor(ipCounter / 62500)}.${Math.floor(ipCounter / 250) % 250}.${(ipCounter % 250) + 1}`;
}

let userCounter = 0;
function nextIdentity(prefix = 'user') {
  userCounter += 1;
  const tag = `${Date.now().toString(36)}${userCounter}`;
  return {
    username: `${prefix}_${tag}`.slice(0, 24),
    email: `${prefix}.${tag}@example.test`,
  };
}

function resetEnv() {
  outbox = [];
  failMail = false;
  process.env.ACCOUNT_SITE_URL = 'https://notice.example.test';
  process.env.ACCOUNT_REGISTRATION_MODE = 'invite';
  process.env.ACCOUNT_INVITE_CODE = INVITE_CODE;
  process.env.SMTP_HOST = 'smtp.example.test';
  process.env.SMTP_PORT = '465';
  process.env.SMTP_SECURE = 'true';
  process.env.SMTP_USER = 'sender@example.test';
  process.env.SMTP_PASSWORD = 'smtp-secret';
  process.env.SMTP_FROM = 'sender@example.test';
  process.env.SMTP_FROM_NAME = '通知推送助手';
  process.env.CAPTCHA_PROVIDER = 'off';
  delete process.env.CAPTCHA_SECRET;
  delete process.env.CAPTCHA_SITE_KEY;
  delete process.env.CAPTCHA_VERIFY_URL;
  process.env.ENCRYPTION_KEY = 'b'.repeat(64);
}

beforeEach(() => {
  resetEnv();
});

function post(pathname, body, ip) {
  return request(app)
    .post(pathname)
    .set('X-Forwarded-For', ip || newIp())
    .send(body === undefined ? {} : body);
}

function patch(pathname, body, ip) {
  return request(app)
    .patch(pathname)
    .set('X-Forwarded-For', ip || newIp())
    .send(body === undefined ? {} : body);
}

function get(pathname, ip) {
  return request(app)
    .get(pathname)
    .set('X-Forwarded-For', ip || newIp());
}

function lastMailTo(email) {
  for (let i = outbox.length - 1; i >= 0; i -= 1) {
    if (outbox[i].message.to === email) return outbox[i];
  }
  return null;
}

function tokenFromMail(entry, param) {
  if (!entry) return null;
  const text = `${entry.message.text || ''}\n${entry.message.html || ''}`;
  const match = text.match(new RegExp(`account\\.html\\?${param}=([A-Za-z0-9_%.-]+)`));
  return match ? decodeURIComponent(match[1]) : null;
}

async function registerPending(over = {}) {
  const id = over.identity || nextIdentity(over.prefix || 'user');
  const body = {
    username: id.username,
    email: id.email,
    password: over.password || STRONG_PASSWORD,
    inviteCode: over.inviteCode !== undefined ? over.inviteCode : INVITE_CODE,
    captchaToken: over.captchaToken,
  };
  if (
    !process.env.ACCOUNT_INVITE_CODE &&
    body.inviteCode === INVITE_CODE &&
    over.omitInviteWhenUnset
  ) {
    delete body.inviteCode;
  }
  const res = await post('/api/account/register', body, over.ip);
  return { res, ...id };
}

async function registerAndVerify(over = {}) {
  const { res, username, email } = await registerPending(over);
  expect(res.status).toBe(201);
  const mail = lastMailTo(email);
  expect(mail).toBeTruthy();
  const verifyToken = tokenFromMail(mail, 'verify');
  expect(verifyToken).toBeTruthy();
  const agent = request.agent(app);
  const verified = await agent
    .post('/api/account/verify-email')
    .set('X-Forwarded-For', newIp())
    .send({ token: verifyToken });
  expect(verified.status).toBe(200);
  return {
    agent,
    account: verified.body.account,
    username,
    email,
    password: over.password || STRONG_PASSWORD,
    verifyToken,
    verifyMail: mail,
  };
}

async function loginAgent(identifier, password, extraHeaders = {}) {
  const agent = request.agent(app);
  let req = agent.post('/api/account/login').set('X-Forwarded-For', newIp()).set(extraHeaders);
  const res = await req.send({ identifier, password });
  return { agent, res };
}

// ===================== TOTP / Cap 求解辅助 =====================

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

async function solveCapChallenge(challenges) {
  const cap = require('capjs-core');
  const state = await cap.hashwxReady();
  const solutions = [];
  for (const item of challenges) {
    expect(item.protocol).toBe('hashwx');
    const { c, d, n } = item.payload;
    const challenge = new Uint8Array(Buffer.from(c, 'hex'));
    const target = cap.hashwxTarget(d);
    let found = null;
    let currentBlock = -1;
    let seed = null;
    for (let nonce = 0; nonce < 5000000; nonce += 1) {
      const block = Math.floor(nonce / n);
      if (block !== currentBlock) {
        currentBlock = block;
        seed = cap.hashwxSeed(challenge, BigInt(block));
      }
      if (cap.hashwxHash(state, seed, BigInt(nonce)) <= target) {
        found = nonce;
        break;
      }
    }
    expect(found).not.toBeNull();
    solutions.push({ nonce: found });
  }
  return solutions;
}

function startTurnstileMock(acceptToken = 'good-token') {
  return new Promise((resolve) => {
    const requests = [];
    const server = http.createServer((req, res) => {
      let raw = '';
      req.on('data', (chunk) => {
        raw += chunk;
      });
      req.on('end', () => {
        const params = Object.fromEntries(new URLSearchParams(raw));
        requests.push({ method: req.method, url: req.url, params });
        const ok = params.response === acceptToken;
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ success: ok }));
      });
    });
    server.listen(0, '127.0.0.1', () => {
      resolve({
        url: `http://127.0.0.1:${server.address().port}/turnstile/v0/siteverify`,
        requests,
        close: () => new Promise((done) => server.close(done)),
      });
    });
  });
}

// ===================== 测试 =====================

describe('账号配置与页面安全头', () => {
  test('公开配置、站点 URL、Cache-Control: no-store', async () => {
    const res = await get('/api/account/config');
    expect(res.status).toBe(200);
    expect(res.headers['cache-control']).toContain('no-store');
    expect(res.body.ok).toBe(true);
    expect(res.body.registrationMode).toBe('invite');
    expect(res.body.inviteRequired).toBe(true);
    expect(res.body.mailConfigured).toBe(true);
    expect(res.body.siteUrl).toBe('https://notice.example.test');
    expect(res.body.captcha).toMatchObject({ provider: 'off', configured: true });
  });

  test('生产环境 CAPTCHA_PROVIDER=off 视为未配置并 fail closed', async () => {
    const prev = process.env.NODE_ENV;
    process.env.NODE_ENV = 'production';
    try {
      const cfg = await get('/api/account/config');
      expect(cfg.status).toBe(200);
      expect(cfg.body.captcha).toMatchObject({ provider: 'off', configured: false });
      const id = nextIdentity('prod');
      const res = await post('/api/account/register', {
        username: id.username,
        email: id.email,
        password: STRONG_PASSWORD,
        inviteCode: INVITE_CODE,
      });
      expect(res.status).toBe(503);
      expect(res.body.error).toBe('captcha_misconfigured');
    } finally {
      process.env.NODE_ENV = prev;
    }
  });

  test('ACCOUNT_SITE_URL 缺省按请求协议与 Host 推导', async () => {
    delete process.env.ACCOUNT_SITE_URL;
    const res = await request(app)
      .get('/api/account/config')
      .set('Host', 'notice.fnthink.top')
      .set('X-Forwarded-Proto', 'https')
      .set('X-Forwarded-For', newIp());
    expect(res.status).toBe(200);
    expect(res.body.siteUrl).toBe('https://notice.fnthink.top');
  });

  test('account.html 的 CSP 按站点验证码类型分流，静态资源可访问', async () => {
    process.env.CAPTCHA_PROVIDER = 'off';
    const off = await get('/account.html');
    expect(off.status).toBe(200);
    expect(off.text).toContain('account.js');
    expect(off.headers['content-security-policy']).toContain("script-src 'self';");
    expect(off.headers['content-security-policy']).not.toContain('wasm-unsafe-eval');

    process.env.CAPTCHA_PROVIDER = 'cap';
    process.env.CAPTCHA_SECRET = 'cap-secret-'.repeat(4);
    const cap = await get('/account.html');
    expect(cap.headers['content-security-policy']).toContain("'wasm-unsafe-eval'");
    expect(cap.headers['content-security-policy']).toContain("worker-src 'self' blob:");

    process.env.CAPTCHA_PROVIDER = 'turnstile';
    delete process.env.CAPTCHA_SECRET;
    const turnstile = await get('/account.html');
    expect(turnstile.headers['content-security-policy']).toContain(
      "script-src 'self' https://challenges.cloudflare.com",
    );
    expect(turnstile.headers['content-security-policy']).toContain(
      'frame-src https://challenges.cloudflare.com',
    );

    for (const asset of [
      '/account.css',
      '/account.js',
      '/account-entry.js',
      '/cap-widget.js',
      '/cap-pako.js',
    ]) {
      const res = await get(asset);
      expect(res.status).toBe(200);
    }
  });
});

describe('注册、邀请制与邮箱验证', () => {
  test('基础字段校验', async () => {
    const id = nextIdentity('bad');
    let res = await post('/api/account/register', {
      username: 'x',
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_username');

    res = await post('/api/account/register', {
      username: id.username,
      email: 'not-an-email',
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_email');

    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: 'short',
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('weak_password');
  });

  test('邀请制：缺邀请码 / 错邀请码 / 未配置邀请码（fail closed）/ 注册关闭', async () => {
    let id = nextIdentity('inv');
    let res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(403);
    expect(res.body.error).toBe('invite_required');

    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: 'wrong-invite',
    });
    expect(res.status).toBe(403);
    expect(res.body.error).toBe('invite_invalid');

    delete process.env.ACCOUNT_INVITE_CODE;
    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(503);
    expect(res.body.error).toBe('invite_not_configured');

    process.env.ACCOUNT_INVITE_CODE = INVITE_CODE;
    process.env.ACCOUNT_REGISTRATION_MODE = 'closed';
    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(403);
    expect(res.body.error).toBe('registration_closed');
    expect(outbox.length).toBe(0);
  });

  test('公开注册（open）不需要邀请码；未知模式按 closed 处理', async () => {
    process.env.ACCOUNT_REGISTRATION_MODE = 'open';
    let id = nextIdentity('pub');
    let res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(201);
    expect(lastMailTo(id.email)).toBeTruthy();

    process.env.ACCOUNT_REGISTRATION_MODE = 'weird-mode';
    id = nextIdentity('weird');
    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(403);
    expect(res.body.error).toBe('registration_closed');
  });

  test('SMTP 未配置时拒绝注册；发信失败回滚账号', async () => {
    delete process.env.SMTP_PASSWORD;
    let id = nextIdentity('nomail');
    let res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(503);
    expect(res.body.error).toBe('mail_not_configured');

    resetEnv();
    failMail = true;
    id = nextIdentity('failsend');
    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(502);
    expect(res.body.error).toBe('mail_send_failed');

    failMail = false;
    const retry = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(retry.status).toBe(201);
  });

  test('注册发信：邮件收件人/链接/发件人正确，密码只存 scrypt 哈希', async () => {
    const id = nextIdentity('flow');
    const res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
    });
    expect(res.status).toBe(201);
    expect(res.body).toMatchObject({ ok: true, pending: true, email: id.email });

    const mail = lastMailTo(id.email);
    expect(mail).toBeTruthy();
    expect(mail.options).toMatchObject({
      host: 'smtp.example.test',
      port: 465,
      secure: true,
      auth: { user: 'sender@example.test', pass: 'smtp-secret' },
    });
    expect(mail.message.from).toEqual({ name: '通知推送助手', address: 'sender@example.test' });
    const verifyToken = tokenFromMail(mail, 'verify');
    expect(verifyToken).toBeTruthy();
    expect(mail.message.text).toContain(
      `https://notice.example.test/account.html?verify=${verifyToken}`,
    );

    const row = require('../lib/account/db')
      .getDb()
      .prepare('SELECT password_hash, status FROM accounts WHERE email = ?')
      .get(id.email);
    expect(row.status).toBe('pending');
    expect(row.password_hash).toMatch(/^scrypt\$/);
    expect(row.password_hash).not.toContain(STRONG_PASSWORD);

    // 未验证前不能登录
    const pendingLogin = await post('/api/account/login', {
      identifier: id.email,
      password: STRONG_PASSWORD,
    });
    expect(pendingLogin.status).toBe(403);
    expect(pendingLogin.body.error).toBe('email_not_verified');
    expect(pendingLogin.body.email).toBe(id.email);

    // 无效 token
    const badVerify = await post('/api/account/verify-email', {
      token: 'invalid-token-invalid-token',
    });
    expect(badVerify.status).toBe(400);
    expect(badVerify.body.error).toBe('invalid_token');

    // 正确 token：激活并建立会话
    const agent = request.agent(app);
    const verified = await agent
      .post('/api/account/verify-email')
      .set('X-Forwarded-For', newIp())
      .send({ token: verifyToken });
    expect(verified.status).toBe(200);
    expect(verified.body.account).toMatchObject({
      username: id.username,
      email: id.email,
      emailVerified: true,
      status: 'active',
      totpEnabled: false,
    });
    expect(verified.body.account).not.toHaveProperty('password_hash');
    const setCookie = String(verified.headers['set-cookie']);
    expect(setCookie).toContain('fn_account_sid=');
    expect(setCookie).toContain('HttpOnly');
    expect(setCookie).toContain('SameSite=Lax');

    const me = await agent.get('/api/account/me').set('X-Forwarded-For', newIp());
    expect(me.status).toBe(200);
    expect(me.body.account.email).toBe(id.email);

    // token 一次性：再次使用失败
    const reused = await post('/api/account/verify-email', { token: verifyToken });
    expect(reused.status).toBe(400);
    expect(reused.body.error).toBe('invalid_token');
  });

  test('重复邮箱 / 重复用户名返回 409；重发验证防枚举且在冷却期内不重复发信', async () => {
    process.env.ACCOUNT_REGISTRATION_MODE = 'open';
    const first = nextIdentity('dup');
    let res = await post('/api/account/register', {
      username: first.username,
      email: first.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(201);
    expect(outbox.length).toBe(1);

    const other = nextIdentity('other');
    res = await post('/api/account/register', {
      username: other.username,
      email: first.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(409);
    expect(res.body.error).toBe('email_taken');

    res = await post('/api/account/register', {
      username: first.username,
      email: other.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(409);
    expect(res.body.error).toBe('username_taken');

    const unknown = nextIdentity('ghost');
    const unknownResend = await post('/api/account/resend-verification', { email: unknown.email });
    expect(unknownResend.status).toBe(200);
    expect(unknownResend.body.ok).toBe(true);
    expect(outbox.length).toBe(1);

    const cooldownResend = await post('/api/account/resend-verification', { email: first.email });
    expect(cooldownResend.status).toBe(200);
    expect(outbox.length).toBe(1);
  });

  test('SMTP_SECURE=false 时传输 options 不带 TLS，默认发件人展示名为通知推送助手', async () => {
    process.env.SMTP_SECURE = 'false';
    process.env.SMTP_PORT = '587';
    process.env.SMTP_FROM_NAME = '';
    expect(config.smtpConfig()).toMatchObject({ configured: true, secure: false, port: 587 });
    process.env.ACCOUNT_REGISTRATION_MODE = 'open';
    const id = nextIdentity('plain');
    const res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
    });
    expect(res.status).toBe(201);
    const mail = lastMailTo(id.email);
    expect(mail.options.secure).toBe(false);
    expect(mail.options.port).toBe(587);
    expect(mail.message.from).toEqual({ name: '通知推送助手', address: 'sender@example.test' });
  });
});

describe('登录、会话与风控', () => {
  test('用户名 / 邮箱均可登录；错误密码与不存在账号同形响应并提示需要验证码', async () => {
    const user = await registerAndVerify({ prefix: 'login' });

    const byUsername = await loginAgent(user.username, user.password);
    expect(byUsername.res.status).toBe(200);
    expect(byUsername.res.body.account.email).toBe(user.email);

    const byEmail = await loginAgent(user.email, user.password);
    expect(byEmail.res.status).toBe(200);

    const wrongPassword = await post('/api/account/login', {
      identifier: user.email,
      password: 'WrongPassw0rd!',
    });
    expect(wrongPassword.status).toBe(401);
    expect(wrongPassword.body.error).toBe('invalid_credentials');
    expect(wrongPassword.body.captchaRequired).toBe(true);
    expect(wrongPassword.body.resetCaptcha).toBe(true);

    const ghost = nextIdentity('ghost');
    const noAccount = await post('/api/account/login', {
      identifier: ghost.email,
      password: 'WrongPassw0rd!',
    });
    expect(noAccount.status).toBe(401);
    expect(noAccount.body.error).toBe(wrongPassword.body.error);
    expect(noAccount.body.message).toBe(wrongPassword.body.message);
    expect(noAccount.body.captchaRequired).toBe(true);
    expect(noAccount.body.resetCaptcha).toBe(true);
  });

  test('会话 Cookie 属性与 Secure（按反代协议）；登出后会话失效；me 未登录 401', async () => {
    const user = await registerAndVerify({ prefix: 'sess' });
    const unauth = await get('/api/account/me');
    expect(unauth.status).toBe(401);
    expect(unauth.body.error).toBe('unauthorized');

    // Secure Cookie 只在 HTTPS 下发送：supertest agent 的 cookie jar 不会把 Secure Cookie
    // 回放到 http 测试请求上，所以先单独校验响应头，再用 http 会话验证登出与 /me。
    const secureAgent = request.agent(app);
    const secureRes = await secureAgent
      .post('/api/account/login')
      .set('X-Forwarded-For', newIp())
      .set('X-Forwarded-Proto', 'https')
      .send({ identifier: user.email, password: user.password });
    expect(secureRes.status).toBe(200);
    const cookie = String(secureRes.headers['set-cookie']);
    expect(cookie).toContain('fn_account_sid=');
    expect(cookie).toContain('HttpOnly');
    expect(cookie).toContain('SameSite=Lax');
    expect(cookie).toContain('Path=/');
    expect(cookie).toContain('Secure');

    const agent = request.agent(app);
    const res = await agent
      .post('/api/account/login')
      .set('X-Forwarded-For', newIp())
      .send({ identifier: user.email, password: user.password });
    expect(res.status).toBe(200);
    expect(String(res.headers['set-cookie'])).not.toContain('; Secure');

    const me = await agent.get('/api/account/me').set('X-Forwarded-For', newIp());
    expect(me.status).toBe(200);

    const logout = await agent.post('/api/account/logout').set('X-Forwarded-For', newIp()).send({});
    expect(logout.status).toBe(200);
    expect(String(logout.headers['set-cookie'])).toContain('Max-Age=0');

    const afterLogout = await agent.get('/api/account/me').set('X-Forwarded-For', newIp());
    expect(afterLogout.status).toBe(401);
  });

  test('同源写保护：跨站 Origin 返回 403 bad_origin，同源放行', async () => {
    const bad = await request(app)
      .post('/api/account/login')
      .set('X-Forwarded-For', newIp())
      .set('Host', 'notice.example.test')
      .set('X-Forwarded-Proto', 'https')
      .set('Origin', 'https://evil.example')
      .send({ identifier: 'a', password: 'b' });
    expect(bad.status).toBe(403);
    expect(bad.body.error).toBe('bad_origin');

    const good = await request(app)
      .post('/api/account/login')
      .set('X-Forwarded-For', newIp())
      .set('Host', 'notice.example.test')
      .set('X-Forwarded-Proto', 'https')
      .set('Origin', 'https://notice.example.test')
      .send({});
    expect(good.status).toBe(400);
    expect(good.body.error).toBe('invalid_request');
  });

  test('标识桶：连续 5 次密码错误后第 6 次锁定（429），且第 5 次仍返回 401', async () => {
    const user = await registerAndVerify({ prefix: 'lockid' });
    for (let i = 1; i <= 5; i += 1) {
      const res = await post('/api/account/login', {
        identifier: user.email,
        password: 'WrongPassw0rd!',
      });
      expect(res.status).toBe(401);
      expect(res.body.error).toBe('invalid_credentials');
      expect(res.body.captchaRequired).toBe(true);
    }
    const locked = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    expect(locked.status).toBe(429);
    expect(locked.body.error).toBe('too_many_attempts');
    expect(locked.body.retryAfterSeconds).toBeGreaterThan(0);
    expect(locked.headers['retry-after']).toBeTruthy();
    expect(locked.body.captchaRequired).toBe(true);
  });

  test('IP 桶：同一 IP 连续 30 次失败后锁定', async () => {
    const ip = newIp();
    for (let i = 0; i < 30; i += 1) {
      const ghost = nextIdentity('ipfail');
      const res = await post(
        '/api/account/login',
        { identifier: ghost.email, password: 'WrongPassw0rd!' },
        ip,
      );
      expect(res.status).toBe(401);
    }
    const ghost = nextIdentity('ipfail2');
    const locked = await post(
      '/api/account/login',
      { identifier: ghost.email, password: 'WrongPassw0rd!' },
      ip,
    );
    expect(locked.status).toBe(429);
    // 路由层 30 次/分钟限流先于登录 IP 桶 15 分钟锁定生效；两者都是 429，窗口过后再落 IP 锁。
    expect(['too_many_attempts', 'rate_limited']).toContain(locked.body.error);
  }, 30000);
});

describe('人机验证：Cap 内嵌 / Turnstile / 配置失败 fail closed', () => {
  test('Cap：challenge → 求解 → 兑换 → 一次性消费 → 防重放', async () => {
    process.env.CAPTCHA_PROVIDER = 'cap';
    process.env.CAPTCHA_SECRET = 'cap-secret-'.repeat(4);

    const cfg = await get('/api/account/config');
    expect(cfg.body.captcha).toMatchObject({
      provider: 'cap',
      configured: true,
      widgetUrl: '/cap-widget.js',
      apiEndpoint: '/api/account/captcha/',
    });

    const challengeRes = await post('/api/account/captcha/challenge', {});
    expect(challengeRes.status).toBe(200);
    expect(challengeRes.body.format).toBe(2);
    expect(Array.isArray(challengeRes.body.challenges)).toBe(true);
    expect(challengeRes.body.challenges.length).toBeGreaterThan(0);
    expect(challengeRes.body.token).toBeTruthy();

    const badRedeem = await post('/api/account/captcha/redeem', {
      token: challengeRes.body.token,
      solutions: challengeRes.body.challenges.map(() => ({ nonce: 0 })),
    });
    expect(badRedeem.status).toBe(200);
    expect(badRedeem.body.success).toBe(false);
    expect(badRedeem.body.reason).toBe('invalid_solution');

    // 上一轮失败不会消耗 challenge，给正确解重新兑换（使用新 challenge 更贴近真实）
    const second = await post('/api/account/captcha/challenge', {});
    expect(second.status).toBe(200);
    const solutions = await solveCapChallenge(second.body.challenges);
    const redeem = await post('/api/account/captcha/redeem', {
      token: second.body.token,
      solutions,
    });
    expect(redeem.status).toBe(200);
    expect(redeem.body.success).toBe(true);
    expect(typeof redeem.body.token).toBe('string');

    const replay = await post('/api/account/captcha/redeem', {
      token: second.body.token,
      solutions,
    });
    expect(replay.body.success).toBe(false);
    expect(replay.body.reason).toBe('already_redeemed');

    // 兑换出的 token 可用于注册，且只能消费一次
    const id = nextIdentity('cap');
    const reg = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
      captchaToken: redeem.body.token,
    });
    expect(reg.status).toBe(201);

    const id2 = nextIdentity('cap2');
    const reused = await post('/api/account/register', {
      username: id2.username,
      email: id2.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
      captchaToken: redeem.body.token,
    });
    expect(reused.status).toBe(400);
    expect(reused.body.error).toBe('captcha_invalid');
    expect(reused.body.resetCaptcha).toBe(true);
  }, 60000);

  test('Cap 未配置密钥时 fail closed；非 Cap 模式不提供 challenge 接口', async () => {
    process.env.CAPTCHA_PROVIDER = 'cap';
    delete process.env.CAPTCHA_SECRET;
    let cfg = await get('/api/account/config');
    expect(cfg.body.captcha.configured).toBe(false);
    let res = await post('/api/account/captcha/challenge', {});
    expect(res.status).toBe(503);
    expect(res.body.success).toBe(false);

    const id = nextIdentity('capbad');
    res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
      captchaToken: 'any-token',
    });
    expect(res.status).toBe(503);
    expect(res.body.error).toBe('captcha_misconfigured');

    process.env.CAPTCHA_PROVIDER = 'off';
    res = await post('/api/account/captcha/challenge', {});
    expect(res.status).toBe(503);
  });

  test('Turnstile：siteverify 请求参数、错 token 拒绝、成功注册、坏 token 重置', async () => {
    const mock = await startTurnstileMock('good-token');
    try {
      process.env.CAPTCHA_PROVIDER = 'turnstile';
      process.env.CAPTCHA_SITE_KEY = 'ts-site-key';
      process.env.CAPTCHA_SECRET = 'ts-secret';
      process.env.CAPTCHA_VERIFY_URL = mock.url;

      const cfg = await get('/api/account/config');
      expect(cfg.body.captcha).toMatchObject({
        provider: 'turnstile',
        configured: true,
        siteKey: 'ts-site-key',
      });
      expect(cfg.body.captcha.scriptUrl).toContain('challenges.cloudflare.com');

      let id = nextIdentity('ts');
      const missing = await post('/api/account/register', {
        username: id.username,
        email: id.email,
        password: STRONG_PASSWORD,
        inviteCode: INVITE_CODE,
      });
      expect(missing.status).toBe(400);
      expect(missing.body.error).toBe('captcha_required');
      expect(mock.requests.length).toBe(0);

      const bad = await post('/api/account/register', {
        username: id.username,
        email: id.email,
        password: STRONG_PASSWORD,
        inviteCode: INVITE_CODE,
        captchaToken: 'bad-token',
      });
      expect(bad.status).toBe(400);
      expect(bad.body.error).toBe('captcha_invalid');
      expect(bad.body.resetCaptcha).toBe(true);
      expect(mock.requests.length).toBe(1);
      expect(mock.requests[0].params).toMatchObject({
        secret: 'ts-secret',
        response: 'bad-token',
      });
      expect(mock.requests[0].params.remoteip).toBeTruthy();

      id = nextIdentity('ts');
      const ip = newIp();
      const good = await post(
        '/api/account/register',
        {
          username: id.username,
          email: id.email,
          password: STRONG_PASSWORD,
          inviteCode: INVITE_CODE,
          captchaToken: 'good-token',
        },
        ip,
      );
      expect(good.status).toBe(201);
      expect(mock.requests.length).toBe(2);
      expect(mock.requests[1].params).toMatchObject({
        secret: 'ts-secret',
        response: 'good-token',
      });
      expect(mock.requests[1].params.remoteip).toBe(ip);
    } finally {
      await mock.close();
    }
  });

  test('Turnstile 校验网络失败时 fail closed', async () => {
    process.env.CAPTCHA_PROVIDER = 'turnstile';
    process.env.CAPTCHA_SITE_KEY = 'ts-site-key';
    process.env.CAPTCHA_SECRET = 'ts-secret';
    process.env.CAPTCHA_VERIFY_URL = 'http://127.0.0.1:1/siteverify';
    const id = nextIdentity('tsdown');
    const res = await post('/api/account/register', {
      username: id.username,
      email: id.email,
      password: STRONG_PASSWORD,
      inviteCode: INVITE_CODE,
      captchaToken: 'token',
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('captcha_invalid');
    expect(outbox.length).toBe(0);
  }, 15000);

  test('登录风险升级：第 1 次密码错后，后续登录必须带有效验证码', async () => {
    const mock = await startTurnstileMock('login-good');
    try {
      process.env.CAPTCHA_PROVIDER = 'turnstile';
      process.env.CAPTCHA_SITE_KEY = 'ts-site-key';
      process.env.CAPTCHA_SECRET = 'ts-secret';
      process.env.CAPTCHA_VERIFY_URL = mock.url;
      const user = await registerAndVerify({ prefix: 'capreq', captchaToken: 'login-good' });

      // 正常首次登录（此前无失败，不需要验证码）
      const first = await loginAgent(user.email, user.password);
      expect(first.res.status).toBe(200);

      const wrong = await post('/api/account/login', {
        identifier: user.email,
        password: 'WrongPassw0rd!',
      });
      expect(wrong.status).toBe(401);
      expect(wrong.body.captchaRequired).toBe(true);

      const noCaptcha = await post('/api/account/login', {
        identifier: user.email,
        password: user.password,
      });
      expect(noCaptcha.status).toBe(400);
      expect(noCaptcha.body.error).toBe('captcha_required');
      expect(noCaptcha.body.captchaRequired).toBe(true);
      expect(noCaptcha.body.resetCaptcha).toBe(true);

      const badCaptcha = await post('/api/account/login', {
        identifier: user.email,
        password: user.password,
        captchaToken: 'not-good',
      });
      expect(badCaptcha.status).toBe(400);
      expect(badCaptcha.body.error).toBe('captcha_invalid');

      const okCaptcha = await post('/api/account/login', {
        identifier: user.email,
        password: user.password,
        captchaToken: 'login-good',
      });
      expect(okCaptcha.status).toBe(200);
      expect(okCaptcha.body.account.email).toBe(user.email);
      // 成功后失败计数清零：再次直接登录不需要验证码
      const afterSuccess = await loginAgent(user.email, user.password);
      expect(afterSuccess.res.status).toBe(200);
    } finally {
      await mock.close();
    }
  });
});

describe('密码找回 / 重置 / 修改', () => {
  test('忘记密码防枚举：未知邮箱与已知邮箱同形响应；已知邮箱收到重置邮件', async () => {
    const user = await registerAndVerify({ prefix: 'forgot' });
    outbox.length = 0;

    const ghost = nextIdentity('nobody');
    const unknown = await post('/api/account/password/forgot', { email: ghost.email });
    expect(unknown.status).toBe(200);
    expect(unknown.body.ok).toBe(true);
    expect(outbox.length).toBe(0);

    const known = await post('/api/account/password/forgot', { email: user.email });
    expect(known.status).toBe(200);
    expect(known.body.message).toBe(unknown.body.message);
    expect(outbox.length).toBe(1);
    const mail = lastMailTo(user.email);
    expect(mail).toBeTruthy();
    expect(tokenFromMail(mail, 'reset')).toBeTruthy();

    // 冷却期内重复请求也返回通用成功，但不重复发信
    const again = await post('/api/account/password/forgot', { email: user.email });
    expect(again.status).toBe(200);
    expect(outbox.length).toBe(1);
  });

  test('重置密码：弱密码 / 无效 token / 过期 token / 成功重置后旧会话失效且 token 一次性', async () => {
    const user = await registerAndVerify({ prefix: 'reset' });
    const otherSession = await loginAgent(user.email, user.password);
    expect(otherSession.res.status).toBe(200);
    outbox.length = 0;

    const forgot = await post('/api/account/password/forgot', { email: user.email });
    expect(forgot.status).toBe(200);
    const resetToken = tokenFromMail(lastMailTo(user.email), 'reset');
    expect(resetToken).toBeTruthy();

    let res = await post('/api/account/password/reset', { token: resetToken, password: 'short' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('weak_password');

    res = await post('/api/account/password/reset', {
      token: 'bogus-token-bogus-token',
      password: 'NewStr0ng!Pass',
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_token');

    res = await post('/api/account/password/reset', {
      token: resetToken,
      password: 'NewStr0ng!Pass',
    });
    expect(res.status).toBe(200);

    res = await post('/api/account/password/reset', {
      token: resetToken,
      password: 'AnotherStr0ng!Pass',
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_token');

    // 旧会话全部失效
    expect((await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      401,
    );
    expect(
      (await otherSession.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status,
    ).toBe(401);

    // 旧密码不能登录，新密码可以
    const oldLogin = await loginAgent(user.email, user.password);
    expect(oldLogin.res.status).toBe(401);
    const newLogin = await loginAgent(user.email, 'NewStr0ng!Pass');
    expect(newLogin.res.status).toBe(200);

    // 过期 token
    outbox.length = 0;
    await post('/api/account/password/forgot', { email: user.email });
    const expiredToken = tokenFromMail(lastMailTo(user.email), 'reset');
    const db = require('../lib/account/db').getDb();
    db.prepare(
      "UPDATE email_tokens SET expires_at = ? WHERE purpose = 'password_reset' AND consumed_at IS NULL",
    ).run(Date.now() - 1000);
    res = await post('/api/account/password/reset', {
      token: expiredToken,
      password: 'ThirdStr0ng!Pass',
    });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_token');
  });

  test('忘记密码也受人机验证保护（Cap 模式下缺 token 直接拒绝）', async () => {
    process.env.CAPTCHA_PROVIDER = 'cap';
    process.env.CAPTCHA_SECRET = 'cap-secret-'.repeat(4);
    const res = await post('/api/account/password/forgot', { email: 'someone@example.test' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('captcha_required');
  });

  test('已登录修改密码：校验当前密码、吊销其他会话、保留当前会话', async () => {
    const user = await registerAndVerify({ prefix: 'changepw' });
    const second = await loginAgent(user.email, user.password);
    expect(second.res.status).toBe(200);

    let res = await user.agent
      .post('/api/account/password/change')
      .set('X-Forwarded-For', newIp())
      .send({ currentPassword: 'WrongPassw0rd!', newPassword: 'NewStr0ng!Pass' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_credentials');

    res = await user.agent
      .post('/api/account/password/change')
      .set('X-Forwarded-For', newIp())
      .send({ currentPassword: user.password, newPassword: 'short' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('weak_password');

    res = await user.agent
      .post('/api/account/password/change')
      .set('X-Forwarded-For', newIp())
      .send({ currentPassword: user.password, newPassword: 'NewStr0ng!Pass' });
    expect(res.status).toBe(200);
    expect(res.body.revokedOtherSessions).toBeGreaterThanOrEqual(1);

    expect((await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      200,
    );
    expect((await second.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      401,
    );
    expect((await loginAgent(user.email, user.password)).res.status).toBe(401);
    expect((await loginAgent(user.email, 'NewStr0ng!Pass')).res.status).toBe(200);
  });
});

describe('邮箱换绑', () => {
  test('请求校验、冷却、确认后换绑成功、旧会话全部失效并通知旧邮箱', async () => {
    const user = await registerAndVerify({ prefix: 'emailchg' });
    const other = await registerAndVerify({ prefix: 'emailoth' });
    const secondSession = await loginAgent(user.email, user.password);
    expect(secondSession.res.status).toBe(200);
    outbox.length = 0;

    let res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'bad-email', password: user.password });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_email');

    res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: user.email, password: user.password });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('email_unchanged');

    res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: other.email, password: user.password });
    expect(res.status).toBe(409);
    expect(res.body.error).toBe('email_taken');

    res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'new.address@example.test', password: 'WrongPassw0rd!' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_credentials');

    res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'new.address@example.test', password: user.password });
    expect(res.status).toBe(200);
    expect(res.body.newEmail).toBe('new.address@example.test');
    const confirmMail = lastMailTo('new.address@example.test');
    expect(confirmMail).toBeTruthy();
    const confirmToken = tokenFromMail(confirmMail, 'change_email');
    expect(confirmToken).toBeTruthy();
    expect(confirmMail.message.text).toContain('new.address@example.test');

    // 冷却期内再次请求 429
    res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'another@example.test', password: user.password });
    expect(res.status).toBe(429);
    expect(res.body.error).toBe('cooldown');
    expect(res.body.retryAfterSeconds).toBeGreaterThan(0);

    // 确认前旧会话仍有效
    expect((await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      200,
    );

    // 无效 token
    res = await post('/api/account/email/change/confirm', { token: 'nope-nope-nope-nope' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_token');

    const mailCountBeforeConfirm = outbox.length;
    res = await post('/api/account/email/change/confirm', { token: confirmToken });
    expect(res.status).toBe(200);
    expect(res.body.email).toBe('new.address@example.test');

    // 所有旧会话失效
    expect((await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(
      401,
    );
    expect(
      (await secondSession.agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status,
    ).toBe(401);
    expect((await loginAgent(user.email, user.password)).res.status).toBe(401);
    const newLogin = await loginAgent('new.address@example.test', user.password);
    expect(newLogin.res.status).toBe(200);
    expect(newLogin.res.body.account.email).toBe('new.address@example.test');

    // 旧邮箱收到安全通知
    const oldNotice = outbox
      .slice(mailCountBeforeConfirm)
      .find((entry) => entry.message.to === user.email);
    expect(oldNotice).toBeTruthy();
    expect(oldNotice.message.subject).toContain('已更改');
    expect(oldNotice.message.text).toContain('new.address@example.test');

    // 确认 token 一次性
    const reused = await post('/api/account/email/change/confirm', { token: confirmToken });
    expect(reused.status).toBe(400);
    expect(reused.body.error).toBe('invalid_token');
  });

  test('换绑确认链接过期时返回 invalid_token', async () => {
    const user = await registerAndVerify({ prefix: 'emailexp' });
    outbox.length = 0;
    const res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'expire.target@example.test', password: user.password });
    expect(res.status).toBe(200);
    const token = tokenFromMail(lastMailTo('expire.target@example.test'), 'change_email');
    const db = require('../lib/account/db').getDb();
    db.prepare(
      "UPDATE email_tokens SET expires_at = ? WHERE purpose = 'email_change_new' AND consumed_at IS NULL",
    ).run(Date.now() - 1000);
    const confirm = await post('/api/account/email/change/confirm', { token });
    expect(confirm.status).toBe(400);
    expect(confirm.body.error).toBe('invalid_token');
  });

  test('确认前新邮箱已被占用时拒绝', async () => {
    const user = await registerAndVerify({ prefix: 'emailrace' });
    const taken = await registerAndVerify({ prefix: 'emailrace2' });
    outbox.length = 0;
    const res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'race.target@example.test', password: user.password });
    expect(res.status).toBe(200);
    const token = tokenFromMail(lastMailTo('race.target@example.test'), 'change_email');
    // 模拟新邮箱在确认前被另一个账号占用
    const db = require('../lib/account/db').getDb();
    db.prepare('UPDATE accounts SET email = ? WHERE id = ?').run(
      'race.target@example.test',
      taken.account.id,
    );
    const confirm = await post('/api/account/email/change/confirm', { token });
    expect(confirm.status).toBe(400);
    expect(confirm.body.error).toBe('email_taken');
  });
});

describe('TOTP 二步验证与恢复码', () => {
  test('启用：setup 生成二维码与密钥并加密暂存；错误码拒绝；启用返回 8 枚恢复码且只存哈希', async () => {
    const user = await registerAndVerify({ prefix: 'totp' });

    // 尚未 setup 直接 enable 失败
    let res = await user.agent
      .post('/api/account/totp/enable')
      .set('X-Forwarded-For', newIp())
      .send({ code: '123456' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('totp_not_setup');

    const setup = await user.agent
      .post('/api/account/totp/setup')
      .set('X-Forwarded-For', newIp())
      .send({});
    expect(setup.status).toBe(200);
    expect(setup.body.secret).toMatch(/^[A-Z2-7]+$/);
    expect(setup.body.otpauth).toContain('otpauth://totp/');
    expect(setup.body.qrCodeDataUrl).toMatch(/^data:image\/png;base64,/);

    const db = require('../lib/account/db').getDb();
    const pendingRow = db
      .prepare('SELECT totp_pending_enc, totp_secret_enc FROM accounts WHERE email = ?')
      .get(user.email);
    expect(pendingRow.totp_pending_enc).toBeTruthy();
    expect(pendingRow.totp_pending_enc).not.toContain(setup.body.secret);
    expect(pendingRow.totp_secret_enc).toBeNull();
    expect(
      security.decryptTotpSecret(
        pendingRow.totp_pending_enc,
        Buffer.from(process.env.ENCRYPTION_KEY, 'hex'),
      ),
    ).toBe(setup.body.secret);

    res = await user.agent
      .post('/api/account/totp/enable')
      .set('X-Forwarded-For', newIp())
      .send({ code: '000000' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_2fa_code');

    const code = totpCode(setup.body.secret);
    const enable = await user.agent
      .post('/api/account/totp/enable')
      .set('X-Forwarded-For', newIp())
      .send({ code });
    expect(enable.status).toBe(200);
    expect(Array.isArray(enable.body.recoveryCodes)).toBe(true);
    expect(enable.body.recoveryCodes.length).toBe(8);
    for (const rc of enable.body.recoveryCodes) {
      expect(rc).toMatch(/^[0-9A-F]{5}-[0-9A-F]{5}$/);
    }

    const enabledRow = db
      .prepare(
        'SELECT totp_secret_enc, totp_pending_enc, totp_enabled_at FROM accounts WHERE email = ?',
      )
      .get(user.email);
    expect(enabledRow.totp_enabled_at).toBeGreaterThan(0);
    expect(enabledRow.totp_pending_enc).toBeNull();
    expect(enabledRow.totp_secret_enc).toBeTruthy();
    expect(enabledRow.totp_secret_enc).not.toContain(setup.body.secret);
    expect(
      security.decryptTotpSecret(
        enabledRow.totp_secret_enc,
        Buffer.from(process.env.ENCRYPTION_KEY, 'hex'),
      ),
    ).toBe(setup.body.secret);

    const recoveryRows = db
      .prepare('SELECT code_hash, used_at FROM recovery_codes WHERE account_id = ?')
      .all(user.account.id);
    expect(recoveryRows.length).toBe(8);
    const plainSet = new Set(enable.body.recoveryCodes);
    for (const row of recoveryRows) {
      expect(row.used_at).toBeNull();
      expect(plainSet.has(row.code_hash)).toBe(false);
      expect(row.code_hash).toMatch(/^scrypt\$/);
    }

    const me = await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp());
    expect(me.body.account.totpEnabled).toBe(true);

    // 重复 setup 409
    res = await user.agent.post('/api/account/totp/setup').set('X-Forwarded-For', newIp()).send({});
    expect(res.status).toBe(409);
    expect(res.body.error).toBe('totp_already_enabled');
  });

  test('登录二次验证：动态码、挑战过期/复用、恢复码一次性、尝试次数上限', async () => {
    const user = await registerAndVerify({ prefix: 'totp2' });
    const setup = await user.agent
      .post('/api/account/totp/setup')
      .set('X-Forwarded-For', newIp())
      .send({});
    const secret = setup.body.secret;
    const enable = await user.agent
      .post('/api/account/totp/enable')
      .set('X-Forwarded-For', newIp())
      .send({ code: totpCode(secret) });
    expect(enable.status).toBe(200);
    const recoveryCodes = enable.body.recoveryCodes;

    // 密码正确 → 2FA challenge
    const start = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    expect(start.status).toBe(200);
    expect(start.body.twoFactorRequired).toBe(true);
    expect(start.body.challengeToken).toBeTruthy();
    expect(start.body.expiresInSeconds).toBeGreaterThan(0);

    // 错误码：可使用次数递减
    let res = await post('/api/account/login/2fa', {
      challengeToken: start.body.challengeToken,
      code: '000000',
    });
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_2fa_code');
    expect(res.body.attemptsRemaining).toBe(4);

    // 正确动态码完成登录
    const agent = request.agent(app);
    res = await agent
      .post('/api/account/login/2fa')
      .set('X-Forwarded-For', newIp())
      .send({ challengeToken: start.body.challengeToken, code: totpCode(secret) });
    expect(res.status).toBe(200);
    expect(res.body.account.totpEnabled).toBe(true);
    expect((await agent.get('/api/account/me').set('X-Forwarded-For', newIp())).status).toBe(200);

    // 同一 challenge 不能复用
    res = await post('/api/account/login/2fa', {
      challengeToken: start.body.challengeToken,
      code: totpCode(secret),
    });
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('challenge_expired');

    // 恢复码登录成功，同一恢复码不能二次使用
    const start2 = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    const recovery = recoveryCodes[0];
    res = await post('/api/account/login/2fa', {
      challengeToken: start2.body.challengeToken,
      code: recovery,
    });
    expect(res.status).toBe(200);

    const start3 = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    res = await post('/api/account/login/2fa', {
      challengeToken: start3.body.challengeToken,
      code: recovery,
    });
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_2fa_code');

    // 5 次失败后 challenge 过期（第 5 次直接 challenge_expired）
    const start4 = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    for (let i = 1; i <= 4; i += 1) {
      const fail = await post('/api/account/login/2fa', {
        challengeToken: start4.body.challengeToken,
        code: '000000',
      });
      expect(fail.status).toBe(401);
      expect(fail.body.error).toBe('invalid_2fa_code');
      expect(fail.body.attemptsRemaining).toBe(5 - i);
    }
    const fifth = await post('/api/account/login/2fa', {
      challengeToken: start4.body.challengeToken,
      code: '000000',
    });
    expect(fifth.status).toBe(401);
    expect(fifth.body.error).toBe('challenge_expired');
    const afterExpired = await post('/api/account/login/2fa', {
      challengeToken: start4.body.challengeToken,
      code: totpCode(secret),
    });
    expect(afterExpired.status).toBe(401);
    expect(afterExpired.body.error).toBe('challenge_expired');
  }, 30000);

  test('邮箱换绑在启用 TOTP 后需要动态码；关闭 TOTP 后恢复普通登录', async () => {
    const user = await registerAndVerify({ prefix: 'totpem' });
    const setup = await user.agent
      .post('/api/account/totp/setup')
      .set('X-Forwarded-For', newIp())
      .send({});
    const secret = setup.body.secret;
    const enable = await user.agent
      .post('/api/account/totp/enable')
      .set('X-Forwarded-For', newIp())
      .send({ code: totpCode(secret) });
    expect(enable.status).toBe(200);
    outbox.length = 0;

    let res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({ newEmail: 'totp-change@example.test', password: user.password });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('invalid_2fa_code');

    res = await user.agent
      .post('/api/account/email/change/request')
      .set('X-Forwarded-For', newIp())
      .send({
        newEmail: 'totp-change@example.test',
        password: user.password,
        code: totpCode(secret),
      });
    expect(res.status).toBe(200);
    expect(lastMailTo('totp-change@example.test')).toBeTruthy();

    // 关闭 TOTP：错误密码 401，正确密码成功
    res = await user.agent
      .post('/api/account/totp/disable')
      .set('X-Forwarded-For', newIp())
      .send({ password: 'WrongPassw0rd!' });
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_credentials');

    res = await user.agent
      .post('/api/account/totp/disable')
      .set('X-Forwarded-For', newIp())
      .send({ password: user.password });
    expect(res.status).toBe(200);

    const me = await user.agent.get('/api/account/me').set('X-Forwarded-For', newIp());
    expect(me.body.account.totpEnabled).toBe(false);

    const direct = await loginAgent(user.email, user.password);
    expect(direct.res.status).toBe(200);
    expect(direct.res.body.account.email).toBe(user.email);

    // 未启用时再次关闭返回 totp_not_enabled
    res = await user.agent
      .post('/api/account/totp/disable')
      .set('X-Forwarded-For', newIp())
      .send({ password: user.password });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('totp_not_enabled');
  }, 30000);

  test('ENCRYPTION_KEY 缺失时 TOTP setup 明确报 503 encryption_key_missing', async () => {
    const user = await registerAndVerify({ prefix: 'totpkey' });
    delete process.env.ENCRYPTION_KEY;
    const res = await user.agent
      .post('/api/account/totp/setup')
      .set('X-Forwarded-For', newIp())
      .send({});
    expect(res.status).toBe(503);
    expect(res.body.error).toBe('encryption_key_missing');
  });

  test('找回恢复码：用当前 6 位动态码验证通过后重发 8 枚并作废旧恢复码', async () => {
    const user = await registerAndVerify({ prefix: 'totprc' });

    // 未启用 TOTP 时不可找回
    let res = await user.agent
      .post('/api/account/totp/recovery-codes/regenerate')
      .set('X-Forwarded-For', newIp())
      .send({ code: '123456' });
    expect(res.status).toBe(400);
    expect(res.body.error).toBe('totp_not_enabled');

    const setup = await user.agent
      .post('/api/account/totp/setup')
      .set('X-Forwarded-For', newIp())
      .send({});
    const secret = setup.body.secret;
    const enable = await user.agent
      .post('/api/account/totp/enable')
      .set('X-Forwarded-For', newIp())
      .send({ code: totpCode(secret) });
    expect(enable.status).toBe(200);
    const oldCodes = enable.body.recoveryCodes;
    expect(oldCodes).toHaveLength(8);

    // 未登录 401
    res = await post('/api/account/totp/recovery-codes/regenerate', { code: totpCode(secret) });
    expect(res.status).toBe(401);

    // 空值 / 非 6 位 / 错误动态码 / 拿旧恢复码冒充动态码均拒绝
    for (const bad of ['', '12345', 'abcdef', '000000', oldCodes[0]]) {
      res = await user.agent
        .post('/api/account/totp/recovery-codes/regenerate')
        .set('X-Forwarded-For', newIp())
        .send({ code: bad });
      expect(res.status).toBe(400);
      expect(res.body.error).toBe('invalid_2fa_code');
    }

    // 正确动态码：返回 8 枚格式正确的新恢复码，且与旧码无重合
    res = await user.agent
      .post('/api/account/totp/recovery-codes/regenerate')
      .set('X-Forwarded-For', newIp())
      .send({ code: totpCode(secret) });
    expect(res.status).toBe(200);
    const newCodes = res.body.recoveryCodes;
    expect(Array.isArray(newCodes)).toBe(true);
    expect(newCodes).toHaveLength(8);
    expect(new Set(newCodes).size).toBe(8);
    for (const code of newCodes) {
      expect(code).toMatch(/^[0-9A-F]{5}-[0-9A-F]{5}$/);
      expect(oldCodes.includes(code)).toBe(false);
    }

    // 数据库只保留 8 枚新恢复码的 scrypt 哈希
    const db = require('../lib/account/db').getDb();
    const rows = db
      .prepare('SELECT code_hash FROM recovery_codes WHERE account_id = ?')
      .all(user.account.id);
    expect(rows).toHaveLength(8);
    for (const row of rows) expect(row.code_hash).toMatch(/^scrypt\$/);

    // 旧恢复码已作废，新恢复码可正常用于二次验证登录
    const startOld = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    res = await post('/api/account/login/2fa', {
      challengeToken: startOld.body.challengeToken,
      code: oldCodes[0],
    });
    expect(res.status).toBe(401);
    expect(res.body.error).toBe('invalid_2fa_code');

    const startNew = await post('/api/account/login', {
      identifier: user.email,
      password: user.password,
    });
    res = await post('/api/account/login/2fa', {
      challengeToken: startNew.body.challengeToken,
      code: newCodes[0],
    });
    expect(res.status).toBe(200);
  }, 30000);
});
