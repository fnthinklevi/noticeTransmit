/* @fnthink-file
 * @file        server/lib/account/config.js
 * @fileVersion 6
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

// 账号体系（第一期）运行配置。
//
// 两站（.com / .top）各自部署一套服务端，数据库、.env、会话密钥完全独立：
// 这里只读本机环境变量，不写死任何域名、邮箱服务商或验证码站点。所有读取都发生在
// 请求时（不是模块加载时），这样测试可以逐条切换配置，也避免启动时缓存了旧的 .env。

const path = require('path');

const SESSION_TTL_MS = 7 * 24 * 60 * 60 * 1000;
const EMAIL_TOKEN_TTL_MS = 30 * 60 * 1000;
const EMAIL_RESEND_COOLDOWN_MS = 60 * 1000;
const LOGIN_CHALLENGE_TTL_MS = 5 * 60 * 1000;
const LOGIN_CHALLENGE_MAX_ATTEMPTS = 5;
const LOGIN_WINDOW_MS = 10 * 60 * 1000;
const LOGIN_LOCK_MS = 15 * 60 * 1000;
const LOGIN_ID_MAX_FAILURES = 5;
const LOGIN_IP_MAX_FAILURES = 30;
const CAPTCHA_TOKEN_TTL_MS = 10 * 60 * 1000;
const ARCHIVE_CODE_TTL_MS = 10 * 60 * 1000;
const ARCHIVE_CODE_COOLDOWN_MS = 60 * 1000;
const ARCHIVE_CODE_MAX_FAILURES = 5;
const ARCHIVE_CODE_LOCK_MS = 15 * 60 * 1000;
const ARCHIVE_ACCESS_TTL_MS = 15 * 60 * 1000;
// 网页归档解锁有效期允许按次调整的范围（最短 5 分钟、最长 24 小时），缺省仍为上面的 15 分钟。
const ARCHIVE_ACCESS_TTL_MIN_MS = 5 * 60 * 1000;
const ARCHIVE_ACCESS_TTL_MAX_MS = 24 * 60 * 60 * 1000;
const SAME_ACCOUNT_REQUEST_TTL_MS = 10 * 60 * 1000;
const TRUSTED_CONFIRMATION_TTL_MS = 5 * 60 * 1000;
const SESSION_COOKIE = 'fn_account_sid';

function envTrim(name) {
  return String(process.env[name] || '').trim();
}

function dataDir() {
  return process.env.DATA_DIR
    ? path.resolve(process.env.DATA_DIR)
    : path.join(__dirname, '..', '..', 'data');
}

function accountDbPath() {
  if (envTrim('ACCOUNT_DB_FILE')) return path.resolve(envTrim('ACCOUNT_DB_FILE'));
  const dir = envTrim('ACCOUNT_DATA_DIR')
    ? path.resolve(envTrim('ACCOUNT_DATA_DIR'))
    : path.join(dataDir(), 'account');
  return path.join(dir, 'account.sqlite');
}

function accountDataDir() {
  return path.dirname(accountDbPath());
}

/// 账号事务邮件语言：ACCOUNT_MAIL_LOCALE=zh|en（也接受 zh-CN / en-US 等带地区后缀写法）。
/// 缺省或非法值按 zh，保持既有中文邮件行为，避免部署漏配时语言突变。
function normalizeMailLocale(value) {
  const raw = String(value == null ? '' : value)
    .trim()
    .toLowerCase();
  if (raw === 'en' || raw.startsWith('en-') || raw.startsWith('en_')) return 'en';
  if (raw === 'zh' || raw.startsWith('zh-') || raw.startsWith('zh_')) return 'zh';
  return null;
}

function mailLocale(value) {
  if (value !== undefined) return normalizeMailLocale(value) || 'zh';
  return normalizeMailLocale(envTrim('ACCOUNT_MAIL_LOCALE')) || 'zh';
}

/// 通用 SMTP 七变量（不绑定任何邮箱服务商）：
/// SMTP_HOST / SMTP_PORT / SMTP_SECURE / SMTP_USER / SMTP_PASSWORD / SMTP_FROM / SMTP_FROM_NAME。
/// host、port、user、password、from 缺一即 mailConfigured=false（fail closed）。
function smtpConfig(locale) {
  const host = envTrim('SMTP_HOST');
  const portRaw = envTrim('SMTP_PORT') || '465';
  const port = Number(portRaw);
  const portOk = Number.isInteger(port) && port >= 1 && port <= 65535;
  const secureRaw = envTrim('SMTP_SECURE').toLowerCase();
  const secure = !['0', 'false', 'no', 'off'].includes(secureRaw);
  const user = envTrim('SMTP_USER');
  const pass = process.env.SMTP_PASSWORD || '';
  const from = envTrim('SMTP_FROM');
  const fromName =
    envTrim('SMTP_FROM_NAME') || (mailLocale(locale) === 'en' ? 'NoticeTransmit' : '通知推送助手');
  const configured = Boolean(host && portOk && user && pass && from);
  return { host, port: portOk ? port : null, secure, user, pass, from, fromName, configured };
}

/// 注册模式：open / invite / closed。缺省按 invite（fail closed 方向），非法值按 closed。
function registrationMode() {
  const raw = envTrim('ACCOUNT_REGISTRATION_MODE').toLowerCase();
  if (!raw) return 'invite';
  if (raw === 'open' || raw === 'invite' || raw === 'closed') return raw;
  return 'closed';
}

function inviteCode() {
  return envTrim('ACCOUNT_INVITE_CODE');
}

/// 人机验证：off / cap / turnstile / hcaptcha。
/// 未配置或配置不合格一律由 captcha 模块 fail closed；这里只汇总环境值。
/// 生产环境（NODE_ENV=production）显式 off 或缺省视为「未正确配置」，不允许静默关闭验证码；
/// off 仅在本地开发/测试环境可用。
function captchaConfig() {
  const rawProvider = envTrim('CAPTCHA_PROVIDER').toLowerCase();
  const isProduction = envTrim('NODE_ENV').toLowerCase() === 'production';
  const provider = rawProvider || 'off';
  const secret = process.env.CAPTCHA_SECRET || '';
  const siteKey = envTrim('CAPTCHA_SITE_KEY');
  const verifyUrl = envTrim('CAPTCHA_VERIFY_URL');
  let configured = false;
  let reason = null;
  if (provider === 'off') {
    if (isProduction) {
      reason = 'captcha_disabled_in_production';
    } else {
      configured = true;
    }
  } else if (provider === 'cap') {
    // 设计口径：Cap secret 至少 32 字节，过短按未配置处理。
    configured = Buffer.byteLength(secret, 'utf8') >= 32;
    if (!configured) reason = 'cap_secret_too_short';
  } else if (provider === 'turnstile' || provider === 'hcaptcha') {
    configured = Boolean(siteKey && secret);
    if (!configured) reason = 'site_key_or_secret_missing';
  } else {
    reason = 'unknown_provider';
  }
  return { provider, secret, siteKey, verifyUrl, configured, reason };
}

/// TOTP 密钥加密主密钥：沿用服务端 ENCRYPTION_KEY（64 位十六进制），两站各自独立配置。
function encryptionKey() {
  const raw = envTrim('ENCRYPTION_KEY');
  if (!/^[0-9a-fA-F]{64}$/.test(raw)) return null;
  return Buffer.from(raw, 'hex');
}

/// 网页只读收信归档：保留天数（1–90，默认 7）与每账号最大条数（1–1000，默认 200）。
/// 非法值回落默认，不因为部署漏配把归档留成永久或把上限变成 0（0 会让每次上传立刻删光）。
function archiveRetentionDays() {
  const raw = Number(envTrim('ACCOUNT_ARCHIVE_RETENTION_DAYS'));
  if (!Number.isFinite(raw) || raw < 1 || raw > 90) return 7;
  return Math.floor(raw);
}

function archiveMaxRecords() {
  const raw = Number(envTrim('ACCOUNT_ARCHIVE_MAX_RECORDS'));
  if (!Number.isFinite(raw) || raw < 1 || raw > 1000) return 200;
  return Math.floor(raw);
}

/// 站点外部地址：优先 ACCOUNT_SITE_URL（用于邮件里的链接），未配置时退回当前请求来源。
function siteUrl(req) {
  const env = envTrim('ACCOUNT_SITE_URL').replace(/\/+$/, '');
  if (env) return env;
  if (!req) return '';
  const proto = String((req.headers && req.headers['x-forwarded-proto']) || req.protocol || 'http')
    .split(',')[0]
    .trim()
    .toLowerCase();
  const host = String((req.headers && req.headers.host) || '').trim();
  if (!host) return '';
  return `${proto === 'https' ? 'https' : 'http'}://${host}`;
}

module.exports = {
  SESSION_TTL_MS,
  EMAIL_TOKEN_TTL_MS,
  EMAIL_RESEND_COOLDOWN_MS,
  LOGIN_CHALLENGE_TTL_MS,
  LOGIN_CHALLENGE_MAX_ATTEMPTS,
  LOGIN_WINDOW_MS,
  LOGIN_LOCK_MS,
  LOGIN_ID_MAX_FAILURES,
  LOGIN_IP_MAX_FAILURES,
  CAPTCHA_TOKEN_TTL_MS,
  ARCHIVE_CODE_TTL_MS,
  ARCHIVE_CODE_COOLDOWN_MS,
  ARCHIVE_CODE_MAX_FAILURES,
  ARCHIVE_CODE_LOCK_MS,
  ARCHIVE_ACCESS_TTL_MS,
  ARCHIVE_ACCESS_TTL_MIN_MS,
  ARCHIVE_ACCESS_TTL_MAX_MS,
  SAME_ACCOUNT_REQUEST_TTL_MS,
  TRUSTED_CONFIRMATION_TTL_MS,
  SESSION_COOKIE,
  dataDir,
  accountDataDir,
  accountDbPath,
  archiveRetentionDays,
  archiveMaxRecords,
  smtpConfig,
  normalizeMailLocale,
  mailLocale,
  registrationMode,
  inviteCode,
  captchaConfig,
  encryptionKey,
  siteUrl,
};
