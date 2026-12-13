/* @fnthink-file
 * @file        server/lib/fnthink/messagestore.js
 * @fileVersion 4
 * @version     v1.6.10
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

// 未送达消息的存储（T34-B）：投递状态机第一次有了能落地的地方。
//
// 这个模块存在的理由，是把三件本来会各写一遍的事收到一处：
//  ① **状态推进只能经由 delivery.advance()** —— 本文件里不出现任何状态名字面量
//     （有一条源码守卫逐字检查这一点）。写第二份 `if (state === 'queued')` 的后果不是难维护，
//     而是将来加一个可重发态时，这里不报错，只是那条状态永远取不到。
//  ② **正文只在盘上以密文存在**，且"进入终态 ⇒ 立刻删正文"由契约的 deleteBodyOn 决定
//     （不是由这里决定 —— 见 applyStep 里那行）。
//  ③ **每设备 pending 上限的溢出策略**：丢最旧 + 给每条被丢的补一条 dropped 回执，
//     绝不静默丢。
//
// ⚠ 本模块**不含任何 HTTP 路由**。收单与 poll 的入口在 §4 第 7 条 ① 那次公网面评审里一次开完；
// 现在这些函数没有调用方，这正是"先做内核、后开门"的形状。

'use strict';

const crypto = require('crypto');
const path = require('path');

const { DATA_DIR } = require('./table');
const { loadTable, saveTable } = require('./table');
const delivery = require('./delivery');
const { encryptBody, decryptBody } = require('./bodycrypto');
const metrics = require('../metrics');

const MESSAGE_FILE = path.join(DATA_DIR, 'fnthink_messages.json');

/// 与 delivery.js 的 `DAY_MS` 同值 —— 物理常量（一天有多长），不是策略；策略只在契约里。
const DAY_MS = 24 * 60 * 60 * 1000;

/// dedupe_id 只存摘要：它是发送方给的任意串，长度完全可能正好等于口令位数，
/// 而落盘闸门按值形状扫（那是防"顺手多存一个配对口令"的）—— 存摘要两头都干净：
/// 匹配照样成立，表里也永远不会有"像口令的值"。键名以 Digest 结尾是闸门认的形式。
function dedupeDigest(dedupeId) {
  if (!dedupeId) return '';
  return crypto.createHash('sha256').update(String(dedupeId), 'utf8').digest('hex');
}

function loadMessages() {
  return loadTable(MESSAGE_FILE, 'messages');
}

function saveMessages(table) {
  return saveTable(MESSAGE_FILE, 'messages', table);
}

/// 只从契约读，不写死：poll 能取走哪些状态、初态是哪个、"覆盖"允许发生在哪个状态。
function pollableStates(contract) {
  return contract.delivery.pollableStates;
}

function isPollable(contract, state) {
  return pollableStates(contract).includes(state);
}

/// 标题与正文一起装进同一个密信封 —— 分开存就是把标题明文留在盘上，
/// 而验证码、金额、姓名常常就在标题里。
function sealContent(contract, envKey, title, body, appName = '') {
  return encryptBody(
    contract,
    envKey,
    JSON.stringify({ t: title || '', b: body || '', a: appName || '' }),
  );
}

function openContent(contract, envKey, envelope) {
  const parsed = JSON.parse(decryptBody(contract, envKey, envelope));
  return {
    title: parsed.t || '',
    body: parsed.b || '',
    // T226：端点入口带来的来源应用名。不建列、不进日志，只封在同一个信封里。
    appName: typeof parsed.a === 'string' ? parsed.a : '',
  };
}

/// 管理面（T45 投递状态视图）能看到的一行。**逐字段挑，不许 spread**：
/// 一行的旁边就躺着 `body`（密信封）与 `dedupeIdDigest`（发送方给的任意串折成的摘要，
/// 是可离线爆破的靶子），一个 spread 就把 `privacy.auditStoresMetadataOnly` 从承诺变成运气。
/// 这也是端点那侧定过的同一条口径：摘要与明文都不出门。
///
/// `hasBody` 是**给运维看的体检项**，不是给协议用的字段：按契约每个终态都该已释放正文，
/// 所以"终态却有正文"就是那条不变量在真实数据上坏了的痕迹（单测证不了生产盘上没漏）。
///
/// `trail` 是投递时间线（T45 第二片）：`[]` 表示"这条什么都没走过"（一直在初态），
/// **`null` 表示这一行比留痕那一列更早** —— 两者在运维眼里不是同一句话，
/// 前者可以说"没重试过"，后者只能说"没有记录"。`trailDropped` 同理：悄悄裁与悄悄丢是同一个错。
function publicMessage(contract, message) {
  return {
    messageId: message.messageId,
    sender: message.sender || '',
    device: message.device || '',
    type: message.type || '',
    item: message.item || '',
    state: message.state,
    terminal: delivery.isTerminal(contract, message.state),
    attempts: message.attempts,
    queuedAt: message.queuedAt,
    updatedAt: message.updatedAt,
    // 到期的那一刻：视图上那句"最长保留 7 天"要么给时刻要么不给，不许只给天数让人自己加。
    expiresAt: delivery.retentionDeadline(contract, message.queuedAt),
    receipt: message.receipt || null,
    receiptSentAt: message.receiptSentAt || null,
    hasBody: message.body !== undefined,
    trail: Array.isArray(message.trail) ? message.trail : null,
    trailDropped: Number.isInteger(message.trailDropped) ? message.trailDropped : null,
  };
}

/// 这几个字段只能由状态机与本层写。调用方递进来的一律当"名单之外"丢掉 ——
/// 否则 `enqueue({... state: 'delivered'})` 就能绕过整张迁移表，而那条消息的正文
/// 会因为它"自称终态"而被立刻删掉：一个字段换来一次静默丢消息。
const MACHINE_OWNED = [
  'messageId',
  'state',
  'attempts',
  'queuedAt',
  'updatedAt',
  'body',
  'dedupeIdDigest',
  // 这两个也是机器写的：回执由状态机在哪一步产生、报没报过给发送端，都不是调用方能声明的。
  // 让调用方给 `receipt`，等于让它替服务端宣布"这条已经 dropped/delivered"。
  'receipt',
  'receiptSentAt',
  // 时间线同理：它记的是"状态机真的这么走过"，调用方能塞一条进去，视图就成了一台可写的话术。
  'trail',
  'trailDropped',
];

/// 留痕的界只能从契约读（写死一个数 = 改契约不动它，而那正是这条判据存在的理由）。
/// 缺这一档是**抛**而不是退回默认值：没界就是这条消息每 15 秒长一条，7 天四万条 ——
/// 无界的日志是攻击者驱动的存储（端点调用日志那处已经算过这笔账）。
function auditTrailConfig(contract) {
  const trail = ((contract || {}).retention || {}).auditTrail;
  const max = Number(trail && trail.maxPerMessage);
  if (!Number.isInteger(max) || max <= 0) {
    throw new Error(
      `retention.auditTrail.maxPerMessage 必须是正整数（实际 ${trail && trail.maxPerMessage}）：` +
        '投递时间线要么有界，要么就别记',
    );
  }
  return max;
}

/// 一次 poll 最多取走几条（契约 `clientEvents.poll.maxBatchPerPoll`，实测 50）。
///
/// ⚠ 这一格此前**只管回执与「我发起的配对」那一面**（`receiptsForSender` / `sentFor` 都被传了它），
///   消息这一面**根本没传** —— 而契约 `clientEvents.poll._maxBatchPerPollWhy` 写的是
///   「一次 poll 最多取走这么多条：设备离线七天积压到 200 条上限时，不设上限等于让它一次把
///   整段历史拉下来（响应体大小与设备侧渲染都会出问题）」，端侧 `receive_kernel.dart` 那句
///   「取满一整批 = 服务端按 `maxBatchPerPoll` 截断过」也是按这个前提写的（R42）。
///   缺这一格就**抛**、不退回默认值：不截断正是契约点名的那个形状。
function maxBatchPerPoll(contract) {
  const poll = ((contract || {}).clientEvents || {}).poll || {};
  const max = Number(poll.maxBatchPerPoll);
  if (!Number.isInteger(max) || max <= 0) {
    throw new Error(
      `clientEvents.poll.maxBatchPerPoll 必须是正整数（实际 ${poll.maxBatchPerPoll}）：` +
        '没有它就不截断，一次 poll 能把 pendingPerDeviceMax 整段取走',
    );
  }
  return max;
}

/// 落一条留痕。**只有真的推进了才记**（ignored 的那一步什么都没发生，记进去就是把网络噪声
/// 写成历史）；裁的是最旧的、留的是最近的，而**裁掉几条要留下计数** —— 悄悄裁与悄悄丢
/// 在运维眼里是同一个错。
function appendTrail(contract, message, step, now) {
  const max = auditTrailConfig(contract);
  const entries = Array.isArray(message.trail) ? message.trail.slice() : [];
  entries.push({ state: step.state, at: now, event: step.event });
  const overflow = entries.length - max;
  message.trailDropped =
    (Number.isInteger(message.trailDropped) ? message.trailDropped : 0) +
    (overflow > 0 ? overflow : 0);
  message.trail = overflow > 0 ? entries.slice(overflow) : entries;
}

/// 这几个是**输入**而不是存储字段：标题与应用名被装进密信封、dedupe_id 被折成摘要。
/// 把它们算进 droppedFields 会让调用方以为"我给的字段被扔了"，其实是被换了个形式存。
const CONSUMED = ['title', 'dedupeId', 'appName'];

/// 白名单裁剪：名单之外的入参一律丢弃。
/// 「只保留必要字段」没有名单就只是一句愿望，所以名单在契约 `retention.storedFields` 里。
function pickStoredFields(contract, input) {
  const allowed = contract.retention.storedFields.filter((f) => !MACHINE_OWNED.includes(f));
  const out = {};
  const dropped = [];
  for (const [key, value] of Object.entries(input)) {
    if (value === undefined) continue; // 没给值 = 缺省，不是"多给了字段"
    if (!allowed.includes(key)) {
      if (!CONSUMED.includes(key)) dropped.push(key);
      continue;
    }
    out[key] = value;
  }
  return { node: out, dropped };
}

function pendingCountFor(contract, messages, device) {
  return Object.values(messages).filter((m) => m.device === device && isPollable(contract, m.state))
    .length;
}

/// T219：**已经交到设备手上、还没等到 ack** 的条数（正常就是 `delivering`）。
///
/// 与 [pendingCountFor] 刻意分开：那个数是「还能再塞几条」的挤位判据（`pendingPerDeviceMax`），
/// 只数可投状态；一旦把 delivering 也算进去，挤位会把"刚到设备手里"的那条当成积压，
/// 于是新消息被挤成 `waiting_online`。这个数是**客户端该不该继续等**的判据：
/// `pending=0` 但 `inflight>0` 意味着"这台设备手上还有货没确认"，那时睡满兜底档
/// 等于把一次丢唤醒放大成整个兜底间隔。
function inflightCountFor(contract, messages, device) {
  return Object.values(messages).filter(
    (m) =>
      m.device === device &&
      !isPollable(contract, m.state) &&
      !delivery.isTerminal(contract, m.state),
  ).length;
}

/// 落一条状态机推进的结果。**删正文这件事只在这里发生**，判据取自契约表（advance 带回来的）。
function applyStep(contract, messages, message, step, now) {
  message.state = step.state;
  message.attempts = step.attempts;
  // 回执由**状态机**产生并留在这里（不是由路由另写一份 state→receipt 映射）。
  // 忽略步不覆盖：`ignored` 意味着什么都没发生，把上一次的回执擦掉就是丢账。
  if (step.receipt) message.receipt = step.receipt;
  if (step.ignored) {
    // ⚠ 这一支对**时间线**是纵深防御，不是唯一那道闸：ack 那一路的忽略步在 `advanceMessage`
    //   开头就返回了，根本到不了这里（反证 TL1 因此红不了，2026-09-29 实测）。
    //   今日真能走到这一支的只有 `evictOverflow` 里"在飞的那条挤不掉"那一次。
    //   留痕不记 ignored 步这条判据由 `advanceMessage` 那条返回钉住（用例：被忽略的那一步不进时间线）。
    messages[message.messageId] = message;
    return step;
  }
  // 留痕排在擦正文之前：记的是"这一步发生了什么"，与正文走不走无关
  appendTrail(contract, message, step, now);
  if (step.deleteBody) {
    // 记录本身留着（审计只要元数据：privacy.auditStoresMetadataOnly），正文必须走。
    delete message.body;
  }
  message.updatedAt = now;
  // T187 片2：这一步真的改了状态 ⇒ 记一次迁移。标签只放契约状态名（封闭词表）。
  // ignored 分支在上面已经返回，所以这里不会把"迟到的 ack"记成一次迁移。
  metrics.fnthink.deliveryTransitions.inc({ to: step.state });
  messages[message.messageId] = message;
  return step;
}

/// 回执账：把"我发出去、且已经到了终态"的消息回给发送端。
///
/// 三条判据都得在这里，而不是在路由里：
///  ① 只回**终态**（非终态还没有结论，回出去就是谎报）；
///  ② 只回**没报过**的（`receiptSentAt` 一置，同一条回执不会每次 poll 重复刷屏）；
///  ③ 正文已经按契约删掉了，回执照样发得出 ——「送达了没有」是元数据，不是内容。
function receiptsForSender(contract, messages, sender, now, limit) {
  if (!sender) return [];
  const mine = Object.values(messages)
    .filter(
      (m) =>
        m.sender === sender &&
        delivery.isTerminal(contract, m.state) &&
        m.receipt &&
        !m.receiptSentAt,
    )
    .sort(
      (a, b) => (a.updatedAt || 0) - (b.updatedAt || 0) || (a.messageId < b.messageId ? -1 : 1),
    );
  const out = mine.slice(0, Math.max(0, Number(limit) || 0));
  for (const m of out) {
    m.receiptSentAt = now;
    messages[m.messageId] = m;
  }
  // T105 片③：回执还带上「对面收下那一刻」（终态迁移的 `updatedAt`）——
  // 发送侧那一栏从此答得了「它什么时候收到的」，而不只是「有没有收到」。
  // 0 = 旧记录没记过时刻（宁可不给，也不拿当下时间凑一个）。
  return out.map((m) => ({
    messageId: m.messageId,
    target: m.device,
    receipt: m.receipt,
    at: m.updatedAt || 0,
  }));
}

/**
 * 收单：加密正文、按 dedupe_id 覆盖或新增、按每设备上限挤位。
 *
 * 返回 `{action, message, evicted, droppedFields}`（action 是**这次入队做了什么**，与投递状态无关）：
 * - `new`       新增一条
 * - `refreshed` 同 dedupe_id 且仍在"可覆盖"那一态 ⇒ 换一份新正文，不新增记录
 * - `duplicate` 同 dedupe_id 但已经发出去了 ⇒ 判重，不覆盖（否则同一条通知提醒两次）
 * `evicted` 是被上限挤掉的条目（每条都带 `dropped` 回执，调用方要把它回给发送端）。
 */
