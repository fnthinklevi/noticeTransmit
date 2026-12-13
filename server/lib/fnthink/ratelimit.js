/* @fnthink-file
 * @file        server/lib/fnthink/ratelimit.js
 * @fileVersion 9
 * @version     v1.6.10
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

// fnthink 面的独立限流（#130 第一片 + A1 第二片）。
//
// 为什么必须在有端点之前就把 fnthink 从共享桶里拆出来 —— 那是 `bfafc2c`（开公网面）自己
// 带回来的缺陷：`store.rateLimitBucket()` 把任何 `/api/*` 都归进同一个 `api` 桶，上限是
// `RATE_LIMIT_GENERAL_MAX`（默认 60/分钟/每 IP）。于是
//  · 设备按 `presence.pollIntervalSeconds` 常规 poll 是 3 次/分钟，但 pending 提频
//    （`burstWhenPending` = 5s）是 12 次/分钟 —— 十几台设备就能把整桶吃满；
//  · 更要紧的是 `TRUST_PROXY` 没配时（默认 0 = 不信任何 X-Forwarded-For），Nginx 之后
//    **所有设备都算作同一个 IP** ⇒ 一次配置遗漏的表现是"推送与版本检查一起 429"，
//    而这正是本仓已经记过一次代价的那条旧教训。
// 拆桶之后：fnthink 的洪水只耗尽自己那一份额度，`/api/version/check`（升级通道）照常活着。
//
// A1 补第二件事：**契约里那两个数原先只写了大小，没写"量谁"**（endpointPerMinute /
// endpointPerDay），于是实现整个绕开它们改用环境变量 ⇒ 两份真值。而照字面把 15/分、500/天
// 套到所有端点上会立刻炸：常态 20 秒一次的轮询本来就是 4320 次/天，比 500 大一个数量级。
// 现在三层各管一件事，每层的"量谁"都写在契约上：
//   层 1（整个面 / 每 IP）  = 环境变量 `RATE_LIMIT_FNTHINK_MAX`，防一个 IP 扇出打一万个端点；
//   层 2（`limits.perEndpoint`）= **身份还没证明**的那一类（目前只有 register），分钟 + 日两档，
//     取的数已随定名改成 `unauthenticatedPerMinute` / `unauthenticatedPerDay`；
//   层 3（`limits.cadenceGoverned`）= 轮询类，分钟档**从 presence 的节奏参数推导**，日档故意不设；
//   `limits.perSenderOnly` = 签名已能证明是谁的操作（配对三步）+ 产品主路径 /message。
//   这一组**不许按 IP 计**：手机 + 手表 + 家里三台在 Nginx 之后是同一个源，共用一份"控制类"
//   额度等于把「同时配对两台」判成攻击 —— 本仓 7 条配对路由用例第一次跑就是这么红的，
//   不是推演。真正的按发送方（设备地址）配额是 A2 的活；在那之前这一组只受层 1 管。
//   为什么列成名单而不是在实现里写 if (path === '/message')：漏登记的端点会被按最紧的一档
//   拦下并留痕点名，而写死的分支只会静默地不受任何专项限流。
// ⚠ 数字也改了：原先 15 ≥ 轮询推导额度 60÷5+2=14，即"身份未证明的那一类反而比正常轮询宽松"，
// 次序是反的 ⇒ 收到 6。而旧名 `endpointPerMinute` 读起来像"所有端点共用一把尺"，
// 那个读法本身就是错的 —— 名字错了，下一个人就会照着错的那个实现。
//
// 响应形状按协议走：状态码取契约 `statusCodes.rateLimited`、`Retry-After` 带秒数，
// 不复用后台那套 `{code:-4, message}` —— 那是管理面的错误契约，推给设备端等于两端各抄一份。

'use strict';

const { statusCode, loadContract, assertSupported, shapeError } = require('./contract');
const { sharedTracker, FACE_KIND } = require('./anomaly');
const store = require('../store');
const metrics = require('../metrics');

const contract = assertSupported(loadContract());
const WINDOW_MS = store.RATE_LIMIT_WINDOW_MS;
const DAY_MS = 24 * 60 * 60 * 1000;

/// 日档窗口的起点：**UTC 自然日零点**。
///
/// 三档日额度的键里编的都是 `Math.floor(now / DAY_MS)`（换日自然换键），所以窗口终点必须落在
/// 同一个零点上。原先 `windowEntry` 把 `windowStart` 取成「这一档第一条请求的时刻」⇒ 429 那枚
/// `Retry-After` 变成「首条 + 24h」：UTC 23:58 被拦的客户端被要求等 23.4 小时，而额度在 92 秒后
/// 就恢复了（B51；按 IP / 按端点 / 按设备地址三档同形，一处实现三处共用）。
function dayWindowStart(now) {
  return Math.floor(now / DAY_MS) * DAY_MS;
}

/// 键基数兜底：记录数随"不同 IP × 不同端点"增长，沿用后台那条"先清过期、仍挤不进就不记账"
/// 的判据 —— 限流表本身不能变成"一个请求换一条内存记录"的攻击面。
const MAX_KEYS = 20000;

/// B48：「未登记种类」点名日志的去重上限。kind 取自 URL 尾段（`/api/fnthink/<任意词>`），
/// 攻击者能让种类数无上限增长；点名是为了给运维看，不需要为每个随机路径各留一行。
const MAX_NAMED_KINDS = 64;

/// 端点形态（T39）在限流这里是一个单独的种类：它既不是"身份还没证明"（register 那一档），
/// 也不是"签名已证明的设备"（按设备地址那一档）—— 它是一把共享口令，配额按**端点**计，
/// 而那件事在 endpointintake 里做。所以这里只让它过层 1 那道洪水闸，不进三档专项。
const ENDPOINT_KIND = 'endpoint';

/// URL 段 → 契约里的事件种类：端点用短横线，契约键用驼峰（`pair-arm` ↔ `pairArm`）。
/// ⚠ 端点形态（`/p/<endpointId>/<secret>`）必须**先**被单独认出来：它的最后一段就是长期口令，
///   照通用规则取尾段会把口令当成 kind —— 而 kind 会进告警事件与"未登记端点"那条 warn 日志，
///   等于把口令写进 pm2/access 日志。那正是契约把口令放在路径段 + 要求脱敏想避免的事。
/// 认的是**任意位置的 `p` 段**而不是首段：中间件看到的 `req.path` 已经被 Express 剥掉挂载前缀
/// （`/p/e_x/secret`），而启动横幅与守卫喂进来的是完整清单行（`GET /api/fnthink/p/:id/:secret`）。
/// 只认首段的话，这两处会算出两个 kind —— 运维照着横幅那条"未登记"去调 env，而实际生效的是另一套。
function endpointKindOf(path) {
  const parts = String(path).split('?')[0].split('/').filter(Boolean);
  if (parts.includes('p')) return ENDPOINT_KIND;
  const tail = parts.pop();
  if (!tail) return '';
  return tail.replace(/-([a-z])/g, (_, c) => c.toUpperCase());
}

function pickAt(src, path) {
  return path.reduce(
    (node, key) => (node && typeof node === 'object' ? node[key] : undefined),
    src,
  );
}

/// 429 上那枚"哪一档额度"的响应头名（T180）。两端读同一格，名字不许在实现里再写一遍。
function quotaWindowHeaderName(src) {
  const name = pickAt(src, ['limits', 'quotaWindowHeader']);
  if (typeof name !== 'string' || name === '' || name !== name.toLowerCase()) {
    throw shapeError(
      `limits.quotaWindowHeader 必须是非空小写头名（实际 ${JSON.stringify(name)}）：` +
        '这枚头让设备分清「分钟档重来」与「今日没了」，两端各写一个名字就会一方永远读不到',
    );
  }
  return name;
}

/// 从契约推导各档窗口。**取不到正数就抛**，不许缺省成"不限"：一份读不出数字的契约表，
/// 正确行为是启动失败，不是悄悄把所有端点放进无限档。
function windowsFor(src) {
  const intOf = (path) => {
    const v = pickAt(src, path);
    if (!Number.isInteger(v) || v <= 0) {
      throw shapeError(`限流推导取不到正整数：${path.join('.')}（实际 ${v}）`);
    }
    return v;
  };
  const listOf = (path) => {
    const v = pickAt(src, path);
    if (!Array.isArray(v)) {
      throw shapeError(`${path.join('.')} 必须是数组：限流不知道"量谁"就会各自猜`);
    }
    return v.map(String);
  };
  const control = listOf(['limits', 'perEndpoint']);
  const cadence = listOf(['limits', 'cadenceGoverned']);
  const senderOnly = listOf(['limits', 'perSenderOnly']);
  // B50：`stream` 这类「票/签名在限流之后才验」的端点，此刻拿不到设备地址，只能按 IP 计。
  // 它在契约里显式归这一档 ⇒ 不再落进「不在 limits 的名单里」的点名，额度口径也写在契约上。
  // 老契约没有这一格时按空名单处理（协议版本不变，只加不改）。
  const controlByIp =
    pickAt(src, ['limits', 'controlByIp']) === undefined ? [] : listOf(['limits', 'controlByIp']);
  if (!control.length) {
    throw shapeError('limits.perEndpoint 不能为空：那两个数字总得有一组端点归它管');
  }
  const seen = new Map();
  const clash = [];
  for (const [name, keys] of Object.entries({
    perEndpoint: control,
    cadenceGoverned: cadence,
    perSenderOnly: senderOnly,
    controlByIp,
  })) {
    for (const k of keys) {
      if (seen.has(k)) clash.push(`${k}（${seen.get(k)} 与 ${name}）`);
      else seen.set(k, name);
    }
  }
  if (clash.length) {
    throw shapeError(
      `limits 的端点名单重叠：${clash.join('、')} ⇒ 同一个端点两把尺子，` +
        '谁先响取决于实现顺序，那是"看起来更严其实更宽"的形状',
    );
  }
  const perMinute = intOf(['limits', 'unauthenticatedPerMinute']);
  const perDay = intOf(['limits', 'unauthenticatedPerDay']);
  const senderPerMinute = intOf(['limits', 'perSenderPerMinute']);
  const senderPerDay = intOf(['limits', 'perSenderPerDay']);
  if (senderPerMinute < perMinute) {
    throw shapeError(
      `limits.perSenderPerMinute=${senderPerMinute} 比按 IP 的 unauthenticatedPerMinute=${perMinute} 还紧：` +
        '已证明身份的端点按设备地址计，这一档的意义是"跑飞保护"而不是反垃圾 —— 比匿名档还紧，' +
        '先被卡住的只会是自己人（A1 那次 7 条配对用例就是替这种用户红的）',
    );
  }
  const burst = intOf(['presence', 'burstWhenPending', 'intervalSeconds']);
  const slack = intOf(['limits', 'pollBurstSlack']);
  // 轮询侧额度是**推导**出来的，不是第四个凭空的数：提频 5 秒一次 ⇒ 12 次/分，
  // 再加 pollBurstSlack 份余量（提频与常态切换的那一分钟里，两种节奏会重叠计数）。
  const pollPerMinute = Math.ceil(60 / burst) + slack;
  if (perMinute < pollPerMinute) {
    throw shapeError(
      `limits.unauthenticatedPerMinute=${perMinute} 严于轮询推导额度（${pollPerMinute}）：` +
        '按 IP 计的端点额度只能当洪水闸 —— 卡紧它误伤的是「家里一次装四台设备」的诚实用户，' +
        '而攻击者换一个 IP 的成本是零。未认证写入的兜底是 limits.devicesMax 与面的总量闸门',
    );
  }
  return {
    controlKinds: new Set([...control, ...controlByIp]),
    // 与上面分开留一份：describeKind 要说清「为什么只能按 IP」—— 身份未证明 vs 验票在限流之后。
    controlKindsByIp: new Set(controlByIp),
    cadenceKinds: new Set(cadence),
    senderOnlyKinds: new Set(senderOnly),
    controlWindow: { perMinute, perDay },
    cadenceWindow: { perMinute: pollPerMinute },
    pollPerMinute,
    // A2：按**发送方设备地址**计的那两档（验签之后才记，见 senderquota.js）。
    // perSenderOnly 用契约里固定的一对数；cadenceGoverned 用从 presence 推导的数、日档不设。
    senderWindows: new Map([
      ...senderOnly.map((k) => [k, { perMinute: senderPerMinute, perDay: senderPerDay }]),
      ...cadence.map((k) => [k, { perMinute: pollPerMinute, perDay: null }]),
    ]),
  };
}

const contractWindows = windowsFor(contract);

function createFnthinkRateLimiter(maxRequests, overrideWindows, options = {}) {
  const max = Number(maxRequests);
  if (!Number.isFinite(max) || max <= 0) {
    throw new Error(
      'RATE_LIMIT_FNTHINK_MAX 必须是正整数（限流上限不许缺省成"不限"，也不许静默按 0 全拒）',
    );
  }
  // ⚠ [observe] 只给测试注入，缺省就是进程内那份告警环（A4）：告警与闸门必须读**同一个**计数器，
  //   另开一份计数就是第二份真值，表现是"已经超额了而告警说没事"。
  // ⚠ 同样在**构造期**取单例（与 senderquota.js 那条同因）：契约缺 alerts 段必须在这里抛，
  //   才能被 lib/app.js 的降级 catch 接住，而不是让每条请求变成 500。
  const tracker = sharedTracker();
  const observe = options.observe || ((event) => tracker.observe(event));
  // 第二份窗口只给测试注入用（日档 500 次不可能在单测里真打满）。
  // ⚠ 缺省仍然是**契约推导的那一份**：留一个"测试专用"的入口不等于生产能绕过它。
  const windows = overrideWindows || contractWindows;
  // T180：同一地址码 + 同一把公钥的重复 register 是幂等重放，不该吃日额度。
  // 这一判**只读请求体与设备表**，不替验签 —— 它只决定"这一次要不要记日档"，
  // 真正的身份仍由路由里的签名证明；谎称一台已登记设备只会让它自己按分钟档受限。
  const idempotentRegister = options.isIdempotentRegister || (() => false);
  const quotaWindowHeader = quotaWindowHeaderName(contract);
  /** key → { count, windowStart, expiresAt }；过期判定按**窗口结束**，不按固定 WINDOW_MS ——
   *  日档的窗口长度是 DAY_MS，用 2×分钟去扫会把日计数器在两分钟后当垃圾清掉。 */
  const counters = new Map();
  const warned = new Set();
  // B48：未登记种类的「第一次点名」去重集合（与 deny 那条「拦下」分开：两条信息不同）。
  const namedKinds = new Set();
  let namedKindsCapped = false;

  function deny(res, now, entry, spanMs, note, windowName) {
    // T187 片2：被限流是一等排障读数。层固定为 ip（本文件只管按 IP 的那两档），
    // 窗口只有 minute/day 两枚 —— 都是代码常量，不含任何请求内容。
    metrics.fnthink.ratelimitDenied.inc({ layer: 'ip', window: windowName || 'minute' });
    res.set('Retry-After', String(Math.ceil((spanMs - (now - entry.windowStart)) / 1000)));
    // T180：再把"哪一档"说出来。日档与分钟档的 Retry-After 都合法，但设备对前者的
    // 正确回答是"今日额度用完，明日恢复"，不是把 12 小时抄成倒计时。
    if (windowName) res.set(quotaWindowHeader, windowName);
    if (note && !warned.has(note)) {
      warned.add(note);
      // 没登记进任何名单的端点：按控制类（最紧的那把）量。B48 后「不在名单里」这件事在
      // **第一发**已由上游入口点名；这里补的是「真的被拦下」那一句 —— 两条信息不同，各自去重。
      console.warn(`[fnthink:ratelimit] 端点种类不在 limits 的名单里，已按控制类额度拦下：${note}`);
    }
    // 体是空的：契约里 `receipts` 那八个词全是**投递结论**，没有哪一个能表示"被限流"，
    // 而 `statusCodes` 已经把 429 这一档定义清楚了 —— 宁可不带 body，也不发明一个回执词。
    return res.status(statusCode(contract, 'rateLimited')).json({});
  }

  /// 取（必要时新建）一个窗口计数器。返回 null = 表已满且清不出空间 ⇒ 这一发不记账。
  ///
  /// [startAt] 只给日档用：窗口起点必须是**键里编的那个零点**，而不是首条请求的时刻 ——
  /// 否则 `Retry-After` 会报成「首条 + 24h」（B51，判据见 [dayWindowStart]）。分钟档与面闸门
  /// 仍是滚动窗口（键里不编时间），起点就是 `now`。
  function windowEntry(key, now, windowMs, startAt = now) {
    let entry = counters.get(key);
    if (entry && entry.expiresAt <= now) {
      counters.delete(key);
      entry = null;
    }
    if (!entry) {
      if (counters.size >= MAX_KEYS) {
        for (const [k, v] of counters) {
          if (v.expiresAt <= now) counters.delete(k);
        }
        if (counters.size >= MAX_KEYS) return null;
      }
      entry = { count: 0, windowStart: startAt, expiresAt: startAt + windowMs };
      counters.set(key, entry);
    }
    return entry;
  }

  const limiter = (req, res, next) => {
    const ip = store.getClientIp(req);
    const now = Date.now();
    // ⚠ 两处取路径的口径不同，都是有意的：
    //   · `kind` 喂 `req.path`（已被 Express 剥掉挂载前缀的 `/poll` / `/p/e_x/secret`）——
    //     `endpointKindOf` 认的是**任意位置的 `p` 段** + 尾段，剥前缀与带前缀两种形状都能
    //     算出同一个 kind（见它上面那段注释）。
    //   · 桶名喂 `req.originalUrl`（带 `/api/fnthink` 前缀的完整路径）—— `store.rateLimitBucket`
    //     判的是 `startsWith('/api/fnthink')`，喂剥掉前缀的 `req.path` 会让 fnthink 面的**每一条**
    //     路径都落进 `'static'` 桶（B47）。**今天无害**：`counters` 是本函数私有的 Map，与
    //     `store.js` 那套全局限流表不共用，而 fnthink 面所有路径又都落进同一个桶名 ⇒ 计数行为与
    //     「按面分桶」完全一样。但喂 `req.path` 时这行读起来像在按面分桶，一旦限流表与全局限流器
    //     共用就会与 `/`、`/public/...` 串桶。
    const kind = endpointKindOf(req.path);

    // 层 1：整个 fnthink 面按 IP 的总量闸门（原来那把，行为不变）。
    const faceKey = `${ip}:${store.rateLimitBucket(req.originalUrl)}`;
    const face = windowEntry(faceKey, now, WINDOW_MS);
    if (face) {
      face.count += 1;
      const overFace = face.count > max;
      // 层 1 的数字来自环境变量而不是契约，所以这里给它一个明确的 kind（FACE_KIND）：
      // 否则"一个 IP 扇出打一万个端点"与"某个端点被玩坏"在告警里长成同一个样子。
      observe({
        subjectKind: 'ip',
        subject: ip,
        kind: FACE_KIND,
        window: 'minute',
        count: face.count,
        limit: max,
        denied: overFace,
        at: now,
      });
      if (overFace) return deny(res, now, face, WINDOW_MS, null, 'minute');
    }

    // 已证明身份的端点（poll / ack / 配对三步 / message）一律**不在这层按 IP 记**：
    // 它们的主键是设备地址，计额点在验签之后（senderquota.js）。留在这里按 IP 记，
    // 反代之后"手机 + 手表 + 家里三台"共用一个源时先被卡住的是自己人 —— A1 那次 7 条红就是这个形状。
    if (windows.senderWindows.has(kind)) return next();
    // 端点形态同上，只是它连"设备地址"都没有：口令验完之后由 endpointintake 按端点计额度。
    // 在这里给它加一档 IP 专项限制，会把"一个 NAS 出口后面挂了三个端点"判成一个攻击者。
    if (kind === ENDPOINT_KIND) return next();

    const isControl = windows.controlKinds.has(kind);
    // 不在 limits 任何名单里的种类 ⇒ 按控制类量（宁可限紧），并留痕。
    const window = windows.controlWindow;
    const note = isControl ? null : kind;
    // B48：漏登记必须**第一次就**说出口。原来唯一那条 warn 挂在 deny 里，要先越过控制类
    // 额度（30/分钟）才会出现 ⇒ 一个偶尔被碰到的漏登记端点永远不点名。这里按 kind 去重，
    // 第一次请求即留痕（同一个 kind 只打一条，不随请求数刷屏）；集合给上限，因为 kind 取自
    // URL 尾段、攻击者能造出无限多个 —— 满额后只再打一条「不再逐条」，不静默。
    //
    // ⚠ 三处边界，都是有意的：
    //   · 去重集合按**进程生命周期**累计，重启复位 —— 日志去重不需要跨重启；
    //   · `has` 判断必须排在封顶判断**之前**：满额后一条「已点过名」的 kind 重复请求
    //     不该触发「点名已到上限」那条日志（它根本不是新种类）；
    //   · 这一支只对真正走到控制类计数的请求生效：被层 1 洪水闸拦下的那一发不会点名
    //     （它根本没进控制类计数），属边界。
    // 措辞是「不在 limits 的名单里」而不是「未登记」：Express 路由可能真实存在（如
    // `/stream`，B50），只是没被登记进契约那三档名单 —— 两种事实不能混成一句。
    if (note && !namedKinds.has(note)) {
      if (namedKinds.size < MAX_NAMED_KINDS) {
        namedKinds.add(note);
        console.warn(
          `[fnthink:ratelimit] 端点种类不在 limits 的名单里，已按控制类额度计（${window.perMinute}/分钟 · ` +
            `${window.perDay}/天）：${note}`,
        );
      } else if (!namedKindsCapped) {
        namedKindsCapped = true;
        console.warn(
          `[fnthink:ratelimit] 端点种类不在 limits 的名单里：点名已到上限（${MAX_NAMED_KINDS} 种），后续不再逐条留痕`,
        );
      }
    }

    const minuteKey = `${ip}:${kind}:m`;
    const minute = windowEntry(minuteKey, now, WINDOW_MS);
    if (minute) {
      minute.count += 1;
      const overMinute = minute.count > window.perMinute;
      observe({
        subjectKind: 'ip',
        subject: ip,
        kind,
        window: 'minute',
        count: minute.count,
        limit: window.perMinute,
        denied: overMinute,
        at: now,
      });
      if (overMinute) return deny(res, now, minute, WINDOW_MS, note, 'minute');
    }
    // 同一地址码 + 同一把公钥的重复登记：内容幂等，**不占日额度**（T180）。
    // 分钟档照记（上面那一段）：这条判据只看请求体自称的身份，不能被用来无限敲门。
    const repeatRegister = kind === 'register' && idempotentRegister(req);
    if (isControl && !repeatRegister) {
      // 日档把日期编进键里，换日自然换新计数器（旧键由过期清扫回收）。
      // ⚠ 窗口起点也取那个零点（B51）：键与终点必须是同一个时间点，否则 429 的 Retry-After
      //   会变成「首条 + 24h」——23:58 被拦的人被告知等 23.4 小时，而额度 92 秒后就恢复了。
      const dayKey = `${ip}:${kind}:d:${Math.floor(now / DAY_MS)}`;
      const day = windowEntry(dayKey, now, DAY_MS, dayWindowStart(now));
      if (day) {
        day.count += 1;
        const overDay = day.count > window.perDay;
        observe({
          subjectKind: 'ip',
          subject: ip,
          kind,
          window: 'day',
          count: day.count,
          limit: window.perDay,
          denied: overDay,
          at: now,
        });
        if (overDay) return deny(res, now, day, DAY_MS, null, 'day');
      }
    }
    next();
  };

  // 供守卫与测试读实际生效的口径（启动横幅也打这些数，别让人去猜 env 与契约谁生效）
  limiter.max = max;
  limiter.windows = windows;
  return limiter;
}

