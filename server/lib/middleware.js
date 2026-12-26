/* @fnthink-file
 * @file        server/lib/middleware.js
 * @fileVersion 6
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-26
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

/**
 * 中间件层：安全头、限流、IP 封锁、认证、async 包装、全局错误处理
 *
 * 从 server.js 拆分而来，保持原有行为不变：
 * - 限流阈值来自 store（RATE_LIMIT_GENERAL_MAX / RATE_LIMIT_AUTH_MAX）
 * - IP 封锁策略（5 次失败触发 / 封锁 1 小时）与公开接口豁免均保留
 */

const bcrypt = require('bcryptjs');

const metrics = require('./metrics');
const store = require('./store');
const { isContractAvailabilityError } = require('./fnthink/contract');
const { TABLE_VERSION_CODE } = require('./fnthink/table');

/// 契约不可用时的对外形状：与 `routes/alerts.js`、`routes/ops.js` 那几处 503 逐字同形。
/// 不带 `message`（development 也不带）：协议面契约坏的细节只进日志，不发给公网。
function contractUnavailable(res) {
  return res.status(503).json({ error: 'fnthink_protocol_unavailable' });
}

/// 表头版本坏了是**这一类**错误，不是普通代码 bug：对外给稳定代号，调用方与运维
/// 不必比对中文文案；正文不带路径/原文（日志里才有），development 也不漏（B60-O3）。
function tableVersionUnavailable(res) {
  return res.status(500).json({
    code: -5,
    message: '服务器内部错误',
    error: 'fnthink_table_version',
  });
}

/// 落盘文件读不动 / 不可解析（`FNTHINK_STORE_CORRUPT`）与表版本错同族：都是**部署/数据坏了**，
/// 不是代码 bug，对外同样给稳定代号、不带路径与原文。此前只有表版本错有代号，这一档落进
/// 无差别 500（production 下正文连原因都没有），客户端只能靠中文文案猜（B59 回执观察）。
function storeCorruptUnavailable(res) {
  return res.status(500).json({
    code: -5,
    message: '服务器内部错误',
    error: 'fnthink_store_corrupt',
  });
}

// ========== 安全 HTTP 头 ==========

function securityHeaders(req, res, next) {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('X-XSS-Protection', '0'); // 现代浏览器已废弃此头，设为 0 禁用旧版非标准行为
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('X-DNS-Prefetch-Control', 'off');
  res.setHeader('X-Permitted-Cross-Domain-Policies', 'none');
  // HSTS：仅在浏览器通过 HTTPS 访问时记录，纯 HTTP 部署无副作用
  res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
  // CSP：仅对管理后台启用严格策略（admin.js 已外置、无内联脚本/onclick）
  // 二维码为 data: URI、多处使用内联 style 属性，故 img-src data: 与 style-src 'unsafe-inline' 需保留
  if (req.path === '/admin.html' || req.path.endsWith('/admin.html')) {
    res.setHeader(
      'Content-Security-Policy',
      "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; font-src 'self'; object-src 'none'; base-uri 'self'; frame-ancestors 'none'; form-action 'self'",
    );
  }
  // 账号页 CSP 按站点验证码配置分流（两站各自一份 .env）：
  //  · Cap 内嵌：仅同源脚本 + wasm-unsafe-eval，worker 用 blob:（Cap 的 Worker 由 Blob 启动）；
  //  · Turnstile：允许 challenges.cloudflare.com 的脚本与 iframe；
  //  · 其余（含 off / 本地调试）：保持最严格的同源策略。
  if (
    req.path === '/account.html' ||
    req.path.endsWith('/account.html') ||
    req.path === '/account' ||
    req.path === '/captcha.html' ||
    req.path.endsWith('/captcha.html')
  ) {
    const provider = String(process.env.CAPTCHA_PROVIDER || 'off')
      .trim()
      .toLowerCase();
    let scriptSrc = "'self'";
    let extra = '';
    if (provider === 'cap') {
      scriptSrc = "'self' 'wasm-unsafe-eval'";
      extra = "; worker-src 'self' blob:";
    } else if (provider === 'turnstile') {
      scriptSrc = "'self' https://challenges.cloudflare.com";
      extra = '; frame-src https://challenges.cloudflare.com';
    } else if (provider === 'hcaptcha') {
      scriptSrc = "'self' https://js.hcaptcha.com";
      extra = '; frame-src https://newassets.hcaptcha.com https://hcaptcha.com';
    }
    res.setHeader(
      'Content-Security-Policy',
      `default-src 'self'; script-src ${scriptSrc}; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; font-src 'self'; object-src 'none'; base-uri 'self'; frame-ancestors 'none'; form-action 'self'${extra}`,
    );
  }
  if (req.path.startsWith('/api/admin') || req.path.startsWith('/api/account')) {
    res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate, private');
  }
  next();
}