function enqueue(contract, messages, input, now, envKey) {
  const device = String(input.device || '');
  if (!device) throw new Error('消息必须归属一台设备（device）才能排队');
  const dedupeId =
    input.dedupeId === undefined || input.dedupeId === null ? '' : String(input.dedupeId);
  const refreshWhile = contract.privacy.dedupeRefreshWhile;
  // B42：终态行按契约 `privacy.dedupeDuplicateOn` 参与匹配（默认只有 `delivered` —— 投成的
  // 那条不该被同一事件再提醒一次；`expired` / `dropped` 是「没投成」，允许重发）。
  // ⚠ 名单来自契约：在这里写死任何一个终态名都是第二份判据。
  const duplicateOn = ((contract || {}).privacy || {}).dedupeDuplicateOn || [];

  // B43：去重**按发送方分组**（契约 `privacy.dedupeGroupBy = 'sender'`）。不加这一格时，
  // A 发一条 `queued`（dedupeId 可猜），B（另一台已配对设备）用同一个 dedupeId 发同一台 ⇒
  // 命中 A 那行、`refreshed` 覆盖掉 A 的正文与 `sender` —— A 的那条不会再被投递、
  // 回执也回不到 A 手里。`dedupeId` 本身还是顶层未签名字段（协议形状，这一条不改），
  // 但至少它只在自己这一格里生效。分组方式读契约，不在这里写死。
  const sender = String(input.sender || '');
  const groupBySender = ((contract || {}).privacy || {}).dedupeGroupBy === 'sender';

  if (dedupeId) {
    const digest = dedupeDigest(dedupeId);
    const existing = Object.values(messages).find(
      (m) =>
        m.device === device &&
        (!groupBySender || String(m.sender || '') === sender) &&
        m.dedupeIdDigest === digest &&
        (!delivery.isTerminal(contract, m.state) || duplicateOn.includes(m.state)),
    );
    if (existing) {
      if (existing.state !== refreshWhile) {
        return {
          action: 'duplicate',
          message: existing,
          evicted: [],
          droppedFields: [],
          evictionBlocked: 0,
        };
      }
      const { node, dropped } = pickStoredFields(contract, input);
      // P2-6：覆盖＝整条正文换成后一条（不是追加）。同 dedupeId 在 queued 期间连发，
      // 盘上只留最后一份，前一条既不留在盘上、也不会补发；要逐条保留必须自带唯一
      // dedupeId。端点响应 action=refreshed 就是给调用方看的"前一条正文已被替换"。
      Object.assign(existing, node);
      existing.body = sealContent(contract, envKey, input.title, input.body, input.appName);
      existing.queuedAt = now;
      existing.updatedAt = now;
      messages[existing.messageId] = existing;
      return {
        action: 'refreshed',
        message: existing,
        evicted: [],
        droppedFields: dropped,
        evictionBlocked: 0,
      };
    }
  }

  const { node, dropped } = pickStoredFields(contract, input);
  const message = {
    ...node,
    // 不接受调用方给的 id：那等于让对端决定主键（覆盖别人的消息）。
    // 前缀 `m_` 不是装饰 —— 落盘闸门按"值长得像不像口令"扫，裸 UUID 去掉连字符正好
    // 等于端点口令的 32 位，会被自己的闸门拦下（这条是被测试逮到的）。
    messageId: 'm_' + crypto.randomBytes(12).toString('hex'),
    device,
    // 没有 dedupe_id 就**不写这个键**，而不是写一个空串：落盘那道闸门要求任何 `*Digest` 都是
    // 64 位十六进制摘要，空串过不去 ⇒ "不带 dedupe_id 的消息根本存不进来"。
    // 这个缺陷是 #126 接上 HTTP 才现形的：此前的用例每条都带了 dedupeId，于是 161 例全绿
    // 却一条也没测到最常见的形状。
    ...(dedupeId ? { dedupeIdDigest: dedupeDigest(dedupeId) } : {}),
    state: contract.delivery.initialState,
    attempts: 0,
    queuedAt: now,
    updatedAt: now,
    // 空白时间线，不是一条"已排队"的留痕：留痕记的是**状态机走过的那一步**，
    // 而刚入队的这条什么都没走过（"排队中"这件事由 `state` + `queuedAt` 说，不必再记一遍）。
    // 反过来，早于这一片的旧行**没有这个键** ⇒ 读口给出 null，视图就能说清"这条没有留痕"
    // 与"这条留痕是空的"是两件事。
    trail: [],
    trailDropped: 0,
    body: sealContent(contract, envKey, input.title, input.body, input.appName),
  };

  messages[message.messageId] = message;
  const { evicted, blocked } = evictOverflow(contract, messages, device, now);
  return { action: 'new', message, evicted, droppedFields: dropped, evictionBlocked: blocked };
}

