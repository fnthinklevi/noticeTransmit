/* @fnthink-file
 * @file        server/lib/store.js
 * @fileVersion 5
 * @version     v1.6.10
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

/**
 * 存储层：文件路径、持久化 JSON 读写、运行时状态（限流/会话/IP 封锁/失败次数/TOTP 配置）
 *
 * 从 server.js 拆分而来，保持原有行为不变：
 * - 数据目录可用 DATA_DIR 环境变量覆盖（默认 <server>/data），便于测试隔离
 * - 限流阈值可用 RATE_LIMIT_GENERAL_MAX / RATE_LIMIT_AUTH_MAX 覆盖（默认 60 / 5）
 */

const path = require('path');
const fs = require('fs');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

const DATA_DIR = process.env.DATA_DIR || path.join(__dirname, '..', 'data');

// T170：两站共用一份 version.json 时，.com 站会把用户送去 .top 的 CDN。
// 裁决＝**按站点分文件**：部署方用 UPDATE_REGION=cn|global 指明这一台是谁，
// 各站只读自己那份。默认 global（今天唯一在跑的那台，行为不变）。
const UPDATE_REGION = (process.env.UPDATE_REGION || 'global').trim().toLowerCase();
if (UPDATE_REGION !== 'cn' && UPDATE_REGION !== 'global') {
  throw new Error(
    'UPDATE_REGION 只能是 cn 或 global（不猜：写错站点会让下载链接指向另一站的 CDN）',
  );
}
const VERSION_FILE = path.join(
  DATA_DIR,
  UPDATE_REGION === 'cn' ? 'version.cn.json' : 'version.global.json',
);
// 升级前的旧文件：没来得及按站拆分时仍读它（只读；下一次保存会写到按站文件）。
const LEGACY_VERSION_FILE = path.join(DATA_DIR, 'version.json');

/// 读哪一份：按站文件存在就用它；否则退回旧文件；都没有则回按站路径（写入会建它）。
function versionFile() {
  if (fs.existsSync(VERSION_FILE)) return VERSION_FILE;
  if (fs.existsSync(LEGACY_VERSION_FILE)) return LEGACY_VERSION_FILE;
  return VERSION_FILE;
}
const TOTP_FILE = path.join(DATA_DIR, 'totp.json');
const BLOCK_FILE = path.join(DATA_DIR, 'blocked_ips.json');
const FAILED_ATTEMPTS_FILE = path.join(DATA_DIR, 'failed_attempts.json');
const SESSIONS_FILE = path.join(DATA_DIR, 'sessions.json');
const RATE_LIMIT_FILE = path.join(DATA_DIR, 'rate_limit.json');

const RATE_LIMIT_WINDOW_MS = 60 * 1000;
const RATE_LIMIT_GENERAL_MAX = Number(process.env.RATE_LIMIT_GENERAL_MAX || 60);
const RATE_LIMIT_AUTH_MAX = Number(process.env.RATE_LIMIT_AUTH_MAX || 5);
// fnthink 面单独一份额度（默认 300/分钟/每 IP）。为什么不复用 GENERAL 那 60：
// 一台设备上"pending 提频 poll"就要 12 次/分钟，家里四五台设备共用一个出口 IP 时
// 60 会天天撞线；而 429 在协议面上是可自愈的（设备按 Retry-After 退避），撞了也不丢消息。
// 真正的按端点/按发送方配额要等 T39/T40 的端点主体存在，那是另一层（见 roadmap #130）。
const RATE_LIMIT_FNTHINK_MAX = Number(process.env.RATE_LIMIT_FNTHINK_MAX || 300);

const SESSION_TTL_MS = 24 * 60 * 60 * 1000;

// 封锁策略：5 次失败触发，封锁 1 小时（原为 3 次/240 小时，罚不当罪；
// NAT 共享出口或运维误操作下 3 次即被长封 10 天，严重影响可用性）
const MAX_FAILED_ATTEMPTS = 5;
const FAILURE_WINDOW_MINUTES = 10;
const BLOCK_DURATION_HOURS = 1;

// IP 封锁开关：设置 DISABLE_IP_BLOCKING=1 可临时关闭 IP 封锁（仍记录失败次数，但不执行封锁/拦截）
const DISABLE_IP_BLOCKING = ['1', 'true', 'yes'].includes(
  (process.env.DISABLE_IP_BLOCKING || '').toLowerCase(),
);

