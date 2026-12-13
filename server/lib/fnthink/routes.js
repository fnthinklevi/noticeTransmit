/* @fnthink-file
 * @file        server/lib/fnthink/routes.js
 * @fileVersion 13
 * @version     v1.6.10
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

// 幻念推送的 HTTP 入口（#126）：本项目**第一个面向公网的写入面**。
//
// 这个文件刻意只做四件事，判据一律不掺进来：
//  ① 把请求体里**契约承认的字段**挑出来（多余的键一概不看，也不回显）；
//  ② 把裁决交给已有的纯函数（`verify.acceptIncoming` / `events.authorizeClientEvent` /
//     `messagestore.*`），它们各自带着自己的双端向量与用例；
//  ③ 状态码一律取自契约 `statusCodes`（本文件不出现 4xx 字面量，有源码守卫钉住）；
//  ④ 失败响应**只带一个 receipt 字段**：`reason` 只进内存留痕，绝不出现在响应里
//     —— 否则这三个入口合起来就是一台"哪些地址码存在 / 哪一步没过"的探针。
//
// 三条要写在文件头上的取舍：
// ⚠ **ENCRYPTION_KEY 缺失 ⇒ 收单 500**：不退回明文、也不"先收下回头再补"
//    （契约 `retention.bodyAtRest.refuseWithoutKey=true`；本仓 TOTP 那条"没密钥就存明文"的取舍不外溢）。
// ⚠ 这几个端点豁免 IP 封锁（豁免表在 `store.ipBlockExempt`，与 `/api/version` 同一处）：
//    封锁按 IP 记账，NAT / 反代后的共享出口会让一次误封把一整片设备集体失联，
//    而这里的凭证本来是签名与短期配对口令，不靠封 IP 保护。
// ⚠ **公网面的开口从这个文件起分成两层**：`/message`、`/poll`、`/ack` 只接受**已在设备表里**的
//    签名者，而 `/register`、`/pair-arm`、`/pair` 这三条把口子开到了"还没有配对关系"的那一侧。
//    其中 `/register` 是全协议唯一一类**提交者还没有身份**的写入面（它自带公钥，证明的是私钥持有），
//    所以它多带了三道别处没有的闸门：按 IP 的独立额度（在 app.js 那层）、
//    设备表上限（契约 `limits.devicesMax`，到顶只拒新的、绝不覆盖已有记录）、
//    以及"公钥形状不对"与"签名不对"同形（否则这条入口就是一台枚举器）。
// ⚠ **配对在这里只到"待确认"为止**：`/pair` 成功 = 表里多一条 pending 请求，A 下一次 poll 能看见它。
//    服务端从不把任何设备写进任何人的白名单（契约 `pairing.autoApprove=false`），
//    确认那一步要 A 自己签一条 pairConfirm —— 那是第三片，没有它之前配不上对是**预期行为**，不是坏了。

'use strict';

const express = require('express');

const metrics = require('../metrics');
const { asyncHandler } = require('../middleware');
const {
  loadContract,
  assertSupported,
  statusCode,
  canonicalOrder,
  shapeError,
  versionEchoSpec,
  compareClientContractVersion,
  carriesClientContractVersion,
} = require('./contract');
const { alphabetFromContract, normalize } = require('./credentials');
const { acceptIncoming } = require('./verify');
const { createSenderQuota } = require('./senderquota');
const { quotaWindowHeaderName } = require('./ratelimit');
const {
  authorizeClientEvent,
  authorizeRegister,
  authorizePairArm,
  authorizePair,
  authorizePairConfirm,
  authorizePairRevoke,
  authorizePairGrantUpdate,
  authorizeEndpointCreate,
  authorizeEndpointList,
  authorizePeerPresence,
  authorizeEndpointRevoke,
  authorizeEndpointRotate,
} = require('./events');
const {
  DEVICE_CAP_CODE,
  DEVICE_KEY_SWAP_CODE,
  ENDPOINT_CAP_CODE,
  armPairingCode,
  createEndpoint,
  endpointConfigFromContract,
  endpointIpAllowed,
  endpointSummary,
  findEndpointBySecret,
  loadDevices,
  loadEndpoints,
  peerReadoutFromContract,
  peerPresenceReadout,
  recordEndpointCall,
  loadNonces,
  registerDevice,
  relationshipField,
  revokeEndpoint,
  revokePeer,
  updatePeerGrant,
  rotateEndpoint,
  saveNonces,
  sharedRejects,
  touchDevice,
} = require('./devicestore');
const {
  createRequest,
  decideRequest,
  initialStatus,
  loadRequests,
  pendingFor,
  pollKey,
  requestSpec,
  sentFields,
  sentFor,
  sentPollKey,
} = require('./pairstore');
const {
  advanceMessage,
  decryptBodyFor,
  dispatchForDevice,
  enqueue,
  expireDueMessages,
  loadMessages,
  pendingCountFor,
  inflightCountFor,
  pruneTerminalMessages,
  receiptsForSender,
  requeueDispatched,
  requeueOnAbortedResponse,
  unmarkReceiptsOnAbortedResponse,
  requeueUnackedStale,
  saveMessages,
  RESPONSE_WRITTEN_ACK_WINDOW_MS,
} = require('./messagestore');
const { createEndpointIngress, readIngress, insecureAllowed } = require('./endpointintake');
const versionEcho = require('./version_echo');
const { waitForDevice, wakeDevice, onWake } = require('./waiters');
const { issueTicket, consumeTicket } = require('./streams');
const { isTerminal } = require('./delivery');

const contract = assertSupported(loadContract());
const router = express.Router();

// T185：长轮询那一段（缺段 = 关）。所有数字与头名只从契约读。
const LONG_POLL = (contract.presence || {}).longPoll || {};
/// T185 第二步：SSE 门铃那一段（缺段 = 关）。
const STREAM = (contract.presence || {}).stream || {};

// R97：容量类拒绝一共**三档** —— 设备表满、配对请求满、端点满。三档同形状：429 + 空正文，
// 且既没有 `Retry-After` 也没有额度窗口头（「没有恢复时间可承诺」就是它的语义，不是漏设）。
// 每档各记一枚无标签计数器（都不进 `ratelimit_denied`：那族的 layer×window 是封闭词表），
// 日志按 kind 分桶点名、每桶 64 种封顶（地址码由请求方自选，攻击者能造无限多个），
// 封顶后打一条「已封顶」—— 否则「计数在涨但日志静默」会被读成「没人在试」。
// 只点名「想占位置的那台」，不记公钥 / 口令 / 正文。
const CAP_LOG_MAX = 64;
const capLogged = new Map();
const capSaturated = new Set();

function noteCapacityDenied(kind, counter, who, detail) {
  counter.inc();
  const code = String(who || '');
  if (!code) return;
  let seen = capLogged.get(kind);
  if (!seen) {
    seen = new Set();
    capLogged.set(kind, seen);
  }
  if (seen.has(code)) return;
  if (seen.size >= CAP_LOG_MAX) {
    if (!capSaturated.has(kind)) {
      capSaturated.add(kind);
      console.warn(
        `[fnthink:ratelimit] 容量点名已封顶（${kind}，${CAP_LOG_MAX} 个地址码）：后续不再点名，计数器照旧累加`,
      );
    }
    return;
  }
  seen.add(code);
  console.warn(`[fnthink:ratelimit] ${detail}：device:${code}`);
}

/// 这次 poll 要 hold 多少毫秒。0 = 立刻回答（旧客户端 / 手动「立即收取」都不带这枚头）。
///
/// ⚠ 用请求头而不是往签名载荷里加键：`signature.canonicalOrder` 是固定六键。头只决定
///   「这次要不要等」，不参与权限、送达结论与签名。
function requestedWaitMs(req) {
  if (LONG_POLL.enabled !== true) return 0;
  const header = String(LONG_POLL.requestHeader || '').toLowerCase();
  const max = Number(LONG_POLL.maxWaitSeconds || 0);
  if (header === '' || !Number.isFinite(max) || max <= 0) return 0;
  const raw = Number(req.get(header));
  if (!Number.isFinite(raw) || raw <= 0) return 0;
  return Math.min(raw, max) * 1000;
}

/// 一台设备在 poll 响应里"看见新东西"的判据：新消息、新回执，或**配对面发生了变化**。
///
/// ⚠ 配对面不能整体当判据：待答复的请求与"我发起过的（含终态）"每一轮都会原样回来 ——
///   拿「列表非空」当有货，会让每个带待答复请求的设备都永远 hold 不住。这里比的是
///   与请求开始时那份快照的**差集**（新 id 或状态变了），而不是列表长度。
function faceKeys(payload) {
  return new Set([
    ...payload.incoming.map((row) => 'i:' + JSON.stringify(row)),
    ...payload.outgoing.map((row) => 'o:' + JSON.stringify(row)),
  ]);
}

function hasNews(payload, baselineFaces) {
  if (payload.messages.length > 0 || payload.receipts.length > 0) return true;
  for (const key of faceKeys(payload)) {
    if (!baselineFaces.has(key)) return true;
  }
  return false;
}

/// 这次 poll 是不是「只换一张 SSE 票」（T185 第二步）。
///
/// 换票走的是**同一条签名 poll 事件**、同一个 `/poll` 入口：不新增一种 clientEvent，
/// 也不动签名链。它只多带一枚请求头，服务端见头就只发票、不取货（否则换票会顺手把
/// 一条消息拿走，而客户端那一侧没有经过落库/ack 的顺序）。
function streamTicketOnly(req) {
  if (STREAM.enabled !== true) return false;
  const header = String(STREAM.ticketRequestHeader || '').toLowerCase();
  if (header === '') return false;
  return String(req.get(header) || '') === '1';
}

/// 票的有效期（毫秒）。数字只从契约读；缺/非法时返回 0（调用方不发票）。
function streamTicketTtlMs() {
  const seconds = Number(STREAM.ticketTtlSeconds || 0);
  if (!Number.isFinite(seconds) || seconds <= 0) return 0;
  return Math.floor(seconds) * 1000;
}
// 按**已证明的发送方地址**计的配额（#130-A2）：计额点只能在验签之后 ——
// 请求体里那个 sender 在验签之前只是字符串，按它计额的后果是 DoS 转移（攻击者拿别人的地址
// 把受害者顶到 429）。所以它出现在下面每条路由的 `auth.ok` 之后、业务副作用之前。
// 数字与名单全部来自契约（经 ratelimit.windowsFor），这里不写第二个数。
const rejectIfOverQuota = createSenderQuota();
// T180：429 上那枚「哪一档额度」的头名（minute / day）。按 IP 的那一档在 ratelimit.js 里设，
// 按设备地址的那一档在 senderquota.js 里设，端点收单这一档在下面 `handleEndpointIngress` 里设 ——
// 三处都从同一个取值函数拿名字，任何一处自己写一遍字面量都是第二份真值。
const quotaWindowHeader = quotaWindowHeaderName(contract);

// 关联键只在这里记一次，**不散进 13 个 handler**：
// 散进去就会漏掉某一条路，而「漏掉的那条路恰好不打这个标记」与「没有不一致」
// 在 `/health` 上长得一模一样 —— 那正是本条要抓的那种失效自己藏起来的形状。
// ⚠ 挂在 `router.use` 而不是第一条路由上：漏挂的那一路照样会被这一格照到。
// ⚠ **「照到」不等于「记一笔」**（R37）：这一格挂在整只 router 上，端点收单 / 端点探针
//   也在里面，而它们的调用方是第三方、永远不会带关联键。所以真正动收件箱的是
//   `carriesClientContractVersion` 那一格 —— 没带 ⇒ 不动（见下面那个函数的注释）。
router.use((req, _res, next) => {
  if (req.method === 'POST') noteClientContractVersion(req.body);
  next();
});

/// 只取契约 `signature.canonicalOrder` 承认的那几个键。
/// 少一个键 ⇒ 下游 `canonicalBytes` 抛（"没填"与"填了空值"必须签出不同的字节）；
/// 多给的键一概丢弃，既不参与判决也不回显。
function signedFields(raw) {
  const source = raw && typeof raw === 'object' ? raw : {};
  const out = {};
  for (const key of canonicalOrder(contract)) {
    if (Object.prototype.hasOwnProperty.call(source, key)) out[key] = source[key];
  }
  return out;
}

/// poll 每条消息回哪些字段：名单取自契约 `clientEvents.poll.messageFields`。
///
/// 为什么按名单投影而不是写一个对象字面量：设备侧的收件表（T47）与这条响应之间只有这一份
/// 共同出处。`sender` 就是这么补进来的 —— 此前的字面量只回 messageId/type/item/title/body，
/// 于是"列设计到一半发现无处取发件人"。名单留在代码里，下一次缺口仍是同样的现形方式。
/// ⚠ 校验放在**装载时**而不是请求里：名单与这台实现对不上，属契约内容不达标（SHAPE），
///   按 #130-A4 定的口径只该降级幻念推送那一段并让启动横幅说破原因；放到请求里就变成
///   "第一条带货的 poll 冒 500"，而投影不出来的那一列本来会**静默地空着**。
const POLL_PROJECTABLE = [
  'messageId',
  'type',
  'item',
  'title',
  'body',
  'sender',
  'sentAt',
  // T226：来源应用名（端点形态也带）。它封在正文信封里，投影时不回这一格，
  // 设备侧 `app_name` 就永远是空串 —— 服务端封了、界面却只显示标题与正文。
  'appName',
];

function pollMessageFields(c) {
  const declared =
    c.clientEvents && c.clientEvents.poll ? c.clientEvents.poll.messageFields : undefined;
  if (!Array.isArray(declared) || declared.length === 0) {
    throw shapeError('契约缺 clientEvents.poll.messageFields：poll 回哪些字段必须有共同出处');
  }
  const bogus = declared.filter((f) => !POLL_PROJECTABLE.includes(f));
  if (bogus.length > 0) {
    throw shapeError(
      `clientEvents.poll.messageFields 里的「${bogus.join('」「')}」投影不出来` +
        `（可投影面只有 ${POLL_PROJECTABLE.join(', ')}：消息表的身份列 + 密信封里的 title/body）`,
    );
  }
  return declared;
}

const POLL_FIELDS = pollMessageFields(contract);

/// 探针响应里那个结论键：从契约读，不写死 `ready`。
/// 写死的下场：契约改了名（或客户端版本读的是新契约），服务端这一份不报错，
/// 只会让设备侧永远读到一个 undefined —— 而 `undefined` 在那边会被读成"探针没结论"。
function probeReadyField(c) {
  const probe = (c.clientEvents || {}).probe;
  const field = probe ? probe.readyField : undefined;
  if (typeof field !== 'string' || field === '') {
    throw shapeError('契约缺 clientEvents.probe.readyField：探针的结论键必须有共同出处');
  }
  return field;
}

const PROBE_READY_FIELD = probeReadyField(contract);

/// 配对请求**两面**的读口：接收方那个键名、发出方那个键名、以及发出方那份投影名单。
/// 装载时取一次（与 `POLL_FIELDS` 同一条理由：名单与这台实现对不上属契约内容不达标 SHAPE，
/// 只该降级 + 启动横幅说破原因，不该等第一次带货的 poll 冒 500）。
/// pairstore 那三个读口自己会抛（缺 `sentPollKey`、两面同名、名单里出现摘要或 neverStored 那一项），
/// 这里只把它们统一成可降级的 SHAPE —— 判据本身不在这里复制一份。
function pairFaces(c) {
  let incoming;
  let outgoing;
  let outgoingFields;
  try {
    incoming = pollKey(c);
    outgoing = sentPollKey(c);
    outgoingFields = sentFields(c);
  } catch (e) {
    throw shapeError(`配对请求那两面的读口与这份契约对不上：${e.message}`);
  }
  return { incoming, outgoing, outgoingFields };
}

const PAIR_FACES = pairFaces(contract);

function projectForPoll(record, content) {
  const source = {
    messageId: record.messageId,
    type: record.type,
    item: record.item || '',
    sender: record.sender || '',
    title: content.title,
    body: content.body,
    // T226：端点形态带来的来源应用名（设备签名面那一条在标题信封里，两条都从这里出）。
    appName: content.appName,
    // 用户面向的「发送时间」＝这条被受理的那一刻（契约 `_sentAtWhy` 写了为什么另起一个名字）。
    sentAt: record.queuedAt,
  };
  const out = {};
  for (const field of POLL_FIELDS) out[field] = source[field];
  return out;
}

/// 一次请求的裁决现场。nonce 由 `checkFresh` 自己落盘 ——
/// 只在内存里记一遍，等于每次重启就重开一次重放窗口。
///
/// ⚠ `rejects` 是**进程内共享**的（R41）：`devices` / `nonces` 每请求从盘上重读一份是对的，
///   而拒收留痕**落不了盘**（`devicestore` 那段「故意不落盘」），每请求新建一份就等于
///   「记了一笔然后当场扔掉」—— 契约 `signature.onFailure.count: true` 与「正在被打的当下
///   能看见」那句注释在生产里都落空。键数由 `REJECT_KEY_CAP` 框住，内存一样有界。
function freshState() {
  const devices = loadDevices();
  const nonces = loadNonces();
  return { devices, nonces, rejects: sharedRejects(), persist: () => saveNonces(nonces) };
}

function text(value) {
  return typeof value === 'string' ? value : '';
}

// ── 客户端契约版本关联键（T155：让「服务器上那份是旧的」可见）────────────────
//
// ⚠ 这一段**只观察，不干预**：比对结果只进 `/health`，请求照常走它自己的那一套
//   判据。不一致时抛错/降级就是 A1 那次部署事故本身（新代码配旧契约 ⇒ 协议面 503，
//   崩启动还会连带 `/api/version` 与管理后台）—— 那正是本条要避免的结果。
//
// ⚠ 存进 `version_echo.js` 而不是本文件的模块变量：第一版就存在这里，
//   而 `/health` 那一侧（`lib/routes/version.js`）为此 require 了本文件 ——
//   本文件顶层会构造 `createSenderQuota()`，那一构造要读契约的 `alerts` 段 ⇒
//   「server/protocol/ 还是上一批那份」的部署下 `version.js` 崩在启动，
//   把 A1 那次事故修好的「只降级协议面」从背后绕了过去。
//   `version_echo` 什么都不 require，契约读不动时它照样能加载。
function noteClientContractVersion(body) {
  const { field } = versionEchoSpec(contract);
  const source = body && typeof body === 'object' ? body : {};
  // ⚠ **没带就不动**（R37）：收件箱存的是「见过带版本的请求之后的最后一次结论」，
  //   而判据对「没带」答的是 `match` —— 接上「最后一次」之后，任何一发不带这一格的 POST
  //   都会把一台真机刚记下的 `mismatch` 冲成 `match`。端点收单 / 端点探针的调用方是
  //   NAS、curl、群晖这些第三方，永远不会带 `contractVersion`；App 自己的端点干跑也只发
  //   空 body。于是只要有人在用端点，这一格就恒为 `match`，而它存在的全部意义就是让
  //   「服务器上那份是旧的」可见。
  //   判据取自 `contract.carriesClientContractVersion`（判据只有一位作者，这里不重写一份）。
  if (!carriesClientContractVersion(contract, body)) return null;
  return versionEcho.note(compareClientContractVersion(contract, body), source[field]);
}

function sendFailure(res, status, receipt) {
  res.status(status).json({ receipt });
}

/// 事件层（events.js）的失败：`expired` / `duplicate` 自带 receipt；形状类的
/// （wrong-event-type / target-not-self / ack-fields / malformed-ack / unknown-result）
/// 统一回 `rejected_capability` —— 它是契约词表里"这件事你不被允许这么办"的那一个，
/// 而具体哪一步没过只进 state.rejects。
function eventFailure(outcome) {
  return { status: outcome.status, receipt: outcome.receipt || 'rejected_capability' };
}

function eventInput(body, now) {
  return {
    senderAddress: text(body.sender),
    fields: signedFields(body.fields),
    signature: text(body.signature),
    now,
  };
}

/// 身份还没被证明那一段的对外回执**取自契约**（`signature.onFailure.receipt`）：
/// 本文件不写 receipt 字面量，与"状态码一律从契约读"是同一条纪律。
const unsignedReceipt = String(((contract.signature || {}).onFailure || {}).receipt);

/// register 的入参：`fields` 里仍是契约那六个键，顶层多带的是 publicKey 与 name ——
/// 只有"自带公钥"的那一种事件才有这两个键，所以它单独一个构造函数，不塞进 eventInput 里
/// 让 poll/ack 也顺手带上（那两个会一路同形地把别人的公钥当成发送者的）。
function registerInput(body, now) {
  return Object.assign({}, eventInput(body, now), {
    publicKey: text(body.publicKey),
    name: text(body.name),
  });
}

// ── POST /message：投递收单（发送方签名的一条消息）──
router.post(
  '/message',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const fields = signedFields(body.fields);
    const state = freshState();

    const outcome = acceptIncoming(contract, state, {
      senderAddress: text(body.sender),
      fields,
      signature: text(body.signature),
      item: text(body.item),
      now,
    });
    if (!outcome.ok) return sendFailure(res, outcome.status, outcome.receipt);

    const sender = normalize(alphabetFromContract(contract), text(body.sender));
    if (rejectIfOverQuota(res, 'message', sender)) return;
    // title 只在**出现在已签字节里**时才收下（与 item 同一条规则）。标题是屏幕上最显眼的一行，
    // 未签名的标题等于给中间人一次"借真消息挂假标题"的机会。
    const signedText = canonicalOrder(contract)
      .map((key) => String(fields[key] === undefined ? '' : fields[key]))
      .join(String(contract.signature.separator));
    const claimedTitle = text(body.title);
    const title =
      claimedTitle !== '' &&
      signedText.split(String(contract.signature.separator)).includes(claimedTitle)
        ? claimedTitle
        : '';

    const messages = loadMessages();
    const result = enqueue(
      contract,
      messages,
      {
        sender,
        device: String(fields.target === undefined ? '' : fields.target),
        type: String(fields.type === undefined ? '' : fields.type),
        item: text(body.item),
        title,
        body: String(fields.body === undefined ? '' : fields.body),
        dedupeId: body.dedupeId,
      },
      now,
      process.env.ENCRYPTION_KEY,
    );
    saveMessages(messages);
    // T185：这一条是给**对端**排的队 ⇒ 叫醒对端正在 hold 的那一发 poll。
    // 没有它，消息最多晚一个 wait（25s）才被看见 —— 功能不坏，但长轮询的意义少了一半。
    wakeDevice(normalize(alphabetFromContract(contract), result.message.device));
    if (result.evictionBlocked) {
      // 上限超着但一条都挤不动（都在飞 / 在等对端上线）：这不是错误，是**额度算不到在飞的这些**。
      // 不写这一行，运维下次看到的就只有"这台怎么堆了这么多条"，而没有任何地方说过为什么。
      console.warn(
        `[fnthink:quota] ${sender} 仍超上限 ${result.evictionBlocked} 条（在飞的挤不动，只能等自己的 ack 或到期）`,
      );
    }

    res.status(outcome.status).json({
      receipt: outcome.receipt,
      messageId: result.message.messageId,
      action: result.action,
      // 被每设备上限挤掉的那些，各自的 dropped 回执已经写在它们自己的记录里 ⇒
      // 发送方下一次 poll 会拿到。这里只报"发生了挤位"这个事实，不另造一条通道。
      evicted: result.evicted.map((e) => e.messageId),
    });
  }),
);

// ── POST /poll：设备取货（poll 即心跳，契约 presence.heartbeatSource）──
router.post(
  '/poll',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    const auth = authorizeClientEvent(contract, state, eventInput(body, now), 'poll');
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }

    if (rejectIfOverQuota(res, 'poll', auth.sender)) return;
    // 到达即心跳（T185）：长轮询会 hold 一段时间，`lastSeenAt` 必须在**请求到达**时刷新，
    // 不能等 hold 结束 —— 否则对端在这 25 秒里会把这台看成离线。
    touchDevice(contract, state.devices, auth.sender, now);

    // SSE 换票（T185 第二步）：只发票，不取货、不 hold。与取货共用同一个 /poll
    // 是刻意的 —— 不新增一种 clientEvent、不动签名链，票只为「GET 连接」服务。
    if (streamTicketOnly(req)) {
      const ttlMs = streamTicketTtlMs();
      const ticket = ttlMs > 0 ? issueTicket(auth.sender, ttlMs, now) : null;
      return res.status(200).json({
        ...(ticket
          ? {
              [STREAM.ticketField]: ticket,
              [STREAM.ticketExpiresField]: now + ttlMs,
            }
          : {}),
        serverTime: now,
      });
    }

    // T217-A：本轮最后一次 collect 交给设备的 messageId。响应没写完就断开时，
    // 只有这一批需要退回（更早的 collect 不可能带消息：一带消息 hasNews 就退出 hold）。
    let lastTaken = [];
    // P1-4：本轮最后一次 collect 交出去的回执 messageId。与 lastTaken 同一个边界 ——
    // `receiptsForSender` 在响应写出**之前**就把 `receiptSentAt` 落了盘，响应中途断掉时
    // 发送端一条都没收到而服务端认为"报过了" ⇒ 那条回执再也不会出现。
    let lastReceipts = [];
    // T219：这一批字节真正写完的时刻（`res.on('finish')` 里赋值）。close 处理器用它判断
    // 「写完了但连接在极短窗口里就断了」—— 那种情况客户端很可能根本没收到，不能当作交付成功。
    let respondedAt = null;
    // 取一次货。长轮询会重复调用它，每次用**当下**的时刻（过期扫描与回执都按它算）：
    // 一次 hold 25 秒之后还拿请求到达那一刻判过期，会把刚过期的货再交出去。
    const collect = (at) => {
      const messages = loadMessages();
      // 到期扫描放在取货之前：过期的那条不该再被当成"待投"下发（正文也按契约已释放）。
      expireDueMessages(contract, messages, at);
      // 「取走了没等到 ack」的恢复也必须排在取货**之前**：扫一次把过期的 delivering 推回 queued，
      // 同一轮 dispatch 就能把它再发出去 —— 晚一步就等于多等一个 cadence，而这一档要消灭的
      // 正是"取走了却再也没人发"（见 messagestore.requeueUnackedStale 与 delivery.ackDeadlineSeconds）。
      requeueUnackedStale(contract, messages, auth.sender, at);
      const dispatched = dispatchForDevice(contract, messages, auth.sender, at);
      lastTaken = dispatched.taken.map((taken) => taken.messageId);

      const out = [];
      for (const taken of dispatched.taken) {
        const record = messages[taken.messageId];
        let content;
        try {
          content = decryptBodyFor(contract, process.env.ENCRYPTION_KEY, record.body);
        } catch (e) {
          // 解不开几乎总是 ENCRYPTION_KEY 被轮换过（旧密文是旧密钥封的）。整条 poll 失败
          // 是对的（fail-closed：宁可设备什么都取不到，也不把一条解不出的消息静默跳过——
          // 跳过就等于替发送方宣布"这条没发过"），但错误必须点名是哪一条、哪台设备：
          // 否则运维在日志里只看到一句"服务器内部错误"，而那条消息会一直卡到过期，
          // 并且每一轮 poll 再炸一次。
          console.error(
            `[fnthink:poll] 正文解密失败 device=${auth.sender} messageId=${record.messageId}: ${e.message}`,
          );
          throw e;
        }
        out.push(projectForPoll(record, content));
      }
      const receipts = receiptsForSender(
        contract,
        messages,
        auth.sender,
        at,
        contract.clientEvents.poll.maxBatchPerPoll,
      );
      lastReceipts = receipts.map((r) => r.messageId);
      // B41：终态行滚动清理。必须排在**回执取走之后**、写盘之前 —— 反过来会删掉本轮刚标记
      // `receiptSentAt`、还没随响应交出去的那几条回执（发送端就再也收不到那条终态了）。
      pruneTerminalMessages(contract, messages, at);
      saveMessages(messages);

      // 一次 collect 只读一遍这张表：两面（谁在请求配对你 / 我发起的那条）读的是**同一份**，
      // 读两遍的话中间落进一次写盘，同一句响应里的两面就来自两个时刻的表。
      const requests = loadRequests();
      return {
        messages: out,
        receipts,
        pending: pendingCountFor(contract, messages, auth.sender),
        // T219：手上还没 ack 的条数（正常就是 delivering）。与 pending 分开的理由见
        // `inflightCountFor` 的注释：客户端靠它决定"能不能安心睡满兜底档"。
        inflight: inflightCountFor(contract, messages, auth.sender),
        // 配对请求走的是另一张表（它不是消息：没有正文、不过 type 词表），
        // 但它的可见性与消息一样只有一条路 —— 设备来取。键名取自契约 pairRequest.pollKey，
        // 少这一行的表现是"请求躺在表里，A 屏幕上永远显示等待配对"。
        incoming: pendingFor(contract, requests, state.devices, auth.sender, at),
        // T110 第二面：同一条记录对**发起方**也要可见（"我发起给谁、现在算什么状态、多久之前"）。
        // 与上面那一条共用这张表、共用到期扫描，但选择键相反（requester 而不是 target）、
        // 且**含终态**——发起方要的恰恰是"后来怎么样了"。投影名单来自契约 pairRequest.sentFields。
        // ⚠ 两面都带 `state.devices`：那一格里「对面自己报的名字」的出处是设备表
        //   （自登记那一发写进去的），请求表里没有这一列，也不存快照（T128 片3）。
        outgoing: sentFor(
          contract,
          requests,
          state.devices,
          auth.sender,
          at,
          contract.clientEvents.poll.maxBatchPerPoll,
        ),
      };
    };

    const waitMs = requestedWaitMs(req);
    let closed = false;
    // 客户端断开（用户关掉接收 / 进程被杀 / 边缘掐断）时：
    // ① 长轮询别拖满；② 本轮已交给设备、但响应没写完的那批必须退回 queued。
    // ⚠ 听 `res` 的 close 而不是 `req` 的：IncomingMessage 在请求体读完时就会发一次 close，
    //   听它会让长轮询连等都等不了。
    res.on('close', () => {
      closed = true;
      if (lastTaken.length === 0 && lastReceipts.length === 0) return;
      try {
        const messages = loadMessages();
        // T219：两半共用同一份证据位（窗口与豁免判据只在 `wroteThenClosedEarly` 里写一次）。
        const closeAt = Date.now();
        const evidence = {
          respondedAt,
          // 客户端自己声明 `Connection: close` ⇒ 之后的断开是干净收场，不能当"字节丢了"。
          connectionClose: String(req.headers.connection || '').toLowerCase() === 'close',
        };
        const requeued = requeueOnAbortedResponse(
          contract,
          messages,
          auth.sender,
          lastTaken,
          res,
          closeAt,
          evidence,
        );
        // P1-4：回执也退回「没报过」那一态。两件事共用同一个 close 边界，
        // 但各判各的（消息退回看状态机、回执退回只看 receiptSentAt）。
        const reverted = unmarkReceiptsOnAbortedResponse(
          contract,
          messages,
          auth.sender,
          lastReceipts,
          res,
          closeAt,
          evidence,
        );
        if (requeued.length > 0 || reverted.length > 0) saveMessages(messages);
      } catch (e) {
        console.error(
          `[fnthink:poll] 响应未写完，退回本轮取走的消息失败 device=${auth.sender}: ${e.message}`,
        );
      }
    });
    let payload = collect(now);
    if (waitMs > 0) {
      const baseline = faceKeys(payload);
      const deadline = Date.now() + waitMs;
      while (!closed && !hasNews(payload, baseline)) {
        const left = deadline - Date.now();
        if (left <= 0) break;
        const woke = await waitForDevice(auth.sender, left);
        if (closed) return;
        // 超时也要再取一次：唤醒可能落在「上一次 collect」与「登记等待」之间，
        // 那一发不会丢（货还在表里），但不在这一刻补取就要等客户端下一轮。
        payload = collect(Date.now());
        if (!woke) break;
      }
    }
    if (waitMs > 0 && LONG_POLL.responseHeader) {
      // 旧服务端的识别位（T185）：只有看到这枚头，新客户端才把下一轮压到零延迟；
      // 没有它（旧服务端不认请求头、立刻回空）时客户端仍按常态间隔 —— 否则是忙等。
      res.set(String(LONG_POLL.responseHeader), '1');
    }
    // 门铃**支持位**（T185 第二步）：新客户端看到它才会去换票。
    // 旧服务端没有这枚头 ⇒ 客户端不换票 ⇒ 也不会有一发"被旧服务端当普通 poll 取走货"
    // 的换票请求（那会把消息从队列里拿走却没人落库/ack）。
    if (STREAM.enabled === true && STREAM.supportHeader) {
      res.set(String(STREAM.supportHeader), '1');
    }
    // T219：`finish` 是「这一批字节全部交给内核」的时刻，close 处理器用它判断写完之后多久断的。
    // 比在 json() 之后取时间准：json() 只是发起写，finish 才是写完。
    res.on('finish', () => {
      respondedAt = Date.now();
      // 写完后 5s 仍没等到 ack ⇒ 主动退回（口径见 messagestore.RESPONSE_WRITTEN_ACK_WINDOW_MS）。
      //
      // 退回原本只有两条路：close 处理器（连接断了）与 `requeueUnackedStale`（poll 时顺手扫，
      // 60s/180s 两档）。后者**只在 poll 进来时才跑**，所以「取走了、ack 丢了、连接却一直好好的」
      // 这一档的延迟 = 客户端下一发 poll 什么时候来（2026-12-12 现场量到 76.8 秒）。
      //
      // ⚠ 只在本轮真的交了货时 arm —— 空闲 poll 零开销。
      if (lastTaken.length === 0) return;
      // 先复制一份 id：后续 collect 会改同一个数组，而定时器要到 5 秒后才读它。
      const taken = lastTaken.slice();
      const timer = setTimeout(() => {
        try {
          const messages = loadMessages();
          const requeued = requeueDispatched(contract, messages, auth.sender, taken, Date.now());
          if (requeued.length === 0) return;
          saveMessages(messages);
          // 设备没卡死、只是 ack 丢了：叫醒它立刻补取（它可能正 hold 在下一发 poll 上）。
          // 这一发与"入队之后叫醒目标设备"是同一个动作（见本文件 enqueue 那一处）。
          wakeDevice(normalize(alphabetFromContract(contract), auth.sender));
        } catch (e) {
          console.error(`[fnthink:poll] 写完后短窗回收失败 device=${auth.sender}: ${e.message}`);
        }
      }, RESPONSE_WRITTEN_ACK_WINDOW_MS);
      // 不吊住事件循环：进程要退时别等这一枚。
      timer.unref?.();
    });
    res.status(200).json({
      messages: payload.messages,
      receipts: payload.receipts,
      pending: payload.pending,
      inflight: payload.inflight,
      [PAIR_FACES.incoming]: payload.incoming,
      [PAIR_FACES.outgoing]: payload.outgoing,
      // T29 的「ts 以服务端时间判定」到这里才有承载处：设备用它算自己的时钟偏移，
      // 之后签出去的 ts 才是服务端认的那个时间。长轮询结束时取的是**回答这一刻**的时间。
      serverTime: Date.now(),
    });
  }),
);

// ── POST /receipts：只取回执（T194）────────────────────────────────────
// 发送端锁屏 / 接收关着时没有收货循环，没人发 poll ⇒ receipts 一直躺在服务端。
// 这一发只做「把我的终态回执取走」：不取货、不 hold、**不刷新在场**（它不回答「这台在收信」），
// 因此接收关着也能用。走同一条签名链与同一个按设备的配额桶（契约 limits.cadenceGoverned）。
// ⚠ 不给 /poll 加 receiptsOnly 位：旧服务端不认识那个位会把消息取走（见契约 _notPollWhy）。
router.post(
  '/receipts',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    // T219：与 /poll 同构 —— `finish` 才是"字节全部交给内核"的时刻，close 处理器拿它算窗口。
    let respondedAt = null;
    const state = freshState();

    const auth = authorizeClientEvent(contract, state, eventInput(body, now), 'receipts');
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'receipts', auth.sender)) return;

    const messages = loadMessages();
    const receipts = receiptsForSender(
      contract,
      messages,
      auth.sender,
      now,
      contract.clientEvents.poll.maxBatchPerPoll,
    );
    saveMessages(messages);

    // P1-4：这一发同样把 `receiptSentAt` 在**写出之前**落了盘。响应中途断掉时
    // 发送端一条都没收到，而服务端认为"报过了" ⇒ 那条回执再也不会出现。
    // T219：判据与 /poll 共用 `wroteThenClosedEarly`（没写完就退；写完 ≤2s 就断也退）。
    const mine = receipts.map((r) => r.messageId);
    res.on('close', () => {
      if (mine.length === 0) return;
      try {
        const latest = loadMessages();
        const reverted = unmarkReceiptsOnAbortedResponse(
          contract,
          latest,
          auth.sender,
          mine,
          res,
          Date.now(),
          {
            respondedAt,
            connectionClose: String(req.headers.connection || '').toLowerCase() === 'close',
          },
        );
        if (reverted.length > 0) saveMessages(latest);
      } catch (e) {
        console.error(
          `[fnthink:receipts] 响应未写完，退回本轮交出去的回执失败 device=${auth.sender}: ${e.message}`,
        );
      }
    });
    res.on('finish', () => {
      respondedAt = Date.now();
    });
    res.status(200).json({ receipts, serverTime: Date.now() });
  }),
);

// ── GET /stream：SSE 门铃（T185 第二步）──────────────────────────────
//
// 它**不是第二条投递通道**：只写 `event: wake`，收到之后设备仍走唯一的
// poll → 落库 → ack 那条链。这样投递语义、去重、ack 归属都没有第二份实现。
//
// 鉴权走一次性短票（见 streams.js）：票在 /poll 里换，GET 只带票、不带签名。
// 票无效 / 过期 / 已用 / 段关闭 —— 对外全是一句 403，不告诉探测者是哪一种。
router.get('/stream', (req, res) => {
  if (STREAM.enabled !== true) {
    return res.status(statusCode(contract, 'forbidden')).end();
  }
  const header = String(STREAM.ticketHeader || '').toLowerCase();
  const token = header === '' ? '' : String(req.get(header) || '');
  const device = consumeTicket(token);
  if (!device) return res.status(statusCode(contract, 'forbidden')).end();

  res.status(200).set({
    'Content-Type': 'text/event-stream; charset=utf-8',
    'Cache-Control': 'no-cache, no-transform',
    Connection: 'keep-alive',
    // nginx 见到这一枚才不会缓冲整条流（缓冲 = 客户端一个 event 都收不到）。
    'X-Accel-Buffering': 'no',
  });
  if (typeof res.flushHeaders === 'function') res.flushHeaders();
  res.write(': connected\n\n');

  // 消息/回执/配对面变化时叫醒这台设备挂着的流。写失败（连接刚断）由 close 清理。
  const wake = () => {
    try {
      res.write('event: wake\ndata: {}\n\n');
    } catch (e) {
      // 连接已经断了；close 那边会 removeListener。这里不抛，免得带崩别的订阅者。
    }
  };
  const off = onWake(device, wake);
  // 建流即补一发 wake：客户端的换票那一发 `/poll` 是**只发票、不取货**的，
  // 而建流前 / 重连退避窗口里到达的消息没有 listener、也没有 wake 可补 ——
  // 不写这一下，它只能等客户端 `safetyPollSeconds`（60 秒）兜底。
  // 重复 wake 是安全的：客户端那一侧会合并成"立刻 poll 一轮"。
  wake();
  // 心跳间隔的唯一真值是契约（B46）：启动闸已保证它是正整数且严格小于边缘回源超时。
  // 这里不再有 `Math.max(5, …)` 硬下界与 `|| 20` 兜底 —— 硬下界会把小于 2 的契约值抬到
  // 5s，而端侧 `isStreamStale` 用 `heartbeatSeconds × 2500ms` 判死 ⇒ 每条流都被误判 degraded。
  const heartbeatSeconds = STREAM.heartbeatSeconds;
  const timer = setInterval(() => {
    try {
      res.write(': ping\n\n');
    } catch (e) {
      // 同上：下一次 close 会清理。
    }
  }, heartbeatSeconds * 1000);
  res.on('close', () => {
    clearInterval(timer);
    off();
  });
});

// ── POST /ack：设备回执（契约 delivery.ackIsOnlyProof：这是唯一的送达依据）──
router.post(
  '/ack',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    const auth = authorizeClientEvent(contract, state, eventInput(body, now), 'ack');
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }

    if (rejectIfOverQuota(res, 'ack', auth.sender)) return;
    const messages = loadMessages();
    // `clientEvents.ack.onlyForOwnMessages` 分两半：前半段（target 必须是本机）在 events.js，
    // 后半段（那条消息确实下发给我）要拿表来查。这里必须用 hasOwnProperty ——
    // 表是普通对象，`messages['__proto__']` 会取到 Object.prototype 那个真值。
    // ⚠ 反证 H1 量出来的事实：这一条**今天单独不可观察** —— 后面那个 `device === sender`
    //   已经把原型键挡在外面（Object.prototype.device 是 undefined）。留着它是纵深防御：
    //   归属判断哪天被改成"只看存在性"，这里不会静默变宽。与 MACHINE_OWNED 那处同一类。
    // 于是"这条存在且属于我"被判成通过（本仓在会话表上栽过同一类，见 store.js 那段注释）。
    const owned =
      Object.prototype.hasOwnProperty.call(messages, auth.messageId) &&
      messages[auth.messageId].device === auth.sender;
    if (!owned) return sendFailure(res, statusCode(contract, 'forbidden'), 'rejected_capability');

    const event = contract.clientEvents.ack.resultToEvent[auth.result];
    if (!event) return sendFailure(res, statusCode(contract, 'forbidden'), 'rejected_capability');

    const { step } = advanceMessage(contract, messages, auth.messageId, event, { now });
    // P2-1：设备报的**是哪个词**必须留下来。
    //
    // 契约 `clientEvents.ack.resultToEvent` 把 `delivered` 与 `displayed` 都推进到
    // `ack_ok`（状态机只认"送达了"这一个结论），而回执的词来自 `step.receipt` ——
    // 于是设备明明报的是 `displayed`，发送端收到的仍是 `delivered`，
    // 「用户看见了」与「只是进了收件表」在协议层再也分不开。
    //
    // 这里把回执那一格改成**设备原话**：两个词都在 `receipts` 词表里，也都在
    // `fnthinkReceiptIsTerminal` 认的那一档，所以下游不用改判据。
    // 只在"这一步真的产生了回执"时替换（`failed_action` 那一步 `step.receipt` 是 null，
    // 迟到的重复 ack 那一步 `step.ignored` 非空）—— 两个条件都不成立时才不动那一格。
    const stored = messages[auth.messageId];
    if (!step.ignored && step.receipt && stored && stored.receipt) {
      stored.receipt = auth.result;
    }
    saveMessages(messages);
    // T185：回执是给**原发送方**的 —— 它可能正 hold 在 /poll 上等「我发的那条到了没有」。
    // sender 可能是端点（`endpoint:<id>`），归一化后为 null ⇒ 叫醒函数自然空转。
    wakeDevice(normalize(alphabetFromContract(contract), messages[auth.messageId].sender));
    res.status(200).json({ receipt: step.receipt || null, state: step.state });
  }),
);

// ── POST /probe：非侵入探针（T106）——只问这条链立不立得住，一条都不投 ──────
// 判序与其余设备面路由同一条（禁带字段 → 事件裁决（身份/种类/self-only/时间重放）→ 验签后配额）。
// 三条这一发特有的口径：
//  ① **不投递**是这一发存在的全部理由：一次都不碰消息表、不产生回执、不动任何投递状态。
//     这不是"顺手不做"而是产品前提（对面不会收到一条他没要过的消息）—— 所以它有一条用例钉着：
//     调完之后队列长度与 receipts 都不变。上面对 `auth` 的用法里能看见这一点：整个处理体
//     只读了设备表与 nonce 表（都在 `freshState` 里）。
//  ② 判定**复用收单那一处**（`verify.intakeGrantFor`，结在 events.js 的 probe 分支里）：
//     绿灯必须等于"真发一条也能进"。两处各判一次的下场是绿徽标配一条发不出去的通知。
//  ③ 结论走**响应正文**而不是失败：'没配对' 是一个合法的探针结论（红灯），不是协议错误。
//     回 403 会让设备分不清"这条链断了"与"我这一发写错了"，而后者不该被记进健康度。
router.post(
  '/probe',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.probe).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizeClientEvent(contract, state, eventInput(body, now), 'probe');
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'probe', auth.sender)) return;
    res.status(200).json({
      [PROBE_READY_FIELD]: auth.ready,
      serverTime: now,
    });
  }),
);

/// 契约声明「这一步不许带」的字段（privateKey / endpointSecret 这类顶层形态）。
/// 只判"带没带"：值一概不读、不转存、不回显。
/// ⚠ 为什么必须在**路由**这里也判一次：裁决层（events.js）拿到的 input 是本文件组装出来的，
///   没抄进来的键它永远看不见 —— 那一层的 mayNotCarry 只保护直接调用方，HTTP 上是空转的
///   （这条是本片用例抓出来的：带私钥来的包曾经回了 200）。
///   两处读同一份契约名单不是第二份真值，是同一个规矩的两个执行点。
function carriesForbidden(body, spec) {
  return (spec.mayNotCarry || []).filter((f) => Object.prototype.hasOwnProperty.call(body, f));
}

// ── POST /register：设备自登记（#131 第一片那个函数在这里第一次有调用方）──
// 唯一一类"表里还没有他"的事件：公钥随请求来、签名证明的是私钥持有。
// ⚠ 三条闸门都在下面：上限只拒新的（绝不覆盖已有记录）、形状不对与签名不对同形、
//    按 IP 的独立额度在 app.js 那一层（本文件不重复判，判两遍就会出现两份额度表）。
router.post(
  '/register',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    // 带着不该带的秘密来的包，连"是谁"都不必回答就丢掉，且回的是与"没签上"同一句话
    //（否则这条入口多了一种可分辨的失败形状）。
    if (carriesForbidden(body, contract.clientEvents.register).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizeRegister(contract, state, registerInput(body, now));
    if (!auth.ok) {
      // 这一段的失败全在身份证明之前 ⇒ 对外只有那一枚契约规定的"没签上"回执。
      return sendFailure(res, auth.status, auth.receipt || unsignedReceipt);
    }
    let record;
    try {
      record = registerDevice(
        contract,
        state.devices,
        { addressCode: auth.addressCode, publicKey: auth.publicKey, name: auth.name },
        now,
      );
    } catch (e) {
      const code = e && e.code;
      // 只有"实例满了"这一种可以说出去（429 不透露任何身份信息）。B57：这一档是**容量上限**
      // 而不是额度窗口（没有可承诺的 Retry-After —— 只能靠运维扩表解除），所以它不记
      // `ratelimit_denied`（那族的 layer×window 是封闭词表），单独记一枚无标签计数器。
      if (code === DEVICE_CAP_CODE) {
        noteCapacityDenied(
          'device',
          metrics.fnthink.deviceCapDenied,
          auth.addressCode,
          `设备表已满（${(contract.limits || {}).devicesMax}），拒绝新登记`,
        );
        return res.status(statusCode(contract, 'rateLimited')).json({});
      }
      // 换公钥：业务拒绝，但**必须与"签名不对"逐字节同形**。
      // 让它们冒成 500 的话，errorMiddleware 的日志与（development 下的）正文里就带着地址码，
      // /register 从此是一台"哪些地址码已绑过钥匙"的枚举器 —— 见 devicestore 那三枚 code。
      if (code === DEVICE_KEY_SWAP_CODE) {
        return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
      }
      // 其余异常一律继续往上抛：把代码 bug 咽成一次 4xx，
      // 就是 app.js 那次 503 降级同样的错法（缺陷伪装成部署问题）。
      throw e;
    }
    // 不回显公钥（它本来就是设备自己带来的），也不回显任何摘要：
    // 设备要确认的是"我这行记上了、档位是多少"，别的它无从核对也不需要核对。
    res.status(200).json({
      // 登记**不给任何授权**，所以这里没有 level 可回（第三片把 grant 从发送方记录上撤了）：
      // 回一个「谁允许我投过去」的条数，让设备知道"你得先被谁配对"，而不是误以为已经能发。
      // ⚠ 列名从契约取（pairing.relationshipField）：这里曾写死 `record.grantsBy`，那是第二份真值 ——
      //   列名换了它不报错，只会永远回 0，而设备侧照这句提示去解释"还没人配对"。
      addressCode: auth.addressCode,
      name: record.name,
      peersGrantingMe: Object.keys(record[relationshipField(contract)] || {}).length,
      serverTime: now,
    });
  }),
);

// ── POST /pair-arm：A 把自己那枚一次性配对口令挂上服务端（只存摘要）──
router.post(
  '/pair-arm',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.pairArm).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizePairArm(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'pairArm', auth.addressCode)) return;
    const pairing = armPairingCode(
      contract,
      state.devices,
      auth.addressCode,
      auth.pairingCode,
      now,
    );
    // 回的是过期时间与"已消耗=null"这类元信息，**口令与摘要都不回显**：
    // A 自己生成的那串它已经知道了，复述一遍只是多一次泄露机会。
    res.status(200).json({
      armed: true,
      expiresAt: pairing.expiresAt,
      ttlSeconds: Math.round((pairing.expiresAt - now) / 1000),
      serverTime: now,
    });
  }),
);

// ── POST /pair：B 带着 A 的口令来握手 ⇒ 表里多一条**待 A 确认**的请求 ──
// ⚠ 这一步不授权任何东西：`pairing.autoApprove=false`，白名单只能由 A 自己的确认签名进来（第三片）。
router.post(
  '/pair',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.pair).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizePair(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'pair', auth.requester)) return;
    const requests = loadRequests();
    const created = createRequest(contract, requests, auth, now);
    if (!created.ok) {
      // 容量类拒绝：与"这条请求没通过判据"是两个世界，但对外仍只有同一句话
      //（配对不许成为"哪些地址码挂着口令"的探针）。状态码取契约，别写 429 字面量。
      // R97：这一档此前在指标面与日志里都没有读数 —— 现在与设备表满走同一套（计数器 + 点名）。
      // 措辞里的数只取 createRequest 自己回的那两个，不在路由里另算一遍上限。
      const detail =
        created.reason === 'per-device-limit'
          ? `拒绝新配对请求（每台上限 ${created.limit}）`
          : `拒绝新配对请求（全局上限，表里现有 ${created.total} 条）`;
      noteCapacityDenied('pair', metrics.fnthink.pairCapDenied, auth.requester, detail);
      return res.status(statusCode(contract, 'rateLimited')).json({});
    }
    // T185：待答复的那一侧在 poll 里等这条请求 —— 叫醒它，别让「有人请求配对」晚 25 秒。
    wakeDevice(normalize(alphabetFromContract(contract), created.request.target));
    res.status(statusCode(contract, 'queued')).json({
      requestId: created.request.id,
      // 状态名取自契约那张表，路由里不出现 'pending' 字面量：
      // 哪天初始态改名，写死的那份不会报错，只会让设备侧读到一个不认识的状态。
      status: initialStatus(contract, requestSpec(contract)),
      expiresAt: created.request.expiresAt,
      serverTime: now,
    });
  }),
);

// ── POST /pair-confirm：A 处理自己的一条配对请求（唯一一次授权写入）──
// 这一条是 #131 的收口：前两片只证明"B 知道那枚口令"并挂起请求，授权一直是空的。
// ⚠ 每一段授权都写在**它自己被投那台**的 grantsBy 上（契约 pairing.relationshipStoredOn）；
//   一次确认创建两段（pairing.reverseGrantOnConfirm，T130 片2），两行各写各的，本文件只串顺序。
//   归属与"只能处理一次"由 pairstore 拿着两张表判。
router.post(
  '/pair-confirm',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.pairConfirm).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizePairConfirm(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'pairConfirm', auth.target)) return;
    const requests = loadRequests();
    const decided = decideRequest(contract, requests, state.devices, auth, now);
    if (!decided.ok) {
      // 三种走法（没这条 / 不是你的 / 已处理过）对外同一句话：
      // 一个能被分辨的 requestId 就等于把"谁的配对请求还在等"这件事说出去了。
      return sendFailure(res, statusCode(contract, 'forbidden'), 'rejected_capability');
    }
    // T185：发起方那一面的状态刚变了（pending → approved/denied），它在 poll 里等的就是这一格。
    wakeDevice(normalize(alphabetFromContract(contract), decided.request.requester));
    res.status(200).json({
      requestId: decided.request.id,
      status: decided.request.status,
      // 同意才有的东西；拒绝时是 null —— 让设备能分清"我刚才划掉了"与"我刚才同意了"。
      grantedLevel: decided.grant ? decided.grant.maxLevel : null,
      serverTime: now,
    });
  }),
);

// ── POST /pair-revoke：A 把 B 从自己的白名单里划掉（唯一一次授权删除）──────
// 与 /pair-confirm 对称的那一发（#131 写了 grantsBy，这一发才第一次删）。三条口径写在这里：
//  ① 设备面**只有这一处**能动 `grantsBy`（实现收在 `devicestore.revokePeer`，本文件只串顺序）；
//  ② 撤销只停投递、不删历史：不动 messagestore、不改设备状态；一次确认写下的**两段**里，这一发只
//    停签名者自己那一段（`pairing.revokeDirection`=incoming），对面那一行上给它的授权由对面自己划
//    （`revocableBy`：能授权的人才划得掉那一段 —— 一台能替别人删授权就是这条红线的反面）；
//  ③ **撤一条不存在的关系也回 200**（`revoked:false`）：撤销是幂等的，目标状态已达成就是成功。
//    回 403/404 会让客户端把"服务器本来没有"当成失败，于是本机那一行留着不删 —— 两边各说一段。
//    ⚠ 这一发不防试探：能查到的只有签名者自己的 grantsBy，与 /pair-confirm 那句"同一句话"不是一回事。
router.post(
  '/pair-revoke',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.pairRevoke).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizePairRevoke(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'pairRevoke', auth.addressCode)) return;
    const revoked = revokePeer(contract, state.devices, auth.addressCode, auth.peerCode, now);
    // T185：对面那一行授权刚被划掉，它的名单/能力面需要重读一次。
    wakeDevice(normalize(alphabetFromContract(contract), auth.peerCode));
    res.status(200).json({
      revoked: revoked.removed,
      serverTime: now,
    });
  }),
);

// ── POST /pair-grant-update：A 改一份「B 能在我这儿做什么」的授权（T174）──────
// 与 /pair-confirm 写同一行、与 /pair-revoke 同属「关于别人」的签名。三条口径：
//  ① **只改已有关系**：目标那一段不在签名者的 grantsBy 里 ⇒ `updated:false`。
//     这一发不许创建关系 —— 一次旧签名不能把早已划掉的对端请回来（撤销后要恢复只能重新配对）。
//  ② 档位上限与清单形状都在事件层判（与 pairConfirm 同一道 ceiling / normalize），
//     非法值不会走到这里；本文件只串顺序，不做第二份校验。
//  ③ 幂等：同一次改动重发只会把 revision +1、内容相同；客户端以服务端回的 items 为准。
router.post(
  '/pair-grant-update',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.pairGrantUpdate).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizePairGrantUpdate(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'pairGrantUpdate', auth.addressCode)) return;
    const updated = updatePeerGrant(
      contract,
      state.devices,
      auth.addressCode,
      auth.peerCode,
      auth.level,
      auth.items,
      now,
    );
    // T185：对面那一行授权的档位/清单变了，它在 poll 里等的是这一格。
    if (updated !== null) {
      wakeDevice(normalize(alphabetFromContract(contract), auth.peerCode));
    }
    res.status(200).json({
      updated: updated !== null,
      ...(updated
        ? { level: updated.maxLevel, items: updated.items, revision: updated.revision }
        : {}),
      serverTime: now,
    });
  }),
);

// ── POST /endpoint-create：接收端给自己建一条接入端点（口令只回这一次）──────
// T42「接收端自己建端点」那一格的服务端那一半：以前只有管理面能建（`/api/admin/fnthink/endpoints/create`），
// 于是自部署的用户要拿 admin token 才能给自己的 NAS 铸一把入口 —— 那一把 token 能做的事比这多得多。
// 四条口径：
//  ① owner **只从签名来**（`auth.addressCode`），载荷里没有 owner 这个键：替别人建端点等于
//    拿到别人那条入口的明文口令，而拿着它就能冒充那台设备。
//  ② 口令由 `createEndpoint` 生成、表里只落摘要；明文**只出现在下面这一次响应里**，
//    本文件不在任何地方留它的副本（也不打日志：这一条与 access log 脱敏是两回事，
//    日志里连路径段都不该出现口令，而这里是响应体）。
//  ③ 到上限（每台 / 全局）走 `rateLimited` 那一档且**空 body**：与 /pair 的容量类拒绝同一形状，
//    对外不提供"这台有几个端点、上限是多少"的可分辨信号（那是运维从管理面看的事）。
//    绝不挤掉已有端点 —— 挤掉一次 = 某台 NAS 的定时任务从此静默失效。
//  ④ 建完不会有任何投递发生：端点是一条**入口**，第三方推过来才走 endpointintake 那条链。
// 反证（`outputs/_endpnt.report.txt`，W1–W6 全 named+restored）：**W2** 把响应里的口令换成一把
// 假的同长度串 ⇒ 红在「回的那把口令是真能用的」（那条用例走的是完整入口，不是比形状）；
// **W3** 把上限那个 code 认不出来 ⇒ 红在「到每台上限」，且冒成 500 而不是"这次没建成"；
// **W5** 契约不声明这条路径 ⇒ 红在「不多不少：挂载清单与契约声明逐条对得上」。
router.post(
  '/endpoint-create',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.endpointCreate).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizeEndpointCreate(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'endpointCreate', auth.addressCode)) return;
    const endpoints = loadEndpoints();
    let created;
    try {
      created = createEndpoint(
        contract,
        endpoints,
        { owner: auth.addressCode, name: auth.name, kind: auth.endpointKind },
        now,
      );
    } catch (e) {
      if (e && e.code === ENDPOINT_CAP_CODE) {
        // 容量类拒绝（每台 / 全局）：与设备表满、配对请求满同一形状 —— 空正文、无头。
        // R97：补上读数（此前这一档只有 429，指标面与日志都没有它）。
        // `e.message` 是 devicestore 自己写的那句（只有契约里的数，不含任何身份）。
        noteCapacityDenied(
          'endpoint',
          metrics.fnthink.endpointCapDenied,
          auth.addressCode,
          `拒绝新建端点（${e.message}）`,
        );
        return res.status(statusCode(contract, 'rateLimited')).json({});
      }
      // 其余异常继续往上抛：把代码 bug 咽成一次 4xx 是 app.js 那次 503 降级同样的错法。
      throw e;
    }
    res.status(200).json({
      endpointId: created.id,
      // 明文口令只在这里出现这一次（表里只有摘要，之后任何口都拿不到它）。
      secret: created.secret,
      kind: created.endpoint.kind,
      postOnly: created.endpoint.postOnly,
      serverTime: now,
    });
  }),
);

// ── POST /endpoint-list：接收端看自己有哪些入口（只读、按 owner 过滤、不回任何口令）──
// 与 /endpoint-create 是一对：只会建、看不见，等于把用户关在"点了但不知道有什么"的界面外面。
// 三条口径：
//  ① 字段只从 `devicestore.endpointSummary` 出（那里已经去了 `secretDigest` 与逐条调用日志）。
//    这一发若自己 `pick` 一遍就有第二份"哪些字段能端出去"，而两份名单的差别永远出现在
//    最糟的一侧：加列的那份在存储层，忘了改的那份在出口。
//  ② 已吊销的也列出来（带 `status`）。只列可用那些的话，用户看不见"有一条已经停了但还在表里"，
//    而那正是他要不要重新建一把的判断依据 —— 这一发不删东西，所以没有"列出来会不会误删"的风险。
//  ③ 排序在**这里**定一次（新的在前），设备侧照这一份显示，不再自己排（两条排序口径早晚分叉）。
// 反证（`outputs/_eplist.report.txt`，Y1–Y8 全 named+restored）：Y1 owner 过滤摘掉 /
// Y2 顺手把逐条调用日志端出去 / Y3 连摘要一起端出去 / Y4 只列可用的（看不见停了哪条）/
// Y5 排序反过来 / Y6 载荷键名单不判 / Y7 self-only 关掉（红 6 条，因为这一发的可达集合整个变了）/
// Y8 契约不声明这条路径。Y2 与 Y3 各钉一半：`calls` 是"读口悄悄变大"，`secretDigest` 是
// "能离线验猜测的靶子出门" —— 两者都不在字段名单里，所以断言的是**不存在**，而不是"值对"。
router.post(
  '/endpoint-list',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.endpointList).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizeEndpointList(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'endpointList', auth.addressCode)) return;
    const endpoints = loadEndpoints();
    const mine = Object.entries(endpoints)
      .filter(([, record]) => record && (record.owner || null) === auth.addressCode)
      .map(([id, record]) => endpointSummary(id, record))
      .sort((a, b) => (Number(b.createdAt) || 0) - (Number(a.createdAt) || 0));
    res.status(200).json({ endpoints: mine, serverTime: now });
  }),
);

// ── POST /peer-presence：读「我看得见的对端各自多久没来取」（T156 片1）──
// 四条口径：
//  ① 三态与可达集合**只在 `devicestore.peerPresenceReadout` 里算**（三态仍由 `devicePresence`
//    唯一作者给）。这一处再判一次"算不算在线"，就是两份在线判据 —— 分叉的表现不是报错，
//    是那页写着在线、投递那侧说这台早掉了（T156 第一条不许顺手做的事）。
//  ② 载荷为空 + self-only ⇒ 它不是一台按地址码问在线状态的探测器（地址码出现在每条消息里）。
//  ③ 响应里的键名全部来自契约 `presence.peerReadout`，这里不写第二份名单 ——
//    与 `/endpoint-list` 只走 `endpointSummary` 那一条同形：加字段时只会改一处。
//  ④ 年龄由**服务端**那把钟算：`now - lastSeenAt` 在同一发里减完，交出去的是"上次收取多少秒前"
//    这一个数。让设备自己拿本地钟减 `lastSeenAt`，设备时间一漂就把"三天没来"显示成"刚刚来过"，
//    而"那台在不在线"是服务端的事实，不是每台客户端各自算一下的事。
router.post(
  '/peer-presence',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.peerPresence).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizePeerPresence(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'peerPresence', auth.addressCode)) return;
    const readout = peerReadoutFromContract(contract);
    res.status(200).json({
      [readout.peersField]: peerPresenceReadout(contract, state.devices, auth.addressCode, now),
      serverTime: now,
    });
  }),
);

// ── POST /endpoint-revoke：接收端关掉自己名下的一条入口 ────────────────
// 这一发改的是"别人还能不能往这台设备推"，所以它比读那一条多一道核查，也少一样东西：不回口令。
// 四条口径：
//  ① **owner 在这里核**（裁决层看不到端点表，那里也不该长出一份"谁拥有什么"的账）。
//  ② 「不存在」与「不是你的」**同形**：同一句 403、同一个 receipt（`rejected_capability`，
//    与 /pair-confirm 那三种走法同一个手法）。分开回等于送一台端点 id 探测器
//    —— 拿别人的 id 试一次，404 就是"没有"、403 就是"有且属于别人"，两句话都是 leaks。
//  ③ 幂等：已吊销的那一把 ⇒ `revoked:false` + 200。撤销的目标状态是"它不再收信"，本来就不收信
//    就是已达成；报成失败会让人再点一次，而第二次拿到的还是 200（与 pair-revoke 同一条论证）。
//  ④ 吊销**不删行**：`devicestore.revokeEndpoint` 只把 status 翻成 revoked（清掉宽限期里的旧摘要），
//    那行还在，`/endpoint-list` 才会继续把它列出来 —— 悄悄少一行的表现是"我什么时候关的？关的是哪个？"
//    响应里也只回 `endpointId` + `revoked`，**不端整条记录**：能端出去的那份投影只服务读口。
// 反证（`outputs/_eprv.report.txt`，RV1–RV8 全 named+restored，基线先验过绿）：
//   RV1 owner 那道核查整条摘掉 / RV2 「根本没这个 id」不再与「不是你的」同形 /
//   RV3 幂等翻掉（第二次也说 revoked:true）/ RV4 顺手把整条记录端出去 /
//   RV5 契约给载荷加第二个键（secret 进签名载荷）/ RV6 契约关掉 targetMustEqualSender（红 8 条，loose）/
//   RV7 契约清空 mayNotCarry / RV8 契约不声明这条路径（红在装配守卫「声明 == 挂载」）。
//   ⚠ RV1 与 RV2 红在**同一条用例**上不是巧合：那条用例同时断"别人的关不掉"与"两种失败同形"，
//   而这两件事本来就是同一道核查的两面 —— 摘掉它和写歪它，症状都从这里冒。
router.post(
  '/endpoint-revoke',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.endpointRevoke).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizeEndpointRevoke(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'endpointRevoke', auth.addressCode)) return;
    const endpoints = loadEndpoints();
    const record = endpoints[auth.endpointId];
    // ② 那一句：两种"不该由你关"对外同一句话（与 /pair-confirm 那三种走法同一个手法）——
    //   能被分辨的 endpointId 就是一台端点探测器。
    if (!record || (record.owner || null) !== auth.addressCode) {
      return sendFailure(res, statusCode(contract, 'forbidden'), 'rejected_capability');
    }
    const revoked = revokeEndpoint(contract, endpoints, auth.endpointId, now);
    res.status(200).json({
      endpointId: auth.endpointId,
      revoked: revoked.revoked,
      serverTime: now,
    });
  }),
);

// ── POST /endpoint-rotate：换一把入口的长期口令（旧的那把进宽限期）────────
// 与 /endpoint-revoke 同一条判序（self-only → 配额 → owner 同形），三条是这一发特有的：
//  ① **宽限期不由这一发决定**：载荷里没有"旧口令立刻失效"那个开关 —— 那个开关一存在，
//    安全属性就变成客户端可以随口关掉的东西。时长只由契约 `endpoint.rotation.graceSeconds` 给。
//  ② 响应**带着新生成的那把明文口令**（协议里唯一一处"换了之后还要再给一次明文"），
//    和 `rotatingUntil` 一起给：旧的那把什么时候算死，是用户要不要现在去改 NAS 的唯一依据。
//    除这两样之外不端任何东西 —— 旧口令的明文本来就没有，两把的摘要、挂着旧摘要的
//    `rotatedFrom` 都不出门（摘要是能离线验猜测的靶子）。
//  ③ **已吊销的那一把不许复活**：`devicestore.rotateEndpoint` 对不工作的端点是抛的，
//    所以这里**先判状态再调用**（而不是 try/catch 把抛咽成一次 4xx —— 那是 app.js 那次
//    "代码 bug 伪装成部署问题"同一个错法）。这一支对外是 `rotated:false` + 200，
//    与吊销不同形：能走到这里的只有 owner 自己，可达集合已被圈住，说清楚比同形有用。
// 反证（`outputs/_erot.report.txt`，RB1–RB8 全 named+restored、基线先验过绿）：
//   RB1 owner 那道核查摘掉 / RB2 「根本没这个 id」不再与「不是你的」同形 / RB3 「已吊销不复活」那道闸摘掉 /
//   RB4 那一支也说 `rotated:true`（没换却说换了）/ RB5 顺手把整条记录端出去（旧摘要跟着 `rotatedFrom` 出门）/
//   RB6 契约给载荷加第二个键（宽限期变成客户端可传的参数）/ RB7 契约关掉 self-only（红 7 条，loose）/
//   RB8 契约不声明这条路径（红在装配守卫「声明 == 挂载」）。
//   ⚠ RB1 与 RB2 红在同一条用例上不是巧合：那条同时断"别人的换不掉"与"两种失败同形"，
//   而这两件事本来就是同一道核查的两面 —— 与 RV1/RV2 同一形状。
router.post(
  '/endpoint-rotate',
  asyncHandler(async (req, res) => {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const now = Date.now();
    const state = freshState();

    if (carriesForbidden(body, contract.clientEvents.endpointRotate).length) {
      return sendFailure(res, statusCode(contract, 'forbidden'), unsignedReceipt);
    }
    const auth = authorizeEndpointRotate(contract, state, eventInput(body, now));
    if (!auth.ok) {
      const failure = eventFailure(auth);
      return sendFailure(res, failure.status, failure.receipt);
    }
    if (rejectIfOverQuota(res, 'endpointRotate', auth.addressCode)) return;
    const endpoints = loadEndpoints();
    const record = endpoints[auth.endpointId];
    if (!record || (record.owner || null) !== auth.addressCode) {
      return sendFailure(res, statusCode(contract, 'forbidden'), 'rejected_capability');
    }
    if (record.status !== endpointConfigFromContract(contract).usableStatus) {
      res.status(200).json({
        endpointId: auth.endpointId,
        rotated: false,
        serverTime: now,
      });
      return;
    }
    const rotated = rotateEndpoint(contract, endpoints, auth.endpointId, now);
    res.status(200).json({
      endpointId: rotated.id,
      rotated: true,
      // ⚠ 这把明文口令只在这里出现这一次（表里只有新摘要，旧那把进宽限期后到期即死）。
      secret: rotated.secret,
      rotatingUntil: rotated.endpoint.rotatingUntil,
      serverTime: now,
    });
  }),
);

// ── 端点收单（T39 + T40 + T41）：口令鉴权的那两条入口 ─────────────────
//
// 与上面那一批签名路由的根本差别：这里的发送方不是设备，是一把共享长期口令（服务端只有摘要）。
// 所以它不产 nonce 台账、不走 acceptIncoming，而是自己一条裁决链（endpointintake.decideIngress）；
// 但**裁完就共用同一个状态机**（enqueue）—— 排队、补发、到期删正文那些事不该有两套实现。
//
// ⚠ 装配在**模块顶层**读契约是安全的、也是刻意的：本文件被 lib/app.js 那段 try require 进来，
//   契约不达标时抛的是可降级的 SHAPE ⇒ 启动日志当场说破原因，而不是等第一条请求才冒 500
//   （A5 那次实测踩过：新模块在顶层读契约本身没问题，怕的是它在 try 之外）。
const endpointIngress = createEndpointIngress(contract);

/// POST 形态的口令在 Authorization: Bearer 里。两种形态都不许把口令放进 query ——
/// URL 的 query 会被 access log、浏览器历史与中间代理各留一份副本，而脱敏规则只管路径段。
function bearerSecret(req) {
  const raw = String(
    req.headers && req.headers.authorization ? req.headers.authorization : '',
  ).trim();
  const match = /^Bearer\s+(\S+)$/i.exec(raw);
  return match ? match[1] : '';
}

function handleEndpointIngress(req, res, endpointId, secret, method) {
  const now = Date.now();
  const ip = req.ip || 'unknown';
  // T190：unifiedpush 端点收原始字节，不解析 JSON。通知端点收到非 JSON body 时
  // message 仍是默认形状，裁决按"空载荷"回 400 —— 不能把 Buffer 当对象读成 500。
  const opaqueBody = Buffer.isBuffer(req.body) ? req.body : null;
  const message = readIngress(contract, req.query, opaqueBody ? {} : req.body);
  const endpoints = loadEndpoints();
  const secure =
    req.secure === true || String(req.headers['x-forwarded-proto'] || '').toLowerCase() === 'https';
  const verdict = endpointIngress.decide({
    endpoints,
    endpointId,
    secret,
    message,
    opaqueBody,
    secure,
    ip,
    method,
    now,
  });
  if (!verdict.ok) {
    if (verdict.logEndpointId) {
      recordEndpointCall(
        contract,
        endpoints,
        verdict.logEndpointId,
        { at: now, ip, outcome: verdict.logOutcome },
        now,
        endpointIngress.state.endpointCfg,
      );
    }
    if (verdict.retryAfter) res.set('Retry-After', String(verdict.retryAfter));
    // T180：端点收单这一档被配额拦下时，同样要把「哪一档」说出来（与按 IP / 按设备地址那两档一致）。
    if (verdict.quotaWindow) res.set(quotaWindowHeader, verdict.quotaWindow);
    // 失败响应最多一个 receipt（能力被拒那种"对方必须知道该改什么"的），其余空 body：
    // 这一面同时开着"这把口令对不对"的探测面，能少说一个字就少说一个字。
    return res.status(verdict.status).json(verdict.receipt ? { receipt: verdict.receipt } : {});
  }
  const messages = loadMessages();
  // ⚠ sender 用一个**明显不是设备地址**的形状：端点没有取货通道，这条 202 就是它的回执。
  //   填一个地址码形状会怎样？receiptsForSender 会往一个不存在的人身上堆回执，
  //   而那堆东西永远不会被取走，也没有任何 poll 能看见 —— 存储被无声占着。
  const result = enqueue(
    contract,
    messages,
    {
      sender: `endpoint:${verdict.endpointId}`,
      device: verdict.target,
      // `message.type` 到这一步一定是**词表内且不超过本面档位上限**的那个词：不认识的取值在
      // `readIngress` 里就按契约 `endpoint.ingress.unknownTypeAs` 折过价，越权的那两个词在 ⑤ 已被 403。
      // 这里写死 `'notice'` 会变成第二个真值来源（契约把缺省档改成别的词时，闸门按新的放、队列落旧的）。
      // ⚠ `item` 必须留空串：本面的授权清单恒为空，第三方载荷里那个 `item` 只是它自己的字段名。
      type: message.type,
      item: '',
      // T190：不透明载荷走 body 这一格（base64），title 恒空。设备侧不靠 type 认它，
      // 靠 sender 的 `endpoint:<id>` 去查本机 distributor 实例表 —— 普通通知端点没有那一行。
      // 空 payload 也合法：空串经 sealContent 仍是非空密文，"可投递却没有正文"那条不变量不受影响。
      title: verdict.opaque ? '' : message.title,
      body: verdict.opaque ? verdict.payload.toString('base64') : message.body,
      dedupeId: verdict.opaque ? '' : message.dedupeId,
      // T226：端点形态带来的来源应用名，随信封一起封（不建列、不进日志）。
      appName: verdict.opaque ? '' : message.appName,
    },
    now,
    process.env.ENCRYPTION_KEY,
  );
  saveMessages(messages);
  // T185：端点入口排进来的货同样是给目标设备的 —— 它在 poll 里 hold 着，叫醒它。
  wakeDevice(normalize(alphabetFromContract(contract), result.message.device));
  // 调用日志只在**认出了端点**时记（随机 id 不该能凭空造出条目），且只记元数据：
  // 正文与标题一个字节都不进日志（契约 endpoint.callLog.fields 钉着这一点）。
  recordEndpointCall(
    contract,
    endpoints,
    verdict.logEndpointId,
    {
      at: now,
      ip,
      outcome: result.action === 'duplicate' ? 'duplicate' : 'queued',
    },
    now,
    endpointIngress.state.endpointCfg,
  );
  return res.status(verdict.status).json({
    messageId: result.message.messageId,
    action: result.action,
    evicted: result.evicted.map((e) => e.messageId),
  });
}

// ── POST /p/:endpointId/probe：端点档的干跑（T106 片①b）──────────────────
//
// 它填的是 T106 片① 留下的那一格：签名面的 `/probe` 只能问「这台到那台设备的链路立不立得住」，
// 而一条 webhook 目标的幻念通道走的是**另一类鉴权**（共享长期口令，没有签名），当时没有路可走，
// 于是那一族的健康度仍只由人手动测那两枚写（`probeFnthinkChannels` 对它 `continue`）。
//
// ⚠ 为什么**不**并进签名面那条 `/probe`：那条的每一条 clientEvents 都在 mayNotCarry 里明令禁止
//   endpointSecret —— 合并就得把口令塞进被签的载荷，那是新开的一条红线，而不是一处方便。
//   这里走的是端点面自己的鉴权（Bearer 头），与 postBearerPath 那条**同一个出示方式**。
//
// 三条这一发特有的口径：
//  ① 判序一步不少（传输→口令/存在性/IP→方法→能力→目标绑定），跳一条就是绿徽标配一条真发进不去的通知；
//  ② 不读任何载荷字段（`readIngress(contract, {}, {})` 拿的是协议默认形状）⇒「带正文来探测」
//     不会顺手投进一条正文；也因此绿灯只承诺「这条入口现在收得进默认形状」，不承诺具体某条；
//  ③ 结论走正文、状态码恒 200：口令错 / 端点不存在 / IP 不在名单 / 已吊销 / 没绑设备 / 明文传输
//     六种在这一发上**同形**（一枚红）。收单那条用 401 同形守住的性质，这里用「永远 200」守得更严，
//     而设备侧的徽标本来就只能画一种红。
//
// ⚠ **注册顺序在这里有语义**：必须排在 `/p/:endpointId/:secret` 之前。Express 按注册顺序匹配，
//   排错了就是把字面量 `probe` 当成口令送去收单 ⇒ 401，表现是「口令错了」而实际是路由没接上。
//   契约那条尾段必须是字面量的校验管不到顺序，所以顺序由用例钉住（fnthink-endpoint-probe.test.js）。
function handleEndpointProbe(req, res) {
  const now = Date.now();
  const ip = req.ip || 'unknown';
  const endpoints = loadEndpoints();
  const secure =
    req.secure === true || String(req.headers['x-forwarded-proto'] || '').toLowerCase() === 'https';
  const verdict = endpointIngress.decide({
    endpoints,
    endpointId: req.params.endpointId,
    secret: bearerSecret(req),
    // ② 载荷：一个字段都不读 —— 请求体与 query 根本不交给裁决，所以「带一段正文来探测」
    //   既不会投进一条正文，也不会让探针去回答「我这条正文合不合格」。
    message: readIngress(contract, {}, {}),
    secure,
    ip,
    // 用请求的真实方法而不是硬编码 'POST'：这条路由今天只注册了 POST（见下面的注册
    // 顺序注释），所以两者等价；但硬编码的那一份在将来有人补一条 GET 探针时不会报错，
    // 只会让 ④ 那道 postOnly 判定永远不执行 —— 而"探针走的是哪条路"就静默地变了。
    method: req.method,
    now,
    dryRun: true,
  });
  // ③ 永远 200 + 结论在正文；结论键用签名面那一枚作者（PROBE_READY_FIELD），不在此另起名字。
  // ⚠ 这里**不** recordEndpointCall：契约 endpoint.probe.writesCallLog=false，装载时已断言。
  //   调用日志是有界环，自动重探每轮塞几行就会把自己要观察的那份历史挤掉。
  res.status(200).json({ [PROBE_READY_FIELD]: !!verdict.ok, serverTime: now });
}

// ── GET /p/:endpointId/status：端点终态查询（P0）──────────────────────────
//
// 202 只是「已受理」：端点没有取货通道，设备面的 /poll 与回执都只认设备签名，
// 调用方原本无法回答「我那条最终到没到」。这一条只读、用与收单同一把 Bearer 口令、
// 同一套 IP 白名单；回状态与时间，正文/标题/目标设备一概不回。
// 不记 callLog（契约 endpoint.status.writesCallLog=false）：查询会被轮询，
// 每查一次都记进有界日志会把真正要排查的收单记录挤掉。
function handleEndpointStatus(req, res, endpointId) {
  const now = Date.now();
  const ip = req.ip || 'unknown';
  const secure =
    req.secure === true || String(req.headers['x-forwarded-proto'] || '').toLowerCase() === 'https';
  // 与收单同一条传输纪律：明文的 Bearer 口令同样不许上路。
  if (!secure && !insecureAllowed()) {
    return res.status(statusCode(contract, 'forbidden')).end();
  }
  const endpoints = loadEndpoints();
  const found = findEndpointBySecret(
    contract,
    endpoints,
    bearerSecret(req),
    now,
    endpointIngress.state.endpointCfg,
  );
  // 口令错 / 端点不存在 / URL 里的 endpointId 与口令不属于同一端点 / IP 不在白名单：
  // 对外一律 401 空 body，与收单那条同形（不送枚举面）。
  if (!found || found.id !== endpointId || !endpointIpAllowed(found, ip)) {
    return res.status(statusCode(contract, 'unauthorized')).end();
  }
  const messageId = String((req.query && req.query.messageId) || '');
  const message = loadMessages()[messageId];
  // 「不存在」与「不是这个端点发的」同形：messageId 虽然随机，也不额外送一个枚举面。
  if (!message || message.sender !== `endpoint:${found.id}`) {
    return res.status(statusCode(contract, 'forbidden')).end();
  }
  return res.status(200).json({
    messageId: message.messageId,
    state: message.state,
    terminal: isTerminal(contract, message.state),
    queuedAt: message.queuedAt || 0,
    updatedAt: message.updatedAt || 0,
    receipt: message.receipt || null,
  });
}

router.get(
  '/p/:endpointId/status',
  asyncHandler(async (req, res) => handleEndpointStatus(req, res, req.params.endpointId)),
);

router.post(
  '/p/:endpointId/probe',
  asyncHandler(async (req, res) => handleEndpointProbe(req, res)),
);

router.get(
  '/p/:endpointId/:secret',
  asyncHandler(async (req, res) =>
    handleEndpointIngress(req, res, req.params.endpointId, req.params.secret, 'GET'),
  ),
);

router.post(
  '/p/:endpointId/:secret',
  asyncHandler(async (req, res) =>
    handleEndpointIngress(req, res, req.params.endpointId, req.params.secret, 'POST'),
  ),
);

router.post(
  '/p/:endpointId',
  asyncHandler(async (req, res) =>
    handleEndpointIngress(req, res, req.params.endpointId, bearerSecret(req), 'POST'),
  ),
);

module.exports = { router, contract };