/// 每设备 pending 上限：**丢最旧**，每条都走一遍状态机（于是它也按契约释放正文）。
/// 挤位不是"删一行"，是一次 `evicted` 事件 —— 差别就在于被挤的那条会留下 dropped 回执。
///
/// ⚠ 候选**只有"还没发出去的"那一档**（契约 `delivery.initialState`），不是"所有可投递的"：
///   `waiting_online` 遇 `evicted` 在迁移表里是 ignored（已经在飞的那条等它的 ack），
///   老实现把两类混在一起挑，于是最旧那条往往正是 in-flight 的 ⇒ 三件坏事同时发生：
///   ① 它照样被 push 进 `evicted` 并回一条 `dropped` 回执 —— 发送端被告知"已丢"，
///      而那条其实还挂在表里等着补发，之后同一个 `message_id` 又能收到一条 `delivered`
///      （一次谎报与一次静默丢，在"不静默丢"这条不变量上是同一个反面）；
///   ② 这一次 ignored 照样扣掉一个挤位预算 ⇒ 上限根本没腾出来，表可以长期超 `pendingPerDeviceMax`；
///   ③ 挤位看起来"成功"（evicted 非空），谁都不会去查。
///   代价要说明白：这样一来上限**管不住**堆了几百条 `waiting_online` 的设备（那些只能等自己的
///   ack 或 `ttl_elapsed`）。`evictionBlocked` 就是把这件事留在响应里而不是留在猜里。
function evictOverflow(contract, messages, device, now) {
  const max = contract.retention.pendingPerDeviceMax;
  const receipts = delivery.evictionReceipts(contract);
  const initial = delivery.initialState(contract);
  const evicted = [];
  let over = pendingCountFor(contract, messages, device) - max;
  while (over > 0) {
    const oldest = Object.values(messages)
      .filter((m) => m.device === device && m.state === initial)
      .sort((a, b) => a.queuedAt - b.queuedAt || (a.messageId < b.messageId ? -1 : 1))[0];
    if (!oldest) break;
    const step = delivery.advance(contract, {
      state: oldest.state,
      event: 'evicted',
      attempts: oldest.attempts,
    });
    // 只挤得动"真的动了"的那一条：ignored 一步既不删行也不腾地方，扣预算就是装样子。
    // ⚠ 这一行今日**不可单独观察**（候选已被上面那道初态筛限定，`evicted` 对初态永远不 ignored）；
    //    反证 TD2 因此红不了，按假绿登记 —— 它防的是将来往迁移表加一条 `waiting_online → dropped`
    //    之类的边（那时候选与迁移会各自变化），属纵深防御，不是没用。
    if (step.ignored) break;
    applyStep(contract, messages, oldest, step, now);
    evicted.push({ messageId: oldest.messageId, receipt: step.receipt || receipts[0] });
    over -= 1;
  }
  // 留在表里的那些"可投递但挤不动"的（在飞 / 等对端上线），按定义就是没腾出来的额度。
  const blocked = pendingCountFor(contract, messages, device) - max;
  return { evicted, blocked: blocked > 0 ? blocked : 0 };
}