const ADMIN_TOKEN_HASH = process.env.ADMIN_TOKEN_HASH;

// ENCRYPTION_KEY 必须为 64 位十六进制（AES-256-GCM 需要 32 字节）。格式不合法则视为未配置，
// 避免 Buffer.from(...,'hex') 产生错误长度密钥导致加解密崩溃。
let ENCRYPTION_KEY = process.env.ENCRYPTION_KEY;
if (ENCRYPTION_KEY && !/^[0-9a-fA-F]{64}$/.test(ENCRYPTION_KEY)) {
  console.warn(
    'ENCRYPTION_KEY 格式不合法（应为 64 位十六进制字符），已忽略，TOTP secret 将以明文存储',
  );
  ENCRYPTION_KEY = undefined;
}

if (!ADMIN_TOKEN_HASH) {
  console.error('错误：未配置 ADMIN_TOKEN_HASH 环境变量，服务无法启动');
  console.error(
    "请运行: ADMIN_TOKEN_HASH=$(node -e \"const bcrypt=require('bcryptjs');bcrypt.hash('your-token',10).then(h=>console.log(h))\")",
  );
  process.exit(1);
}

/// 文件存在但解析不了 ≠ 文件不存在。前者若回默认值，调用方下一次保存就会把
/// "损坏"确认成"清空"（B59 实测：messages.json 截半 ⇒ 空表 ⇒ 两行永久丢失）。
/// 所以默认 **fail-closed**：抛带 code 的错误，坏文件原样留在盘上等人处理。
/// 只有可重建的状态（会话 / 限流窗口）才显式传 `{ onCorrupt: 'default' }` ——
/// 丢它们的代价只是重新登录 / 计数清零，而丢消息表、TOTP、封锁表不是。
const STORE_CORRUPT_CODE = 'FNTHINK_STORE_CORRUPT';

/// B62：这些文件里装的是会话 id、TOTP secret（没配 `ENCRYPTION_KEY` 时是明文）、
/// 客户端 IP、失败计数 —— 与幻念五张表同档，落盘一律 0600。不传 `mode` 时
/// `writeJsonFile` 走 `0o666 & ~umask`（通常 0644），同机其他用户可直接读走。
const SENSITIVE_FILE_MODE = 0o600;

/// B62 回执③：敏感文件**只有这一份清单**。落盘处逐个传 `mode` 仍是对的（写的时候才
/// 知道要收紧），但"哪些文件算敏感"必须集中在这里 —— 否则守卫只能认死常量名，将来
/// 新增一张敏感表用新常量名落盘、漏传 mode，测试抓不到。新增敏感文件：加进这里，
/// 落盘处传 `{ mode: SENSITIVE_FILE_MODE }` 即可（守卫按清单 + "默认必须带"双向夹）。
/// ⚠ 版本文件不在清单里：它是入库的公开内容（见 `routes/version.js` 落盘处的说明）。
const SENSITIVE_FILES = [
  RATE_LIMIT_FILE,
  SESSIONS_FILE,
  BLOCK_FILE,
  FAILED_ATTEMPTS_FILE,
  TOTP_FILE,
];

function corruptStoreError(filePath, cause) {
  const err = new Error(`读取失败（文件存在但不可解析）: ${filePath}: ${cause.message}`);
  err.code = STORE_CORRUPT_CODE;
  err.path = filePath;
  err.cause = cause;
  return err;
}

function readJsonFile(filePath, defaultValue, options) {
  const onCorrupt = options && options.onCorrupt === 'default' ? 'default' : 'throw';
  let content;
  try {
    content = fs.readFileSync(filePath, 'utf8');
  } catch (e) {
    // 只有「文件不存在」算首次启动；权限 / 目录 / IO 错误都是读不到，按损坏处理。
    if (e && e.code === 'ENOENT') return defaultValue;
    if (onCorrupt === 'default') {
      console.error('读取文件失败:', filePath, e.message);
      return defaultValue;
    }
    throw corruptStoreError(filePath, e);
  }
  try {
    return JSON.parse(content);
  } catch (e) {
    if (onCorrupt === 'default') {
      console.error('读取文件失败:', filePath, e.message);
      return defaultValue;
    }
    throw corruptStoreError(filePath, e);
  }
}

