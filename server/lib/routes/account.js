/* @fnthink-file
 * @file        server/lib/routes/account.js
 * @fileVersion 18
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-27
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
const zlib = require('node:zlib');
const QRCode = require('qrcode');
const sharp = require('sharp');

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
  invalid_report_interval: '上报间隔需为 30 到 3600 秒之间的整数',
  invalid_archive: '通知归档载荷格式不正确',
  archive_locked: '请先完成验证解锁网页收信',
  archive_not_enabled: '该设备未开启通知归档上报',
  archive_not_found: '归档记录不存在或已过期删除',
  invalid_archive_code: '邮箱验证码不正确或已过期',
  invalid_archive_ttl: '解锁有效期需为 5 到 1440 分钟之间的整数',
  invalid_request_type: '请求类型不支持',
  invalid_request_payload: '请求内容格式不正确',
  request_not_found: '请求不存在或已过期',
  request_already_finished: '请求已经结束，不能重复回传结果',
  target_not_authorized: '目标设备尚未在幻念配对中授权发送端（快捷 L1 还需目标开启同账号快捷 L1）',
  trusted_device_required: '仅可信设备可以处理该确认请求',
  trusted_confirmation_required: '该操作需要可信设备确认',
  trusted_confirmation_pending: '等待可信设备确认',
  trusted_confirmation_rejected: '可信设备已拒绝该操作',
  trusted_confirmation_expired: '可信设备确认已过期，请重试',
  trusted_confirmation_invalid: '可信设备确认无效或已被使用',
  confirmation_not_found: '确认请求不存在',
  confirmation_not_pending: '确认请求已处理',
  invalid_decision: '确认结果不合法',
  trusted_not_allowed_in_production: '当前环境未启用可信设备确认',
  trust_grant_requires_password:
    '首个可信设备需在官网个人中心验证当前密码（及已开启的 TOTP）后开通，不能仅凭本机签名自提权',
  trust_revoke_requires_password:
    '这是本账号最后一个可信设备，取消将关闭敏感操作设备确认保护，请在官网个人中心验证密码后操作',
  invalid_confirm: '确认信息不匹配，请输入当前用户名以确认注销',
  totp_already_enabled: '二步验证已启用',
  totp_not_setup: '请先开始设置二步验证',
  totp_not_enabled: '二步验证尚未启用',
  fnthink_unavailable: '设备服务暂时不可用',
  invalid_avatar: '头像图片格式无效或已损坏',
  avatar_too_large: '头像图片不能超过 64KB，请压缩后再试',
  avatar_not_set: '尚未设置头像',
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

function rateLimit(name, max, windowMs, errorCode = 'rate_limited') {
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
      return fail(res, 429, errorCode, { retryAfterSeconds });
    }
    next();
  };
}

const authLimiter = rateLimit('account-auth', 30, 60 * 1000);
const captchaLimiter = rateLimit('account-captcha', 60, 60 * 1000);
const deviceLimiter = rateLimit('account-device', 120, 60 * 1000);
const avatarLimiter = rateLimit('account-avatar', 10, 10 * 60 * 1000, 'too_many_attempts');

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
              a.totp_enabled_at, a.avatar_version, a.created_at, a.updated_at,
              EXISTS(SELECT 1 FROM account_avatars WHERE account_id = a.id) AS has_avatar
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
  return (
    getDb()
      .prepare(
        `SELECT accounts.*,
                EXISTS(SELECT 1 FROM account_avatars WHERE account_id = accounts.id) AS has_avatar
         FROM accounts WHERE id = ?`,
      )
      .get(id) || null
  );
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

const DEFAULT_REPORT_INTERVAL_SEC = 60;
const MIN_REPORT_INTERVAL_SEC = 30;
const MAX_REPORT_INTERVAL_SEC = 3600;

function normalizeReportIntervalSec(value) {
  if (typeof value !== 'number' || !Number.isInteger(value)) return null;
  if (value < MIN_REPORT_INTERVAL_SEC || value > MAX_REPORT_INTERVAL_SEC) return null;
  return value;
}

function rowReportIntervalSec(row) {
  return (
    normalizeReportIntervalSec(row && row.status_report_interval_sec) || DEFAULT_REPORT_INTERVAL_SEC
  );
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
    reportIntervalSec: rowReportIntervalSec(row),
    sameAccountL1: Boolean(row.same_account_l1),
    archiveEnabled: Boolean(row.archive_enabled),
    boundAt: row.bound_at,
    status,
  };
}

// ---------- 第三期：归档 / 同账号请求 / 可信设备确认辅助 ----------

function clipPlainText(value, maxChars) {
  if (typeof value !== 'string') return null;
  const normalized = value.replace(/\r\n?/g, '\n').replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g, '');
  return Array.from(normalized).slice(0, maxChars).join('');
}

function canonicalizeArchivePayload(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { ok: false };
  const allowed = new Set(['title', 'body', 'appName', 'packageName', 'postedAt']);
  for (const key of Object.keys(raw)) {
    if (!allowed.has(key)) return { ok: false };
  }
  const title = clipPlainText(raw.title === undefined ? '' : raw.title, 200);
  const body = clipPlainText(raw.body === undefined ? '' : raw.body, 2000);
  const appName = clipPlainText(raw.appName === undefined ? '' : raw.appName, 80);
  const packageName = clipPlainText(raw.packageName === undefined ? '' : raw.packageName, 128);
  const postedAt = raw.postedAt;
  if (title === null || body === null || appName === null || packageName === null) {
    return { ok: false };
  }
  if (
    typeof postedAt !== 'number' ||
    !Number.isInteger(postedAt) ||
    postedAt < 0 ||
    postedAt > 9007199254740991
  ) {
    return { ok: false };
  }
  const sorted = { appName, body, packageName, postedAt, title };
  const json = JSON.stringify(sorted);
  if (Buffer.byteLength(json, 'utf8') > 8192) return { ok: false };
  return { ok: true, json, hash: security.sha256Hex(json), payload: sorted };
}

function canonicalizeResultValue(raw) {
  if (raw === undefined || raw === null) {
    const json = '{}';
    return { ok: true, json, hash: security.sha256Hex(json), value: {} };
  }
  if (typeof raw !== 'object' || Array.isArray(raw)) return { ok: false };
  const keys = Object.keys(raw);
  if (keys.length > 32) return { ok: false };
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
      const clipped = clipPlainText(value, 500);
      if (clipped === null) return { ok: false };
      sorted[key] = clipped;
    } else {
      return { ok: false };
    }
  }
  const json = JSON.stringify(sorted);
  if (Buffer.byteLength(json, 'utf8') > 4096) return { ok: false };
  return { ok: true, json, hash: security.sha256Hex(json), value: sorted };
}

function pruneAccountArchives(db, accountId, now) {
  db.prepare('DELETE FROM device_archives WHERE account_id = ? AND expires_at <= ?').run(
    accountId,
    now,
  );
  const max = config.archiveMaxRecords();
  const overflow = db
    .prepare(
      'SELECT id FROM device_archives WHERE account_id = ? ORDER BY id DESC LIMIT -1 OFFSET ?',
    )
    .all(accountId, max);
  if (overflow.length > 0) {
    const del = db.prepare('DELETE FROM device_archives WHERE id = ?');
    for (const row of overflow) del.run(row.id);
  }
}

function decryptArchiveRow(row, masterKey) {
  const plain = security.decryptArchivePayload(row.payload_enc, masterKey);
  if (!plain) return null;
  try {
    return JSON.parse(plain);
  } catch (_) {
    return null;
  }
}

/// 归档解锁校验：当前会话的 archive_access 未过期（有效期在解锁时选定：5 分钟–24 小时，默认 15 分钟）。
function requireArchiveUnlocked(req, res, next) {
  const db = getDb();
  const now = Date.now();
  const row = db
    .prepare(
      'SELECT expires_at FROM archive_access WHERE session_id = ? AND account_id = ? AND expires_at > ?',
    )
    .get(req.account.session_id, req.account.id, now);
  if (!row) return fail(res, 403, 'archive_locked');
  req.archiveAccessExpiresAt = row.expires_at;
  return next();
}

function hasTrustedDevice(db, accountId) {
  return Boolean(
    db
      .prepare(
        "SELECT 1 FROM account_devices WHERE account_id = ? AND revoked_at IS NULL AND role = 'trusted' LIMIT 1",
      )
      .get(accountId),
  );
}

/// 除指定地址码外，本账号仍有效的可信设备数（判断「取消后是否还保留 428 保护」用）。
function countOtherTrustedDevices(db, accountId, excludeAddressCode) {
  return Number(
    db
      .prepare(
        "SELECT COUNT(*) AS n FROM account_devices WHERE account_id = ? AND revoked_at IS NULL AND role = 'trusted' AND address_code <> ?",
      )
      .get(accountId, excludeAddressCode || '').n || 0,
  );
}

/// 敏感操作的可信设备确认闸门。返回 true 表示响应已发送（创建确认或校验失败），
/// 返回 false 表示可以继续执行原操作（账号无 trusted 设备，或刚消费掉一个已批准的确认）。
/// expectedSummaryPrefix 可选：要求确认单 summary 以指定前缀（如目标 addressCode + 空格）开头，
/// 防止同一动作（device_trust_grant）的确认单跨目标设备挪用。
function trustedConfirmationGate(
  req,
  res,
  db,
  account,
  { action, summary, body, expectedSummaryPrefix = null },
) {
  if (!hasTrustedDevice(db, account.id)) return false;
  const now = Date.now();
  const suppliedId =
    typeof body.confirmationId === 'string' ? body.confirmationId.trim().slice(0, 128) : '';
  if (!suppliedId) {
    const confirmationId = crypto.randomUUID();
    const expiresAt = now + config.TRUSTED_CONFIRMATION_TTL_MS;
    db.prepare(
      `INSERT INTO trusted_confirmations
         (id, account_id, action, summary, status, created_at, expires_at)
       VALUES (?, ?, ?, ?, 'pending', ?, ?)`,
    ).run(confirmationId, account.id, action, String(summary).slice(0, 200), now, expiresAt);
    security.audit(db, {
      accountId: account.id,
      event: 'trusted_confirmation_requested',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { action, confirmationId },
    });
    fail(res, 428, 'trusted_confirmation_required', {
      confirmationId,
      action,
      summary,
      expiresAt,
    });
    return true;
  }
  const row = db
    .prepare('SELECT * FROM trusted_confirmations WHERE id = ? AND account_id = ?')
    .get(suppliedId, account.id);
  if (
    !row ||
    row.action !== action ||
    (expectedSummaryPrefix && !String(row.summary).startsWith(expectedSummaryPrefix))
  ) {
    fail(res, 400, 'trusted_confirmation_invalid');
    return true;
  }
  if (row.status === 'rejected') {
    fail(res, 403, 'trusted_confirmation_rejected', { confirmationId: row.id });
    return true;
  }
  if (row.status === 'consumed' || row.consumed_at) {
    fail(res, 400, 'trusted_confirmation_invalid');
    return true;
  }
  if (row.status === 'expired' || row.expires_at <= now) {
    if (row.status === 'pending') {
      db.prepare("UPDATE trusted_confirmations SET status = 'expired' WHERE id = ?").run(row.id);
    }
    fail(res, 400, 'trusted_confirmation_expired', { confirmationId: row.id });
    return true;
  }
  if (row.status !== 'approved') {
    fail(res, 428, 'trusted_confirmation_required', {
      confirmationId: row.id,
      action: row.action,
      summary: row.summary,
      expiresAt: row.expires_at,
      pending: true,
    });
    return true;
  }
  const claimed = db
    .prepare(
      "UPDATE trusted_confirmations SET status = 'consumed', consumed_at = ? WHERE id = ? AND account_id = ? AND status = 'approved' AND consumed_at IS NULL",
    )
    .run(now, row.id, account.id);
  if (claimed.changes !== 1) {
    fail(res, 400, 'trusted_confirmation_invalid');
    return true;
  }
  security.audit(db, {
    accountId: account.id,
    event: 'trusted_confirmation_consumed',
    ip: security.clientIp(req),
    userAgent: req.headers['user-agent'],
    detail: { action, confirmationId: row.id, decidedBy: row.decided_by },
  });
  return false;
}

function maskEmail(email) {
  const raw = String(email || '');
  const at = raw.indexOf('@');
  if (at <= 0) return '***';
  const local = raw.slice(0, at);
  const domain = raw.slice(at + 1);
  const head = Array.from(local).slice(0, 1).join('');
  return `${head}***@${domain}`;
}

function peerGrantFor(contract, targetCode, senderCode) {
  try {
    const { record } = loadDeviceRecord(targetCode);
    if (!record) return null;
    const field = String((contract.pairing || {}).relationshipField || '');
    if (!field) return null;
    const map = record[field];
    if (!map || typeof map !== 'object' || Array.isArray(map)) return null;
    const direct = map[senderCode];
    if (direct && typeof direct === 'object') return direct;
    const key = Object.keys(map).find((k) => k.toUpperCase() === senderCode);
    return key && typeof map[key] === 'object' ? map[key] : null;
  } catch (_) {
    return null;
  }
}

function l1ActionSet() {
  try {
    const contract = getContract();
    const actions = (((contract.capabilities || {}).l1 || {}).actions || []).filter(
      (a) => typeof a === 'string',
    );
    return new Set(actions);
  } catch (_) {
    return new Set();
  }
}

function requestStatusIsOpen(status) {
  return status === 'pending' || status === 'dispatched';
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

/// 登录成功后的安全提醒邮件：best-effort，SMTP 未配置或发送失败都不阻塞登录。
async function sendLoginNoticeBestEffort(account, req, ip) {
  if (!mailer.isConfigured()) return;
  try {
    await mailer.sendLoginNotice({
      to: account.email,
      username: account.username,
      time: Date.now(),
      ip,
      userAgent: req.headers['user-agent'] || '',
    });
  } catch (e) {
    console.error('[account] 登录提醒邮件发送失败:', e.message);
  }
}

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
      .prepare(
        `SELECT accounts.*,
                EXISTS(SELECT 1 FROM account_avatars WHERE account_id = accounts.id) AS has_avatar
         FROM accounts WHERE email = ? OR username = ? LIMIT 1`,
      )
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
    await sendLoginNoticeBestEffort(account, req, ip);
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
    await sendLoginNoticeBestEffort(account, req, ip);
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

// ---------- 可选头像（仅本人会话可读写，纯 base64 JSON，≤64KB） ----------
// 服务端不保存客户端原始字节：完整解码并限制输入尺寸后，统一居中裁成 256×256 JPEG
// 重新编码入库（丢弃 EXIF / 尾随拼接数据，防畸形图与压缩炸弹）。

const AVATAR_MAX_BYTES = 65536;
const AVATAR_MAX_BASE64_LENGTH = 98304;
const AVATAR_MIMES = new Set(['image/png', 'image/jpeg']);
const AVATAR_MAX_SIDE = 1024;
const AVATAR_MAX_PIXELS = 1024 * 1024;
const AVATAR_OUTPUT_SIZES = [256, 192, 128];
const AVATAR_OUTPUT_QUALITIES = [82, 70, 55, 40];
const AVATAR_OUTPUT_MIME = 'image/jpeg';

function sniffAvatarMime(buf) {
  if (
    buf.length >= 8 &&
    buf[0] === 0x89 &&
    buf[1] === 0x50 &&
    buf[2] === 0x4e &&
    buf[3] === 0x47 &&
    buf[4] === 0x0d &&
    buf[5] === 0x0a &&
    buf[6] === 0x1a &&
    buf[7] === 0x0a
  ) {
    return 'image/png';
  }
  if (buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) {
    return 'image/jpeg';
  }
  return null;
}

/// 容器完整性：sharp 对缺 IEND / 缺 EOI 的截断图可能照常解码，这里先自己确认结构完整。
/// PNG 逐块核对长度与 CRC 到 IEND（IEND 之后的尾随字节允许，重编码时会丢弃）；
/// JPEG 至少要有 SOI 与 EOI 标记。
function isCompleteAvatarContainer(buf, mime) {
  if (mime === 'image/png') {
    if (buf.length < 8 + 12 + 13) return false;
    let off = 8;
    let seenIhdr = false;
    let seenIend = false;
    while (off + 12 <= buf.length) {
      const len = buf.readUInt32BE(off);
      if (len > buf.length - off - 12) return false;
      const type = buf.toString('latin1', off + 4, off + 8);
      const dataEnd = off + 8 + len;
      const expectedCrc = buf.readUInt32BE(dataEnd);
      const actualCrc = zlib.crc32(buf.subarray(off + 4, dataEnd)) >>> 0;
      if (actualCrc !== expectedCrc) return false;
      if (off === 8 && (type !== 'IHDR' || len !== 13)) return false;
      if (off === 8) seenIhdr = true;
      off = dataEnd + 4;
      if (type === 'IEND') {
        if (len !== 0) return false;
        seenIend = true;
        break;
      }
    }
    return seenIhdr && seenIend;
  }
  if (mime === 'image/jpeg') {
    if (buf.length < 4 || buf[0] !== 0xff || buf[1] !== 0xd8) return false;
    for (let i = 2; i + 1 < buf.length; i += 1) {
      if (buf[i] === 0xff && buf[i + 1] === 0xd9) return true;
    }
    return false;
  }
  return false;
}

/// 完整解码 + 尺寸闸门 + 规范化重编码。返回 {data,mime,size} 或 {error}。
async function normalizeAvatarImage(data, declaredMime) {
  if (!isCompleteAvatarContainer(data, declaredMime)) return { error: 'invalid_avatar' };
  const inputOptions = {
    limitInputPixels: AVATAR_MAX_PIXELS,
    failOn: 'error',
    sequentialRead: true,
    animated: false,
  };
  let meta;
  try {
    meta = await sharp(data, inputOptions).metadata();
  } catch (_) {
    return { error: 'invalid_avatar' };
  }
  const width = Number(meta && meta.width) || 0;
  const height = Number(meta && meta.height) || 0;
  const formatMime =
    meta && meta.format === 'png'
      ? 'image/png'
      : meta && meta.format === 'jpeg'
        ? 'image/jpeg'
        : null;
  if (
    formatMime !== declaredMime ||
    width <= 0 ||
    height <= 0 ||
    width > AVATAR_MAX_SIDE ||
    height > AVATAR_MAX_SIDE ||
    width * height > AVATAR_MAX_PIXELS
  ) {
    return { error: 'invalid_avatar' };
  }
  for (const size of AVATAR_OUTPUT_SIZES) {
    for (const quality of AVATAR_OUTPUT_QUALITIES) {
      try {
        const out = await sharp(data, inputOptions)
          .rotate()
          .resize(size, size, { fit: 'cover', position: 'centre' })
          .flatten({ background: '#ffffff' })
          .jpeg({ quality, mozjpeg: true })
          .toBuffer();
        if (out.length > 0 && out.length <= AVATAR_MAX_BYTES) {
          return { data: out, mime: AVATAR_OUTPUT_MIME, size: out.length };
        }
      } catch (_) {
        // 解码失败与声明的格式一致无关：一律按坏图拒绝，不保留半成品。
        return { error: 'invalid_avatar' };
      }
    }
  }
  return { error: 'avatar_too_large' };
}

router.post(
  '/me/avatar',
  avatarLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    if (typeof body.imageBase64 !== 'string' || typeof body.mime !== 'string') {
      return fail(res, 400, 'invalid_request');
    }
    const imageBase64 = body.imageBase64.trim();
    const mime = body.mime;
    if (!imageBase64 || !AVATAR_MIMES.has(mime)) return fail(res, 400, 'invalid_avatar');
    if (imageBase64.length > AVATAR_MAX_BASE64_LENGTH) {
      return fail(res, 400, 'avatar_too_large');
    }
    if (imageBase64.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(imageBase64)) {
      return fail(res, 400, 'invalid_avatar');
    }
    const raw = Buffer.from(imageBase64, 'base64');
    if (raw.length === 0) return fail(res, 400, 'invalid_avatar');
    if (raw.length > AVATAR_MAX_BYTES) return fail(res, 400, 'avatar_too_large');
    if (sniffAvatarMime(raw) !== mime) return fail(res, 400, 'invalid_avatar');
    const normalized = await normalizeAvatarImage(raw, mime);
    if (normalized.error) return fail(res, 400, normalized.error);
    const data = normalized.data;
    const storedMime = normalized.mime;

    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const now = Date.now();
    const nextVersion = Number(account.avatar_version || 0) + 1;

    db.exec('BEGIN IMMEDIATE');
    try {
      db.prepare(
        `INSERT INTO account_avatars (account_id, mime, data, version, updated_at)
         VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(account_id) DO UPDATE SET
           mime = excluded.mime,
           data = excluded.data,
           version = excluded.version,
           updated_at = excluded.updated_at`,
      ).run(account.id, storedMime, data, nextVersion, now);
      db.prepare('UPDATE accounts SET avatar_version = ?, updated_at = ? WHERE id = ?').run(
        nextVersion,
        now,
        account.id,
      );
      security.audit(db, {
        accountId: account.id,
        event: 'avatar_updated',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { mime: storedMime, size: data.length },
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
    return ok(res, 200, { avatarVersion: nextVersion, mime: storedMime, size: data.length });
  }),
);

router.get(
  '/me/avatar',
  requireAuth,
  asyncHandler(async (req, res) => {
    const row = getDb()
      .prepare('SELECT mime, data, version FROM account_avatars WHERE account_id = ?')
      .get(req.account.id);
    if (!row) return fail(res, 404, 'avatar_not_set');
    const bytes = Buffer.from(row.data);
    res.status(200);
    res.setHeader('Content-Type', row.mime);
    res.setHeader('Content-Length', String(bytes.length));
    res.setHeader('ETag', `"${row.version}"`);
    return res.send(bytes);
  }),
);

router.delete(
  '/me/avatar',
  avatarLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const now = Date.now();
    const nextVersion = Number(account.avatar_version || 0) + 1;

    db.exec('BEGIN IMMEDIATE');
    try {
      db.prepare('DELETE FROM account_avatars WHERE account_id = ?').run(account.id);
      db.prepare('UPDATE accounts SET avatar_version = ?, updated_at = ? WHERE id = ?').run(
        nextVersion,
        now,
        account.id,
      );
      security.audit(db, {
        accountId: account.id,
        event: 'avatar_reset',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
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
    return ok(res, 200, { avatarVersion: nextVersion });
  }),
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
    if (
      trustedConfirmationGate(req, res, db, fresh, {
        action: 'password_change',
        summary: '修改账号密码',
        body,
      })
    ) {
      return;
    }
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

    if (
      trustedConfirmationGate(req, res, db, account, {
        action: 'email_change_request',
        summary: `更换邮箱为 ${maskEmail(newEmail)}`,
        body,
      })
    ) {
      return;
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
    if (
      trustedConfirmationGate(req, res, db, account, {
        action: 'totp_disable',
        summary: '关闭二步验证',
        body: req.body || {},
      })
    ) {
      return;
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

// 恢复码找回：用认证器当前 6 位 TOTP 动态码重新验证；通过后作废旧恢复码并重发 8 枚新恢复码（仅本次响应返回明文）。
router.post(
  '/totp/recovery-codes/regenerate',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const key = config.encryptionKey();
    if (!key) return fail(res, 503, 'encryption_key_missing');
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    if (!account.totp_enabled_at || !account.totp_secret_enc) {
      return fail(res, 400, 'totp_not_enabled');
    }
    const secret = security.decryptTotpSecret(account.totp_secret_enc, key);
    if (!secret) return fail(res, 503, 'encryption_key_missing');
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
    db.exec('BEGIN IMMEDIATE');
    try {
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
      event: 'recovery_codes_regenerated',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200, { recoveryCodes });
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

// 状态上报间隔（秒）：网页会话或已登录 App 改云端的设备记录；设备下次上报 / 快捷轮询响应里下发给手机执行。
router.patch(
  '/devices/:addressCode/report-interval',
  deviceLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const addressCode = security.normalizeAddressCode(req.params.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const reportIntervalSec = normalizeReportIntervalSec((req.body || {}).reportIntervalSec);
    if (reportIntervalSec === null) return fail(res, 400, 'invalid_report_interval');
    const db = getDb();
    const result = db
      .prepare(
        'UPDATE account_devices SET status_report_interval_sec = ? WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL',
      )
      .run(reportIntervalSec, req.account.id, addressCode);
    if (result.changes !== 1) return fail(res, 404, 'device_not_bound');
    security.audit(db, {
      accountId: req.account.id,
      event: 'device_report_interval_updated',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode, reportIntervalSec },
    });
    return ok(res, 200, { addressCode, reportIntervalSec });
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
    db.prepare('DELETE FROM device_archives WHERE account_id = ? AND address_code = ?').run(
      req.account.id,
      addressCode,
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
              SET display_name = ?, role = CASE WHEN revoked_at IS NULL THEN role ELSE 'owner' END,
                  status_visible = ?, same_account_l1 = ?,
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
      // 关闭归档上报时清掉该设备旧归档；同一地址码换绑到别的账号时清掉旧账号残留。
      if (!archiveEnabled) {
        db.prepare('DELETE FROM device_archives WHERE account_id = ? AND address_code = ?').run(
          req.account.id,
          addressCode,
        );
      }
      db.prepare('DELETE FROM device_archives WHERE address_code = ? AND account_id <> ?').run(
        addressCode,
        req.account.id,
      );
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
async function verifySensitiveAction(account, body, { consumeRecovery = false } = {}) {
  if (typeof body.password !== 'string' || !body.password) {
    return { ok: false, status: 400, error: 'invalid_credentials' };
  }
  const passwordOk = await security.verifyPassword(body.password, account.password_hash);
  if (!passwordOk) {
    return { ok: false, status: 400, error: 'invalid_credentials' };
  }
  if (account.totp_enabled_at && account.totp_secret_enc) {
    const code = body.code !== undefined ? body.code : body.totpCode;
    const secondFactor = await verifySecondFactor(account, code, { consumeRecovery });
    if (!secondFactor.ok) {
      if (secondFactor.reason === 'encryption_key_missing') {
        return { ok: false, status: 503, error: 'encryption_key_missing' };
      }
      return { ok: false, status: 400, error: 'invalid_2fa_code' };
    }
    return {
      ok: true,
      usedRecovery: Boolean(secondFactor.usedRecovery),
      recoveryCodeId: secondFactor.recoveryCodeId || null,
    };
  }
  return { ok: true };
}

/// 可信设备确认通过后，如果刚才校验的是恢复码，此刻才真正消费它。
function consumeVerifiedRecoveryIfNeeded(db, verification) {
  if (!verification || !verification.usedRecovery || !verification.recoveryCodeId) return true;
  return consumeRecoveryCodeById(db, verification.recoveryCodeId);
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
    if (
      trustedConfirmationGate(req, res, db, account, {
        action: 'account_export',
        summary: '导出账号数据',
        body,
      })
    ) {
      return;
    }
    if (!consumeVerifiedRecoveryIfNeeded(db, verification)) {
      return fail(res, 400, 'invalid_2fa_code');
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
    // 排除例行遥测事件（含历史版本已写入的旧行），避免 100 条导出窗口被状态/归档上报占满。
    const auditRows = db
      .prepare(
        'SELECT event, detail, created_at FROM audit_log WHERE account_id = ? AND event NOT IN (?, ?) ORDER BY created_at DESC, id DESC LIMIT 100',
      )
      .all(account.id, 'device_status_reported', 'archive_uploaded');
    const auditEvents = auditRows.map((row) => ({
      event: row.event,
      detail: parseAuditDetail(row.detail),
      createdAt: row.created_at,
    }));
    const archiveRows = db
      .prepare(
        'SELECT id, address_code, archive_uid, payload_enc, occurred_at, received_at, expires_at FROM device_archives WHERE account_id = ? AND expires_at > ? ORDER BY id DESC',
      )
      .all(account.id, now);
    const masterKey = config.encryptionKey();
    const archives = [];
    for (const row of archiveRows) {
      const payload = masterKey ? decryptArchiveRow(row, masterKey) : null;
      if (!payload) continue;
      archives.push({
        id: row.id,
        archiveId: row.archive_uid,
        addressCode: row.address_code,
        title: payload.title,
        body: payload.body,
        appName: payload.appName,
        packageName: payload.packageName,
        postedAt: payload.postedAt,
        receivedAt: row.received_at,
        expiresAt: row.expires_at,
      });
    }

    const avatarRow = db
      .prepare('SELECT mime, data FROM account_avatars WHERE account_id = ?')
      .get(account.id);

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
        avatarVersion: Number(account.avatar_version || 0),
        avatar: avatarRow
          ? {
              mime: avatarRow.mime,
              dataBase64: Buffer.from(avatarRow.data).toString('base64'),
            }
          : null,
        createdAt: account.created_at,
        updatedAt: account.updated_at,
      },
      devices,
      archives,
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
    if (
      trustedConfirmationGate(req, res, db, account, {
        action: 'account_delete',
        summary: `注销账号 ${account.username}`,
        body,
      })
    ) {
      return;
    }
    if (!consumeVerifiedRecoveryIfNeeded(db, verification)) {
      return fail(res, 400, 'invalid_2fa_code');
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
      // 第三期新表显式清理；外键 ON DELETE CASCADE 同时兜底 sessions、email_tokens、
      // login_challenges、recovery_codes、account_devices、archive_access、device_archives、
      // archive_code_guards、same_account_requests、trusted_confirmations、account_avatars。
      db.prepare('DELETE FROM account_avatars WHERE account_id = ?').run(account.id);
      db.prepare('DELETE FROM device_archives WHERE account_id = ?').run(account.id);
      db.prepare('DELETE FROM archive_access WHERE account_id = ?').run(account.id);
      db.prepare('DELETE FROM archive_code_guards WHERE account_id = ?').run(account.id);
      db.prepare('DELETE FROM same_account_requests WHERE account_id = ?').run(account.id);
      db.prepare('DELETE FROM trusted_confirmations WHERE account_id = ?').run(account.id);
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
    // 周期心跳不写 audit_log：每次上报写一条会把登录/改密等安全事件挤出导出与审计窗口；
    // 设备最新上报时间与快照本来就有 device_status_latest.updated_at 可查。
    return ok(res, 200, { stored, reportIntervalSec: rowReportIntervalSec(binding) });
  }),
);

// ---------- 第三期：网页只读收信（归档上报 / MFA 解锁 / 只读查询） ----------

function archiveItemJson(row, payload, deviceNames) {
  return {
    id: row.id,
    archiveId: row.archive_uid,
    addressCode: row.address_code,
    deviceName: deviceNames.get(row.address_code) || row.address_code,
    title: payload.title,
    body: payload.body,
    appName: payload.appName,
    packageName: payload.packageName,
    postedAt: payload.postedAt,
    receivedAt: row.received_at,
    expiresAt: row.expires_at,
  };
}

router.post(
  '/devices/archive',
  deviceLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(body.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const archiveId = typeof body.archiveId === 'string' ? body.archiveId.trim() : '';
    if (!/^[A-Za-z0-9_.:-]{1,64}$/.test(archiveId)) return fail(res, 400, 'invalid_archive');
    const canonical = canonicalizeArchivePayload(body.payload);
    if (!canonical.ok) return fail(res, 400, 'invalid_archive');
    const ts = parseTimestamp(body.ts);
    if (!timestampFresh(ts, Date.now())) return fail(res, 400, 'signature_expired');
    if (!security.isValidNonce(body.nonce)) return fail(res, 400, 'invalid_nonce');
    if (typeof body.signature !== 'string' || !body.signature.trim()) {
      return fail(res, 401, 'invalid_signature');
    }
    const signedText = [
      'fnthink-account-archive-v1',
      addressCode,
      archiveId,
      canonical.hash,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }
    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('archive', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');
    if (!binding.archive_enabled) return fail(res, 403, 'archive_not_enabled');
    // 先清掉已过期归档，避免过期行仍占用 (account_id, address_code, archive_uid) 唯一键，
    // 导致同 archiveId 在保留期后重试时被误判为 duplicate 并从库里删掉。
    pruneAccountArchives(db, binding.account_id, now);
    const masterKey = config.encryptionKey();
    if (!masterKey) return fail(res, 503, 'encryption_key_missing');
    const payloadEnc = security.encryptArchivePayload(canonical.json, masterKey);
    if (!payloadEnc) return fail(res, 503, 'encryption_key_missing');

    const retentionDays = config.archiveRetentionDays();
    const receivedAt = now;
    const expiresAt = now + retentionDays * 24 * 60 * 60 * 1000;
    const occurredAt = canonical.payload.postedAt > 0 ? canonical.payload.postedAt : now;
    const inserted = db
      .prepare(
        `INSERT OR IGNORE INTO device_archives
           (account_id, address_code, archive_uid, payload_enc, occurred_at, received_at, expires_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        binding.account_id,
        addressCode,
        archiveId,
        payloadEnc,
        occurredAt,
        receivedAt,
        expiresAt,
      );
    const duplicate = inserted.changes === 0;
    const existing = duplicate
      ? db
          .prepare(
            'SELECT expires_at FROM device_archives WHERE account_id = ? AND address_code = ? AND archive_uid = ?',
          )
          .get(binding.account_id, addressCode, archiveId)
      : null;
    pruneAccountArchives(db, binding.account_id, now);
    // 按方案保留 archive_uploaded 审计（不含正文），但幂等重复上传不重复写；
    // 该高频遥测事件不计入 /export 的 100 条安全审计窗口，且 audit_log 整体 90 天滚动清理。
    if (!duplicate) {
      security.audit(db, {
        accountId: binding.account_id,
        event: 'archive_uploaded',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { addressCode, archiveId, duplicate },
      });
    }
    return ok(res, 200, {
      stored: true,
      duplicate,
      expiresAt: existing ? existing.expires_at : expiresAt,
      retentionDays,
    });
  }),
);

router.get(
  '/archive/status',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const now = Date.now();
    pruneAccountArchives(db, req.account.id, now);
    const access = db
      .prepare(
        'SELECT expires_at FROM archive_access WHERE session_id = ? AND account_id = ? AND expires_at > ?',
      )
      .get(req.account.session_id, req.account.id, now);
    const total = db
      .prepare('SELECT COUNT(*) AS n FROM device_archives WHERE account_id = ?')
      .get(req.account.id).n;
    const deviceRows = db
      .prepare(
        'SELECT address_code, display_name FROM account_devices WHERE account_id = ? AND revoked_at IS NULL AND archive_enabled = 1 ORDER BY bound_at DESC',
      )
      .all(req.account.id);
    const account = getAccountById(req.account.id);
    return ok(res, 200, {
      unlocked: Boolean(access),
      expiresAt: access ? access.expires_at : null,
      totpEnabled: Boolean(account && account.totp_enabled_at && account.totp_secret_enc),
      mailConfigured: mailer.isConfigured(),
      retentionDays: config.archiveRetentionDays(),
      maxRecords: config.archiveMaxRecords(),
      serverTime: now,
      minTtlMinutes: Math.floor(config.ARCHIVE_ACCESS_TTL_MIN_MS / 60000),
      maxTtlMinutes: Math.floor(config.ARCHIVE_ACCESS_TTL_MAX_MS / 60000),
      defaultTtlMinutes: Math.floor(config.ARCHIVE_ACCESS_TTL_MS / 60000),
      total,
      devicesWithArchive: deviceRows.map((row) => ({
        addressCode: row.address_code,
        displayName: row.display_name || row.address_code,
      })),
    });
  }),
);

router.post(
  '/archive/unlock',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const method = body.method === undefined ? 'email' : String(body.method);
    const db = getDb();
    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const now = Date.now();
    if (method !== 'totp' && method !== 'email') return fail(res, 400, 'invalid_request');
    // 解锁有效期按次可调：缺省 15 分钟；ttlMinutes 必须是 5–1440 的整数（最短 5 分钟、最长 24 小时）。
    let ttlMs = config.ARCHIVE_ACCESS_TTL_MS;
    if (body.ttlMinutes !== undefined && body.ttlMinutes !== null && body.ttlMinutes !== '') {
      const requested =
        typeof body.ttlMinutes === 'number' ? body.ttlMinutes : Number(body.ttlMinutes);
      const outOfRange =
        !Number.isInteger(requested) ||
        requested * 60000 < config.ARCHIVE_ACCESS_TTL_MIN_MS ||
        requested * 60000 > config.ARCHIVE_ACCESS_TTL_MAX_MS;
      if (outOfRange) return fail(res, 400, 'invalid_archive_ttl');
      ttlMs = requested * 60000;
    }
    const ttlMinutes = Math.round(ttlMs / 60000);
    const grantAccess = () => {
      const expiresAt = now + ttlMs;
      db.prepare(
        `INSERT INTO archive_access (session_id, account_id, expires_at)
         VALUES (?, ?, ?)
         ON CONFLICT(session_id) DO UPDATE SET account_id = excluded.account_id, expires_at = excluded.expires_at`,
      ).run(req.account.session_id, account.id, expiresAt);
      return expiresAt;
    };

    if (method === 'totp') {
      if (!account.totp_enabled_at || !account.totp_secret_enc) {
        return fail(res, 400, 'totp_not_enabled');
      }
      const rawCode =
        body.code !== undefined
          ? body.code
          : body.totpCode !== undefined
            ? body.totpCode
            : body.recoveryCode;
      const secondFactor = await verifySecondFactor(account, rawCode, { consumeRecovery: true });
      if (!secondFactor.ok) {
        if (secondFactor.reason === 'encryption_key_missing') {
          return fail(res, 503, 'encryption_key_missing');
        }
        security.audit(db, {
          accountId: account.id,
          event: 'archive_unlock_failed',
          ip: security.clientIp(req),
          userAgent: req.headers['user-agent'],
          detail: { method: 'totp' },
        });
        return fail(res, 400, 'invalid_2fa_code');
      }
      if (secondFactor.usedRecovery && secondFactor.recoveryCodeId) {
        if (!consumeRecoveryCodeById(db, secondFactor.recoveryCodeId)) {
          return fail(res, 400, 'invalid_2fa_code');
        }
      }
      const expiresAt = grantAccess();
      security.audit(db, {
        accountId: account.id,
        event: 'archive_unlocked',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { method: 'totp', ttlMinutes },
      });
      return ok(res, 200, { unlocked: true, expiresAt, ttlMinutes, serverTime: now });
    }

    if (method !== 'email') return fail(res, 400, 'invalid_request');

    const codeRaw = typeof body.code === 'string' ? body.code.replace(/\s+/g, '') : '';
    if (!codeRaw) {
      if (!mailer.isConfigured()) return fail(res, 503, 'mail_not_configured');
      const last = latestTokenCreatedAt(db, account.id, 'archive_code');
      if (last !== null && now - last < config.ARCHIVE_CODE_COOLDOWN_MS) {
        const retryAfterSeconds = Math.max(
          1,
          Math.ceil((config.ARCHIVE_CODE_COOLDOWN_MS - (now - last)) / 1000),
        );
        res.setHeader('Retry-After', String(retryAfterSeconds));
        return fail(res, 429, 'cooldown', { retryAfterSeconds });
      }
      const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
      const codeHash = security.hashToken(`${account.id}:${code}`);
      const expiresAtToken = now + config.ARCHIVE_CODE_TTL_MS;
      db.prepare(
        `INSERT INTO email_tokens (account_id, purpose, token_hash, email, new_email, expires_at, created_at)
         VALUES (?, 'archive_code', ?, ?, NULL, ?, ?)`,
      ).run(account.id, codeHash, account.email, expiresAtToken, now);
      try {
        await mailer.sendArchiveAccessCode({
          to: account.email,
          username: account.username,
          code,
          minutes: Math.floor(config.ARCHIVE_CODE_TTL_MS / 60000),
        });
      } catch (e) {
        console.error('[account] 网页收信验证码邮件发送失败:', e.message);
        db.prepare(
          "UPDATE email_tokens SET consumed_at = ? WHERE account_id = ? AND purpose = 'archive_code' AND token_hash = ?",
        ).run(Date.now(), account.id, codeHash);
        return fail(res, 502, 'mail_send_failed');
      }
      security.audit(db, {
        accountId: account.id,
        event: 'archive_code_sent',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
      });
      return ok(res, 200, {
        sent: true,
        cooldownSeconds: Math.floor(config.ARCHIVE_CODE_COOLDOWN_MS / 1000),
        expiresInSeconds: Math.floor(config.ARCHIVE_CODE_TTL_MS / 1000),
      });
    }

    const guard = db
      .prepare('SELECT * FROM archive_code_guards WHERE account_id = ?')
      .get(account.id);
    if (guard && guard.locked_until && guard.locked_until > now) {
      const retryAfterSeconds = Math.max(1, Math.ceil((guard.locked_until - now) / 1000));
      res.setHeader('Retry-After', String(retryAfterSeconds));
      return fail(res, 429, 'too_many_attempts', { retryAfterSeconds });
    }
    const tokenRow = /^\d{6}$/.test(codeRaw)
      ? db
          .prepare(
            `SELECT id, token_hash, expires_at FROM email_tokens
              WHERE account_id = ? AND purpose = 'archive_code' AND consumed_at IS NULL AND expires_at > ?
              ORDER BY id DESC LIMIT 1`,
          )
          .get(account.id, now)
      : null;
    const expectedHash = security.hashToken(`${account.id}:${codeRaw}`);
    const matches = Boolean(
      tokenRow &&
      tokenRow.expires_at > now &&
      security.constantTimeEqual(tokenRow.token_hash, expectedHash),
    );
    if (!matches) {
      const failures = (guard ? Number(guard.failures) || 0 : 0) + 1;
      const lockedUntil =
        failures >= config.ARCHIVE_CODE_MAX_FAILURES ? now + config.ARCHIVE_CODE_LOCK_MS : null;
      db.prepare(
        `INSERT INTO archive_code_guards (account_id, failures, locked_until, updated_at)
         VALUES (?, ?, ?, ?)
         ON CONFLICT(account_id) DO UPDATE SET
           failures = excluded.failures,
           locked_until = excluded.locked_until,
           updated_at = excluded.updated_at`,
      ).run(account.id, failures, lockedUntil, now);
      security.audit(db, {
        accountId: account.id,
        event: 'archive_unlock_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { method: 'email', failures },
      });
      if (lockedUntil) {
        const retryAfterSeconds = Math.max(1, Math.ceil((lockedUntil - now) / 1000));
        res.setHeader('Retry-After', String(retryAfterSeconds));
        return fail(res, 429, 'too_many_attempts', { retryAfterSeconds });
      }
      return fail(res, 400, 'invalid_archive_code');
    }
    const consumed = db
      .prepare('UPDATE email_tokens SET consumed_at = ? WHERE id = ? AND consumed_at IS NULL')
      .run(now, tokenRow.id);
    if (consumed.changes !== 1) return fail(res, 400, 'invalid_archive_code');
    db.prepare('DELETE FROM archive_code_guards WHERE account_id = ?').run(account.id);
    const expiresAt = grantAccess();
    security.audit(db, {
      accountId: account.id,
      event: 'archive_unlocked',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { method: 'email', ttlMinutes },
    });
    return ok(res, 200, { unlocked: true, expiresAt, ttlMinutes, serverTime: now });
  }),
);

router.post(
  '/archive/lock',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    db.prepare('DELETE FROM archive_access WHERE session_id = ? AND account_id = ?').run(
      req.account.session_id,
      req.account.id,
    );
    security.audit(db, {
      accountId: req.account.id,
      event: 'archive_locked',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
    });
    return ok(res, 200);
  }),
);

router.get(
  '/archive',
  authLimiter,
  requireAuth,
  requireArchiveUnlocked,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const now = Date.now();
    pruneAccountArchives(db, req.account.id, now);
    const masterKey = config.encryptionKey();
    if (!masterKey) return fail(res, 503, 'encryption_key_missing');
    let limit = Number(req.query.limit);
    if (!Number.isInteger(limit) || limit < 1) limit = 50;
    if (limit > 100) limit = 100;
    let before = Number(req.query.before);
    if (!Number.isInteger(before) || before <= 0) before = null;
    let rows;
    if (before) {
      // 游标仍传列表项 id：按 postedAt/occurredAt 倒序翻页需用 (occurred_at, id) 联合定位。
      const cursor = db
        .prepare('SELECT occurred_at, id FROM device_archives WHERE id = ? AND account_id = ?')
        .get(before, req.account.id);
      rows = cursor
        ? db
            .prepare(
              `SELECT * FROM device_archives
                WHERE account_id = ?
                  AND (occurred_at < ? OR (occurred_at = ? AND id < ?))
                ORDER BY occurred_at DESC, id DESC LIMIT ?`,
            )
            .all(req.account.id, cursor.occurred_at, cursor.occurred_at, cursor.id, limit)
        : [];
    } else {
      rows = db
        .prepare(
          'SELECT * FROM device_archives WHERE account_id = ? ORDER BY occurred_at DESC, id DESC LIMIT ?',
        )
        .all(req.account.id, limit);
    }
    const deviceRows = db
      .prepare('SELECT address_code, display_name FROM account_devices WHERE account_id = ?')
      .all(req.account.id);
    const names = new Map(deviceRows.map((r) => [r.address_code, r.display_name || '']));
    const items = [];
    for (const row of rows) {
      const payload = decryptArchiveRow(row, masterKey);
      if (!payload) continue;
      items.push(archiveItemJson(row, payload, names));
    }
    return ok(res, 200, {
      items,
      hasMore: rows.length === limit,
      accessExpiresAt: req.archiveAccessExpiresAt,
    });
  }),
);

router.get(
  '/archive/:id',
  authLimiter,
  requireAuth,
  requireArchiveUnlocked,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const now = Date.now();
    pruneAccountArchives(db, req.account.id, now);
    const masterKey = config.encryptionKey();
    if (!masterKey) return fail(res, 503, 'encryption_key_missing');
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return fail(res, 404, 'archive_not_found');
    const row = db
      .prepare('SELECT * FROM device_archives WHERE id = ? AND account_id = ?')
      .get(id, req.account.id);
    if (!row) return fail(res, 404, 'archive_not_found');
    const payload = decryptArchiveRow(row, masterKey);
    if (!payload) return fail(res, 404, 'archive_not_found');
    const device = db
      .prepare('SELECT display_name FROM account_devices WHERE account_id = ? AND address_code = ?')
      .get(req.account.id, row.address_code);
    const names = new Map([[row.address_code, device ? device.display_name || '' : '']]);
    security.audit(db, {
      accountId: req.account.id,
      event: 'archive_viewed',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { id: row.id, addressCode: row.address_code },
    });
    return ok(res, 200, { item: archiveItemJson(row, payload, names) });
  }),
);

router.delete(
  '/archive/:id',
  authLimiter,
  requireAuth,
  requireArchiveUnlocked,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) return fail(res, 404, 'archive_not_found');
    const row = db
      .prepare('SELECT id, address_code FROM device_archives WHERE id = ? AND account_id = ?')
      .get(id, req.account.id);
    if (!row) return fail(res, 404, 'archive_not_found');
    db.prepare('DELETE FROM device_archives WHERE id = ? AND account_id = ?').run(
      row.id,
      req.account.id,
    );
    security.audit(db, {
      accountId: req.account.id,
      event: 'archive_deleted',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { id: row.id, addressCode: row.address_code },
    });
    return ok(res, 200, { deleted: true });
  }),
);

// ---------- 第三期：同账号快捷发信 / 快捷 L1 ----------

function sameAccountRequestView(row) {
  let payload = {};
  let result = null;
  try {
    payload = JSON.parse(row.payload_json || '{}');
  } catch (_) {
    payload = {};
  }
  try {
    result = row.result_json ? JSON.parse(row.result_json) : null;
  } catch (_) {
    result = null;
  }
  return {
    id: row.id,
    kind: row.kind,
    senderAddressCode: row.sender_address_code,
    targetAddressCode: row.target_address_code,
    payload,
    status: row.status,
    result,
    errorCode: row.error_code || null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    expiresAt: row.expires_at,
  };
}

router.post(
  '/requests',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const senderCode = security.normalizeAddressCode(body.senderAddressCode);
    const targetCode = security.normalizeAddressCode(body.targetAddressCode);
    if (!senderCode || !targetCode) return fail(res, 400, 'invalid_address_code');
    if (senderCode === targetCode) return fail(res, 400, 'invalid_request_payload');
    const kind = body.kind === undefined ? '' : String(body.kind);
    if (kind !== 'message' && kind !== 'l1') return fail(res, 400, 'invalid_request_type');
    let payloadObj;
    if (kind === 'message') {
      const text = clipPlainText(body.text, 2000);
      if (!text || !text.trim()) return fail(res, 400, 'invalid_request_payload');
      payloadObj = { text };
    } else {
      const item = typeof body.item === 'string' ? body.item.trim() : '';
      if (!item || !l1ActionSet().has(item)) {
        return fail(res, 400, 'invalid_request_payload');
      }
      payloadObj = { item };
    }
    const db = getDb();
    const now = Date.now();
    const sender = db
      .prepare(
        'SELECT * FROM account_devices WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL',
      )
      .get(req.account.id, senderCode);
    const target = db
      .prepare(
        'SELECT * FROM account_devices WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL',
      )
      .get(req.account.id, targetCode);
    if (!sender || !target) return fail(res, 404, 'device_not_bound');

    let contract;
    try {
      contract = getContract();
    } catch (_) {
      return fail(res, 503, 'invalid_request');
    }
    // S7 选项 A（2026-12-26 拍板）：message 与 l1 一律要求目标在幻念数据面已授权发送端
    // （grantsBy）。same_account_l1 只是目标侧对「网页快捷 L1」的附加开关，绝不豁免配对 ——
    // 数据面 sendNotice 同样按 grantsBy 判授权，若在此豁免建单，只会在发送端执行时 not-paired 空等超时。
    const grant = peerGrantFor(contract, targetCode, senderCode);
    if (!grant || (kind === 'l1' && !target.same_account_l1)) {
      return fail(res, 403, 'target_not_authorized');
    }

    const id = crypto.randomUUID();
    const expiresAt = now + config.SAME_ACCOUNT_REQUEST_TTL_MS;
    db.prepare(
      `INSERT INTO same_account_requests
         (id, account_id, sender_address_code, target_address_code, kind, payload_json, status, created_at, updated_at, expires_at)
       VALUES (?, ?, ?, ?, ?, ?, 'pending', ?, ?, ?)`,
    ).run(
      id,
      req.account.id,
      senderCode,
      targetCode,
      kind,
      JSON.stringify(payloadObj),
      now,
      now,
      expiresAt,
    );
    security.audit(db, {
      accountId: req.account.id,
      event: 'same_account_request_created',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { requestId: id, kind, senderAddressCode: senderCode, targetAddressCode: targetCode },
    });
    const row = db.prepare('SELECT * FROM same_account_requests WHERE id = ?').get(id);
    return ok(res, 200, { request: sameAccountRequestView(row) });
  }),
);

router.get(
  '/requests',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const now = Date.now();
    db.prepare(
      "UPDATE same_account_requests SET status = 'failed', error_code = 'expired', updated_at = ? WHERE account_id = ? AND status IN ('pending', 'dispatched') AND expires_at <= ?",
    ).run(now, req.account.id, now);
    let limit = Number(req.query.limit);
    if (!Number.isInteger(limit) || limit < 1) limit = 20;
    if (limit > 50) limit = 50;
    const rows = db
      .prepare(
        'SELECT * FROM same_account_requests WHERE account_id = ? ORDER BY created_at DESC, id DESC LIMIT ?',
      )
      .all(req.account.id, limit);
    return ok(res, 200, { requests: rows.map(sameAccountRequestView), serverTime: now });
  }),
);

router.post(
  '/devices/requests/poll',
  deviceLimiter,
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
    const signedText = [
      'fnthink-account-requests-poll-v1',
      addressCode,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }
    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('requests_poll', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');
    db.prepare(
      "UPDATE same_account_requests SET status = 'failed', error_code = 'expired', updated_at = ? WHERE account_id = ? AND status IN ('pending', 'dispatched') AND expires_at <= ?",
    ).run(now, binding.account_id, now);
    const rows = db
      .prepare(
        `SELECT * FROM same_account_requests
          WHERE account_id = ? AND sender_address_code = ? AND status IN ('pending', 'dispatched') AND expires_at > ?
          ORDER BY created_at ASC, id ASC LIMIT 10`,
      )
      .all(binding.account_id, addressCode, now);
    if (rows.length > 0) {
      const mark = db.prepare(
        "UPDATE same_account_requests SET status = 'dispatched', updated_at = ? WHERE id = ? AND status = 'pending'",
      );
      for (const row of rows) mark.run(now, row.id);
    }
    return ok(res, 200, {
      requests: rows.map((row) => {
        let payload = {};
        try {
          payload = JSON.parse(row.payload_json || '{}');
        } catch (_) {
          payload = {};
        }
        return {
          id: row.id,
          kind: row.kind,
          targetAddressCode: row.target_address_code,
          payload,
          status: 'dispatched',
          createdAt: row.created_at,
          expiresAt: row.expires_at,
        };
      }),
      reportIntervalSec: rowReportIntervalSec(binding),
      serverTime: now,
    });
  }),
);

router.post(
  '/devices/requests/:id/result',
  deviceLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(body.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const requestId = typeof req.params.id === 'string' ? req.params.id.trim() : '';
    if (!requestId) return fail(res, 404, 'request_not_found');
    const status =
      body.status === 'completed' ? 'completed' : body.status === 'failed' ? 'failed' : '';
    if (!status) return fail(res, 400, 'invalid_request_payload');
    const canonical = canonicalizeResultValue(body.result);
    if (!canonical.ok) return fail(res, 400, 'invalid_request_payload');
    const ts = parseTimestamp(body.ts);
    if (!timestampFresh(ts, Date.now())) return fail(res, 400, 'signature_expired');
    if (!security.isValidNonce(body.nonce)) return fail(res, 400, 'invalid_nonce');
    if (typeof body.signature !== 'string' || !body.signature.trim()) {
      return fail(res, 401, 'invalid_signature');
    }
    const signedText = [
      'fnthink-account-request-result-v1',
      addressCode,
      requestId,
      status,
      canonical.hash,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }
    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('request_result', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');
    const row = db
      .prepare(
        'SELECT * FROM same_account_requests WHERE id = ? AND account_id = ? AND sender_address_code = ?',
      )
      .get(requestId, binding.account_id, addressCode);
    if (!row) return fail(res, 404, 'request_not_found');
    if (!requestStatusIsOpen(row.status)) return fail(res, 409, 'request_already_finished');
    if (row.expires_at <= now) {
      db.prepare(
        "UPDATE same_account_requests SET status = 'failed', error_code = 'expired', updated_at = ? WHERE id = ?",
      ).run(now, row.id);
      return fail(res, 400, 'request_expired');
    }
    const errorCode =
      status === 'failed'
        ? clipPlainText(body.errorCode === undefined ? '' : String(body.errorCode), 64) || null
        : null;
    db.prepare(
      'UPDATE same_account_requests SET status = ?, result_json = ?, error_code = ?, updated_at = ? WHERE id = ?',
    ).run(status, canonical.json, errorCode, now, row.id);
    security.audit(db, {
      accountId: binding.account_id,
      event: `same_account_request_${status}`,
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { requestId: row.id, kind: row.kind, addressCode, errorCode },
    });
    const updated = db.prepare('SELECT * FROM same_account_requests WHERE id = ?').get(row.id);
    return ok(res, 200, { request: sameAccountRequestView(updated) });
  }),
);

// ---------- 第三期：可信设备登记 / 确认流程 ----------

router.post(
  '/devices/trust',
  deviceLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(body.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    let trusted;
    if (typeof body.trusted === 'boolean') trusted = body.trusted;
    else if (body.trusted === 0 || body.trusted === 1) trusted = Boolean(body.trusted);
    else return fail(res, 400, 'invalid_request');
    const ts = parseTimestamp(body.ts);
    if (!timestampFresh(ts, Date.now())) return fail(res, 400, 'signature_expired');
    if (!security.isValidNonce(body.nonce)) return fail(res, 400, 'invalid_nonce');
    if (typeof body.signature !== 'string' || !body.signature.trim()) {
      return fail(res, 401, 'invalid_signature');
    }
    const signedText = [
      'fnthink-account-trust-v1',
      addressCode,
      trusted ? '1' : '0',
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }
    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('trust', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');
    const accountId = binding.account_id;

    // 取消可信是降权操作：只要账号还有其他可信设备保留 428 保护，允许本机签名自取消；
    // 但最后一台可信设备被取消会关掉整个 428 总闸，必须去网页验证密码（+TOTP）。
    if (!trusted) {
      if (
        binding.role === 'trusted' &&
        countOtherTrustedDevices(db, accountId, addressCode) === 0
      ) {
        return fail(res, 403, 'trust_revoke_requires_password');
      }
      if (binding.role !== 'owner') {
        db.prepare(
          "UPDATE account_devices SET role = 'owner' WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL",
        ).run(accountId, addressCode);
        security.audit(db, {
          accountId,
          event: 'device_trust_changed',
          ip: security.clientIp(req),
          userAgent: req.headers['user-agent'],
          detail: { addressCode, trusted: false, via: 'device_signature' },
        });
      }
      return ok(res, 200, { addressCode, trusted: false, role: 'owner' });
    }

    // 授予可信（收紧边界，2026-12-26 拍板）：绝不凭设备自身签名自提权为 trusted。
    // 幂等：本机已是 trusted 时重复开启直接返回 200（兼容响应丢失后的重试，不重复写审计）。
    if (binding.role === 'trusted') {
      return ok(res, 200, { addressCode, trusted: true, role: 'trusted' });
    }

    // 确认单 summary 以「<addressCode> 」开头，把确认严格绑定到目标设备地址码（不可挪给其他设备）。
    const summaryPrefix = `${addressCode} `;
    const summary = `${addressCode} 申请设为可信设备（别名：${String(binding.alias || '未设置').slice(0, 40)}）`;
    const suppliedConfirmationId =
      typeof body.confirmationId === 'string' ? body.confirmationId.trim() : '';

    if (!suppliedConfirmationId) {
      const otherTrustedCount = countOtherTrustedDevices(db, accountId, addressCode);
      if (otherTrustedCount === 0) {
        // 首台可信设备：没有任何其他可信设备能签批，自身签名也不可信，只能去网页验证密码(+TOTP)。
        return fail(res, 403, 'trust_grant_requires_password');
      }
      const nowPending = Date.now();
      const existing = db
        .prepare(
          `SELECT * FROM trusted_confirmations
            WHERE account_id = ? AND action = 'device_trust_grant' AND status = 'pending' AND expires_at > ?
            ORDER BY created_at DESC`,
        )
        .all(accountId, nowPending)
        .find((item) => String(item.summary).startsWith(summaryPrefix));
      if (existing) {
        return fail(res, 428, 'trusted_confirmation_required', {
          confirmationId: existing.id,
          action: existing.action,
          summary: existing.summary,
          expiresAt: existing.expires_at,
          pending: true,
        });
      }
      const confirmationId = crypto.randomUUID();
      const expiresAt = nowPending + config.TRUSTED_CONFIRMATION_TTL_MS;
      db.prepare(
        `INSERT INTO trusted_confirmations
           (id, account_id, action, summary, status, created_at, expires_at)
         VALUES (?, ?, 'device_trust_grant', ?, 'pending', ?, ?)`,
      ).run(confirmationId, accountId, summary, nowPending, expiresAt);
      security.audit(db, {
        accountId,
        event: 'trusted_confirmation_requested',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { action: 'device_trust_grant', confirmationId, addressCode },
      });
      return fail(res, 428, 'trusted_confirmation_required', {
        confirmationId,
        action: 'device_trust_grant',
        summary,
        expiresAt,
      });
    }

    const row = db
      .prepare('SELECT * FROM trusted_confirmations WHERE id = ? AND account_id = ?')
      .get(suppliedConfirmationId, accountId);
    if (
      !row ||
      row.action !== 'device_trust_grant' ||
      !String(row.summary).startsWith(summaryPrefix)
    ) {
      return fail(res, 400, 'trusted_confirmation_invalid');
    }
    if (row.status === 'rejected') {
      return fail(res, 403, 'trusted_confirmation_rejected', { confirmationId: row.id });
    }
    if (row.status === 'consumed' || row.consumed_at) {
      return fail(res, 400, 'trusted_confirmation_invalid');
    }
    const nowCheck = Date.now();
    if (row.status === 'expired' || row.expires_at <= nowCheck) {
      if (row.status === 'pending') {
        db.prepare("UPDATE trusted_confirmations SET status = 'expired' WHERE id = ?").run(row.id);
      }
      return fail(res, 400, 'trusted_confirmation_expired', { confirmationId: row.id });
    }
    if (row.status !== 'approved') {
      return fail(res, 428, 'trusted_confirmation_required', {
        confirmationId: row.id,
        action: row.action,
        summary: row.summary,
        expiresAt: row.expires_at,
        pending: true,
      });
    }
    // 签批人必须仍是本账号另一台有效可信设备（不能是自己批自己）。
    if (
      !row.decided_by ||
      row.decided_by === addressCode ||
      !db
        .prepare(
          "SELECT 1 FROM account_devices WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL AND role = 'trusted' LIMIT 1",
        )
        .get(accountId, row.decided_by)
    ) {
      return fail(res, 400, 'trusted_confirmation_invalid');
    }
    const claimed = db
      .prepare(
        "UPDATE trusted_confirmations SET status = 'consumed', consumed_at = ? WHERE id = ? AND account_id = ? AND status = 'approved' AND consumed_at IS NULL",
      )
      .run(nowCheck, row.id, accountId);
    if (claimed.changes !== 1) return fail(res, 400, 'trusted_confirmation_invalid');
    db.prepare(
      "UPDATE account_devices SET role = 'trusted' WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL",
    ).run(accountId, addressCode);
    security.audit(db, {
      accountId,
      event: 'trusted_confirmation_consumed',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { action: 'device_trust_grant', confirmationId: row.id, decidedBy: row.decided_by },
    });
    security.audit(db, {
      accountId,
      event: 'device_trust_changed',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode, trusted: true, via: 'trusted_peer', decidedBy: row.decided_by },
    });
    return ok(res, 200, { addressCode, trusted: true, role: 'trusted' });
  }),
);

// 网页会话授予/取消可信设备：必须验证当前密码 + 已启用 TOTP（动态码或恢复码）。
// - 授予：账号已有可信设备时还要走 428 由其他可信设备批准（防止密码泄露后自加可信绕过保护）；
//   首台可信设备凭密码(+TOTP) 直接 bootstrap。
// - 取消：取消后仍有其他可信设备则走 428；取消最后一台可信设备凭密码(+TOTP) 即可（避免丢手机被锁死）。
router.post(
  '/devices/:addressCode/trust',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(
      typeof req.params.addressCode === 'string' ? req.params.addressCode : '',
    );
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    if (typeof body.trusted !== 'boolean') return fail(res, 400, 'invalid_request');

    const account = getAccountById(req.account.id);
    if (!account) return fail(res, 401, 'unauthorized');
    const target = db
      .prepare(
        'SELECT * FROM account_devices WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(account.id, addressCode);
    if (!target) return fail(res, 404, 'device_not_bound');

    const targetTrusted = body.trusted;
    const role = targetTrusted ? 'trusted' : 'owner';
    if (target.role === role) {
      return ok(res, 200, { addressCode, trusted: targetTrusted, role });
    }

    const verification = await verifySensitiveAction(account, body, { consumeRecovery: false });
    if (!verification.ok) {
      security.audit(db, {
        accountId: account.id,
        event: 'device_trust_failed',
        ip: security.clientIp(req),
        userAgent: req.headers['user-agent'],
        detail: { addressCode, trusted: targetTrusted, error: verification.error },
      });
      return fail(res, verification.status, verification.error);
    }

    const action = targetTrusted ? 'device_trust_grant' : 'device_trust_revoke';
    const label = String(target.alias || '').slice(0, 40);
    const summary = `${addressCode} ${targetTrusted ? '设为' : '取消'}可信设备${label ? `（${label}）` : ''}`;
    const needTrustedGate = targetTrusted
      ? hasTrustedDevice(db, account.id)
      : countOtherTrustedDevices(db, account.id, addressCode) > 0;
    if (needTrustedGate) {
      if (
        trustedConfirmationGate(req, res, db, account, {
          action,
          summary,
          body,
          expectedSummaryPrefix: `${addressCode} `,
        })
      ) {
        return;
      }
    }

    if (!consumeVerifiedRecoveryIfNeeded(db, verification)) {
      return fail(res, 400, 'invalid_2fa_code');
    }
    db.prepare(
      'UPDATE account_devices SET role = ? WHERE account_id = ? AND address_code = ? AND revoked_at IS NULL',
    ).run(role, account.id, addressCode);
    security.audit(db, {
      accountId: account.id,
      event: 'device_trust_changed',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { addressCode, trusted: targetTrusted, via: 'web_password' },
    });
    return ok(res, 200, { addressCode, trusted: targetTrusted, role });
  }),
);

router.post(
  '/devices/confirmations/poll',
  deviceLimiter,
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
    const signedText = [
      'fnthink-account-confirm-poll-v1',
      addressCode,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }
    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('confirm_poll', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');
    if (binding.role !== 'trusted') return fail(res, 403, 'trusted_device_required');
    db.prepare(
      "UPDATE trusted_confirmations SET status = 'expired' WHERE account_id = ? AND status = 'pending' AND expires_at <= ?",
    ).run(binding.account_id, now);
    const rows = db
      .prepare(
        "SELECT * FROM trusted_confirmations WHERE account_id = ? AND status = 'pending' AND expires_at > ? ORDER BY created_at DESC LIMIT 20",
      )
      .all(binding.account_id, now);
    return ok(res, 200, {
      confirmations: rows.map((row) => ({
        id: row.id,
        action: row.action,
        summary: row.summary,
        createdAt: row.created_at,
        expiresAt: row.expires_at,
      })),
      reportIntervalSec: rowReportIntervalSec(binding),
      serverTime: now,
    });
  }),
);

router.post(
  '/devices/confirmations/:id/decide',
  deviceLimiter,
  asyncHandler(async (req, res) => {
    const body = req.body || {};
    const addressCode = security.normalizeAddressCode(body.addressCode);
    if (!addressCode) return fail(res, 400, 'invalid_address_code');
    const decision =
      body.decision === 'approve' ? 'approve' : body.decision === 'reject' ? 'reject' : '';
    if (!decision) return fail(res, 400, 'invalid_decision');
    const confirmationId = typeof req.params.id === 'string' ? req.params.id.trim() : '';
    if (!confirmationId) return fail(res, 404, 'confirmation_not_found');
    const ts = parseTimestamp(body.ts);
    if (!timestampFresh(ts, Date.now())) return fail(res, 400, 'signature_expired');
    if (!security.isValidNonce(body.nonce)) return fail(res, 400, 'invalid_nonce');
    if (typeof body.signature !== 'string' || !body.signature.trim()) {
      return fail(res, 401, 'invalid_signature');
    }
    const signedText = [
      'fnthink-account-confirm-decide-v1',
      addressCode,
      confirmationId,
      decision,
      body.nonce,
      String(ts),
    ].join('\n');
    if (!verifyDeviceSignature(addressCode, signedText, body.signature)) {
      return fail(res, 401, 'invalid_signature');
    }
    const db = getDb();
    const now = Date.now();
    if (!claimDeviceNonce('confirm_decide', addressCode, body.nonce, now)) {
      return fail(res, 409, 'nonce_reused');
    }
    const binding = db
      .prepare(
        'SELECT * FROM account_devices WHERE address_code = ? AND revoked_at IS NULL LIMIT 1',
      )
      .get(addressCode);
    if (!binding) return fail(res, 404, 'device_not_bound');
    if (binding.role !== 'trusted') return fail(res, 403, 'trusted_device_required');
    const row = db
      .prepare('SELECT * FROM trusted_confirmations WHERE id = ? AND account_id = ?')
      .get(confirmationId, binding.account_id);
    if (!row) return fail(res, 404, 'confirmation_not_found');
    if (row.status !== 'pending') return fail(res, 409, 'confirmation_not_pending');
    if (row.expires_at <= now) {
      db.prepare("UPDATE trusted_confirmations SET status = 'expired' WHERE id = ?").run(row.id);
      return fail(res, 400, 'trusted_confirmation_expired');
    }
    const status = decision === 'approve' ? 'approved' : 'rejected';
    const updated = db
      .prepare(
        "UPDATE trusted_confirmations SET status = ?, decided_at = ?, decided_by = ? WHERE id = ? AND account_id = ? AND status = 'pending'",
      )
      .run(status, now, addressCode, row.id, binding.account_id);
    if (updated.changes !== 1) return fail(res, 409, 'confirmation_not_pending');
    security.audit(db, {
      accountId: binding.account_id,
      event:
        decision === 'approve' ? 'trusted_confirmation_approved' : 'trusted_confirmation_rejected',
      ip: security.clientIp(req),
      userAgent: req.headers['user-agent'],
      detail: { confirmationId: row.id, action: row.action, addressCode },
    });
    return ok(res, 200, {
      confirmation: {
        id: row.id,
        status,
        decidedAt: now,
      },
    });
  }),
);

router.get(
  '/confirmations/:id',
  authLimiter,
  requireAuth,
  asyncHandler(async (req, res) => {
    const db = getDb();
    const now = Date.now();
    const id = typeof req.params.id === 'string' ? req.params.id.trim() : '';
    if (!id) return fail(res, 404, 'confirmation_not_found');
    const row = db
      .prepare('SELECT * FROM trusted_confirmations WHERE id = ? AND account_id = ?')
      .get(id, req.account.id);
    if (!row) return fail(res, 404, 'confirmation_not_found');
    let status = row.status;
    if (status === 'pending' && row.expires_at <= now) {
      db.prepare("UPDATE trusted_confirmations SET status = 'expired' WHERE id = ?").run(row.id);
      status = 'expired';
    }
    return ok(res, 200, {
      confirmation: {
        id: row.id,
        action: row.action,
        summary: row.summary,
        status,
        createdAt: row.created_at,
        expiresAt: row.expires_at,
        decidedAt: row.decided_at || null,
      },
    });
  }),
);

module.exports = router;