/// 状态机推进的唯一入口（ack、超时、到期都走这里）。
function advanceMessage(contract, messages, messageId, event, options) {
  const message = messages[messageId];
  if (!message) throw new Error(`没有这条消息：${messageId}`);
  const opts = options || {};
  const step = delivery.advance(contract, {
    state: message.state,
    event,
    attempts: message.attempts,
    hasBackupChannel: opts.hasBackupChannel === true,
  });
  if (step.ignored) {
    // 迟到的 ack / 重复的事件：什么都不动（连 updatedAt 都不动，否则审计时间线会被噪声填满）
    return { step, message };
  }
  applyStep(contract, messages, message, step, opts.now || Date.now());
  return { step, message };
}

/// poll 取货：按排队顺序把可投递的条目交给设备。
///
/// "该不该把这条交出去"不靠比较状态名，靠**推进结果**：dispatch / peer_online 成功时
/// 尝试数一定 +1（见 delivery 的迁移语义），所以"尝试数变了没有"就是"发出去了没有"。
///
/// ⚠ 一次最多交 `clientEvents.poll.maxBatchPerPoll` 条（R42）：契约 `_maxBatchPerPollWhy`
///   点名的形状是「设备离线七天积压到 200 条，一次把整段历史拉下来」—— 实测 200 条 ×
///   每条 400 字正文时 messages 数组约 258 KiB，而响应侧没有 `requestBodyMaxBytes` 那一格兜着。
///   剩下的一条都不动（既不推进、也不进 `taken`），它们仍留在可投递状态里，
///   响应里的 `pending` 就是「后面还有货」的信号 —— 端侧 `receive_kernel.dart` 正是按
///   `pending > 0 || messages.length >= maxBatchPerPoll` 提频的，两条判据指向同一件事。
function dispatchForDevice(contract, messages, device, now) {
  const taken = [];
  const skipped = [];
  const initial = contract.delivery.initialState;
  const maxBatch = maxBatchPerPoll(contract);
  const candidates = Object.values(messages)
    .filter((m) => m.device === device && isPollable(contract, m.state))
    .sort((a, b) => a.queuedAt - b.queuedAt || (a.messageId < b.messageId ? -1 : 1));
  for (const message of candidates) {
    // 取满就停：再往下推会把「没交给设备」的消息写成 delivering，那正是这条链最贵的错法。
    if (taken.length >= maxBatch) break;
    if (!message.body) {
      // 可投递的状态却没有正文 = 不变量被破坏（比如某处把正文提前删了）。
      // **在推进之前**就抛：否则状态已经改了一半，而调用方因为异常不会落盘。
      throw new Error(
        `消息 ${message.messageId} 处于可投递状态却没有正文（不变量被破坏，拒绝下发空内容）`,
      );
    }
    const event = message.state === initial ? 'dispatch' : 'peer_online';
    const before = message.attempts;
    const step = delivery.advance(contract, {
      state: message.state,
      event,
      attempts: message.attempts,
    });
    applyStep(contract, messages, message, step, now);
    if (step.ignored || step.attempts === before) {
      skipped.push({ messageId: message.messageId, reason: step.ignored || 'not-dispatched' });
      continue;
    }
    taken.push({ messageId: message.messageId, type: message.type, item: message.item });
  }
  return { taken, skipped };
}