/// Windows 上 rename 覆盖"刚被读过 / 被杀软占用"的文件会偶发 EPERM：
/// 实测原行为（不带任何 mode/chmod）600 次写入失败 3 次，且**立刻重试就能成** ——
/// 是瞬时占用，不是权限配错（Linux 部署机上走不到这条）。
/// 只认这一类错误码、次数有上限：真写不进去仍然要抛给调用方，
/// 不许把"没落盘"咽成"写好了" —— 那正是本仓库反复拦的那类假成功。
const TRANSIENT_RENAME_CODES = new Set(['EPERM', 'EBUSY']);
const RENAME_ATTEMPTS = 5;

function sleepMs(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function renameIntoPlace(tmp, filePath) {
  for (let attempt = 1; ; attempt += 1) {
    try {
      fs.renameSync(tmp, filePath);
      return;
    } catch (e) {
      if (!TRANSIENT_RENAME_CODES.has(e && e.code) || attempt >= RENAME_ATTEMPTS) throw e;
      sleepMs(20 * attempt);
    }
  }
}

/// rename 只保证"旧文件 / 新文件"二选一，不保证新文件的**内容**已经落盘：
/// 掉电后 rename 可能已生效而数据块仍是空的 / 截半的 —— 这正是 B59 里
/// "损坏被当成清空"的上游。所以顺序必须是 write → fsync(数据) → rename；
/// rename 之后再 fsync 目录，保证目录项本身也持久化。
function fsyncDirectory(dir) {
  // Windows 不能以只读方式打开目录，目录项由 NTFS 日志保证；跳过即可。
  if (process.platform === 'win32') return;
  let fd;
  try {
    fd = fs.openSync(dir, 'r');
    fs.fsyncSync(fd);
  } catch (e) {
    // 网络盘 / 部分容器文件系统不支持目录 fsync；rename 已完成，不能倒回"写失败"。
  } finally {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch (closeErr) {
        // 关闭失败不影响已经落盘的数据。
      }
    }
  }
}

function writeJsonFile(filePath, data, options) {
  const mode = options && options.mode;
  const tmp = filePath + '.tmp';
  let fd;
  try {
    const dir = path.dirname(filePath);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    // 原子写入：先写 .tmp → fsync → rename，防止崩溃/掉电产生截断文件。
    const json = JSON.stringify(data, null, 2);
    fd = fs.openSync(tmp, 'w', mode === undefined ? 0o666 : mode);
    fs.writeFileSync(fd, json, 'utf8');
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = undefined;
    // mode 只在**创建**时生效且会被 umask 削掉几位，所以显式 chmod；
    // rename 保留 tmp 的权限，落盘文件因此与 tmp 一致（含"文件已存在被替换"的情况）。
    if (mode !== undefined) fs.chmodSync(tmp, mode);
    renameIntoPlace(tmp, filePath);
    fsyncDirectory(dir);
    return true;
  } catch (e) {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch (closeErr) {
        // fd 已不可用，继续清理 tmp。
      }
    }
    try {
      fs.unlinkSync(tmp);
    } catch (unlinkErr) {
      // tmp 可能根本没创建，或本身是个目录（audit-regression 的故障注入）；忽略。
    }
    console.error('写入文件失败:', filePath, e.message);
    return false;
  }
}

if (!fs.existsSync(DATA_DIR)) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
}

/// B62 回执①：**存量文件不自愈** —— 上面那几处落盘只在"真的发生写入"时才 chmod，
/// 而 `totp.json` / `blocked_ips.json` / `failed_attempts.json` 只在事件发生时写，
/// 升级后可能长期停在 0644（其中 `totp.json` 在没配 `ENCRYPTION_KEY` 时是明文 secret
/// + 恢复码哈希，是全仓最该收紧的一张）。启动时扫一次：一个进程一次 chmod，
/// 权限已对就不碰盘；任何失败只 warn，绝不阻断启动。
/// Windows 的 `stat.mode` 恒 666、chmod 是 no-op，跳过（没有可收紧的语义）。
function tightenSensitiveFiles() {
  if (process.platform === 'win32') return;
  for (const filePath of SENSITIVE_FILES) {
    try {
      const st = fs.statSync(filePath);
      if ((st.mode & 0o777) === SENSITIVE_FILE_MODE) continue;
      fs.chmodSync(filePath, SENSITIVE_FILE_MODE);
    } catch (e) {
      // 还没写过这张表 ⇒ 下一次落盘自带 0600，不算问题。
      if (e && e.code === 'ENOENT') continue;
      console.warn('收紧文件权限失败:', filePath, e.message);
    }
  }
}