// ========== 限流 ==========

// 限流表条目硬上限（防御性封顶，正常情况下按桶计数远达不到此值）
const RATE_LIMIT_MAX_KEYS = 20000;

function createRateLimitMiddleware(maxRequests, windowMs, message) {
  // 过期条目按**时间周期**回收，而不是只靠"来新 key"触发。原因：一个 IP 死磕同一个
  // bucket 时永远不会有新 key，而 RATE_LIMIT_MAX_KEYS 那把硬顶是全局的 —— 不按期扫，
  // 被过期条目占着的格子要等到任意一个新 key 才释放，"表已满 ⇒ 这一发不记账"的
  // fail-open 窗口会被无限拉长（越久放行，能偷的额度越多）。
  let lastSweepAt = 0;
  return (req, res, next) => {
    // 已有专职限流器的路径不再吃全局那份额度（否则拆桶等于白拆：两把闸门里紧的那把先响）
    if (store.dedicatedRateLimitCovers(req.path)) return next();
    const ip = store.getClientIp(req);
    // 键里的 path 由请求者控制：原实现按 `ip:精确路径` 记账，而任意路径（含 404、
    // 带随机 query 的探测串）都会新建一条记录并整体落盘 → 内存与 rate_limit.json
    // 可被撑到任意大。改为**按路由桶**计数：同一 IP 最多产生个位数条目，
    // 限流语义（每 IP 每分钟 N 次）也随之更贴近本意。
    const bucket = store.rateLimitBucket(req.path);
    const key = `${ip}:${bucket}`;
    const now = Date.now();

    if (now - lastSweepAt >= windowMs) {
      lastSweepAt = now;
      store.cleanupRateLimitStore();
    }
    if (!store.rateLimitStore[key]) {
      // 兜底封顶：极端情况（海量不同 IP）下先清过期，仍超限则本次不记账
      if (Object.keys(store.rateLimitStore).length >= RATE_LIMIT_MAX_KEYS) {
        return next();
      }
      store.rateLimitStore[key] = { count: 0, windowStart: now };
    }

    const entry = store.rateLimitStore[key];

    if (now - entry.windowStart > windowMs) {
      entry.count = 0;
      entry.windowStart = now;
    }

    entry.count++;

    if (entry.count > maxRequests) {
      const remainingMs = windowMs - (now - entry.windowStart);
      const remainingSeconds = Math.ceil(remainingMs / 1000);
      return res.status(429).json({
        code: -4,
        message: message,
        retryAfter: remainingSeconds,
      });
    }

    next();
  };
}

const generalRateLimiter = createRateLimitMiddleware(
  store.RATE_LIMIT_GENERAL_MAX,
  store.RATE_LIMIT_WINDOW_MS,
  '请求过于频繁，请稍后再试',
);

const authRateLimiter = createRateLimitMiddleware(
  store.RATE_LIMIT_AUTH_MAX,
  store.RATE_LIMIT_WINDOW_MS,
  '认证请求过于频繁，请稍后再试',
);

// ========== IP 封锁 ==========

function ipBlockMiddleware(req, res, next) {
  // 豁免表在 store.IP_BLOCK_EXEMPT_PREFIXES（唯一一处，理由写在那儿）：
  // 这里只读，不再自己抄一份前缀 —— 之前正是这两份各写各的，让新增的公网路由
  // 一上线就落在封锁面里，而它看起来像"推送功能坏了"而不是"配置分叉了"。
  if (store.ipBlockExempt(req.path)) {
    return next();
  }

  const ip = store.getClientIp(req);

  if (store.isIpBlocked(ip)) {
    // T187 片1：这一发"因封锁被拒"要留痕。两个拒绝点（这里 + `/api/admin/login` 的前置检查）
    // 都记同一枚计数器 ⇒ 读数＝"封锁真的在拦人"的次数，而不只是"封锁表里有几个人"。
    metrics.security.ipBlockRefusals.inc();
    const blockedIPs = store.getBlockedIPs();
    const entry = blockedIPs.find((item) => item.ip === ip);
    const remainingHours = Math.ceil((entry.unblockTime - Date.now()) / (1000 * 60 * 60));
    return res.status(403).json({
      code: -3,
      message: `您的IP已被封锁，剩余 ${remainingHours} 小时后解除`,
      blocked: true,
      remainingHours,
    });
  }

  next();
}

// ========== Token 验证 ==========

async function verifyToken(token) {
  try {
    return await bcrypt.compare(token, store.ADMIN_TOKEN_HASH);
  } catch (e) {
    console.error('Token验证失败:', e.message);
    return false;
  }
}

// ========== async 包装 ==========

/**
 * 安全包装 async 路由处理函数，捕获所有异常并返回 500，
 * 防止 Express 4 中 async 函数异常导致请求挂起（504 网关超时）。
 */