/// poll 顺带扫一遍「取走了没等到 ack」的那些条：过了契约那一档就按 `no_ack` 推进
/// （回到 queued 还有预算就重发；预算用完转 waiting_online）。
///
/// 必须在 `dispatchForDevice` **之前**调：这条一推回 queued，同一轮的 dispatch 就能把它
/// 再发出去 —— 晚一步就等于再多等一个 cadence，而"取走了却没人再发"正是这一档要消灭的形状。
/// 判据（哪一档算超时、是不是在 delivering）全在 delivery.js，两半共读契约那一把尺。
function requeueUnackedStale(contract, messages, device, now) {
  const requeued = [];
  for (const message of Object.values(messages)) {
    if (message.device !== device) continue;
    if (!delivery.isAckOverdue(contract, message, now)) continue;
    // 推进仍走 advanceMessage 这一个咽喉：这一档唯一能做的事就是 no_ack，
    // 直接调 advance 就等于在这层再造第二个入口。
    const { step, message: moved } = advanceMessage(
      contract,
      messages,
      message.messageId,
      'no_ack',
      {
        now,
      },
    );
    if (step.ignored) continue;
    requeued.push({ messageId: moved.messageId, state: step.state, receipt: step.receipt });
  }
  return requeued;
}

/// T217-A：把「本轮 poll 已经交给设备、但响应没写完」的那批退回。
///
/// 只退**本轮自己取走**的 id，且只退仍属于这台设备、仍在 delivering 的那些；
/// 推进仍走 `advanceMessage(no_ack)` 这一个咽喉（不直接改 state）。
function requeueDispatched(contract, messages, device, messageIds, now) {
  const requeued = [];
  for (const messageId of messageIds || []) {
    const message = messages[messageId];
    if (!message || message.device !== device) continue;
    const { step, message: moved } = advanceMessage(contract, messages, messageId, 'no_ack', {
      now,
    });
    if (step.ignored) continue;
    requeued.push({ messageId: moved.messageId, state: step.state });
  }
  return requeued;
}

