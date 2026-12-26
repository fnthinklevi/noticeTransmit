/* @fnthink-file
 * @file        server/lib/app.js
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
 * Express 应用组装：CORS / JSON / 安全头 / 静态资源 / IP 封锁 / 限流 / 路由 / 全局错误
 *
 * 从 server.js 拆分而来，保持原有行为不变；只组装并导出 app，不监听端口
 * （由入口 server.js 启动），便于测试直接 require 后使用 supertest 发起真实 HTTP 请求。
 */

require('dotenv').config({ quiet: true });
const express = require('express');
const cors = require('cors');
const path = require('path');

const store = require('./store');
const { isContractAvailabilityError, CONTRACT_SHAPE } = require('./fnthink/contract');
const table = require('./fnthink/table');
const metrics = require('./metrics');
const middleware = require('./middleware');
const authRoutes = require('./routes/auth');
const alertRoutes = require('./routes/alerts');
const opsRoutes = require('./routes/ops');
const accountRoutes = require('./routes/account');
const versionRoutes = require('./routes/version');

const app = express();

/// B60-O1：启动时把五张幻念表只读一遍。坏表**不许**把进程拖死（那会连带
/// `/api/version` 与管理后台），但必须在启动日志第一屏和 `/health` 上看得见 ——
/// 否则坏版本表只有等某条请求 500 才暴露，运维没有任何主动信号。
/// 只读 `loadTable`，不写、不改文件；缺失文件仍按首次启动算 ok。
function probeFnthinkTables() {
  const devicestore = require('./fnthink/devicestore');
  const messagestore = require('./fnthink/messagestore');
  const pairstore = require('./fnthink/pairstore');
  const specs = [
    ['devices', devicestore.DEVICE_FILE, 'devices'],
    ['endpoints', devicestore.ENDPOINT_FILE, 'endpoints'],
    ['nonces', devicestore.NONCE_FILE, 'nonces'],
    ['messages', messagestore.MESSAGE_FILE, 'messages'],
    ['pairRequests', pairstore.REQUEST_FILE, 'pairRequests'],
  ];
  const tables = specs.map(([name, file, key]) => {
    try {
      table.loadTable(file, key);
      return { name, ok: true };
    } catch (e) {
      const code = (e && e.code) || 'UNKNOWN';
      console.error(`[fnthink] 表自检失败：${name}（${code}）：${e && e.message}`);
      return { name, ok: false, code };
    }
  });
  const failed = tables.filter((t) => !t.ok);
  if (failed.length > 0) {
    console.error(
      `[fnthink] 表自检：${failed.map((t) => t.name).join(' / ')} 读不了；` +
        '服务继续启动，相关请求会 500。修好表或恢复版本后重启。',
    );
  }
  return { ok: failed.length === 0, checkedAt: new Date().toISOString(), tables };
}

// 禁用 X-Powered-By 响应头，避免暴露 Express 指纹
app.disable('x-powered-by');

// 信任反向代理跳数：默认 0（不信任任何代理头，直连部署安全默认值）。
// 反代部署（Nginx/CF）必须显式设置 TRUST_PROXY=1（多级代理按跳数递增），
// 否则 IP 封锁与限流看到的都是代理 IP；而未挂反代时若信任 X-Forwarded-For，
// 攻击者伪造该头即可伪造 IP 绕过封锁/限流（fail-safe 默认）。
app.set('trust proxy', Number(process.env.TRUST_PROXY ?? 0));

// T187 片1：指标采集钩子挂在**整条链最前面**（连 CORS 都在它之后）。
// 理由不是"顺手"：被 CORS 拒、被体积闸拒、被 IP 封锁、被限流的每一发都要留痕，
// 而排障时最想看见的恰好是"被打爆的那一段"——它全发生在原有中间件之前。
// ⚠ 它只加一个 finish 钩子和一次 hrtime，不改任何响应；关掉（METRICS_ENABLED=0）时直接 next()。
app.use(metrics.createMetricsMiddleware({ bucketOf: store.rateLimitBucket }));

// CORS 白名单：默认仅允许无 Origin 的请求（App 原生 http / curl 等服务端调用）与
// ALLOWED_ORIGINS 中**逐条列出**的来源。多个来源用逗号分隔。
// ⚠ 不设 '*' 通配（T-sec 收紧）：通配等于把管理面（会话 cookie、备份导入）的响应
// 对任意站点可读；需要新增来源时把它写进 ALLOWED_ORIGINS，一行一条地来。
// 部署注意：若线上 .env 里曾写 ALLOWED_ORIGINS='*'，改成显式域名清单。
const ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGINS || '')
  .split(',')
  .map((s) => s.trim())
  .filter((s) => s && s !== '*');
