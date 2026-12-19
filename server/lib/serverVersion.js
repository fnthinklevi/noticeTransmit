/* @fnthink-file
 * @file        server/lib/serverVersion.js
 * @fileVersion 3
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-06
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

/**
 * 服务端版本自检（T-SV）：把「这台机器上跑的是不是某个版本的 server/」变成一个读数。
 *
 * 判据只有一份：仓库里 `server/server-manifest.json`（由 `npm run server:manifest` 生成，
 * 名单住 `server/tools/server_file_set.json`）。本模块不维护第二份文件清单 —— 那正是
 * 本仓反复在治的「两份真值，第一次改动只落到一边」。
 *
 * 结论三档，互不冒充：
 *   - `match`   ：清单里每一个文件的 sha256 都与本机一致 ⇒ 这就是 `version` 那一版；
 *   - `drift`   ：至少一个文件不符（改过、漏传、或仍是上一批）⇒ 只说「不是那一版」，并点名；
 *   - `unknown` ：清单缺失/读不懂（例如只上传了 server/ 而清单没跟着走）⇒ 不做任何版本断言。
 *
 * ⚠ 只报，不拦：`/health` 是整台风服务的心跳，版本不符不该让更新通道跟着 5xx
 *   （与契约缺失那条降级口径同一个理由，见 lib/routes/version.js 的注释）。
 * ⚠ 哈希在进程内缓存 60s：部署换文件必须重启进程，但热修脚本可能不重启 ——
 *   一分钟的滞后比「永远报启动那一刻的旧结论」诚实。
 */

'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

/// server/ 的根（本文件在 lib/ 下）。
const SERVER_ROOT = path.resolve(__dirname, '..');
const MANIFEST_FILE = path.join(SERVER_ROOT, 'server-manifest.json');
const CACHE_TTL_MS = 60 * 1000;

let cache = null;
let cacheAt = 0;

/// 哈希按**行尾归一化后**的内容算：CRLF 先折成 LF。
/// 理由：同一份代码在 Windows 工作区（autocrlf=true）与 CI（LF）上会得到两个摘要，
/// 而那是"签出配置"的差异、不是"版本"的差异 —— 拿它当 drift 报，第一条就会被人关掉。
function sha256File(abs) {
  const hash = crypto.createHash('sha256');
  hash.update(fs.readFileSync(abs, 'utf8').replace(/\r\n/g, '\n'), 'utf8');
  return hash.digest('hex');
}

function readManifest() {
  try {
    const parsed = JSON.parse(fs.readFileSync(MANIFEST_FILE, 'utf8'));
    if (
      !parsed ||
      typeof parsed !== 'object' ||
      !parsed.files ||
      typeof parsed.files !== 'object'
    ) {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

function compute() {
  const manifest = readManifest();
  if (!manifest) {
    return {
      version: null,
      commit: null,
      status: 'unknown',
      total: 0,
      matched: 0,
      drifted: [],
      generatedAt: null,
    };
  }
  const entries = Object.entries(manifest.files);
  const drifted = [];
  let matched = 0;
  for (const [rel, expected] of entries) {
    let actual = null;
    try {
      actual = sha256File(path.resolve(SERVER_ROOT, rel));
    } catch {
      actual = null; // 缺失也算不符：漏传一个文件正是要抓的那一格
    }
    if (actual && typeof expected === 'string' && actual === expected) matched += 1;
    else drifted.push(rel);
  }
  return {
    version: typeof manifest.version === 'string' ? manifest.version : null,
    commit: typeof manifest.commit === 'string' ? manifest.commit : null,
    status: drifted.length === 0 ? 'match' : 'drift',
    total: entries.length,
    matched,
    drifted,
    generatedAt: typeof manifest.generatedAt === 'string' ? manifest.generatedAt : null,
  };
}

/// 当前读数（带 60s 缓存）。
function snapshot() {
  const now = Date.now();
  if (cache && now - cacheAt < CACHE_TTL_MS) return cache;
  cache = compute();
  cacheAt = now;
  return cache;
}

/// 丢掉缓存，下一次 snapshot() 重新算（测试与部署后自检用）。
function refresh() {
  cache = null;
  cacheAt = 0;
  return snapshot();
}

module.exports = { snapshot, refresh, MANIFEST_FILE, SERVER_ROOT };