tightenSensitiveFiles();

// ========== 限流（内存 + 定期持久化） ==========

// 必须用 null 原型：键是 `${ip}:${bucket}`，而 ip 在 TRUST_PROXY>0 时取自客户端可控的
// X-Forwarded-For。用 `{}` 时 `rateLimitStore['constructor']` 会沿原型链返回真值 ⇒
// "这个键已经建过"被误判，计数器永不新建，对那个主体的限流静默失效（与下面
// isValidSession 注释里那条同一族）。正常键里带冒号，不可能等于原型属性名，
// 但防卫不依赖"今天恰好安全"。
const rateLimitStore = Object.create(null);

function saveRateLimitStore() {
  // 仅保存当前窗口内的记录，减少文件体积
  const now = Date.now();
  const slim = {};
  for (const [key, entry] of Object.entries(rateLimitStore)) {
    if (now - entry.windowStart <= RATE_LIMIT_WINDOW_MS) {
      slim[key] = entry;
    }
  }
  if (Object.keys(slim).length > 0) {
    if (!writeJsonFile(RATE_LIMIT_FILE, slim, { mode: SENSITIVE_FILE_MODE })) {
      console.error('[persist] 限流表写入失败：重启后窗口计数清零，被限流的 IP 会立刻放行');
    }
  } else {
    // 全部过期就删文件
    try {
      if (fs.existsSync(RATE_LIMIT_FILE)) fs.unlinkSync(RATE_LIMIT_FILE);
    } catch (_) {}
  }
}

// 启动时加载上次持久化的限流记录
(function loadRateLimitStore() {
  // 限流窗口可重建：坏文件回空表不会丢不可恢复的数据（B59 的显式豁免）
  const saved = readJsonFile(RATE_LIMIT_FILE, {}, { onCorrupt: 'default' });
  const now = Date.now();
  for (const [key, entry] of Object.entries(saved)) {
    if (now - entry.windowStart <= RATE_LIMIT_WINDOW_MS) {
      rateLimitStore[key] = entry;
    }
  }
  if (Object.keys(rateLimitStore).length > 0) {
    console.log(`[persist] 恢复限流记录 ${Object.keys(rateLimitStore).length} 条`);
  }
})();

function cleanupRateLimitStore() {
  const now = Date.now();
  for (const [key, entry] of Object.entries(rateLimitStore)) {
    if (now - entry.windowStart > RATE_LIMIT_WINDOW_MS * 2) {
      delete rateLimitStore[key];
    }
  }
}

function getClientIp(req) {
  return req.ip || 'unknown';
}

/**
 * 限流键的路由桶：把请求者可控的任意路径收敛为固定少数几类，
 * 否则每个探测路径都会新建一条记录并整体落盘（内存/文件无上限增长）。
 */
// IP 封锁的豁免路径（**唯一一处**白名单，中间件只读这里 —— 两处各写一份的话，
// 早晚一边加了路由、另一边还在封它）。
//
// 三条豁免的理由各不相同：
//  · /health、/api/version：NAT 共享出口下一次误封会殃及所有设备的版本检查与更新，
//    而它们本身不携带任何凭证；
//  · /api/fnthink：凭证是 Ed25519 签名 + 5 分钟一次性配对口令 + nonce 去重，本来就不靠封 IP 保护；
//    反过来，一次误封会把**已经在跑的设备集群**整片挡在门外，而那看起来像"推送功能坏了"。
//    网关层的滥用控制留给按发送方/端点/IP 的四层限流（#130、T58）。
const IP_BLOCK_EXEMPT_PREFIXES = ['/health', '/api/version', '/api/fnthink'];

// 已经有**专职限流器**的路径前缀：全局那层必须跳过它们，否则同一个请求被两把闸门
// 各记一遍数，而其中较紧的那把（GENERAL 60）先响 —— 那正是"拆了桶却仍然整站 429"的形状。
// ⚠ /api/admin 故意不列在这里：它历史上就同时吃 GENERAL 与 AUTH 两道，
//   本任务不动它的既有行为（改了会顺手放宽管理面，那不是本片该做的事）。
const DEDICATED_RATE_LIMIT_PREFIXES = ['/api/fnthink'];