app.use(
  cors({
    origin(origin, callback) {
      // 无 Origin（原生 App、服务端调用、同源）直接放行
      if (!origin) return callback(null, true);
      if (ALLOWED_ORIGINS.includes(origin)) {
        return callback(null, true);
      }
      return callback(null, false);
    },
  }),
);
// 公网面（fnthink）的请求体上限**必须挂在这把管理面的 1 MB 之前**：body-parser 见到已解析的
// `req._body` 就跳过，所以谁先注册谁说了算 —— 顺序错了不报错，只是公网面静默地继续吃 1 MB。
// 两把尺子量的是方向不同的东西：公网面 1 MB 松了 16 倍，而管理面（备份导入）就是要 1 MB 以上。
try {
  const { createFnthinkBodyLimit } = require('./fnthink/bodylimit');
  const fnthinkBody = createFnthinkBodyLimit();
  app.set('fnthinkBodyMaxBytes', fnthinkBody.max);
  app.use('/api/fnthink', fnthinkBody.middlewares);
} catch (e) {
  // 契约读不到 ⇒ 这一档挂不上。不静默：下面那把 1 MB 会接管公网面，而路由本身也会降级 503，
  // 但日志必须说破"体积闸没挂上"，否则运维以为公网面已经有上限了。
  console.error('[fnthink] 请求体上限没挂上，公网面暂时吃管理面的 1 MB：', e.message);
}
app.use(express.json({ limit: '1mb' }));

// 安全 HTTP 头（含管理后台 CSP / API 缓存禁用）
app.use(middleware.securityHeaders);

// 静态资源：根路径直接映射到 public 目录
// notice.fnthink.top/            → public/index.html（网站主页）
// notice.fnthink.top/admin.html → public/admin.html（管理后台）
app.use(express.static(path.join(__dirname, '..', 'public')));
// 兼容旧地址：保留 /public 前缀（notice.fnthink.top/public/... 仍可用）
app.use('/public', express.static(path.join(__dirname, '..', 'public')));

// IP 封锁（公开接口豁免）→ 全局限流 → 认证接口限流（顺序与原 server.js 一致）
app.use(middleware.ipBlockMiddleware);
app.use(middleware.generalRateLimiter);
app.use('/api/admin', middleware.authRateLimiter);