/// 「写完了、但连接在极短窗口里就断了」的快速退回窗口（T219）。见 [requeueOnAbortedResponse]。
///
/// 2 秒是量出来的：同城 4G / WiFi 下一条 poll 响应（几 KB）写进内核缓冲后，客户端真正收到
/// 在几十毫秒内；真收到之后它会立刻发 ack（`delivering` → `delivered`），退回落空。
/// 因此"写完 ≤2s 就 close 且这些消息还停在 delivering"几乎只有一种解释：**这批字节没落地**。
const FAST_RETURN_WINDOW_MS = 2000;

/// 「响应已完整写出、但 5 秒内没等到 ack」时由路由侧主动退回的回收窗。
///
/// 与 [FAST_RETURN_WINDOW_MS] 是**同一条证据链上的两个时刻**，不是两套判据：
/// 2 秒那一格看的是**连接**（写完之后连接在极短窗口里就断了 ⇒ 这批字节很可能没落地），
/// 5 秒这一格看的是 **ack**（字节明明落地了，设备却一直不报 ⇒ 那条消息卡在 `delivering`）。
///
/// 为什么必须有它：退回原本只由两条路负责 —— close 处理器（连接断了）与
/// [requeueUnackedStale]（poll 时顺手扫，60s/180s 两档）。后者**只在 poll 进来时才跑**，
/// 于是「取走了、ack 丢了、但连接一直好好的」这一档的延迟 = 客户端下一发 poll 什么时候来。
/// 2026-12-12 的现场量出来是 **76.8 秒**（60s 短窗是地板不是原因：真正的地板是"下一发 poll"）。
///
/// 5 秒的依据：实测 ack 延迟 0.27~0.66s（当天 25 条里 24 条）；服务端是 hold **结束后**才
/// `res.status(200).json(...)`，响应头与 body 一起写、body 是单批上限内的单个 JSON（KB 级），
/// 所以"写完 5 秒还没 ack"几乎只有一种解释：设备这一发没把消息落库。
///
/// ⚠ 只对「响应已完整写出」那一档生效，且只在路由侧真的交给了设备货（`lastTaken.length > 0`）
/// 时才 arm —— 空闲 poll 零开销。定时器随进程重启丢失，长窗（`requeueUnackedStale`）仍是兜底。
///
/// 退回走的是同一条咽喉 `advanceMessage(no_ack)`（见 [requeueDispatched]）：仍停在 `delivering`
/// 的才会动，已 ack 成 `delivered` 的、已被 close 处理器退回 `queued` 的都会被 `ignored` 跳过，
/// 因此与现有两条退回路径**幂等共存**。`delivering` 不在契约的 `pollableStates` 里
/// （只有 `queued` / `waiting_online`），所以到点时看到的必然是**同一次**投递，不存在
/// "把一个刚开始的新尝试误退回去"。
const RESPONSE_WRITTEN_ACK_WINDOW_MS = 5000;