function dedicatedRateLimitCovers(path) {
  const p = String(path || '');
  return DEDICATED_RATE_LIMIT_PREFIXES.some((prefix) => p.startsWith(prefix));
}
function ipBlockExempt(path) {
  const p = String(path || '');
  // 必须是"整段相等"或"前缀 + /"：只写 startsWith(prefix) 的话，
  // /api/fnthinkx/… 这种**前缀相似**的路径也会被免掉封锁（豁免面悄悄变大，而且没人报错）。
  return IP_BLOCK_EXEMPT_PREFIXES.some(
    (prefix) => p === prefix || p.startsWith(prefix.endsWith('/') ? prefix : prefix + '/'),
  );
}
function rateLimitBucket(path) {
  const p = String(path || '');
  if (p.startsWith('/api/admin')) return 'api-admin';
  if (p.startsWith('/api/fnthink')) return 'api-fnthink';
  if (p.startsWith('/api/')) return 'api';
  return 'static';
}

// ========== 会话 ==========

// 必须用 null 原型：`{}` 会经原型链命中，`sessions['__proto__']` / `sessions['constructor']`
// 返回真值对象，使「请求头带的会话键恰为原型属性名」被误判为有效会话 → 无凭据通过认证。
const sessions = Object.create(null);

/**
 * 会话是否有效。三重判定：键为自有属性（排除原型链命中）+ 记录存在 + 确实已认证。
 * 攻击者可控的 x-session-id 只能走到这里，不再能借原型链绕过。
 */
function isValidSession(sessionId) {
  if (typeof sessionId !== 'string' || sessionId === '') return false;
  if (!Object.prototype.hasOwnProperty.call(sessions, sessionId)) return false;
  const s = sessions[sessionId];
  return !!s && s.authenticated === true;
}

/** 吊销全部会话（二步验证开关等凭据状态变更后必须重新登录） */
function revokeAllSessions(reason) {
  const ids = Object.keys(sessions);
  for (const id of ids) delete sessions[id];
  saveSessions();
  console.log(`[auth] 已吊销全部会话（${ids.length} 条）：${reason || '未说明'}`);
}

function saveSessions() {
  // 写盘失败必须在这里点明是哪张表：writeJsonFile 内部只打路径，而"会话没落盘"与
  // "封锁记录没落盘"的后果完全不同（前者=重启后要重新登录，后者=封过的 IP 解封）。
  // 同一个 return false 不该被三种调用方咽成同一种沉默。
  if (!writeJsonFile(SESSIONS_FILE, sessions, { mode: SENSITIVE_FILE_MODE })) {
    console.error('[persist] 会话表写入失败：重启后已登录的后台会话全部失效，需重新登录');
  }
}

// 启动时加载上次的会话
(function loadSessions() {
  // 会话可重建：坏文件最多让所有人重新登录，不会丢业务数据（B59 的显式豁免）
  const saved = readJsonFile(SESSIONS_FILE, {}, { onCorrupt: 'default' });
  const now = Date.now();
  for (const [id, session] of Object.entries(saved)) {
    if (now - session.createdAt <= SESSION_TTL_MS) {
      sessions[id] = session;
    }
  }
  if (Object.keys(sessions).length > 0) {
    console.log(`[persist] 恢复会话 ${Object.keys(sessions).length} 条`);
  }
})();

// 定期清理过期会话 + 持久化，避免内存无上限增长
function cleanupSessions() {
  const now = Date.now();
  for (const [id, session] of Object.entries(sessions)) {
    if (now - session.createdAt > SESSION_TTL_MS) {
      delete sessions[id];
    }
  }
  saveSessions();
}

function generateSessionId() {
  return crypto.randomUUID();
}

// ========== IP 封锁 ==========

// 内存为准 + 变更落盘。原实现每个非公开请求都 existsSync + readFileSync + JSON.parse
// 一个文件（`isIpBlocked` 在中间件里逐请求调用），同步 IO 压在事件循环上，负载下
// 等于自我 DoS。启动后首次访问读入，此后读写走内存。
let blockedIPsCache = null;

