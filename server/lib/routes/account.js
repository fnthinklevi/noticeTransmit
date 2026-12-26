/* @fnthink-file
 * @file        server/lib/routes/account.js
 * @fileVersion 2
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-26
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

'use strict';

// 账号体系第一期 HTTP 路由（挂载在 /api/account）。
//
// 设计稿：docs/account_system_plan.md §4。两站各自部署一套，本路由不感知域名；
// 所有配置来自环境变量。响应统一 JSON，失败体 {ok:false,error,message,...}，
// 所有响应 Cache-Control: no-store。

const express = require('express');
const crypto = require('crypto');
const QRCode = require('qrcode');

const config = require('../account/config');
const { getDb, pruneExpired } = require('../account/db');
const security = require('../account/security');
const mailer = require('../account/mailer');
const captcha = require('../account/captcha');
const { generateSecret, generateURI, verifyOtp } = require('../otp');
const { asyncHandler } = require('../middleware');
const { loadContract, assertSupported } = require('../fnthink/contract');
const verify = require('../fnthink/verify');
const devicestore = require('../fnthink/devicestore');

const router = express.Router();

const MESSAGES = {
  invalid_request: '请求参数不完整或格式不正确',
  invalid_username: '用户名需为 2–24 位字母、数字、下划线或连字符',
  invalid_email: '邮箱格式不正确',
  weak_password: '密码需为 8–128 位，且至少包含字母、数字、符号中的两类',
  email_taken: '该邮箱已被使用',
  username_taken: '该用户名已被使用',
  registration_closed: '当前站点已关闭注册',
  invite_required: '当前为邀请制注册，请输入邀请码',
  invite_invalid: '邀请码不正确',
  invite_not_configured: '邀请码尚未配置，暂时无法注册',
  mail_not_configured: '邮件服务尚未配置，暂时无法发送邮件',
  mail_send_failed: '邮件发送失败，请稍后重试',
  captcha_required: '请先完成人机验证',
  captcha_invalid: '人机验证未通过，请重新验证',
  captcha_misconfigured: '人机验证服务尚未正确配置',
  invalid_token: '链接无效或已过期，请重新申请',
  invalid_credentials: '邮箱/用户名或密码错误',
  email_not_verified: '请先完成邮箱验证',
  too_many_attempts: '尝试次数过多，请稍后再试',
  invalid_2fa_code: '二步验证码或恢复码不正确',
  challenge_expired: '二步验证已过期，请重新登录',
  email_unchanged: '新邮箱与当前邮箱相同',
  cooldown: '操作过于频繁，请稍后再试',
  rate_limited: '请求过于频繁，请稍后再试',
  encryption_key_missing: '服务端加密密钥未配置或不可用',
  unauthorized: '请先登录',
  bad_origin: '请求来源校验失败',
  invalid_alias: '设备备注最多 40 个字符，且不能包含控制字符',
  invalid_address_code: '设备地址码格式不正确',
  invalid_signature: '设备签名校验失败',
  signature_expired: '设备签名时间戳无效或已过期',
  invalid_nonce: '设备请求 nonce 格式不正确',
  nonce_reused: '设备请求已被使用（nonce 重复）',
  device_bound_elsewhere: '该设备已被其他账号绑定',
  device_not_bound: '设备未绑定或已解绑',
  invalid_status: '设备状态快照格式不正确',
  invalid_confirm: '确认信息不匹配，请输入当前用户名以确认注销',
  totp_already_enabled: '二步验证已启用',
  totp_not_setup: '请先开始设置二步验证',
  totp_not_enabled: '二步验证尚未启用',
  fnthink_unavailable: '设备服务暂时不可用',
};

function fail(res, status, error, extra = {}, message = null) {
  return res.status(status).json({
    ok: false,
    error,
    message: message || MESSAGES[error] || error,
    ...extra,
  });
}

function ok(res, status, payload = {}) {
  return res.status(status).json({ ok: true, ...payload });
}

function captchaFailure(res, result) {
  return fail(res, result.status || 400, result.error || 'captcha_invalid', {
    resetCaptcha: result.resetCaptcha === true,
  });
}

// ---------- 路由级限流（叠加在全局 IP 限流之上，按路由桶计数） ----------

const rateBuckets = new Map();

function rateLimit(name, max, windowMs) {
  let lastSweep = 0;
  return (req, res, next) => {
    const now = Date.now();
    if (now - lastSweep >= windowMs) {
      lastSweep = now;
      for (const [key, entry] of rateBuckets) {
        if (now - entry.windowStart > windowMs * 2) rateBuckets.delete(key);
      }
    }
    const key = `${name}:${security.clientIp(req)}`;
    let entry = rateBuckets.get(key);
    if (!entry || now - entry.windowStart > windowMs) {
      entry = { count: 0, windowStart: now };
      rateBuckets.set(key, entry);
    }
    entry.count += 1;
    if (entry.count > max) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((windowMs - (now - entry.windowStart)) / 1000),
      );
      res.setHeader('Retry-After', String(retryAfterSeconds));
      return fail(res, 429, 'rate_limited', { retryAfterSeconds });
    }
    next();
  };
}

const authLimiter = rateLimit('account-auth', 30, 60 * 1000);
const captchaLimiter = rateLimit('account-captcha', 60, 60 * 1000);
const deviceLimiter = rateLimit('account-device', 120, 60 * 1000);

// ---------- 通用中间件 ----------

router.use((req, res, next) => {
  res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate, private');
  res.setHeader('Pragma', 'no-cache');
  next();
});

router.use((req, res, next) => {
  if (['POST', 'PUT', 'PATCH', 'DELETE'].includes(req.method) && !security.isSameOrigin(req)) {
    return fail(res, 403, 'bad_origin');
  }
  next();
});

// ---------- 会话 / 风控 / 一次性 token 辅助 ----------

function issueSession(req, res, accountId) {
  const db = getDb();
  const token = security.randomToken(32);
  const now = Date.now();
  db.prepare(
    'INSERT INTO sessions (account_id, token_hash, created_at, expires_at, last_seen_at, ip, user_agent) VALUES (?, ?, ?, ?, ?, ?, ?)',
  ).run(
    accountId,
    security.hashToken(token),
    now,
    now + config.SESSION_TTL_MS,
    now,
    security.clientIp(req),
    String((req.headers && req.headers['user-agent']) || '').slice(0, 256) || null,
  );
  security.setSessionCookie(res, token, req);
  return token;
}

function currentSession(req) {
  const token = security.getSessionToken(req);
  if (!token) return null;
  const db = getDb();
  const now = Date.now();
  const row = db
    .prepare(
      `SELECT s.id AS session_id, s.token_hash AS session_hash,
              a.id, a.username, a.email, a.password_hash, a.status,
              a.email_verified_at, a.totp_secret_enc, a.totp_pending_enc,
              a.totp_enabled_at, a.created_at, a.updated_at
         FROM sessions s
         JOIN accounts a ON a.id = s.account_id
        WHERE s.token_hash = ? AND s.revoked_at IS NULL AND s.expires_at > ? AND a.status = 'active'`,
    )
    .get(security.hashToken(token), now);
  if (!row) return null;
  db.prepare('UPDATE sessions SET last_seen_at = ? WHERE id = ?').run(now, row.session_id);
  return row;
}

function requireAuth(req, res, next) {
  const session = currentSession(req);
  if (!session) return fail(res, 401, 'unauthorized');
  req.account = session;
  return next();
}

function revokeAllSessions(accountId, exceptSessionId = null) {
  const db = getDb();
  const now = Date.now();
  if (exceptSessionId != null) {
    return db
      .prepare(
        'UPDATE sessions SET revoked_at = ? WHERE account_id = ? AND revoked_at IS NULL AND id <> ?',
      )
      .run(now, accountId, exceptSessionId).changes;
  }
  return db
    .prepare('UPDATE sessions SET revoked_at = ? WHERE account_id = ? AND revoked_at IS NULL')
    .run(now, accountId).changes;
}

function getAccountById(id) {
  return getDb().prepare('SELECT * FROM accounts WHERE id = ?').get(id) || null;
}

function createEmailToken(
  db,
  { accountId, purpose, email = null, newEmail = null, ttlMs = config.EMAIL_TOKEN_TTL_MS },
) {
  const token = security.randomToken(32);
  const now = Date.now();
  db.prepare(
    'INSERT INTO email_tokens (account_id, purpose, token_hash, email, new_email, expires_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
  ).run(accountId, purpose, security.hashToken(token), email, newEmail, now + ttlMs, now);
  return token;
}

function latestTokenCreatedAt(db, accountId, purpose) {
  const row = db
    .prepare(
      'SELECT MAX(created_at) AS created_at FROM email_tokens WHERE account_id = ? AND purpose = ?',
    )
    .get(accountId, purpose);
  return row && row.created_at ? Number(row.created_at) : null;
}

function findConsumableEmailToken(db, rawToken, purpose) {
  if (typeof rawToken !== 'string' || rawToken.length < 16 || rawToken.length > 256) return null;
  const now = Date.now();
  const row = db
    .prepare(
      'SELECT id, account_id, purpose, email, new_email, expires_at, consumed_at FROM email_tokens WHERE token_hash = ? AND purpose = ?',
    )
    .get(security.hashToken(rawToken), purpose);
  if (!row || row.consumed_at || row.expires_at <= now) return null;
  return row;
}

function consumeEmailTokenRow(db, row) {
  const now = Date.now();
  const result = db
    .prepare('UPDATE email_tokens SET consumed_at = ? WHERE id = ? AND consumed_at IS NULL')
    .run(now, row.id);
  return result.changes === 1;
}

/// 风控桶：先看锁定，再看 10 分钟窗口。过期窗口按 0 次处理（不物理删除，失败时覆盖）。
function readRiskBucket(db, bucket, now) {
  const row = db.prepare('SELECT * FROM login_risk WHERE bucket = ?').get(bucket);
  if (!row) return { failures: 0, lockedUntil: null };
  if (row.locked_until && row.locked_until > now) {
    return { failures: row.failures, lockedUntil: row.locked_until };
  }
  if (now - row.window_started_at > config.LOGIN_WINDOW_MS) {
    return { failures: 0, lockedUntil: null };
  }
  return { failures: row.failures, lockedUntil: null };
}

function recordFailure(db, bucket, limit, now) {
  const row = db.prepare('SELECT * FROM login_risk WHERE bucket = ?').get(bucket);
  let failures = 1;
  let windowStartedAt = now;
  if (row && now - row.window_started_at <= config.LOGIN_WINDOW_MS) {
    failures = row.failures + 1;
    windowStartedAt = row.window_started_at;
  }
  const lockedUntil = failures >= limit ? now + config.LOGIN_LOCK_MS : null;
  db.prepare(
    `INSERT INTO login_risk (bucket, failures, window_started_at, locked_until, updated_at)
     VALUES (?, ?, ?, ?, ?)
     ON CONFLICT(bucket) DO UPDATE SET
       failures = excluded.failures,
       window_started_at = excluded.window_started_at,
       locked_until = excluded.locked_until,
       updated_at = excluded.updated_at`,
  ).run(bucket, failures, windowStartedAt, lockedUntil, now);
  return { failures, lockedUntil };
}

function clearRiskBuckets(db, buckets) {
  const stmt = db.prepare('DELETE FROM login_risk WHERE bucket = ?');
  for (const bucket of new Set(buckets.filter(Boolean))) stmt.run(bucket);
}

function clearAccountRisk(db, account, ip, extraBuckets = []) {
  if (!account) return;
  clearRiskBuckets(db, [
    `id:${account.email}`,
    `id:${account.username}`,
    ip ? `ip:${ip}` : null,
    ...extraBuckets,
  ]);
}

function normalizedLoginIdentifier(raw) {
  if (typeof raw !== 'string') return null;
  const value = raw.trim().toLowerCase();
  if (!value || value.length > 254 || /[\x00-\x1f\x7f]/.test(value)) return null;
  return value;
}

function normalizeRecoveryCode(raw) {
  return String(raw || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '');
}

function generateRecoveryCodesPlain() {
  const codes = [];
  for (let i = 0; i < 8; i += 1) {
    const raw = crypto.randomBytes(5).toString('hex').toUpperCase();
    codes.push(`${raw.slice(0, 5)}-${raw.slice(5)}`);
  }
  return codes;
}

async function hashRecoveryCodes(codes) {
  const hashes = [];
  for (const code of codes) hashes.push(await security.hashPassword(normalizeRecoveryCode(code)));
  return hashes;
}

/// 校验 TOTP 或恢复码。consumeRecovery=false 用于“先校验，等发信等步骤成功后再消费”的场景。
async function verifySecondFactor(account, rawCode, { consumeRecovery = true } = {}) {
  if (!account || !account.totp_enabled_at || !account.totp_secret_enc) {
    return { ok: true, skipped: true };
  }
  if (typeof rawCode !== 'string' || !rawCode.trim()) {
    return { ok: false, reason: 'invalid' };
  }
  const code = rawCode.trim();
  const compact = code.replace(/\s+/g, '');
  if (/^\d{6}$/.test(compact)) {
    const key = config.encryptionKey();
    if (!key) return { ok: false, reason: 'encryption_key_missing' };
    const secret = security.decryptTotpSecret(account.totp_secret_enc, key);
    if (!secret) return { ok: false, reason: 'encryption_key_missing' };
    let valid = false;
    try {
      valid = await verifyOtp(secret, compact);
    } catch (_) {
      valid = false;
    }
    return valid ? { ok: true, usedTotp: true } : { ok: false, reason: 'invalid' };
  }

  const normalized = normalizeRecoveryCode(code);
  if (!normalized) return { ok: false, reason: 'invalid' };
  const db = getDb();
  const rows = db
    .prepare('SELECT id, code_hash FROM recovery_codes WHERE account_id = ? AND used_at IS NULL')
    .all(account.id);
  for (const row of rows) {
    if (await security.verifyPassword(normalized, row.code_hash)) {
      if (!consumeRecovery) return { ok: true, usedRecovery: true, recoveryCodeId: row.id };
      const claimed = db
        .prepare('UPDATE recovery_codes SET used_at = ? WHERE id = ? AND used_at IS NULL')
        .run(Date.now(), row.id);
      if (claimed.changes !== 1) return { ok: false, reason: 'invalid' };
      return { ok: true, usedRecovery: true, recoveryCodeId: row.id };
    }
  }
  return { ok: false, reason: 'invalid' };
}

function consumeRecoveryCodeById(db, id) {
  return (
    db
      .prepare('UPDATE recovery_codes SET used_at = ? WHERE id = ? AND used_at IS NULL')
      .run(Date.now(), id).changes === 1
  );
}

// ---------- 设备辅助 ----------

let cachedContract = null;

function getContract() {
  if (!cachedContract) cachedContract = assertSupported(loadContract());
  return cachedContract;
}

function loadDeviceRecord(addressCode) {
  const contract = getContract();
  const devices = devicestore.loadDevices();
  return { contract, record: devices[addressCode] || null };
}

function verifyDeviceSignature(addressCode, text, signatureB64) {
  if (typeof signatureB64 !== 'string' || !signatureB64) return false;
  try {
    const { contract, record } = loadDeviceRecord(addressCode);
    if (!record || typeof record.publicKey !== 'string') return false;
    return verify.verifySignature(
      contract,
      record.publicKey,
      Buffer.from(text, 'utf8'),
      signatureB64,
    );
  } catch (e) {
    console.error('[account] 设备验签读取失败:', e.message);
    return false;
  }
}

function parseTimestamp(raw) {
  if (typeof raw === 'number' && Number.isInteger(raw)) return raw;
  if (typeof raw === 'string' && /^\d{1,12}$/.test(raw.trim())) return Number(raw.trim());
  return null;
}

function timestampFresh(ts, nowMs) {
  if (ts === null) return false;
  const nowSec = Math.floor(nowMs / 1000);
  return Math.abs(nowSec - ts) <= 300;
}

function claimDeviceNonce(scope, addressCode, nonce, now) {
  const db = getDb();
  db.prepare('DELETE FROM bind_nonces WHERE expires_at < ?').run(now);
  const result = db
    .prepare(
      'INSERT OR IGNORE INTO bind_nonces (scope, address_code, nonce, expires_at, created_at) VALUES (?, ?, ?, ?, ?)',
    )
    .run(scope, addressCode, nonce, now + 10 * 60 * 1000, now);
  return result.changes === 1;
}

function canonicalizeStatus(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return { ok: false };
  }
  const keys = Object.keys(raw);
  if (keys.length > 24) return { ok: false };
  const sorted = {};
  for (const key of keys.sort()) {
    if (!/^[A-Za-z][A-Za-z0-9_]{0,31}$/.test(key)) return { ok: false };
    const value = raw[key];
    if (value === null || typeof value === 'boolean') {
      sorted[key] = value;
    } else if (typeof value === 'number') {
      if (!Number.isFinite(value)) return { ok: false };
      sorted[key] = value;
    } else if (typeof value === 'string') {
      if (Array.from(value).length > 200) return { ok: false };
      if (/[\x00-\x1f\x7f]/.test(value)) return { ok: false };
      sorted[key] = value;
    } else {
      return { ok: false };
    }
  }
  const json = JSON.stringify(sorted);
  if (Buffer.byteLength(json, 'utf8') > 4096) return { ok: false };
  return { ok: true, json, hash: security.sha256Hex(json) };
}

function buildDeviceView(row, { now = Date.now(), snapshot = undefined } = {}) {
  const db = getDb();
  let deviceRecord = null;
  let contract = null;
  try {
    const loaded = loadDeviceRecord(row.address_code);
    deviceRecord = loaded.record;
    contract = loaded.contract;
  } catch (e) {
    console.error('[account] 设备表读取失败:', e.message);
  }
  let presence = 'unknown';
  if (contract && deviceRecord) {
    try {
      presence = devicestore.devicePresence(contract, deviceRecord, now);
    } catch (_) {
      presence = 'unknown';
    }
  }
  const registeredName =
    deviceRecord && typeof deviceRecord.name === 'string' ? deviceRecord.name.trim() : '';
  const displayName = row.display_name || registeredName || row.address_code;
  const snap =
    snapshot !== undefined
      ? snapshot
      : db
          .prepare(
            'SELECT status_json, updated_at FROM device_status_latest WHERE address_code = ? AND account_id = ?',
          )
          .get(row.address_code, row.account_id);
  let status = null;
  if (snap) {
    let data = null;
    try {
      data = JSON.parse(snap.status_json);
    } catch (_) {
      data = null;
    }
    if (data && typeof data === 'object') status = { data, updatedAt: snap.updated_at };
  }
  return {
    addressCode: row.address_code,
    displayName,
    alias: row.display_name || '',
    registeredName,
    name: displayName,
    role: row.role,
    presence,
    lastSeenAt:
      deviceRecord && Number.isFinite(deviceRecord.lastSeenAt) ? deviceRecord.lastSeenAt : null,
    statusVisible: Boolean(row.status_visible),
    sameAccountL1: Boolean(row.same_account_l1),
    archiveEnabled: Boolean(row.archive_enabled),
    boundAt: row.bound_at,
    status,
  };
}

// ---------- 配置 / 验证码 ----------

router.get(
  '/config',
  asyncHandler(async (req, res) => {
    const mode = config.registrationMode();
    return ok(res, 200, {
      registrationMode: mode,
      inviteRequired: mode === 'invite',
      mailConfigured: mailer.isConfigured(),
      captcha: captcha.publicConfig(),
      siteUrl: config.siteUrl(req),
    });
  }),
);

router.post(
  '/captcha/challenge',
  captchaLimiter,
  asyncHandler(async (req, res) => {
    const cfg = captcha.publicConfig();
    if (cfg.provider !== 'cap' || !cfg.configured) {
      return res.status(503).json({ success: false, error: 'captcha_misconfigured' });
    }
    try {
      const result = await captcha.generateCapChallenge();
      return res.json(result);
    } catch (e) {
      console.error('[account] Cap challenge 生成失败:', e.message);
      return res.status(503).json({ success: false, error: 'captcha_misconfigured' });
    }
  }),
);

router.post(
  '/captcha/redeem',
  captchaLimiter,
  asyncHandler(async (req, res) => {
    const cfg = captcha.publicConfig();
    if (cfg.provider !== 'cap' || !cfg.configured) {
      return res.status(503).json({ success: false, error: 'captcha_misconfigured' });
    }
    try {
      const result = await captcha.redeemCapChallenge(req.body || {});
      return res.json(result);
    } catch (e) {
      console.error('[account] Cap redeem 失败:', e.message);
      return res.status(503).json({ success: false, error: 'captcha_misconfigured' });
    }
  }),
);

// ---------- 注册 / 邮箱验证 ----------

router.post(
  '/register',
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const username = security.normalizeUsername(body.username);
    if (!username) return fail(res, 400, 'invalid_username');
    const email = security.normalizeEmail(body.email);
    if (!email) return fail(res, 400, 'invalid_email');
    if (!security.isStrongPassword(body.password)) return fail(res, 400, 'weak_password');

    const mode = config.registrationMode();
    if (mode === 'closed') return fail(res, 403, 'registration_closed');
    if (!mailer.isConfigured()) return fail(res, 503, 'mail_not_configured');

    if (mode === 'invite') {
      const configuredCode = config.inviteCode();
      if (!configuredCode) return fail(res, 503, 'invite_not_configured');
      if (typeof body.inviteCode !== 'string' || !body.inviteCode.trim()) {
        return fail(res, 403, 'invite_required');
      }
      if (!security.constantTimeEqual(body.inviteCode.trim(), configuredCode)) {
        return fail(res, 403, 'invite_invalid');
      }
    }

    const captchaResult = await captcha.verifyCaptcha(
      req,
      body.captchaToken || body.captcha_token || body.captcha,
    );
    if (!captchaResult.ok) return captchaFailure(res, captchaResult);

    const db = getDb();
    const now = Date.now();
    pruneExpired(now);
    if (db.prepare('SELECT 1 FROM accounts WHERE email = ?').get(email)) {
      return fail(res, 409, 'email_taken');
    }
    if (db.prepare('SELECT 1 FROM accounts WHERE username = ?').get(username)) {
      return fail(res, 409, 'username_taken');
    }

    const id = crypto.randomUUID();
    const passwordHash = await security.hashPassword(body.password);
    try {
      db.prepare(
        `INSERT INTO accounts (id, username, email, password_hash, status, created_at, updated_at)
         VALUES (?, ?, ?, ?, 'pending', ?, ?)`,
      ).run(id, username, email, passwordHash, now, now);
    } catch (e) {
      if (/UNIQUE constraint failed: accounts\.email/i.test(e.message)) {
        return fail(res, 409, 'email_taken');
      }
      if (/UNIQUE constraint failed: accounts\.username/i.test(e.message)) {
        return fail(res, 409, 'username_taken');
      }
      throw e;
    }

    const token = createEmailToken(db, { accountId: id, purpose: 'verify_email', email });
    const link = `${config.siteUrl(req)}/account.html?verify=${encodeURIComponent(token)}`;
    try {
      await mailer.sendVerifyEmail({ to: email, username, link });
    } catch (e) {
      console.error('[account] 注册验证邮件发送失败:', e.message);
      try {
        db.prepare('DELETE FROM accounts WHERE id = ?').run(id);
      } catch (cleanupError) {
        console.error('[account] 注册失败回滚账号失败:', cleanupError.message);
      }
      security.audit(db, {
        accountId: null,
        event: 'register_mail_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
      return fail(res, 502, 'mail_send_failed');
    }

    security.audit(db, {
      accountId: id,
      event: 'register',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 201, {
      pending: true,
      email,
      message: '验证邮件已发送，请查收并完成验证',
    });
  }),
);

router.post(
  '/verify-email',
  authLimiter,
  asyncHandler(async (req, res) => {
    const token = (req.body || {}).token;
    if (typeof token !== 'string' || !token.trim()) return fail(res, 400, 'invalid_token');
    const db = getDb();
    const row = findConsumableEmailToken(db, token.trim(), 'verify_email');
    if (!row) return fail(res, 400, 'invalid_token');
    const account = getAccountById(row.account_id);
    if (!account) return fail(res, 400, 'invalid_token');
    if (!consumeEmailTokenRow(db, row)) return fail(res, 400, 'invalid_token');

    const now = Date.now();
    db.prepare(
      "UPDATE accounts SET status = 'active', email_verified_at = COALESCE(email_verified_at, ?), updated_at = ? WHERE id = ?",
    ).run(now, now, account.id);
    // 其余未消费的验证邮件 token 一并作废，避免旧邮件再点出第二个会话。
    db.prepare(
      "UPDATE email_tokens SET consumed_at = ? WHERE account_id = ? AND purpose = 'verify_email' AND consumed_at IS NULL",
    ).run(now, account.id);

    issueSession(req, res, account.id);
    const updated = getAccountById(account.id);
    security.audit(db, {
      accountId: account.id,
      event: 'email_verified',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, { account: security.publicAccount(updated) });
  }),
);

router.post(
  '/resend-verification',
  authLimiter,
  asyncHandler(async (req, res) => {
    const email = security.normalizeEmail((req.body || {}).email);
    if (!email) return fail(res, 400, 'invalid_email');
    if (!mailer.isConfigured()) return fail(res, 503, 'mail_not_configured');

    const db = getDb();
    const account = db.prepare('SELECT * FROM accounts WHERE email = ?').get(email);
    const generic = () =>
      ok(res, 200, {
        message: '如果该邮箱存在待验证账号，验证邮件已重新发送',
      });
    if (!account || account.status !== 'pending') return generic();

    const now = Date.now();
    const last = latestTokenCreatedAt(db, account.id, 'verify_email');
    if (last !== null && now - last < config.EMAIL_RESEND_COOLDOWN_MS) return generic();

    const token = createEmailToken(db, {
      accountId: account.id,
      purpose: 'verify_email',
      email,
    });
    const link = `${config.siteUrl(req)}/account.html?verify=${encodeURIComponent(token)}`;
    try {
      await mailer.sendVerifyEmail({ to: email, username: account.username, link });
      security.audit(db, {
        accountId: account.id,
        event: 'resend_verification',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
    } catch (e) {
      console.error('[account] 重发验证邮件失败:', e.message);
    }
    return generic();
  }),
);

// ---------- 登录 / 二次验证 / 登出 ----------

router.post(
  '/login',
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const identifier = normalizedLoginIdentifier(body.identifier);
    if (!identifier || typeof body.password !== 'string') {
      return fail(res, 400, 'invalid_request');
    }
    const db = getDb();
    const now = Date.now();
    pruneExpired(now);
    const ip = security.clientIp(req);
    const ipBucket = `ip:${ip}`;
    const idBucket = `id:${identifier}`;

    const ipState = readRiskBucket(db, ipBucket, now);
    const idState = readRiskBucket(db, idBucket, now);
    const lockedUntil = Math.max(ipState.lockedUntil || 0, idState.lockedUntil || 0);
    if (lockedUntil > now) {
      const retryAfterSeconds = Math.ceil((lockedUntil - now) / 1000);
      res.setHeader('Retry-After', String(retryAfterSeconds));
      return fail(res, 429, 'too_many_attempts', {
        retryAfterSeconds,
        captchaRequired: idState.failures >= 1,
      });
    }
    const captchaRequired = idState.failures >= 1;
    if (captchaRequired) {
      const captchaResult = await captcha.verifyCaptcha(
        req,
        body.captchaToken || body.captcha_token || body.captcha,
      );
      if (!captchaResult.ok) {
        return fail(res, captchaResult.status || 400, captchaResult.error, {
          resetCaptcha: true,
          captchaRequired: true,
        });
      }
    }

    const account = db
      .prepare('SELECT * FROM accounts WHERE email = ? OR username = ? LIMIT 1')
      .get(identifier, identifier);

    if (!account) {
      await security.burnPasswordCheck(body.password);
      recordFailure(db, idBucket, config.LOGIN_ID_MAX_FAILURES, now);
      recordFailure(db, ipBucket, config.LOGIN_IP_MAX_FAILURES, now);
      security.audit(db, {
        accountId: null,
        event: 'login_failed',
        ip,
        userAgent: req.headers['user-agent'],
        detail: { reason: 'invalid_credentials' },
      });
      return fail(res, 401, 'invalid_credentials', {
        captchaRequired: true,
        resetCaptcha: true,
      });
    }

    const passwordOk = await security.verifyPassword(body.password, account.password_hash);
    if (!passwordOk) {
      recordFailure(db, idBucket, config.LOGIN_ID_MAX_FAILURES, now);
      recordFailure(db, ipBucket, config.LOGIN_IP_MAX_FAILURES, now);
      security.audit(db, {
        accountId: account.id,
        event: 'login_failed',
        ip,
        userAgent: req.headers['user-agent'],
        detail: { reason: 'invalid_credentials' },
      });
      return fail(res, 401, 'invalid_credentials', {
        captchaRequired: true,
        resetCaptcha: true,
      });
    }

    if (account.status !== 'active') {
      security.audit(db, {
        accountId: account.id,
        event: 'login_pending',
        ip,
        userAgent: req.headers['user-agent'],
      });
      return fail(res, 403, 'email_not_verified', { email: account.email });
    }

    if (account.totp_enabled_at && account.totp_secret_enc) {
      const challengeToken = security.randomToken(32);
      db.prepare(
        'INSERT INTO login_challenges (account_id, token_hash, expires_at, created_at) VALUES (?, ?, ?, ?)',
      ).run(
        account.id,
        security.hashToken(challengeToken),
        now + config.LOGIN_CHALLENGE_TTL_MS,
        now,
      );
      security.audit(db, {
        accountId: account.id,
        event: 'login_2fa_challenge',
        ip,
        userAgent: req.headers['user-agent'],
      });
      return ok(res, 200, {
        twoFactorRequired: true,
        challengeToken,
        expiresInSeconds: Math.floor(config.LOGIN_CHALLENGE_TTL_MS / 1000),
      });
    }

    issueSession(req, res, account.id);
    clearAccountRisk(db, account, ip, [idBucket, ipBucket]);
    security.audit(db, {
      accountId: account.id,
      event: 'login_success',
      ip,
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, { account: security.publicAccount(account) });
  }),
);

router.post(
  '/login/2fa',
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const challengeToken = body.challengeToken;
    const code = body.code;
    if (
      typeof challengeToken !== 'string' ||
      !challengeToken.trim() ||
      typeof code !== 'string' ||
      !code.trim()
    ) {
      return fail(res, 400, 'invalid_request');
    }
    const db = getDb();
    const now = Date.now();
    const challenge = db
      .prepare('SELECT * FROM login_challenges WHERE token_hash = ?')
      .get(security.hashToken(challengeToken.trim()));
    if (
      !challenge ||
      challenge.consumed_at ||
      challenge.expires_at <= now ||
      challenge.attempts >= config.LOGIN_CHALLENGE_MAX_ATTEMPTS
    ) {
      return fail(res, 401, 'challenge_expired');
    }
    const account = getAccountById(challenge.account_id);
    if (!account || account.status !== 'active') {
      return fail(res, 401, 'challenge_expired');
    }

    const result = await verifySecondFactor(account, code, { consumeRecovery: true });
    if (!result.ok) {
      if (result.reason === 'encryption_key_missing') {
        return fail(res, 503, 'encryption_key_missing');
      }
      const attempts = challenge.attempts + 1;
      const exhausted = attempts >= config.LOGIN_CHALLENGE_MAX_ATTEMPTS;
      db.prepare('UPDATE login_challenges SET attempts = ?, consumed_at = ? WHERE id = ?').run(
        attempts,
        exhausted ? now : null,
        challenge.id,
      );
      security.audit(db, {
        accountId: account.id,
        event: 'login_2fa_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
      return fail(
        res,
        401,
        exhausted ? 'challenge_expired' : 'invalid_2fa_code',
        exhausted ? {} : { attemptsRemaining: config.LOGIN_CHALLENGE_MAX_ATTEMPTS - attempts },
      );
    }

    const claimed = db
      .prepare('UPDATE login_challenges SET consumed_at = ? WHERE id = ? AND consumed_at IS NULL')
      .run(now, challenge.id);
    if (claimed.changes !== 1) return fail(res, 401, 'challenge_expired');

    const ip = security.clientIp(req);
    issueSession(req, res, account.id);
    clearAccountRisk(db, account, ip);
    security.audit(db, {
      accountId: account.id,
      event: 'login_2fa_success',
      ip,
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, { account: security.publicAccount(account) });
  }),
);

router.post(
  '/logout',
  asyncHandler(async (req, res) => {
    const token = security.getSessionToken(req);
    if (token) {
      const db = getDb();
      const hash = security.hashToken(token);
      const session = db
        .prepare('SELECT id, account_id FROM sessions WHERE token_hash = ? AND revoked_at IS NULL')
        .get(hash);
      if (session) {
        db.prepare('UPDATE sessions SET revoked_at = ? WHERE id = ?').run(Date.now(), session.id);
        security.audit(db, {
          accountId: session.account_id,
          event: 'logout',
          ip: security.clientIp(req),
          userAgent: req.headers['user-agent'],
        });
      }
    }
    security.clearSessionCookie(res, req);
    return ok(res, 200);
  }),
);

router.get(
  '/me',
  requireAuth,
  asyncHandler(async (req, res) => ok(res, 200, { account: security.publicAccount(req.account) })),
);

// ---------- 密码找回 / 重置 / 修改 ----------

router.post(
  '/password/forgot',
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const email = security.normalizeEmail(body.email);
    if (!email) return fail(res, 400, 'invalid_email');
    if (!mailer.isConfigured()) return fail(res, 503, 'mail_not_configured');
    const captchaResult = await captcha.verifyCaptcha(
      req,
      body.captchaToken || body.captcha_token || body.captcha,
    );
    if (!captchaResult.ok) return captchaFailure(res, captchaResult);

    const generic = () =>
      ok(res, 200, {
        message: '如果该邮箱已注册，我们已发送重置邮件，请查收',
      });
    const db = getDb();
    const account = db
      .prepare("SELECT * FROM accounts WHERE email = ? AND status = 'active'")
      .get(email);
    if (!account) return generic();

    const now = Date.now();
    const last = latestTokenCreatedAt(db, account.id, 'password_reset');
    if (last !== null && now - last < config.EMAIL_RESEND_COOLDOWN_MS) return generic();

    const token = createEmailToken(db, { accountId: account.id, purpose: 'password_reset', email });
    const link = `${config.siteUrl(req)}/account.html?reset=${encodeURIComponent(token)}`;
    try {
      await mailer.sendResetEmail({ to: email, username: account.username, link });
      security.audit(db, {
        accountId: account.id,
        event: 'password_forgot',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
    } catch (e) {
      console.error('[account] 重置密码邮件发送失败:', e.message);
      db.prepare('UPDATE email_tokens SET consumed_at = ? WHERE token_hash = ?').run(
        now,
        security.hashToken(token),
      );
    }
    return generic();
  }),
);

router.post(
  '/password/reset',
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    if (typeof body.token !== 'string' || !body.token.trim())
      return fail(res, 400, 'invalid_token');
    if (!security.isStrongPassword(body.password)) return fail(res, 400, 'weak_password');
    const db = getDb();
    const row = findConsumableEmailToken(db, body.token.trim(), 'password_reset');
    if (!row) return fail(res, 400, 'invalid_token');
    const account = getAccountById(row.account_id);
    if (!account) return fail(res, 400, 'invalid_token');

    const passwordHash = await security.hashPassword(body.password);
    const now = Date.now();
    if (!consumeEmailTokenRow(db, row)) return fail(res, 400, 'invalid_token');
    db.prepare('UPDATE accounts SET password_hash = ?, updated_at = ? WHERE id = ?').run(
      passwordHash,
      now,
      account.id,
    );
    revokeAllSessions(account.id);
    db.prepare(
      'UPDATE login_challenges SET consumed_at = ? WHERE account_id = ? AND consumed_at IS NULL',
    ).run(now, account.id);
    clearAccountRisk(db, account, null);
    security.audit(db, {
      accountId: account.id,
      event: 'password_reset',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    security.clearSessionCookie(res, req);
    return ok(res, 200);
  }),
);

router.post(
  '/password/change',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    if (typeof body.currentPassword !== 'string' || !body.currentPassword) {
      return fail(res, 400, 'invalid_credentials');
    }
    const db = getDb();
    const fresh = getAccountById(req.account.id);
    if (!fresh) return fail(res, 401, 'unauthorized');
    const currentOk = await security.verifyPassword(body.currentPassword, fresh.password_hash);
    if (!currentOk) {
      security.audit(db, {
        accountId: fresh.id,
        event: 'password_change_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
      return fail(res, 400, 'invalid_credentials');
    }
    if (!security.isStrongPassword(body.newPassword)) return fail(res, 400, 'weak_password');
    const passwordHash = await security.hashPassword(body.newPassword);
    const now = Date.now();
    db.prepare('UPDATE accounts SET password_hash = ?, updated_at = ? WHERE id = ?').run(
      passwordHash,
      now,
      fresh.id,
    );
    const revokedOtherSessions = revokeAllSessions(fresh.id, req.account.session_id);
    security.audit(db, {
      accountId: fresh.id,
      event: 'password_change',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { revokedOtherSessions },
    });
    return ok(res, 200, { revokedOtherSessions });
  }),
);

// ---------- 邮箱换绑 ----------

router.post(
  '/email/change/request',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const newEmail = security.normalizeEmail(
      body.newEmail !== undefined ? body.newEmail : body.email,
    );
    if (!newEmail) return fail(res, 400, 'invalid_email');
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    if (newEmail === account.email) return fail(res, 400, 'email_unchanged');
    if (
      db.prepare('SELECT 1 FROM accounts WHERE email = ? AND id <> ?').get(newEmail, account.id)
    ) {
      return fail(res, 409, 'email_taken');
    }
    if (typeof body.password !== 'string' || !body.password) {
      return fail(res, 400, 'invalid_credentials');
    }
    const passwordOk = await security.verifyPassword(body.password, account.password_hash);
    if (!passwordOk) return fail(res, 400, 'invalid_credentials');

    let secondFactor = { ok: true, skipped: true };
    if (account.totp_enabled_at && account.totp_secret_enc) {
      const code = body.code !== undefined ? body.code : body.totpCode;
      secondFactor = await verifySecondFactor(account, code, { consumeRecovery: false });
      if (!secondFactor.ok) {
        if (secondFactor.reason === 'encryption_key_missing') {
          return fail(res, 503, 'encryption_key_missing');
        }
        return fail(res, 400, 'invalid_2fa_code');
      }
    }

    if (!mailer.isConfigured()) return fail(res, 503, 'mail_not_configured');
    const now = Date.now();
    const last = latestTokenCreatedAt(db, account.id, 'email_change_new');
    if (last !== null && now - last < config.EMAIL_RESEND_COOLDOWN_MS) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((config.EMAIL_RESEND_COOLDOWN_MS - (now - last)) / 1000),
      );
      res.setHeader('Retry-After', String(retryAfterSeconds));
      return fail(res, 429, 'cooldown', { retryAfterSeconds });
    }

    let usedRecoveryCodeId = null;
    if (secondFactor.usedRecovery && secondFactor.recoveryCodeId) {
      if (!consumeRecoveryCodeById(db, secondFactor.recoveryCodeId)) {
        return fail(res, 400, 'invalid_2fa_code');
      }
      usedRecoveryCodeId = secondFactor.recoveryCodeId;
    }

    const token = createEmailToken(db, {
      accountId: account.id,
      purpose: 'email_change_new',
      email: account.email,
      newEmail,
    });
    const link = `${config.siteUrl(req)}/account.html?change_email=${encodeURIComponent(token)}`;
    try {
      await mailer.sendEmailChangeConfirm({
        to: newEmail,
        username: account.username,
        newEmail,
        link,
      });
    } catch (e) {
      console.error('[account] 换绑确认邮件发送失败:', e.message);
      db.prepare('UPDATE email_tokens SET consumed_at = ? WHERE token_hash = ?').run(
        Date.now(),
        security.hashToken(token),
      );
      if (usedRecoveryCodeId) {
        db.prepare('UPDATE recovery_codes SET used_at = NULL WHERE id = ?').run(usedRecoveryCodeId);
      }
      return fail(res, 502, 'mail_send_failed');
    }

    security.audit(db, {
      accountId: account.id,
      event: 'email_change_requested',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, {
      newEmail,
      message: '确认邮件已发送至新邮箱，请在 30 分钟内完成确认',
    });
  }),
);

router.post(
  '/email/change/confirm',
  authLimiter,
  asyncHandler(async (req, res) => {
    const token = (req.body || {}).token;
    if (typeof token !== 'string' || !token.trim()) return fail(res, 400, 'invalid_token');
    const db = getDb();
    const row = findConsumableEmailToken(db, token.trim(), 'email_change_new');
    if (!row) return fail(res, 400, 'invalid_token');
    const account = getAccountById(row.account_id);
    if (!account) return fail(res, 400, 'invalid_token');
    const newEmail = security.normalizeEmail(row.new_email);
    if (!newEmail) return fail(res, 400, 'invalid_token');
    if (
      db.prepare('SELECT 1 FROM accounts WHERE email = ? AND id <> ?').get(newEmail, account.id)
    ) {
      return fail(res, 400, 'email_taken');
    }
    const oldEmail = account.email;
    const now = Date.now();
    if (!consumeEmailTokenRow(db, row)) return fail(res, 400, 'invalid_token');
    try {
      db.prepare(
        'UPDATE accounts SET email = ?, email_verified_at = ?, updated_at = ? WHERE id = ?',
      ).run(newEmail, now, now, account.id);
    } catch (e) {
      if (/UNIQUE constraint failed: accounts\.email/i.test(e.message)) {
        return fail(res, 400, 'email_taken');
      }
      throw e;
    }
    db.prepare(
      "UPDATE email_tokens SET consumed_at = ? WHERE account_id = ? AND purpose = 'email_change_new' AND consumed_at IS NULL",
    ).run(now, account.id);
    revokeAllSessions(account.id);
    clearAccountRisk(db, account, null, [`id:${newEmail}`]);
    security.audit(db, {
      accountId: account.id,
      event: 'email_changed',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });

    try {
      await mailer.sendEmailChangedNotice({
        to: oldEmail,
        username: account.username,
        oldEmail,
        newEmail,
      });
    } catch (e) {
      console.error('[account] 旧邮箱安全通知发送失败:', e.message);
    }

    security.clearSessionCookie(res, req);
    return ok(res, 200, { email: newEmail });
  }),
);

// ---------- TOTP 二步验证 ----------

router.post(
  '/totp/setup',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const key = config.encryptionKey();
    if (!key) return fail(res, 503, 'encryption_key_missing');
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    if (account.totp_enabled_at && account.totp_secret_enc) {
      return fail(res, 409, 'totp_already_enabled');
    }
    const secret = generateSecret(32);
    const otpauth = generateURI({
      secret,
      label: account.email,
      issuer: '通知推送助手',
    });
    let qrCodeDataUrl;
    try {
      qrCodeDataUrl = await QRCode.toDataURL(otpauth);
    } catch (e) {
      console.error('[account] 生成 TOTP 二维码失败:', e.message);
      return fail(res, 500, 'invalid_request', {}, '生成二维码失败');
    }
    const encrypted = security.encryptTotpSecret(secret, key);
    db.prepare('UPDATE accounts SET totp_pending_enc = ?, updated_at = ? WHERE id = ?').run(
      encrypted,
      Date.now(),
      account.id,
    );
    security.audit(db, {
      accountId: account.id,
      event: 'totp_setup',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, { secret, otpauth, qrCodeDataUrl });
  }),
);

router.post(
  '/totp/enable',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const key = config.encryptionKey();
    if (!key) return fail(res, 503, 'encryption_key_missing');
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    if (!account.totp_pending_enc) return fail(res, 400, 'totp_not_setup');
    const secret = security.decryptTotpSecret(account.totp_pending_enc, key);
    if (!secret) return fail(res, 400, 'totp_not_setup');
    const rawCode = (req.body || {}).code;
    const code = typeof rawCode === 'string' ? rawCode.replace(/\s+/g, '') : '';
    if (!/^\d{6}$/.test(code)) return fail(res, 400, 'invalid_2fa_code');
    let valid = false;
    try {
      valid = await verifyOtp(secret, code);
    } catch (_) {
      valid = false;
    }
    if (!valid) return fail(res, 400, 'invalid_2fa_code');

    const recoveryCodes = generateRecoveryCodesPlain();
    const hashes = await hashRecoveryCodes(recoveryCodes);
    const now = Date.now();
    const encrypted = security.encryptTotpSecret(secret, key);
    db.exec('BEGIN IMMEDIATE');
    try {
      db.prepare(
        `UPDATE accounts
            SET totp_secret_enc = ?, totp_pending_enc = NULL, totp_enabled_at = ?, updated_at = ?
          WHERE id = ?`,
      ).run(encrypted, now, now, account.id);
      db.prepare('DELETE FROM recovery_codes WHERE account_id = ?').run(account.id);
      const stmt = db.prepare(
        'INSERT INTO recovery_codes (account_id, code_hash, created_at) VALUES (?, ?, ?)',
      );
      for (const hash of hashes) stmt.run(account.id, hash, now);
      db.exec('COMMIT');
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    }
    security.audit(db, {
      accountId: account.id,
      event: 'totp_enabled',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, { recoveryCodes });
  }),
);

router.post(
  '/totp/disable',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const password = (req.body || {}).password;
    if (typeof password !== 'string' || !password) return fail(res, 401, 'invalid_credentials');
    const passwordOk = await security.verifyPassword(password, account.password_hash);
    if (!passwordOk) return fail(res, 401, 'invalid_credentials');
    if (!account.totp_enabled_at && !account.totp_secret_enc && !account.totp_pending_enc) {
      return fail(res, 400, 'totp_not_enabled');
    }
    const now = Date.now();
    db.prepare(
      'UPDATE accounts SET totp_secret_enc = NULL, totp_pending_enc = NULL, totp_enabled_at = NULL, updated_at = ? WHERE id = ?',
    ).run(now, account.id);
    db.prepare('DELETE FROM recovery_codes WHERE account_id = ?').run(account.id);
    security.audit(db, {
      accountId: account.id,
      event: 'totp_disabled',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200);
  }),
);

// ---------- 个人中心：设备列表 / 改名 / 解绑 ----------

router.get(
  '/devices',
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const now = Date.now();
    const rows = db
      .prepare(
        'SELECT * FROM account_devices WHERE account_id = ? AND revoked_at IS NULL ORDER BY bound_at DESC',
      )
      .all(req.account.id);
    const devices = rows.map((row) => buildDeviceView(row, { now }));
    return ok(res, 200, { devices, serverTime: now });
  }),
);

router.patch(
  '/devices/:addressCode',
  deviceLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const addressCode = security.normalizeAddressCode(req.params.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const alias = security.normalizeAlias((req.body || {}).alias);
    if (alias === null) return fail(res, 400, 'invalid_alias');
    const db = getDb();
    const result = db
      .prepare(
        'UPDATE account_devices SET display_name = ? WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL',
      )
      .run(alias, req.account.id, addressCode);
    if (result.changes !== 1) return fail(res, 404, 'device_not_bound');
    security.audit(db, {
      accountId: req.account.id,
      event: 'device_alias_updated',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode },
    });
    return ok(res, 200, { addressCode, alias });
  }),
);

router.delete(
  '/devices/:addressCode',
  deviceLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const addressCode = security.normalizeAddressCode(req.params.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const db = getDb();
    const now = Date.now();
    const result = db
      .prepare(
        'UPDATE account_devices SET revoked_at = ? WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL',
      )
      .run(now, req.account.id, addressCode);
    if (result.changes !== 1) return fail(res, 404, 'device_not_bound');
    db.prepare('DELETE FROM device_status_latest WHERE address_code = ? AND account_id = ?').run(
      addressCode,
      req.account.id,
    );
    security.audit(db, {
      accountId: req.account.id,
      event: 'device_unbound',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode },
    });
    return ok(res, 200);
  }),
);

// ---------- 设备签名绑定 / 状态上报（一期协议，Android 二期接入） ----------

router.post(
  '/devices/bind',
  deviceLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(body.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const ts = parseTimestamp(body.ts);
    if (!timestampFresh(ts, Date.now())) return fail(res, 400, 'signature_expired');
    if (!security.isValidNonce(body.nonce)) return fail(res, 400, 'invalid_nonce');
    if (typeof body.signature !== 'string' || !body.signature.trim()) {
      return fail(res, 401, 'invalid_signature');
    }
    const alias = body.alias === undefined ? '' : security.normalizeAlias(body.alias);
    if (alias === null) return fail(res, 400, 'invalid_alias');

    const boolOr = (value, fallback) => {
      if (value === undefined) return fallback;
      if (typeof value === 'boolean') return value;
      if (value === 0 || value === 1) return Boolean(value);
      return null;
    };
    const statusVisible = boolOr(body.statusVisible, true);
    const sameAccountL1 = boolOr(body.sameAccountL1, false);
    const archiveEnabled = boolOr(body.archiveEnabled, false);
    if (statusVisible === null || sameAccountL1 === null || archiveEnabled === null) {
      return fail(res, 400, 'invalid_request');
    }

    const signedText = [
      'fnthink-account-bind-v1',
      req.account.id,
      addressCode,
      statusVisible ? '1' : '0',
      sameAccountL1 ? '1' : '0',
      archiveEnabled ? '1' : '0',
      alias,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }

    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('bind', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }

    const active = db
      .prepare(
        'SELECT account_id FROM account_devices WHERE address_code = ? AND revoked_at IS NULL',
      )
      .get(addressCode);
    if (active && active.account_id !== req.account.id) {
      return fail(res, 409, 'device_bound_elsewhere');
    }

    try {
      db.exec('BEGIN IMMEDIATE');
      const sameRow = db
        .prepare('SELECT rowid FROM account_devices WHERE account_id = ? AND address_code = ?')
        .get(req.account.id, addressCode);
      if (sameRow) {
        db.prepare(
          `UPDATE account_devices
              SET display_name = ?, role = 'owner', status_visible = ?, same_account_l1 = ?,
                  archive_enabled = ?, bound_at = ?, bound_by = ?, revoked_at = NULL
            WHERE account_id = ? AND address_code = ?`,
        ).run(
          alias,
          statusVisible ? 1 : 0,
          sameAccountL1 ? 1 : 0,
          archiveEnabled ? 1 : 0,
          now,
          'device_signature',
          req.account.id,
          addressCode,
        );
      } else {
        db.prepare(
          `INSERT INTO account_devices
             (account_id, address_code, display_name, role, status_visible, same_account_l1,
              archive_enabled, bound_at, bound_by, revoked_at)
           VALUES (?, ?, ?, 'owner', ?, ?, ?, ?, 'device_signature', NULL)`,
        ).run(
          req.account.id,
          addressCode,
          alias,
          statusVisible ? 1 : 0,
          sameAccountL1 ? 1 : 0,
          archiveEnabled ? 1 : 0,
          now,
        );
      }
      db.prepare('DELETE FROM device_status_latest WHERE address_code = ? AND account_id <> ?').run(
        addressCode,
        req.account.id,
      );
      if (!statusVisible) {
        db.prepare(
          'DELETE FROM device_status_latest WHERE address_code = ? AND account_id = ?',
        ).run(addressCode, req.account.id);
      }
      db.exec('COMMIT');
    } catch (e) {
      try {
        db.exec('ROLLBACK');
      } catch (_) {
        // 忽略回滚失败
      }
      if (/UNIQUE constraint failed: account_devices\.address_code/i.test(e.message)) {
        return fail(res, 409, 'device_bound_elsewhere');
      }
      throw e;
    }

    const row = db
      .prepare('SELECT * FROM account_devices WHERE account_id = ? AND address_code = ?')
      .get(req.account.id, addressCode);
    security.audit(db, {
      accountId: req.account.id,
      event: 'device_bound',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode },
    });
    return ok(res, 200, { device: buildDeviceView(row, { now }) });
  }),
);

/// 敏感操作再验证：当前密码 + 已启用 TOTP 时的动态码/恢复码。
/// 恢复码校验成功即消费（一次性）；调用方在验证通过后继续执行导出或注销。
async function verifySensitiveAction(account, body) {
  if (typeof body.password !== 'string' || !body.password) {
    return { ok: false, status: 400, error: 'invalid_credentials' };
  }
  const passwordOk = await security.verifyPassword(body.password, account.password_hash);
  if (!passwordOk) {
    return { ok: false, status: 400, error: 'invalid_credentials' };
  }
  if (account.totp_enabled_at && account.totp_secret_enc) {
    const code = body.code !== undefined ? body.code : body.totpCode;
    const secondFactor = await verifySecondFactor(account, code, { consumeRecovery: true });
    if (!secondFactor.ok) {
      if (secondFactor.reason === 'encryption_key_missing') {
        return { ok: false, status: 503, error: 'encryption_key_missing' };
      }
      return { ok: false, status: 400, error: 'invalid_2fa_code' };
    }
    return { ok: true };
  }
  return { ok: true };
}

function parseAuditDetail(raw) {
  if (raw == null || raw === '') return null;
  try {
    return JSON.parse(raw);
  } catch (_) {
    return null;
  }
}

// ---------- 账号数据导出 / 自助注销（第二期） ----------

router.post(
  '/export',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const body = req.body || {};
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const verification = await verifySensitiveAction(account, body);
    if (!verification.ok) {
      security.audit(db, {
        accountId: account.id,
        event: 'account_export_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
      return fail(res, verification.status, verification.error);
    }

    const now = Date.now();
    // 先写审计，再读取审计事件，让本次导出也出现在导出内容里；只导出必要字段，不含 IP/UA。
    security.audit(db, {
      accountId: account.id,
      event: 'account_exported',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    const deviceRows = db
      .prepare(
        'SELECT address_code, display_name, role, status_visible, same_account_l1, archive_enabled, bound_at FROM account_devices WHERE account_id = ? AND revoked_at IS NULL ORDER BY bound_at DESC',
      )
      .all(account.id);
    const devices = deviceRows.map((row) => ({
      addressCode: row.address_code,
      alias: row.display_name || '',
      displayName: row.display_name || row.address_code,
      role: row.role,
      statusVisible: Boolean(row.status_visible),
      sameAccountL1: Boolean(row.same_account_l1),
      archiveEnabled: Boolean(row.archive_enabled),
      boundAt: row.bound_at,
    }));
    const auditRows = db
      .prepare(
        'SELECT event, detail, created_at FROM audit_log WHERE account_id = ? ORDER BY created_at DESC, id DESC LIMIT 100',
      )
      .all(account.id);
    const auditEvents = auditRows.map((row) => ({
      event: row.event,
      detail: parseAuditDetail(row.detail),
      createdAt: row.created_at,
    }));

    const stamp = new Date(now).toISOString().slice(0, 10).replace(/-/g, '');
    res.setHeader(
      'Content-Disposition',
      `attachment; filename="fnthink-account-export-${stamp}.json"`,
    );
    return ok(res, 200, {
      exportedAt: now,
      account: {
        id: account.id,
        username: account.username,
        email: account.email,
        emailVerifiedAt: account.email_verified_at || null,
        totpEnabled: Boolean(account.totp_enabled_at && account.totp_secret_enc),
        createdAt: account.created_at,
        updatedAt: account.updated_at,
      },
      devices,
      auditEvents,
    });
  }),
);

router.post(
  '/delete',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const body = req.body || {};
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const confirm = typeof body.confirm === 'string' ? body.confirm.trim().toLowerCase() : '';
    if (!confirm || confirm !== account.username.toLowerCase()) {
      return fail(res, 400, 'invalid_confirm');
    }
    const verification = await verifySensitiveAction(account, body);
    if (!verification.ok) {
      security.audit(db, {
        accountId: account.id,
        event: 'account_delete_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
      return fail(res, verification.status, verification.error);
    }

    const now = Date.now();
    const deviceRows = db
      .prepare('SELECT address_code FROM account_devices WHERE account_id = ?')
      .all(account.id);
    const deviceCodes = deviceRows.map((row) => row.address_code);
    const activeCount = db
      .prepare(
        'SELECT COUNT(*) AS n FROM account_devices WHERE account_id = ? AND revoked_at IS NULL',
      )
      .get(account.id).n;
    const email = account.email;
    const username = account.username;

    // 注销前清理该账号标识直接相关的登录风控桶（IP 桶也一并清掉，避免残留锁定）。
    clearAccountRisk(db, account, security.clientIp(req));

    db.exec('BEGIN IMMEDIATE');
    try {
      if (deviceCodes.length > 0) {
        const deleteNonce = db.prepare('DELETE FROM bind_nonces WHERE address_code = ?');
        for (const code of deviceCodes) deleteNonce.run(code);
      }
      db.prepare('DELETE FROM device_status_latest WHERE account_id = ?').run(account.id);
      // 外键 ON DELETE CASCADE 级联清理：sessions、email_tokens、login_challenges、
      // recovery_codes、account_devices；device_status_latest 无外键，已在上面显式删除。
      db.prepare('DELETE FROM accounts WHERE id = ?').run(account.id);
      // 验证码防重放表：清掉已消费与过期记录（未过期未消费的全局 token 不动）。
      db.prepare('DELETE FROM captcha_tokens WHERE consumed_at IS NOT NULL OR expires_at < ?').run(
        now,
      );
      security.audit(db, {
        accountId: account.id,
        event: 'account_deleted',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { devicesRevoked: activeCount },
      });
      db.exec('COMMIT');
    } catch (e) {
      try {
        db.exec('ROLLBACK');
      } catch (_) {
        // 忽略回滚失败
      }
      throw e;
    }

    security.clearSessionCookie(res, req);
    if (mailer.isConfigured()) {
      try {
        await mailer.sendAccountDeletedNotice({ to: email, username });
      } catch (e) {
        console.error('[account] 注销通知邮件发送失败:', e.message);
      }
    }
    return ok(res, 200, { deleted: true, devicesRevoked: activeCount });
  }),
);

router.post(
  '/devices/status',
  deviceLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(body.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const canonical = canonicalizeStatus(body.status);
    if (!canonical.ok) return fail(res, 400, 'invalid_status');
    const ts = parseTimestamp(body.ts);
    if (!timestampFresh(ts, Date.now())) return fail(res, 400, 'signature_expired');
    if (!security.isValidNonce(body.nonce)) return fail(res, 400, 'invalid_nonce');
    if (typeof body.signature !== 'string' || !body.signature.trim()) {
      return fail(res, 401, 'invalid_signature');
    }
    const signedText = [
      'fnthink-account-status-v1',
      addressCode,
      canonical.hash,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }

    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('status', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');

    let stored = false;
    if (binding.status_visible) {
      db.prepare(
        `INSERT INTO device_status_latest (address_code, account_id, status_json, updated_at)
         VALUES (?, ?, ?, ?)
         ON CONFLICT(address_code) DO UPDATE SET
           account_id = excluded.account_id,
           status_json = excluded.status_json,
           updated_at = excluded.updated_at`,
      ).run(addressCode, binding.account_id, canonical.json, now);
      stored = true;
    }
    security.audit(db, {
      accountId: binding.account_id,
      event: 'device_status_reported',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode, stored },
    });
    return ok(res, 200, { stored });
  }),
);

module.exports = router;