/// 响应已经完整写出（`res.writableFinished === true`）时的退回判据。
///
/// 历史（T217-A）：写完了就**不退回** —— 那个边界之后的丢失交给回收窗（180 秒）负责。
/// 但 2026-11-28 的现场把这条的代价量出来了：服务端在 `writableFinished` 之后不退回，
/// 而客户端可能根本没收到这批字节（连接被边缘节点/网络切换掐掉），于是那条消息要等满
/// `delivery.ackDeadlineSeconds=180` 才会被 `requeueUnackedStale` 扫回队列 —— 用户看到的是 184 秒。
///
/// 现在多给一组证据位 `opts`（由路由侧从请求/响应上取）：
///  - `respondedAt`：响应 `finish` 的时刻。只有「finish 之后 ≤ [FAST_RETURN_WINDOW_MS] 内就 close」
///    才算"可能没落地"；不给 / 超窗 ⇒ 与历史完全一致（一个都不退）。
///  - `connectionClose`：请求头声明了 `Connection: close`。那种客户端本来就说好"这一发完就关"，
///    它随后的 close 是**干净收场**，不能当证据 —— 否则每一个"用完即关"的客户端都会让
///    每条消息被重发一遍（supertest 那一批用例正是这种客户端）。
///
/// 退回走的是同一条咽喉 `advanceMessage(no_ack)`：仍停在 `delivering` 的才会动，
/// 已经 ack 成 `delivered`、或已被别的路径退回 `queued` 的都会被 `ignored` 跳过。
/// 重复投递的代价是有界的：客户端按 messageId 去重（`duplicate` 分支）并补一次 ack。
/// 「这一批字节可能没落地」的唯一判据（T219）：消息那一半与回执那一半共用这一份。
///
/// 两半都在**响应写出之前**就把账落了盘（消息进 `delivering`、回执置 `receiptSentAt`），
/// 所以判断"客户端到底有没有收到"只能靠响应对象与路由侧给的证据位；写成两份实现的话，
/// 日后只改一处就会出现"消息退了、回执没退"的半截状态。
function wroteThenClosedEarly(res, now, opts) {
  if (!res) return false;
  if (!res.writableFinished) return true;
  const evidence = opts || {};
  if (evidence.connectionClose === true) return false;
  const respondedAt = evidence.respondedAt;
  if (typeof respondedAt !== 'number') return false;
  const since = now - respondedAt;
  return since >= 0 && since <= FAST_RETURN_WINDOW_MS;
}

function requeueOnAbortedResponse(contract, messages, device, messageIds, res, now, opts) {
  if (!wroteThenClosedEarly(res, now, opts)) return [];
  return requeueDispatched(contract, messages, device, messageIds, now);
}

/// T217-A 的回执半（P1-4）：把「本轮 poll 已经交给发送端、但响应没写完」的回执退回。
///
/// 与消息那一半是同一个道理，也同样只在本轮自己交出去的那批上动手：
/// [receiptsForSender] 在响应**写出之前**就把 `receiptSentAt` 落了盘，响应中途断掉时
/// 发送端一条都没收到，而服务端认为"报过了" ⇒ 那条回执再也不会出现 —— 发送端历史
/// 永远停在「已推送到服务器·待目标设备上线」，而对面其实早已收下。
///
/// ⚠ 只清 `receiptSentAt`（回到"没报过"那一态），**不动** `receipt` / `state` /
/// `updatedAt`：后三者是状态机的账，「报没报给发送端」与「对面什么时候收下的」
/// 是两件事，混在一起会让 T105 那个 `at` 变成"最后一次重报的时刻"。
function unmarkReceiptsSent(contract, messages, sender, messageIds) {
  const reverted = [];
  for (const messageId of messageIds || []) {
    const message = messages[messageId];
    if (!message || message.sender !== sender) continue;
    if (!delivery.isTerminal(contract, message.state)) continue;
    if (!message.receiptSentAt) continue;
    delete message.receiptSentAt;
    reverted.push(messageId);
  }
  return reverted;
}