function getBlockedIPs() {
  if (blockedIPsCache === null) {
    const saved = readJsonFile(BLOCK_FILE, []);
    const now = Date.now();
    // 读入即剔除已过期封锁，行为与原来的惰性剔除一致但只做一次
    blockedIPsCache = Array.isArray(saved)
      ? saved.filter((item) => item && item.unblockTime > now)
      : [];
    if (Array.isArray(saved) && blockedIPsCache.length !== saved.length) {
      writeJsonFile(BLOCK_FILE, blockedIPsCache, { mode: SENSITIVE_FILE_MODE });
    }
  }
  return blockedIPsCache;
}

function saveBlockedIPs(ips) {
  blockedIPsCache = Array.isArray(ips) ? ips : [];
  if (!writeJsonFile(BLOCK_FILE, blockedIPsCache, { mode: SENSITIVE_FILE_MODE })) {
    // 这一条最安静也最危险：isIpBlocked 在读路径上就会调它（过期条目剔除），
    // 失败被咽掉意味着"这次该解封的没解封、该续期的没续期"，而日志里一个字都没有。
    console.error(
      '[persist] IP 封锁表写入失败：内存与磁盘已分叉，重启后封锁名单回退到上一次落盘的版本',
    );
  }
}

function isIpBlocked(ip) {
  if (DISABLE_IP_BLOCKING) return false;
  const blockedIPs = getBlockedIPs();
  const entry = blockedIPs.find((item) => item.ip === ip);
  if (!entry) return false;
  if (Date.now() > entry.unblockTime) {
    const filtered = blockedIPs.filter((item) => item.ip !== ip);
    saveBlockedIPs(filtered);
    return false;
  }
  return true;
}

function blockIp(ip) {
  const blockedIPs = getBlockedIPs();
  const existing = blockedIPs.find((item) => item.ip === ip);
  if (existing) {
    existing.unblockTime = Date.now() + BLOCK_DURATION_HOURS * 60 * 60 * 1000;
  } else {
    blockedIPs.push({
      ip,
      blockTime: Date.now(),
      unblockTime: Date.now() + BLOCK_DURATION_HOURS * 60 * 60 * 1000,
    });
  }
  saveBlockedIPs(blockedIPs);
  console.log(
    `IP ${ip} has been blocked for ${BLOCK_DURATION_HOURS} hours due to too many failed 2FA attempts`,
  );
}

// ========== 失败次数（2FA） ==========

let failedAttempts = loadFailedAttempts();

function loadFailedAttempts() {
  const data = readJsonFile(FAILED_ATTEMPTS_FILE, {});
  const cutoff = Date.now() - FAILURE_WINDOW_MINUTES * 60 * 1000;
  // null 原型：ip 在 TRUST_PROXY>0 时来自客户端可控的 X-Forwarded-For，
  // 普通对象上的 `failedAttempts['__proto__'].count++` 会写进 Object.prototype。
  const cleaned = Object.create(null);
  for (const [ip, record] of Object.entries(data)) {
    if (record.lastAttempt > cutoff) {
      cleaned[ip] = record;
    }
  }
  if (Object.keys(cleaned).length !== Object.keys(data).length) {
    saveFailedAttempts(cleaned);
  }
  return cleaned;
}

function saveFailedAttempts(data) {
  const cutoff = Date.now() - FAILURE_WINDOW_MINUTES * 60 * 1000;
  const cleaned = Object.create(null);
  for (const [ip, record] of Object.entries(data)) {
    if (record.lastAttempt > cutoff) {
      cleaned[ip] = record;
    }
  }
  if (!writeJsonFile(FAILED_ATTEMPTS_FILE, cleaned, { mode: SENSITIVE_FILE_MODE })) {
    // 丢的是"还差几次就封 IP"那张账：重启后攻击者白送一整轮尝试，而封锁策略
    // 全靠它计数。这类静默失败比会话丢失更接近安全事件，所以单独点出来。
    console.error('[persist] 2FA 失败计数写入失败：重启后失败次数清零，封锁策略从零开始计');
  }
}

