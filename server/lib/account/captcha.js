/* @fnthink-file
 * @file        server/lib/account/captcha.js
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

// 人机验证适配层：off / cap / turnstile / hcaptcha。
//
// 两站分工：
//  - .com（成都）用 Cap 内嵌：capjs-core 在服务端生成/校验 challenge，前端用同源的
//    /cap-widget.js 完成计算；兑换出的 token 在本地 SQLite 里一次性消费，防重放。
//  - .top（洛杉矶）用 Cloudflare Turnstile Free：前端 explicit render，服务端调
//    siteverify 校验。Token 由 Cloudflare 保证一次性。
// 任何未配置 / 非法配置 / 校验不通过都 fail closed，不存在“验证码挂了就放行”。

const config = require('./config');
const { getDb, pruneExpired } = require('./db');
const { hashToken, sha256Hex } = require('./security');

const DEFAULT_VERIFY_URLS = {
  turnstile: 'https://challenges.cloudflare.com/turnstile/v0/siteverify',
  hcaptcha: 'https://hcaptcha.com/siteverify',
};

function publicConfig() {
  const c = config.captchaConfig();
  if (c.provider === 'cap') {
    return {
      provider: 'cap',
      configured: c.configured,
      siteKey: null,
      widgetUrl: '/cap-widget.js',
      apiEndpoint: '/api/account/captcha/',
      scriptUrl: null,
    };
  }
  if (c.provider === 'turnstile') {
    return {
      provider: 'turnstile',
      configured: c.configured,
      siteKey: c.siteKey || null,
      widgetUrl: null,
      apiEndpoint: null,
      scriptUrl: 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit',
    };
  }
  if (c.provider === 'hcaptcha') {
    return {
      provider: 'hcaptcha',
      configured: c.configured,
      siteKey: c.siteKey || null,
      widgetUrl: null,
      apiEndpoint: null,
      scriptUrl: 'https://js.hcaptcha.com/1/api.js?render=explicit',
    };
  }
  if (c.provider === 'off') {
    return {
      provider: 'off',
      configured: c.configured,
      siteKey: null,
      widgetUrl: null,
      apiEndpoint: null,
      scriptUrl: null,
    };
  }
  return {
    provider: c.provider,
    configured: false,
    siteKey: null,
    widgetUrl: null,
    apiEndpoint: null,
    scriptUrl: null,
  };
}

function loadCapCore() {
  // capjs-core 是 ESM；Node 22.12+ / 24 的 CommonJS 可以直接 require(esm)。
  return require('capjs-core');
}

function capSecretOrNull() {
  const c = config.captchaConfig();
  if (c.provider !== 'cap' || !c.configured) return null;
  return c.secret;
}

async function generateCapChallenge() {
  const secret = capSecretOrNull();
  if (!secret) throw new Error('CAPTCHA_MISCONFIGURED');
  const cap = loadCapCore();
  return cap.generateChallenge(secret, {
    scope: 'account',
    expiresMs: config.CAPTCHA_TOKEN_TTL_MS,
    tokenTtlMs: config.CAPTCHA_TOKEN_TTL_MS,
  });
}

function claimCapNonce(sig, ttlMs) {
  const db = getDb();
  const now = Date.now();
  const expiresAt = now + Math.max(1000, Number(ttlMs) || 60000);
  const result = db
    .prepare(
      "INSERT OR IGNORE INTO captcha_tokens (token_hash, kind, expires_at, created_at) VALUES (?, 'cap_nonce', ?, ?)",
    )
    .run(hashToken(sig), expiresAt, now);
  return result.changes === 1;
}

function saveCapRedeemToken(token, expiresAt) {
  const db = getDb();
  const now = Date.now();
  const expires = Number(expiresAt) > now ? Number(expiresAt) : now + config.CAPTCHA_TOKEN_TTL_MS;
  const result = db
    .prepare(
      "INSERT OR IGNORE INTO captcha_tokens (token_hash, kind, expires_at, created_at) VALUES (?, 'cap_redeem', ?, ?)",
    )
    .run(hashToken(token), expires, now);
  return result.changes === 1;
}

/// 校验并兑换 Cap challenge。返回方与 capjs-core 一致（success / token / expires / reason）。
async function redeemCapChallenge(body) {
  const secret = capSecretOrNull();
  if (!secret) throw new Error('CAPTCHA_MISCONFIGURED');
  const cap = loadCapCore();
  const input = body && typeof body === 'object' ? body : {};
  const result = await cap.validateChallenge(
    secret,
    {
      token: input.token,
      solutions: input.solutions,
      ...(input.instr ? { instr: input.instr } : {}),
      ...(input.instr_error ? { instr_error: input.instr_error } : {}),
      ...(input.instr_blocked ? { instr_blocked: input.instr_blocked } : {}),
      ...(input.instr_timeout ? { instr_timeout: input.instr_timeout } : {}),
    },
    {
      scope: 'account',
      tokenTtlMs: config.CAPTCHA_TOKEN_TTL_MS,
      consumeNonce: claimCapNonce,
    },
  );
  if (!result || !result.success) {
    return {
      success: false,
      reason: (result && result.reason) || 'invalid_solution',
    };
  }
  if (!saveCapRedeemToken(result.token, result.expires)) {
    return { success: false, reason: 'redeem_store_failed' };
  }
  return { success: true, token: result.token, expires: result.expires };
}

function consumeCapRedeemToken(token) {
  if (typeof token !== 'string' || !token.trim()) return false;
  const db = getDb();
  const now = Date.now();
  pruneExpired(now);
  const tokenHash = hashToken(token.trim());
  const row = db
    .prepare(
      "SELECT token_hash, expires_at, consumed_at FROM captcha_tokens WHERE token_hash = ? AND kind = 'cap_redeem'",
    )
    .get(tokenHash);
  if (!row || row.consumed_at || row.expires_at <= now) return false;
  const result = db
    .prepare(
      "UPDATE captcha_tokens SET consumed_at = ? WHERE token_hash = ? AND kind = 'cap_redeem' AND consumed_at IS NULL",
    )
    .run(now, tokenHash);
  return result.changes === 1;
}

async function verifySiteToken(provider, token, ip) {
  const c = config.captchaConfig();
  if (!c.configured) return false;
  const endpoint = c.verifyUrl || DEFAULT_VERIFY_URLS[provider];
  const body = new URLSearchParams();
  body.set('secret', c.secret);
  body.set('response', token);
  if (ip && ip !== 'unknown') body.set('remoteip', ip);
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 8000);
  try {
    const res = await fetch(endpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: body.toString(),
      signal: controller.signal,
    });
    if (!res.ok) return false;
    const data = await res.json();
    return Boolean(data && data.success === true);
  } catch (e) {
    console.error(`[account] ${provider} 校验请求失败:`, e.message);
    return false;
  } finally {
    clearTimeout(timer);
  }
}

/// 统一校验入口：路由拿到结果后只按 error 映射中文文案与 HTTP 状态码。
async function verifyCaptcha(req, token) {
  const c = config.captchaConfig();
  if (c.provider === 'off' && c.configured) return { ok: true };
  if (!c.configured) {
    return { ok: false, status: 503, error: 'captcha_misconfigured' };
  }
  if (typeof token !== 'string' || !token.trim()) {
    return { ok: false, status: 400, error: 'captcha_required', resetCaptcha: false };
  }
  if (c.provider === 'cap') {
    const ok = consumeCapRedeemToken(token);
    return ok
      ? { ok: true }
      : { ok: false, status: 400, error: 'captcha_invalid', resetCaptcha: true };
  }
  if (c.provider === 'turnstile' || c.provider === 'hcaptcha') {
    const ok = await verifySiteToken(c.provider, token.trim(), tokenIp(req));
    return ok
      ? { ok: true }
      : { ok: false, status: 400, error: 'captcha_invalid', resetCaptcha: true };
  }
  return { ok: false, status: 503, error: 'captcha_misconfigured' };
}

function tokenIp(req) {
  return req && req.ip ? req.ip : 'unknown';
}

module.exports = {
  publicConfig,
  generateCapChallenge,
  redeemCapChallenge,
  verifyCaptcha,
  _internal: { sha256Hex },
};