/// 响应已经完整写出时不退回回执（与 [requeueOnAbortedResponse] 同一道边界）。
///
/// T219：写完之后 ≤2s 就断的那一档同样要退。回执与消息是**同一发响应里的两半**，
/// 字节没落地时发送端一条回执也收不到，而 `receiptSentAt` 早在写出之前就落了盘 —
/// 只修消息那一半，用户看得见的那一行仍是「待目标设备上线」。
function unmarkReceiptsOnAbortedResponse(contract, messages, sender, messageIds, res, now, opts) {
  if (!wroteThenClosedEarly(res, now, opts)) return [];
  return unmarkReceiptsSent(contract, messages, sender, messageIds);
}

/// 到期扫描：非终态且超过 maxRetentionDays 的全部走一遍 `ttl_elapsed`。
/// 由路由侧在 poll 时顺手跑（服务端不主动探测设备），所以它必须是幂等的。
function expireDueMessages(contract, messages, now) {
  const expired = [];
  for (const message of Object.values(messages)) {
    if (delivery.isTerminal(contract, message.state)) continue;
    if (!delivery.isExpired(contract, message.queuedAt, now)) continue;
    const step = delivery.advance(contract, {
      state: message.state,
      event: 'ttl_elapsed',
      attempts: message.attempts,
    });
    applyStep(contract, messages, message, step, now);
    if (!step.ignored) expired.push({ messageId: message.messageId, receipt: step.receipt });
  }
  return { expired };
}

/// B41：终态行的保留期（天）。**只有一个作者**：契约 `retention.metadataRetentionDays`
/// （默认 30）；部署者可用环境变量 `FNTHINK_METADATA_RETENTION_DAYS` 覆盖（自建服务的部署者
/// 就是用户本人）—— `0` / 负数 / 非数字 = **不清理**，缺省 = 用契约那一格。
function metadataRetentionDays(contract) {
  const raw = process.env.FNTHINK_METADATA_RETENTION_DAYS;
  const override = raw === undefined || String(raw).trim() === '' ? NaN : Number(raw);
  const days = Number.isFinite(override)
    ? override
    : Number(((contract || {}).retention || {}).metadataRetentionDays);
  return Number.isFinite(days) && days > 0 ? days : 0;
}

/// B41：终态行滚动清理。`maxRetentionDays` 只管**正文**，而元数据此前**没有任何保留期** ——
/// 全仓没有一处删除消息行，于是表无限增长，而 `saveMessages` 每轮 poll、每条 ack 都要整表
/// 重写（实测 5000 条终态行 = 2.1 MB ⇒ 每个请求重写 2 MB）。
///
/// ⚠ 只删**终态**行：在飞的那几条（`queued` / `delivering` / `waiting_online`）一条都不动 ——
///   删一条在飞的就等于替发送方宣布「这条没发过」，正是本仓反复在防的那种静默丢。
/// ⚠ 终态时刻取 `updatedAt`（终态行不再推进，它就是进入终态的那一刻）。**缺这个键的旧行不动**
///   —— 拿不到时刻就判不了过期，猜一个等于替它决定何时消失。
/// 调用点必须在**回执取走之后、写盘之前**（`routes.js` 的 poll）：反过来会删掉本轮刚标记
/// `receiptSentAt`、还没随响应交出去的那几条回执。
function pruneTerminalMessages(contract, messages, now) {
  const days = metadataRetentionDays(contract);
  if (days <= 0) return { pruned: [] };
  const span = days * DAY_MS;
  const pruned = [];
  for (const message of Object.values(messages)) {
    if (!delivery.isTerminal(contract, message.state)) continue;
    const at = Number(message.updatedAt);
    if (!Number.isFinite(at)) continue;
    if (now - at < span) continue;
    delete messages[message.messageId];
    pruned.push(message.messageId);
  }
  return { pruned };
}

module.exports = {
  MESSAGE_FILE,
  FAST_RETURN_WINDOW_MS,
  RESPONSE_WRITTEN_ACK_WINDOW_MS,
  advanceMessage,
  evictOverflow,
  dedupeDigest,
  decryptBodyFor: openContent,
  dispatchForDevice,
  enqueue,
  expireDueMessages,
  loadMessages,
  metadataRetentionDays,
  pendingCountFor,
  inflightCountFor,
  pruneTerminalMessages,
  publicMessage,
  receiptsForSender,
  requeueDispatched,
  requeueOnAbortedResponse,
  requeueUnackedStale,
  saveMessages,
  unmarkReceiptsOnAbortedResponse,
  unmarkReceiptsSent,
};