function recordFailedAttempt(ip) {
  const now = Date.now();
  const windowMs = FAILURE_WINDOW_MINUTES * 60 * 1000;
  // 窗口判定排在计数**之前**：这条记录早就过了窗口，就当全新的一次失败（count=1）。
  // 写在后面的最终效果等价，但"先给旧计数 +1、再用旧窗口判断要不要重置"读起来像在
  // 修改历史计数；而下一个人改窗口长度时，很容易只改一处而漏掉另一处。
  let record = failedAttempts[ip];
  if (!record || now - record.firstAttempt > windowMs) {
    record = { count: 0, firstAttempt: now, lastAttempt: now };
    failedAttempts[ip] = record;
  }

  record.count += 1;
  record.lastAttempt = now;

  if (record.count >= MAX_FAILED_ATTEMPTS) {
    if (!DISABLE_IP_BLOCKING) {
      blockIp(ip);
    }
    delete failedAttempts[ip];
    saveFailedAttempts(failedAttempts);
    return !DISABLE_IP_BLOCKING;
  }

  saveFailedAttempts(failedAttempts);
  return false;
}

function clearFailedAttempts(ip) {
  delete failedAttempts[ip];
  saveFailedAttempts(failedAttempts);
}

function getRemainingAttempts(ip) {
  if (!failedAttempts[ip]) return MAX_FAILED_ATTEMPTS;
  const windowEnd = failedAttempts[ip].firstAttempt + FAILURE_WINDOW_MINUTES * 60 * 1000;
  if (Date.now() > windowEnd) return MAX_FAILED_ATTEMPTS;
  return MAX_FAILED_ATTEMPTS - failedAttempts[ip].count;
}

// ========== TOTP 配置 + 加解密 ==========