/// 给启动横幅与运维看的"这个端点受哪一档管"。它必须**由同一份 windows 说出来**，
/// 而不是在 server.js 里再抄一句"限流 N/分钟/每 IP" —— 三档各管不同端点之后，
/// 那句笼统的话对 /poll 和 /register 都是错的，而运维照着错的日志去调 env 只会更糟。
function describeKind(kind) {
  const sender = contractWindows.senderWindows.get(kind);
  if (sender) {
    const day = sender.perDay ? ` · ${sender.perDay}/天` : '（无日档）';
    const from = contractWindows.cadenceKinds.has(kind) ? '数字从 presence 节奏推导' : '契约固定值';
    return `按设备地址 ${sender.perMinute}/分钟${day}（${from}，验签后计）`;
  }
  if (contractWindows.controlKinds.has(kind)) {
    // B50：同一个「按 IP」有两种来由 —— 身份还没证明（register），或票/签名在限流之后
    // 才验（stream）。运维要能一眼看出自己该去动哪一头，所以两种说法分开。
    if (contractWindows.controlKindsByIp.has(kind)) {
      return `按 IP ${contractWindows.controlWindow.perMinute}/分钟 · ${contractWindows.controlWindow.perDay}/天（票/签名在限流之后才验，此刻拿不到设备地址）`;
    }
    return `按 IP ${contractWindows.controlWindow.perMinute}/分钟 · ${contractWindows.controlWindow.perDay}/天（身份未证明，只能按 IP）`;
  }
  // 第四类：端点形态。它不在上面任何一份名单里，因为"量谁"这件事对它来说是**端点**（一把口令），
  // 而计额的活归 endpointintake（验完口令之后）。横幅必须这么说，否则运维看到"未登记"会以为
  // 这一面漏配了，去动那个本该只管洪水的 RATE_LIMIT_FNTHINK_MAX。
  if (kind === ENDPOINT_KIND) {
    const quota = ((contract.endpoint || {}).ingress || {}).quota || {};
    if (!Number.isInteger(quota.perMinute) || !Number.isInteger(quota.perDay)) {
      return '按端点计（但契约没有 endpoint.ingress.quota ⇒ 端点收单那两条入口不会起来）';
    }
    return `按端点 ${quota.perMinute}/分钟 · ${quota.perDay}/天（口令验完后由端点收单计，不占 IP 那三档）`;
  }
  return `未登记 ⇒ 按最紧的一档（${contractWindows.controlWindow.perMinute}/分钟）拦下并留痕点名`;
}

module.exports = {
  createFnthinkRateLimiter,
  windowsFor,
  endpointKindOf,
  describeKind,
  // T180：按 IP 的那一档与按设备地址 / 按端点的那两档都要在 429 上说清「哪一档额度」。
  // 三处共用这一个取头名的函数，任何一处自己写一遍字面量都是第二份真值。
  quotaWindowHeaderName,
  MAX_KEYS,
  DAY_MS,
  // B51：日档窗口的起点（UTC 零点）。按 IP / 按端点 / 按设备地址三档共用这一个函数 ——
  // 三处各写一遍 `Math.floor(now / DAY_MS) * DAY_MS` 就是第二份真值，错一处只错一档。
  dayWindowStart,
  WINDOW_MS,
};