// 路由挂载
app.use('/api/admin', authRoutes);
// 突增告警的读取口（A4）。挂在 authRoutes 之后：那条链上有登录/2FA，而这个口只读不写，
// 两条路径共用同一套鉴权与 `/api/admin` 的认证限流，不另建信任根。
app.use('/api/admin', alertRoutes);
// 运维入口（A5：列状态 / 冻结 / 解冻 / 吊销 / 一键全部失效）。放在同一条鉴权 + 认证限流链之后：
// 这些是会动的写操作，而"一键全部失效"的误点代价是一整个设备群失联。
app.use('/api/admin', opsRoutes);
// 可选账号体系（第一期）：两站各自部署一套，数据与会话在本机 SQLite / .env 内独立。
// 走全局 IP 限流；敏感路由在 account 路由内部另有按路由桶的限流与登录风控。
app.use('/api/account', accountRoutes);
app.use('/', versionRoutes);
// T187 片1：`/metrics`（Prometheus 文本面）。⚠ 两道门都在**请求时**读 env：
// `METRICS_ENABLED` 关或 `METRICS_TOKEN` 没配 ⇒ 透传给应用级 404，与未知路由同形
// （与下面 echo 同一条取向：新增对外读数面默认不存在，比"存在但拒绝"更稳）。
// ⚠ 这里刻意**不**给它进 IP 封锁豁免名单，理由写在 lib/metrics.js 顶部。
app.use('/metrics', metrics.createMetricsRouter());
// T09：token 门控 echo 端点（generic 盖章用的收件方，维护者 2026-10-17 拍「加就行」）。
// ⚠ `ECHO_TOKEN` 没配 ⇒ 请求进来一律 404，与未知路由同形 —— 新增公网入面默认
//   不存在，比"存在但拒绝"更稳。token 在请求时读 env，测试逐条换环境不用重启。
app.use('/api/echo', require('./routes/echo').createEchoRouter());
// 幻念推送（fnthink-v1）的公网入口。⚠ 这一段必须"坏了也不连累别的端点"：
// 契约文件默认在 server/protocol/，随 server/ 一起部署；若只覆盖了部分文件而漏了它，
// require 链会直接抛 ENOENT，冒到顶层被拖死的是 /api/version 与管理后台（所有设备的更新检查），
// 而它们和幻念推送一点关系都没有。所以这里接住，降级成"明确 503 + 启动日志说清缺哪份文件"，
// 并让运维在日志第一屏就看到（不是等用户反馈"推送连不上"）。
try {
  // 限流器挂在路由之前：协议面上的洪水应该先被闸门挡住，再谈验签（验签比计数贵得多）。
  const { createFnthinkRateLimiter } = require('./fnthink/ratelimit');
  const fnthinkStore = require('./fnthink/devicestore');
  // T180：同一地址码 + 同一把公钥的重复 register 是冷启动重放，不该吃日额度。
  // ⚠ 这一判只读请求体与设备表，**不证明任何身份**：它只决定"这一次记不记日档"，
  //   签名仍由路由验；谎报一台已登记的设备只会让它自己继续受分钟档管。
  const isIdempotentRegister = (req) => {
    try {
      const body = req.body && typeof req.body === 'object' ? req.body : {};
      const fields = body.fields && typeof body.fields === 'object' ? body.fields : {};
      const address = String(fields.target || '');
      const publicKey = String(body.publicKey || '');
      if (address === '' || publicKey === '') return false;
      const record = fnthinkStore.loadDevices()[address];
      return !!record && record.publicKey === publicKey;
    } catch (e) {
      // B60-O4 / B59 回执②：表版本不兼容与设备表损坏都是部署/数据错，
      // 不许咽成「这次注册不幂等」—— 咽掉的后果是先白记一次日额度、路由再 500，
      // 日志里还看不出原因。原样抛给 errorMiddleware（同步 throw 会被 Express 接住）。
      if (table.isTableReadError(e)) throw e;
      return false;
    }
  };
  const fnthinkLimiter = createFnthinkRateLimiter(store.RATE_LIMIT_FNTHINK_MAX, undefined, {
    isIdempotentRegister,
  });
  app.use('/api/fnthink', fnthinkLimiter);
  const fnthink = require('./fnthink/routes');
  app.use('/api/fnthink', fnthink.router);
  // T187 片2：业务读数（状态机四态/队列深度/SSE 连接数/长轮询 hold 数）。
  // ⚠ 自成一段 try：指标面缺席只能说"看不到读数"，不许把已经起来的协议入口带下去。
  try {
    require('./fnthink/business_metrics').register();
  } catch (e) {
    console.error('[fnthink] 业务指标没挂上（协议面照常，只是少这几族读数）：', e.message);
  }
  // 启动日志要报"公网面上到底开了哪几条"。这份清单**从路由本身取**，不在 server.js 里再抄一串：
  // 抄的那份早晚少一个，而少的表现是"运维以为没开，其实开着"（或反过来，去加固错的那一侧）。
  app.set(
    'fnthinkEndpoints',
    fnthink.router.stack
      .filter((layer) => layer.route)
      .map(
        (layer) =>
          `${Object.keys(layer.route.methods)
            .sort()
            .join(',')
            .toUpperCase()} /api/fnthink${layer.route.path}`,
      ),
  );
} catch (e) {
  // ⚠ 只咽"契约这一层真的不可用"：文件不在 / 不是合法 JSON / 协议主版本不认识。
  //   其它异常一律往上抛 —— 本片实测踩过：这里漏了 `require('./store')`，抛的是
  //   ReferenceError，被这道 catch 吞成 503，日志变成"请把契约文件放到 server/protocol/"，
  //   于是一个代码 bug 伪装成了部署问题（而且测试里只看到一串 503）。
  if (!isContractAvailabilityError(e)) throw e;
  app.set('fnthinkEndpoints', []);
  console.error('[fnthink] 协议入口没有起来，这段路由已降级为 503：', e.message);
  // ⚠ 两种原因的修法完全不同，所以分开打：文件不在（去传文件）vs 文件在但内容缺这台服务端
  //   要读的数（去把**本批**那份契约一起传 —— 只更新代码不更新契约正是这一类的成因，
  //   #130-A4 加 alerts 段时把它逼了出来：那时它走的还是"崩在启动"，拖死的是 /api/version）。
  console.error(
    e.code === CONTRACT_SHAPE
      ? '[fnthink] 契约文件在、也能解析，但内容缺这台服务端要读的数 ⇒ 把本批的 ' +
          'server/protocol/fnthink-v1.json 与代码一起上传（或用 FNTHINK_CONTRACT 指过去）后重启；' +
          '更新服务与管理后台不受影响'
      : '[fnthink] 需要把契约文件放到 server/protocol/fnthink-v1.json，或用 FNTHINK_CONTRACT 指向它',
  );
  app.use('/api/fnthink', (req, res) =>
    res.status(503).json({ error: 'fnthink_protocol_unavailable' }),
  );
}

// 启动自检放在协议入口之后：它只读表，不依赖契约是否可用；即使 require 链
// 出意外也只记一条，绝不让整台服务起不来（B60-O1）。
try {
  app.locals.fnthinkTables = probeFnthinkTables();
} catch (e) {
  app.locals.fnthinkTables = {
    ok: false,
    checkedAt: new Date().toISOString(),
    tables: [],
    error: 'PROBE_UNAVAILABLE',
  };
  console.error('[fnthink] 表自检没跑起来（服务照常启动）：', e.message);
}

// 全局错误处理中间件（放在所有路由之后）
app.use(middleware.errorMiddleware);

module.exports = app;