function encryptSecret(secret) {
  if (!ENCRYPTION_KEY) {
    console.warn('未配置 ENCRYPTION_KEY，TOTP secret 将以明文存储');
    return { plain: secret };
  }
  const iv = crypto.randomBytes(16);
  const cipher = crypto.createCipheriv('aes-256-gcm', Buffer.from(ENCRYPTION_KEY, 'hex'), iv);
  const encrypted = Buffer.concat([cipher.update(secret, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return {
    iv: iv.toString('hex'),
    data: encrypted.toString('hex'),
    tag: tag.toString('hex'),
  };
}

// 解密 TOTP secret。返回 { ok, value }：
//   ok=false 表示 ENCRYPTION_KEY 缺失/不匹配（解密失败），调用方应明确报错，
//   而不是静默当作空 secret —— 否则 OTP 永远验证失败且被误计为登录尝试。
function decryptSecret(encryptedData) {
  if (!encryptedData) {
    return { ok: true, value: '' };
  }
  // 明文存储（未配置 ENCRYPTION_KEY 时代写入）
  if (encryptedData.plain !== undefined) {
    return { ok: true, value: encryptedData.plain };
  }
  if (!ENCRYPTION_KEY) {
    console.error('TOTP secret 已加密但未配置 ENCRYPTION_KEY，无法解密');
    return { ok: false, value: '' };
  }
  try {
    const iv = Buffer.from(encryptedData.iv, 'hex');
    const data = Buffer.from(encryptedData.data, 'hex');
    const tag = Buffer.from(encryptedData.tag, 'hex');
    const decipher = crypto.createDecipheriv('aes-256-gcm', Buffer.from(ENCRYPTION_KEY, 'hex'), iv);
    decipher.setAuthTag(tag);
    return { ok: true, value: decipher.update(data) + decipher.final('utf8') };
  } catch (e) {
    console.error('TOTP secret 解密失败:', e.message);
    return { ok: false, value: '' };
  }
}

function getTotpConfig() {
  let decryptError = false;
  try {
    const config = readJsonFile(TOTP_FILE, { enabled: false, secret: '', recoveryCodes: [] });
    if (config.secret && typeof config.secret !== 'string') {
      const decrypted = decryptSecret(config.secret);
      if (!decrypted.ok) {
        decryptError = true;
        console.error('[totp] secret 解密失败，请检查 ENCRYPTION_KEY 是否与启用二步验证时一致');
      }
      config.secret = decrypted.value || '';
    }
    // 确保 secret 是字符串，防止 verify 抛出异常
    if (typeof config.secret !== 'string') {
      config.secret = '';
    }
    // 内部标志：仅用于区分"密钥配置错误"与"未启用 2FA"，不会写入文件
    if (decryptError) {
      config._decryptError = true;
    }
    return config;
  } catch (e) {
    // B59：坏文件必须炸，不能咽成「2FA 未启用」—— 那等于把损坏静默降级成关闸。
    if (e && e.code === STORE_CORRUPT_CODE) throw e;
    console.error('读取 TOTP 配置失败:', e.message);
    return { enabled: false, secret: '', recoveryCodes: [] };
  }
}

function saveTotpConfig(config) {
  const saveConfig = { ...config };
  // _decryptError 是内存诊断标志，禁止写入 totp.json
  delete saveConfig._decryptError;
  if (saveConfig.secret) {
    saveConfig.secret = encryptSecret(saveConfig.secret);
  }
  return writeJsonFile(TOTP_FILE, saveConfig, { mode: SENSITIVE_FILE_MODE });
}

// ========== 恢复码原子消费 ==========

// 同进程认证临界区（串行队列）。恢复码的「读配置 → bcrypt 校验 → 核销 → 落盘」中间有
// await（bcrypt.compare 会让出事件循环），并发请求各自读到同一份 recoveryCodes 数组，
// 最后一个写盘者覆盖前一个 → 同一个「一次性」恢复码可被重复使用，等于绕过二步验证。
let authChain = Promise.resolve();

function withAuthLock(task) {
  const result = authChain.then(() => task());
  // 队列必须与前序结果解耦：前一个请求抛错不得卡死后续认证
  authChain = result.then(
    () => undefined,
    () => undefined,
  );
  return result;
}

/**
 * 原子核销一个恢复码。锁内**重新读取**配置，因此并发重放的第二个请求看到的是
 * 已被前序请求移除后的集合。
 * @param {string} plainCode 用户提交的明文恢复码
 * @returns {Promise<boolean>} true = 本次核销成功（该码此前未被使用）
 */
function consumeRecoveryCode(plainCode) {
  return withAuthLock(async () => {
    const config = getTotpConfig();
    if (!config || !Array.isArray(config.recoveryCodes) || !plainCode) return false;
    for (let i = 0; i < config.recoveryCodes.length; i++) {
      let matched = false;
      try {
        matched = await bcrypt.compare(plainCode, config.recoveryCodes[i]);
      } catch (e) {
        console.error('恢复码校验异常:', e.message);
        matched = false;
      }
      if (matched) {
        config.recoveryCodes.splice(i, 1);
        saveTotpConfig(config);
        return true;
      }
    }
    return false;
  });
}

async function generateRecoveryCodes() {
  const codes = [];
  const hashedCodes = [];
  for (let i = 0; i < 8; i++) {
    const code = crypto.randomBytes(4).toString('hex').toUpperCase();
    codes.push(code);
    hashedCodes.push(await bcrypt.hash(code, 10));
  }
  return { plain: codes, hashed: hashedCodes };
}

module.exports = {
  DATA_DIR,
  IP_BLOCK_EXEMPT_PREFIXES,
  ipBlockExempt,
  VERSION_FILE,
  VERSION_REGION: UPDATE_REGION,
  versionFile,
  TOTP_FILE,
  BLOCK_FILE,
  FAILED_ATTEMPTS_FILE,
  SESSIONS_FILE,
  RATE_LIMIT_FILE,
  RATE_LIMIT_WINDOW_MS,
  RATE_LIMIT_GENERAL_MAX,
  RATE_LIMIT_AUTH_MAX,
  RATE_LIMIT_FNTHINK_MAX,
  DEDICATED_RATE_LIMIT_PREFIXES,
  dedicatedRateLimitCovers,
  SESSION_TTL_MS,
  MAX_FAILED_ATTEMPTS,
  FAILURE_WINDOW_MINUTES,
  BLOCK_DURATION_HOURS,
  DISABLE_IP_BLOCKING,
  ADMIN_TOKEN_HASH,
  readJsonFile,
  writeJsonFile,
  STORE_CORRUPT_CODE,
  SENSITIVE_FILE_MODE,
  SENSITIVE_FILES,
  tightenSensitiveFiles,
  rateLimitStore,
  saveRateLimitStore,
  cleanupRateLimitStore,
  getClientIp,
  sessions,
  isValidSession,
  revokeAllSessions,
  saveSessions,
  cleanupSessions,
  generateSessionId,
  getBlockedIPs,
  rateLimitBucket,
  saveBlockedIPs,
  isIpBlocked,
  blockIp,
  failedAttempts,
  saveFailedAttempts,
  recordFailedAttempt,
  clearFailedAttempts,
  getRemainingAttempts,
  getTotpConfig,
  saveTotpConfig,
  consumeRecoveryCode,
  generateRecoveryCodes,
};
