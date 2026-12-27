/* @fnthink-file
 * @file        server/lib/account/security.js
 * @fileVersion 5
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

// 账号体系安全原语：口令哈希、一次性 token、TOTP 密钥加密、会话 Cookie、同源校验、
// 输入规范化与审计写入。这里不放业务路由，所有路由共享同一套口径。

const crypto = require('crypto');
const { promisify } = require('util');
const config = require('./config');
const { tokenMatches } = require('../token_compare');

const scryptAsync = promisify(crypto.scrypt);
const SCRYPT_N = 16384;
const SCRYPT_R = 8;
const SCRYPT_P = 1;
const SCRYPT_KEYLEN = 64;
const SCRYPT_OPTIONS = {
  N: SCRYPT_N,
  r: SCRYPT_R,
  p: SCRYPT_P,
  maxmem: 64 * 1024 * 1024,
};

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const USERNAME_RE = /^[\p{L}\p{N}_-]{2,24}$/u;
const ADDRESS_CODE_RE = /^[0-9A-HJKMNP-TV-Z]{18}$/;
const NONCE_RE = /^[A-Za-z0-9_-]{16,128}$/;

function normalizeEmail(value) {
  if (typeof value !== 'string') return null;
  const email = value.trim().toLowerCase();
  if (!email || email.length > 254 || /[\s\x00-\x1f\x7f]/.test(email)) return null;
  if (!EMAIL_RE.test(email)) return null;
  const [local, domain] = email.split('@');
  if (!local || local.length > 64 || !domain || domain.length > 253) return null;
  return email;
}

function normalizeUsername(value) {
  if (typeof value !== 'string') return null;
  const username = value.trim().toLowerCase();
  if (!USERNAME_RE.test(username)) return null;
  return username;
}

/// 密码策略：8–128 位，至少包含字母 / 数字 / 符号中的两类；拒绝控制字符。
function isStrongPassword(password) {
  if (typeof password !== 'string') return false;
  const chars = Array.from(password);
  if (chars.length < 8 || chars.length > 128) return false;
  if (/[\x00-\x1f\x7f]/.test(password)) return false;
  let letters = false;
  let digits = false;
  let symbols = false;
  for (const ch of chars) {
    if (/\p{L}/u.test(ch)) letters = true;
    else if (/\p{N}/u.test(ch)) digits = true;
    else symbols = true;
  }
  return Number(letters) + Number(digits) + Number(symbols) >= 2;
}

async function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const derived = await scryptAsync(String(password), salt, SCRYPT_KEYLEN, SCRYPT_OPTIONS);
  return [
    'scrypt',
    SCRYPT_N,
    SCRYPT_R,
    SCRYPT_P,
    salt.toString('base64url'),
    Buffer.from(derived).toString('base64url'),
  ].join('$');
}

async function verifyPassword(password, stored) {
  if (typeof password !== 'string' || typeof stored !== 'string') return false;
  const parts = stored.split('$');
  if (parts.length !== 6 || parts[0] !== 'scrypt') return false;
  const n = Number(parts[1]);
  const r = Number(parts[2]);
  const p = Number(parts[3]);
  if (
    !Number.isInteger(n) ||
    !Number.isInteger(r) ||
    !Number.isInteger(p) ||
    n <= 1 ||
    n > 1 << 20 ||
    r <= 0 ||
    r > 32 ||
    p <= 0 ||
    p > 16
  ) {
    return false;
  }
  let salt;
  let expected;
  try {
    salt = Buffer.from(parts[4], 'base64url');
    expected = Buffer.from(parts[5], 'base64url');
  } catch (_) {
    return false;
  }
  if (salt.length === 0 || expected.length === 0) return false;
  try {
    const actual = await scryptAsync(password, salt, expected.length, {
      N: n,
      r,
      p,
      maxmem: Math.max(64 * 1024 * 1024, n * r * 128 * 2),
    });
    return tokenMatches(actual.toString('base64url'), expected.toString('base64url'));
  } catch (_) {
    return false;
  }
}

let dummyHashPromise = null;
/// 账号不存在时也跑一次 scrypt，避免响应时间泄漏「邮箱/用户名是否已注册」。
async function burnPasswordCheck(password) {
  if (!dummyHashPromise) dummyHashPromise = hashPassword('fnthink-dummy-password-2026');
  const dummy = await dummyHashPromise;
  await verifyPassword(typeof password === 'string' ? password : '', dummy);
  return false;
}

function randomToken(bytes = 32) {
  return crypto.randomBytes(bytes).toString('base64url');
}

function sha256Hex(value) {
  return crypto.createHash('sha256').update(String(value), 'utf8').digest('hex');
}

function hashToken(token) {
  return sha256Hex(token);
}

function constantTimeEqual(a, b) {
  return tokenMatches(sha256Hex(a), sha256Hex(b));
}

function parseCookies(header) {
  const out = Object.create(null);
  if (typeof header !== 'string' || !header) return out;
  for (const part of header.split(';')) {
    const idx = part.indexOf('=');
    if (idx <= 0) continue;
    const key = part.slice(0, idx).trim();
    const raw = part.slice(idx + 1).trim();
    if (!key) continue;
    try {
      out[key] = decodeURIComponent(raw);
    } catch (_) {
      out[key] = raw;
    }
  }
  return out;
}

function isSecureRequest(req) {
  const forwarded = String((req.headers && req.headers['x-forwarded-proto']) || '')
    .split(',')[0]
    .trim()
    .toLowerCase();
  if (forwarded === 'https') return true;
  return Boolean(req.secure);
}

function sessionCookie(token, req, maxAgeSeconds) {
  const parts = [
    `${config.SESSION_COOKIE}=${token}`,
    'Path=/',
    'HttpOnly',
    'SameSite=Lax',
    `Max-Age=${maxAgeSeconds}`,
  ];
  if (maxAgeSeconds <= 0) parts.push('Expires=Thu, 01 Jan 1970 00:00:00 GMT');
  if (isSecureRequest(req)) parts.push('Secure');
  return parts.join('; ');
}

function setSessionCookie(res, token, req) {
  res.setHeader('Set-Cookie', sessionCookie(token, req, Math.floor(config.SESSION_TTL_MS / 1000)));
}

function clearSessionCookie(res, req) {
  res.setHeader('Set-Cookie', sessionCookie('', req, 0));
}

function getSessionToken(req) {
  const cookies = parseCookies(req.headers && req.headers.cookie);
  const token = cookies[config.SESSION_COOKIE];
  return typeof token === 'string' && token.length > 0 ? token : null;
}

/// 写请求的 Origin 校验：有 Origin 头时必须与当前请求 Host + 协议同源；无 Origin 的
/// 原生 App / curl 放行（它们不携带浏览器 Cookie，不构成 CSRF）。
function isSameOrigin(req) {
  const origin = req.headers && req.headers.origin;
  if (!origin) return true;
  let parsed;
  try {
    parsed = new URL(String(origin));
  } catch (_) {
    return false;
  }
  const host = String((req.headers && req.headers.host) || '')
    .trim()
    .toLowerCase();
  if (!host || parsed.host.toLowerCase() !== host) return false;
  const forwarded = String((req.headers && req.headers['x-forwarded-proto']) || '')
    .split(',')[0]
    .trim()
    .toLowerCase();
  const proto = forwarded || String(req.protocol || 'http').toLowerCase();
  return parsed.protocol.replace(':', '').toLowerCase() === proto;
}

function clientIp(req) {
  return (req && req.ip) || 'unknown';
}

function normalizeAlias(value) {
  if (typeof value !== 'string') return null;
  if (/[\x00-\x1f\x7f]/.test(value)) return null;
  const alias = value.trim();
  if (Array.from(alias).length > 40) return null;
  return alias;
}

function normalizeAddressCode(value) {
  if (typeof value !== 'string') return null;
  const code = value.trim().toUpperCase().replace(/[\s-]/g, '');
  return ADDRESS_CODE_RE.test(code) ? code : null;
}

function isValidNonce(value) {
  return typeof value === 'string' && NONCE_RE.test(value);
}

/// TOTP 密钥加密：主密钥 ENCRYPTION_KEY 经 HKDF 派生出专用子钥，
/// AES-256-GCM + 固定 AAD 做域分隔；数据库中绝不出现明文 secret。
function deriveTotpKey(masterKey) {
  return Buffer.from(
    crypto.hkdfSync(
      'sha256',
      masterKey,
      Buffer.from('fnthink-account', 'utf8'),
      Buffer.from('totp-secret-enc-v1', 'utf8'),
      32,
    ),
  );
}

function encryptTotpSecret(plain, masterKey) {
  if (!masterKey) return null;
  const key = deriveTotpKey(masterKey);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  cipher.setAAD(Buffer.from('fnthink-account-totp-v1', 'utf8'));
  const ciphertext = Buffer.concat([cipher.update(String(plain), 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return [
    'v1',
    iv.toString('base64url'),
    tag.toString('base64url'),
    ciphertext.toString('base64url'),
  ].join(':');
}

function decryptTotpSecret(encrypted, masterKey) {
  if (!masterKey || typeof encrypted !== 'string') return null;
  const parts = encrypted.split(':');
  if (parts.length !== 4 || parts[0] !== 'v1') return null;
  try {
    const key = deriveTotpKey(masterKey);
    const iv = Buffer.from(parts[1], 'base64url');
    const tag = Buffer.from(parts[2], 'base64url');
    const ciphertext = Buffer.from(parts[3], 'base64url');
    if (iv.length !== 12 || tag.length !== 16) return null;
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
    decipher.setAAD(Buffer.from('fnthink-account-totp-v1', 'utf8'));
    decipher.setAuthTag(tag);
    return Buffer.concat([decipher.update(ciphertext), decipher.final()]).toString('utf8');
  } catch (_) {
    return null;
  }
}

/// 归档正文静态加密：与 TOTP 子钥域分隔，AES-256-GCM + 固定 AAD。
/// 服务端运行时持有 ENCRYPTION_KEY 可解密（这是托管归档，不是端到端加密）。
function deriveArchiveKey(masterKey) {
  return Buffer.from(
    crypto.hkdfSync(
      'sha256',
      masterKey,
      Buffer.from('fnthink-account', 'utf8'),
      Buffer.from('archive-payload-enc-v1', 'utf8'),
      32,
    ),
  );
}

function encryptArchivePayload(plain, masterKey) {
  if (!masterKey) return null;
  const key = deriveArchiveKey(masterKey);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  cipher.setAAD(Buffer.from('fnthink-account-archive-v1', 'utf8'));
  const ciphertext = Buffer.concat([cipher.update(String(plain), 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return [
    'v1',
    iv.toString('base64url'),
    tag.toString('base64url'),
    ciphertext.toString('base64url'),
  ].join(':');
}

function decryptArchivePayload(encrypted, masterKey) {
  if (!masterKey || typeof encrypted !== 'string') return null;
  const parts = encrypted.split(':');
  if (parts.length !== 4 || parts[0] !== 'v1') return null;
  try {
    const key = deriveArchiveKey(masterKey);
    const iv = Buffer.from(parts[1], 'base64url');
    const tag = Buffer.from(parts[2], 'base64url');
    const ciphertext = Buffer.from(parts[3], 'base64url');
    if (iv.length !== 12 || tag.length !== 16) return null;
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
    decipher.setAAD(Buffer.from('fnthink-account-archive-v1', 'utf8'));
    decipher.setAuthTag(tag);
    return Buffer.concat([decipher.update(ciphertext), decipher.final()]).toString('utf8');
  } catch (_) {
    return null;
  }
}

function publicAccount(row) {
  if (!row) return null;
  return {
    id: row.id,
    username: row.username,
    email: row.email,
    emailVerified: Boolean(row.email_verified_at),
    status: row.status,
    totpEnabled: Boolean(row.totp_enabled_at && row.totp_secret_enc),
    emailVerifiedAt: row.email_verified_at || null,
    totpEnabledAt: row.totp_enabled_at || null,
    avatarVersion: Number(row.avatar_version || 0),
    hasAvatar:
      row.has_avatar !== undefined
        ? Boolean(Number(row.has_avatar))
        : Number(row.avatar_version || 0) > 0,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function audit(db, { accountId = null, event, ip = null, userAgent = null, detail = null }) {
  try {
    const safeDetail = detail == null ? null : JSON.stringify(detail).slice(0, 2000);
    db.prepare(
      'INSERT INTO audit_log (account_id, event, ip, user_agent, detail, created_at) VALUES (?, ?, ?, ?, ?, ?)',
    ).run(
      accountId,
      String(event || 'unknown'),
      ip,
      userAgent ? String(userAgent).slice(0, 256) : null,
      safeDetail,
      Date.now(),
    );
  } catch (e) {
    console.error('[account] 审计写入失败:', e.message);
  }
}

module.exports = {
  normalizeEmail,
  normalizeUsername,
  isStrongPassword,
  hashPassword,
  verifyPassword,
  burnPasswordCheck,
  randomToken,
  sha256Hex,
  hashToken,
  constantTimeEqual,
  parseCookies,
  isSecureRequest,
  setSessionCookie,
  clearSessionCookie,
  getSessionToken,
  isSameOrigin,
  clientIp,
  normalizeAlias,
  normalizeAddressCode,
  isValidNonce,
  encryptTotpSecret,
  decryptTotpSecret,
  encryptArchivePayload,
  decryptArchivePayload,
  publicAccount,
  audit,
};