function asyncHandler(fn) {
  return (req, res, next) => {
    Promise.resolve(fn(req, res, next)).catch((err) => {
      // 契约缺格/读不到是**部署问题**，不是代码 bug：协议面必须答成与启动降级同一套 503，
      // 而不是冒成 500（那会把「契约文件是旧的」伪装成「服务出错了」，且 development 下
      // 把契约文案漏给公网）。B33 把标签打对了，这条链在请求期直到这里才接上。
      if (isContractAvailabilityError(err)) {
        console.error('Contract unavailable while serving:', err.message, err.stack);
        return contractUnavailable(res);
      }
      if (err && err.code === TABLE_VERSION_CODE) {
        console.error('Fnthink table version mismatch:', err.message);
        return tableVersionUnavailable(res);
      }
      if (err && err.code === store.STORE_CORRUPT_CODE) {
        console.error('Fnthink store corrupt while serving:', err.message);
        return storeCorruptUnavailable(res);
      }
      console.error('Async route error:', err.message, err.stack);
      res.status(500).json({
        code: -5,
        message: '服务器内部错误',
        error: process.env.NODE_ENV === 'development' ? err.message : undefined,
      });
    });
  };
}

// ========== 认证中间件 ==========

async function authMiddleware(req, res, next) {
  try {
    const token = req.headers['x-admin-token'];
    const sessionId = req.headers['x-session-id'];

    if (store.isValidSession(sessionId)) {
      const session = store.sessions[sessionId];
      if (Date.now() - session.createdAt > store.SESSION_TTL_MS) {
        delete store.sessions[sessionId];
        store.saveSessions();
        return res.status(401).json({ code: -1, message: '会话已过期，请重新登录' });
      }
      // 仅凭 Token 铸造的会话（twoFAVerified !== true）在二步验证已开启后不得继续享有
      // 管理员权限——否则「事后开启 2FA」可被开启前拿到会话的人完整绕过。
      const totpConfig = store.getTotpConfig();
      if (totpConfig.enabled && session.twoFAVerified !== true) {
        // code: -2 与下方纯 Token 分支同语义（-1 = 会话失效需重登，-2 = 需二次验证）。
        // 后台 admin.js 的自动登出条件只认 -1 + 「未授权/会话…」，用 -2 才不会误踢。
        return res.status(401).json({ code: -2, message: '需要二步验证', require2FA: true });
      }
      // 注意：不重置 createdAt —— 会话为固定 24h TTL，持续使用不会无限续期
      req.session = session;
      return next();
    }

    const isValid = await verifyToken(token);
    if (!isValid) {
      return res.status(401).json({ code: -1, message: '未授权' });
    }

    const config = store.getTotpConfig();
    if (config.enabled) {
      return res.status(401).json({ code: -2, message: '需要二步验证', require2FA: true });
    }

    const newSessionId = store.generateSessionId();
    store.sessions[newSessionId] = {
      createdAt: Date.now(),
      authenticated: true,
      twoFAVerified: false,
    };
    store.saveSessions();
    req.session = store.sessions[newSessionId];
    res.setHeader('x-session-id', newSessionId);
    next();
  } catch (err) {
    // authMiddleware 里读 totp.json 也在 try 内：坏文件同样给稳定代号，别让后台
    // 只看到「服务器内部错误」而无从判断是数据坏了还是代码 bug。
    if (err && err.code === store.STORE_CORRUPT_CODE) {
      console.error('Fnthink store corrupt (auth):', err.message);
      return storeCorruptUnavailable(res);
    }
    console.error('authMiddleware error:', err.message);
    return res.status(500).json({ code: -5, message: '服务器内部错误' });
  }
}

// ========== 全局错误处理 ==========

function errorMiddleware(err, req, res, next) {
  // 同上：任何漏到全局处理器的契约可用性错误（没被路由自己 consult 的那种）也答 503。
  if (isContractAvailabilityError(err)) {
    console.error('Contract unavailable (unhandled):', err.message, err.stack);
    return contractUnavailable(res);
  }
  if (err && err.code === TABLE_VERSION_CODE) {
    console.error('Fnthink table version mismatch (unhandled):', err.message);
    return tableVersionUnavailable(res);
  }
  if (err && err.code === store.STORE_CORRUPT_CODE) {
    console.error('Fnthink store corrupt (unhandled):', err.message);
    return storeCorruptUnavailable(res);
  }
  console.error('Unhandled error:', err.message, err.stack);
  res.status(500).json({
    code: -5,
    message: 'Internal server error',
    error: process.env.NODE_ENV === 'development' ? err.message : undefined,
  });
}

module.exports = {
  securityHeaders,
  createRateLimitMiddleware,
  generalRateLimiter,
  authRateLimiter,
  ipBlockMiddleware,
  verifyToken,
  asyncHandler,
  authMiddleware,
  errorMiddleware,
};
