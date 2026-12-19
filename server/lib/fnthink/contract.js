/* @fnthink-file
 * @file        server/lib/fnthink/contract.js
 * @fileVersion 14
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

// 幻念推送协议契约（T71）· 服务端这一半。
//
// 单一真值是 `server/protocol/fnthink-v1.json`：Dart 侧（packages/fnthink_push）与这里
// 都读同一份，**谁都不许把表抄进代码**。抄一份的下场在本仓库已经见过多次——
// 两份常量一开始一致，第一次改动只落到一边，而它不会报错，只会表现成
// "设备按 7 天排队、服务端第 3 天就删了"这类查不出来的缺陷。
//
// 这里只放取值与一条真正会跑的逻辑（字段容错取词），不放业务：端点、投递状态机、
// 能力分级各自在后续任务里实现，都从这里读表。
//
// ⚠ 在线阈值换算**不在本文件**：它的唯一作者是 `devicestore.devicePresence`
// （契约 presence 段明文：「在线/离线/未知三态的唯一作者是服务端 devicestore.devicePresence，
// 在线 = onlineThresholdMultiplier × 拉取间隔 内 poll 过」）。B32 之前这里还有一份
// `onlineThresholdMs`，零生产调用方、只被自己的测试钉着 —— 两份各算各的，算错一格
// 不会有任何用例红。已删除，别再加回来。

'use strict';

const fs = require('fs');
const path = require('path');

/// 本模块实现的协议主版本。与契约文件里的 `contractVersion` 不一致就必须拒绝，
/// 而不是"能读多少算多少"——半懂不懂地解释一个新协议比直接报错危险得多。
const SUPPORTED_MAJOR = 1;

/// 协议面会读的状态码名字。**不是第二份状态码表**（数值仍然只从契约读），
/// 只回答"启动闸要知道哪些名字必须有"。
///
/// 来源是 51 处 `statusCode(contract, name)` 调用点：routes.js 27、endpointintake 10、
/// events 5、verify 5、bodylimit 2、ratelimit 1、senderquota 1。
/// 以前这张表一格不验，缺 `forbidden` 这类**只在请求期读**的名字时服务照常起来，
/// 协议面每个走到那一格的请求回 500（`asyncHandler` 当年不看标签）；
/// 缺 `requestTooLarge` / `rateLimited` 这种**模块顶层**读的名字时，模块加载就抛。
/// 新增调用点时必须把名字加进来 —— `fnthink-contract.test.js` 有一例扫源码对账。
const REQUIRED_STATUS_CODES = [
  'badRequest',
  'duplicate',
  'expired',
  'forbidden',
  'queued',
  'rateLimited',
  'requestTooLarge',
  'unauthorized',
];

/// 契约文件位置：默认取 `server/protocol/`（随 server/ 一起部署）；非常规布局
/// 可以用 `FNTHINK_CONTRACT` 把它指过去。
const CONTRACT_FILE = process.env.FNTHINK_CONTRACT
  ? path.resolve(process.env.FNTHINK_CONTRACT)
  : path.resolve(__dirname, '..', '..', 'protocol', 'fnthink-v1.json');

// 契约层面的失败必须能被调用方**按种类**判断，而不是靠比对错误文案（文案一改，判断就瞎）。
// code 只可能是这四种：MISSING（文件读不到）/ UNPARSEABLE（不是合法 JSON 或顶层不是对象）/
// UNSUPPORTED（协议名形状或主版本这台实现不认识）/ SHAPE（文件在、能解析、版本也认识，但
// **内容缺这台实现要读的那些数** —— 典型形状就是只换了代码而 `server/protocol` 里仍是上一批次那份）。
// 除此之外冒出来的异常一律是代码 bug —— 挂载方（lib/app.js）不许把它们咽成"协议不可用"：
// 本片就实测过一次 app.js 漏 `require('./store')` 抛 ReferenceError，被那道降级 catch 吞掉，
// 日志上一句"请把契约文件放到 server/protocol/"就把 bug 伪装成了部署问题。
// ⚠ SHAPE 只许由取数处**显式**用 shapeError() 打，绝不在 catch 里按"异常从哪个文件来"判断 ——
//   那样任何 TypeError 都会被抓成"契约不可用"，上面那条教训就白记了。
//   为什么这一类必须能降级而不是崩在启动：它与 MISSING 是同一族部署问题，而崩掉的爆炸半径是
//   整台风服务，其中包括与幻念推送毫无关系的 `/api/version`（所有设备的更新通道）与管理后台。
//   A1 那次的部署口径写的是"新代码配旧契约 ⇒ 协议面降级 503"，而当时代码走的是崩启动 ——
//   #130-A4 加 alerts 段时把这条不一致逼了出来，按口径修正了代码。
const CONTRACT_MISSING = 'FNTHINK_CONTRACT_MISSING';
const CONTRACT_UNPARSEABLE = 'FNTHINK_CONTRACT_UNPARSEABLE';
const CONTRACT_UNSUPPORTED = 'FNTHINK_CONTRACT_UNSUPPORTED';
const CONTRACT_SHAPE = 'FNTHINK_CONTRACT_SHAPE';

function tagged(code, cause) {
  cause.code = code;
  return cause;
}

/// 契约内容不达标（缺键、非正数、名单为空、两份名单重叠⋯⋯）都由这里打，取数函数自己不造种类。
function shapeError(message) {
  return tagged(CONTRACT_SHAPE, new Error(message));
}

/// 只有这四类契约层面的失败可以降级；其它异常必须继续往上抛。
function isContractAvailabilityError(err) {
  return (
    err &&
    [CONTRACT_MISSING, CONTRACT_UNPARSEABLE, CONTRACT_UNSUPPORTED, CONTRACT_SHAPE].includes(
      err.code,
    )
  );
}

function loadContract() {
  let text;
  try {
    text = fs.readFileSync(CONTRACT_FILE, 'utf8');
  } catch (e) {
    throw tagged(CONTRACT_MISSING, new Error(`读不到契约文件 ${CONTRACT_FILE}：${e.message}`));
  }
  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch (e) {
    throw tagged(CONTRACT_UNPARSEABLE, new Error(`契约文件不是合法 JSON：${e.message}`));
  }
  // JSON 数组也是 object —— 但 `contract.protocol` 在数组上是 undefined，
  // 于是"顶层不是对象"这种形状错误会以"协议名不合法"的面目报出来，把排查方向带偏。
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw tagged(CONTRACT_UNPARSEABLE, new Error(`契约文件顶层必须是对象：${CONTRACT_FILE}`));
  }
  return parsed;
}

/// 版本闸门：不兼容时抛错（调用方在启动时跑一次，运行期不再判）。
function assertSupported(contract) {
  const declared = /^fnthink-v(\d+)$/.exec(contract.protocol);
  if (!declared) {
    throw tagged(
      CONTRACT_UNSUPPORTED,
      new Error(`protocol 名不是 fnthink-v<N> 的形状：${contract.protocol}`),
    );
  }
  if (Number(declared[1]) !== contract.contractVersion) {
    throw tagged(
      CONTRACT_UNSUPPORTED,
      new Error(
        `protocol 名里的版本（v${declared[1]}）与 contractVersion（${contract.contractVersion}）不一致`,
      ),
    );
  }
  if (contract.contractVersion !== SUPPORTED_MAJOR) {
    throw tagged(
      CONTRACT_UNSUPPORTED,
      new Error(
        `契约 contractVersion=${contract.contractVersion}，服务端只实现到 v${SUPPORTED_MAJOR}`,
      ),
    );
  }
  // 边缘回源超时是这组数字的外部上限：EdgeOne 当前 60s（控制台规则 `push回源超时60s`），
  // Cloudflare 默认 100s。被 hold 的请求一旦超过最紧的 60s，边缘会先放弃连接并回 524/554；
  // 而源站可能已把消息取成 delivering ⇒ 客户端收不到响应，要等 ackDeadlineSeconds 才退回。
  // 这一闸放在启动闸里：宁可协议面降级 503，也不让一台"必被边缘掐"的配置上线。
  const presence = contract.presence || {};
  const stream = presence.stream || {};
  const longPoll = presence.longPoll || {};
  const gateway = presence.gatewayTimeouts || {};
  const edgeoneSeconds = gateway.edgeoneSeconds;
  const cloudflareSeconds = gateway.cloudflareSeconds;
  if (
    !(typeof edgeoneSeconds === 'number' && edgeoneSeconds > 0) ||
    !(typeof cloudflareSeconds === 'number' && cloudflareSeconds > 0)
  ) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        'presence.gatewayTimeouts 必须是正数 edgeoneSeconds/cloudflareSeconds：' +
          '边缘回源超时是心跳/长轮询的唯一上限来源',
      ),
    );
  }
  const gatewayTimeout = Math.min(edgeoneSeconds, cloudflareSeconds);
  // 在线阈值换算的输入（B32）：唯一作者是 devicestore.isOnline / devicePresence，
  // 但这两格以前启动闸不看 —— 缺格/类型错时服务照常起来，第一个读在线状态的管理面请求
  // 才抛。放进启动闸：契约缺格 ⇒ 503 降级，与 B33 同一条纪律。
  const pollDefault = (presence.pollIntervalSeconds || {}).default;
  if (!(typeof pollDefault === 'number' && pollDefault > 0)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(`presence.pollIntervalSeconds.default 必须是正数：${JSON.stringify(pollDefault)}`),
    );
  }
  const onlineMultiplier = presence.onlineThresholdMultiplier;
  if (!(Number.isInteger(onlineMultiplier) && onlineMultiplier > 0)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `presence.onlineThresholdMultiplier 必须是正整数：${JSON.stringify(onlineMultiplier)}`,
      ),
    );
  }
  // 心跳间隔（B46）：它是端侧判死的唯一输入（`isStreamStale` 用
  // `heartbeatSeconds × 2500 ms` 判「静默断了」），也是 routes.js 唯一一处 setInterval 的周期。
  // 以前这一格「缺席也放行」（`value === undefined` 就 continue），routes.js 再用
  // `Math.max(5, Number(…) || 20)` 补一个硬下界与一个默认值 —— 契约给 1 时服务端每 5s
  // 才 ping，而端侧 2.5s 就判死 ⇒ 每条流都被误判 degraded；缺格时两端一个用 20、一个
  // （Dart streamSpec「不补默认值」）直接拒。这里对齐 Dart：**必须是正整数**，不补默认值，
  // 且严格小于边缘回源超时。
  const heartbeat = stream.heartbeatSeconds;
  if (!(Number.isInteger(heartbeat) && heartbeat >= 1 && heartbeat < gatewayTimeout)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `presence.stream.heartbeatSeconds 必须是 1–${gatewayTimeout - 1} 的整数：` +
          `${JSON.stringify(heartbeat)}（端侧 isStreamStale 用 heartbeatSeconds × 2500ms 判死；` +
          '不许补默认值 —— 与 Dart streamSpec 同一口径）',
      ),
    );
  }
  // longPoll 的两格可缺省；在的时候同样不许越过边缘回源超时。
  for (const [name, value] of [
    ['presence.longPoll.waitSeconds', longPoll.waitSeconds],
    ['presence.longPoll.maxWaitSeconds', longPoll.maxWaitSeconds],
  ]) {
    if (value === undefined) continue;
    if (!(typeof value === 'number' && value < gatewayTimeout)) {
      throw tagged(
        CONTRACT_SHAPE,
        new Error(
          `${name}=${value} 必须严格小于边缘回源超时 ${gatewayTimeout}s` +
            `（EdgeOne ${edgeoneSeconds}s / Cloudflare ${cloudflareSeconds}s）：` +
            '否则边缘会先放弃被 hold 的连接并回 524/554，被取走的消息要等 ack 期限才退回',
        ),
      );
    }
  }
  // T217-B：首次投递的短回收窗必须存在，且必须盖住一次最长 hold + 10s 网络余量、
  // 又不越过长窗。少了它，首次响应被边缘掐掉的消息仍要等满 ackDeadlineSeconds。
  const delivery = contract.delivery || {};
  const ackDeadline = delivery.ackDeadlineSeconds;
  const firstDeadline = delivery.firstDeliveryAckDeadlineSeconds;
  if (!(Number.isInteger(ackDeadline) && ackDeadline > 0)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(`delivery.ackDeadlineSeconds 必须是正整数：${ackDeadline}`),
    );
  }
  if (!(Number.isInteger(firstDeadline) && firstDeadline > 0)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(`delivery.firstDeliveryAckDeadlineSeconds 必须是正整数：${firstDeadline}`),
    );
  }
  if (firstDeadline >= ackDeadline) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `delivery.firstDeliveryAckDeadlineSeconds（${firstDeadline}）必须小于 ` +
          `ackDeadlineSeconds（${ackDeadline}）：短窗越过长窗就没有意义`,
      ),
    );
  }
  if (typeof longPoll.maxWaitSeconds === 'number' && firstDeadline < longPoll.maxWaitSeconds + 10) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `delivery.firstDeliveryAckDeadlineSeconds（${firstDeadline}）必须至少是 ` +
          `longPoll.maxWaitSeconds（${longPoll.maxWaitSeconds}）+ 10s：` +
          '否则一次正常的最长 hold 也会被误判成丢 ack',
      ),
    );
  }
  if (typeof longPoll.waitSeconds === 'number' && firstDeadline < longPoll.waitSeconds * 2) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `delivery.firstDeliveryAckDeadlineSeconds（${firstDeadline}）必须至少是 ` +
          `2× longPoll.waitSeconds（${longPoll.waitSeconds}）：短窗至少覆盖两个常态 hold`,
      ),
    );
  }

  // ── 签名段（B38）──
  // 这一段此前**只有 Dart 侧 `validate()` 校验**，服务端 `assertSupported` 完全不看；契约签名段
  // 坏掉时服务端照常启动，表现是全量 403 `rejected_unsigned`（`canonicalBytes` 抛被
  // `verifyIdentity` 吞成 forbidden('fields')、`publicKeyFromRaw` 抛被 `verifySignature`
  // 吞成 false）—— 与「你的钥匙不对」**同形**，排查时看不出是契约坏了。
  // 以下逐条对齐 `packages/fnthink_push/lib/src/contract.dart` 的「── 签名 ──」一节：
  // 两端对同一份契约「能不能用」必须同一套口径，否则又回到「各补一个默认值就是第二份实现」。
  const signature = contract.signature || {};
  const order = signature.canonicalOrder;
  if (!Array.isArray(order) || order.length === 0) {
    throw tagged(CONTRACT_SHAPE, new Error('signature.canonicalOrder 为空'));
  }
  if (new Set(order).size !== order.length) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(`signature.canonicalOrder 有重复字段：${order.join(',')}`),
    );
  }
  for (const required of ['version', 'type', 'target', 'ts', 'nonce', 'body']) {
    if (!order.includes(required)) {
      throw tagged(CONTRACT_SHAPE, new Error(`签名规范化顺序缺了 ${required}：${order.join(',')}`));
    }
  }
  if (!(typeof signature.separator === 'string' && signature.separator.length > 0)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error('signature.separator 不能缺省或空串：两端各补一个默认值就是第二份实现'),
    );
  }
  if (signature.trustLocalClock !== false) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error('signature.trustLocalClock 必须是 false：设备自算偏移，不信本机时钟'),
    );
  }
  if (signature.timestampSource !== 'serverTime') {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(`signature.timestampSource 必须是 serverTime：${signature.timestampSource}`),
    );
  }
  if (signature.nonceDedupe !== true) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error('signature.nonceDedupe 必须为 true（双端去重是防重放的一半）'),
    );
  }
  if (signature.verifyOnlyForWhitelistedKeys !== true) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error('signature.verifyOnlyForWhitelistedKeys 必须为 true：只对白名单内公钥验签'),
    );
  }
  const skew = signature.maxSkewSeconds;
  const dedupe = signature.nonceDedupeSeconds;
  if (!(Number.isInteger(skew) && skew > 0)) {
    throw tagged(CONTRACT_SHAPE, new Error(`signature.maxSkewSeconds 必须是正数：${skew}`));
  }
  if (!(Number.isInteger(dedupe) && dedupe >= skew * 2)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `signature.nonceDedupeSeconds（${dedupe}）必须不小于 2 × maxSkewSeconds（${skew}）：` +
          '否则一条"迟到在容差外、但仍在去重窗口内"的重放会两边都不管',
      ),
    );
  }
  // 一根轴只许有一个旋钮（同 Dart 侧）：skew 类的**数值**键只许 maxSkewSeconds 一个。
  // `maxSkewWhy` 那种解释性字符串不算第二个旋钮。
  const skewKeys = Object.keys(signature)
    .filter((key) => key.toLowerCase().includes('skew') && typeof signature[key] === 'number')
    .sort();
  if (skewKeys.length !== 1 || skewKeys[0] !== 'maxSkewSeconds') {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `signature 段里 skew 类的数值键必须只有 maxSkewSeconds 一个，实为 ${skewKeys.join(',')}`,
      ),
    );
  }
  const encoding = signature.publicKeyEncoding || {};
  const spkiPrefix = encoding.spkiPrefixHex;
  if (!(typeof spkiPrefix === 'string' && spkiPrefix.length === 24 && /^302a/.test(spkiPrefix))) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        'signature.publicKeyEncoding.spkiPrefixHex 必须是 12 字节的 Ed25519 SPKI 头（以 302a 开头）',
      ),
    );
  }
  if (encoding.rawLength !== 32) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(`signature.publicKeyEncoding.rawLength 必须是 32：${encoding.rawLength}`),
    );
  }
  // `isReceipt` 是 `(contract.receipts || []).includes(name)` —— 表本身不是非空字符串数组时，
  // 它要么抛**未打标签的 TypeError**（`{}` ⇒ `includes is not a function` ⇒ `app.js` 的
  // `isContractAvailabilityError` 判 false ⇒ `throw e`，契约问题伪装成代码崩、启动直接挂，
  // 而不是 503 降级），要么退化成**子串匹配**（`"rejected_unsigned".includes("unsigned")` ⇒
  // 表外词过闸、对外回执就是那个词）。两格都窄，第二格正是 B38 要消灭的形状：契约坏了、闸门放行。
  // B38 回执①。
  const receiptsTable = contract.receipts;
  if (
    !Array.isArray(receiptsTable) ||
    receiptsTable.length === 0 ||
    receiptsTable.some((r) => typeof r !== 'string' || r === '') ||
    new Set(receiptsTable).size !== receiptsTable.length
  ) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `receipts 必须是非空、无重复的字符串表（实为 ${JSON.stringify(receiptsTable)}）：` +
          'isReceipt 直接吃这张表 —— 非数组会抛未打标签的 TypeError（启动崩而不是 503），' +
          '字符串会退化成子串匹配（表外词也能过闸）',
      ),
    );
  }
  const onFailure = signature.onFailure || {};
  if (onFailure.count !== true) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error('signature.onFailure.count 必须是 true：拒了不留数就是静默丢弃'),
    );
  }
  // ⚠ `receipt` 也必须是 `receipts` 表里的一个词（B38 回执①，与 B38 完全同形的那一格）：
  // `routes.js` 在**模块加载时**就读它当「身份未证明」那一段的对外回执
  // （`const unsignedReceipt = String(...receipt)`，约 20 处 `sendFailure(..., unsignedReceipt)`）。
  // 缺省 ⇒ 闸门放行、对外回执变成字面量 `"undefined"`；写成表外的词 ⇒ 闸门放行、那个错词
  // 就原样发给设备（`isReceipt` = false）。Dart 侧「── 回执 ──」一节本来就报这一格，
  // 这里不补就还是「服务端不降级、现场像钥匙不对」。
  if (!isReceipt(contract, onFailure.receipt)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `signature.onFailure.receipt 必须是 receipts 表里的一个词（实为 ${JSON.stringify(
          onFailure.receipt,
        )}）：routes.js 在模块加载时读它当「身份未证明」的对外回执`,
      ),
    );
  }
  // ── 状态码表（B33 回执①）──
  // 这张表是协议面的硬依赖：51 处 `statusCode(contract, name)` 全部从它取数。
  // 以前一格都不验 —— 缺名字的表现按读取时点分成两种，两种都不是"503 降级"：
  //   · 模块顶层读（bodylimit 的 requestTooLarge/badRequest、senderquota 的 rateLimited）
  //     ⇒ 模块加载直接抛；
  //   · 请求期读（routes.js / endpointintake / events / verify）⇒ 请求回 500。
  // 现在形状 + 必需名字在启动闸里一次验完：契约缺格 ⇒ 明确 503，不再等到某个请求才暴露。
  // 名字清单只列"协议面会读哪些键"，数值仍只从契约读 —— 不是第二份状态码表。
  const codes = contract.statusCodes;
  if (!codes || typeof codes !== 'object' || Array.isArray(codes)) {
    throw tagged(CONTRACT_SHAPE, new Error(`statusCodes 必须是对象：${JSON.stringify(codes)}`));
  }
  for (const [name, value] of Object.entries(codes)) {
    // `_` 开头是解释键；`indistinguishable` 是「哪几个名字必须同形」的名单，不是码。
    if (name.startsWith('_') || name === 'indistinguishable') continue;
    if (!(typeof value === 'number' && Number.isInteger(value) && value >= 100 && value <= 599)) {
      throw tagged(
        CONTRACT_SHAPE,
        new Error(`statusCodes.${name} 必须是 100–599 的整数：${JSON.stringify(value)}`),
      );
    }
  }
  for (const name of REQUIRED_STATUS_CODES) {
    statusCode(contract, name); // 缺格 ⇒ shapeError，文案里带名字
  }
  // ── L2 回传参数的上下界（B38 补充）──
  // 这一段此前**只有 Dart 侧 `validate()` 校验**（`packages/fnthink_push/lib/src/contract.dart`
  // 「capabilities.l2.reports」一节），服务端启动闸一格不看。上下界坏掉时服务照常起来，
  // 请求期把「契约坏」判成「用户填错」——`events` 在写表之前就把 reason 折成
  // 400 `rejected_capability`（R87 在写表闸新加的 `contract-shape:` 信号因此在生产里到不了），
  // 排查时看不出是契约坏了。与签名段同一条纪律：两端对同一份契约「能不能用」必须同一套口径。
  // 口径逐条对齐 Dart：count 看 minItems/maxItems、keyword 看 minChars/maxChars，
  // 必须是整数（`Number.isInteger` —— 整值小数 `2.0` 两端都放行、真小数 `2.5` 两端都拒）、
  // 下界 ≥1、上界 ≥ 下界。`argumentKind` 只认 Dart 那四个词：拼错的 kind 会让这一格**整条绕过**，
  // 那是新判据自己带进来的 fail-open。
  const l2Reports = ((contract.capabilities || {}).l2 || {}).reports;
  if (!l2Reports || typeof l2Reports !== 'object' || Array.isArray(l2Reports)) {
    throw tagged(
      CONTRACT_SHAPE,
      new Error(
        `capabilities.l2.reports 必须是对象（实为 ${JSON.stringify(l2Reports)}）：` +
          'L2 回传动作的上下界只从这一张表读，缺了它每一次带 items 的请求都会被判成「用户填错」',
      ),
    );
  }
  for (const [base, spec] of Object.entries(l2Reports)) {
    const kind =
      spec && typeof spec === 'object' && !Array.isArray(spec) ? spec.argumentKind : null;
    if (kind !== 'count' && kind !== 'keyword' && kind !== 'none' && kind !== 'channelTarget') {
      throw tagged(
        CONTRACT_SHAPE,
        new Error(
          `capabilities.l2.reports.${base}.argumentKind 必须是 count、keyword、none 或 channelTarget` +
            `（实为 ${JSON.stringify(kind)}）`,
        ),
      );
    }
    // none / channelTarget 的形状各有自己的单点（`l2.channelTargetShape`），不住这一格。
    const bounds =
      kind === 'count'
        ? ['minItems', 'maxItems']
        : kind === 'keyword'
          ? ['minChars', 'maxChars']
          : null;
    if (!bounds) continue;
    const [minKey, maxKey] = bounds;
    const min = spec[minKey];
    const max = spec[maxKey];
    if (!(Number.isInteger(min) && min >= 1)) {
      throw tagged(
        CONTRACT_SHAPE,
        new Error(
          `capabilities.l2.reports.${base}.${minKey} 必须是 ≥1 的整数（实为 ${JSON.stringify(min)}）`,
        ),
      );
    }
    if (!(Number.isInteger(max) && max >= min)) {
      throw tagged(
        CONTRACT_SHAPE,
        new Error(
          `capabilities.l2.reports.${base}.${maxKey} 必须是不小于 ${minKey} 的整数` +
            `（实为 ${JSON.stringify(max)}）`,
        ),
      );
    }
  }
  // ── 事件规则名单（B33 回执②）──
  // 两个读点都在验签之后的事件处理里，启动期原先没人读 ⇒ 缺这一格时服务照常起来、
  // 带签名的事件请求才炸。这里读一遍，把"契约缺格"提前到启动闸。
  selfOnlyRules(contract);
  return contract;
}

/// 客户端那枚关联键的读法（键名与 `/health` 上那个键名都取自契约 `versionEcho`）。
///
/// ⚠ **不一致时不抛、不降级**：本函数唯一的用途是让「服务器上那份契约是旧的」
/// 这件事**可见**。降级就是 A1 那次部署事故本身（新代码配旧契约 ⇒ 协议面 503，
/// 而崩启动会连带 `/api/version` 与管理后台）—— 那正是我们要避免的结果。
///
/// ⚠ 三档分开报，不折成 `null`：
/// - `match` —— 对得上（或客户端没带，那是老客户端，不该算成不一致）；
/// - `mismatch` —— 带的那个与服务端这份不是同一个数；
/// - `unreadable` —— 带了但不是可比的形状（字符串 / null / 对象）。
///   折成一个布尔的话，"客户端在说谎"与"客户端那枚读不出来"长得一模一样。
function versionEchoSpec(contract) {
  const spec = contract.versionEcho || {};
  const field = typeof spec.field === 'string' ? spec.field : 'contractVersion';
  const healthKey =
    typeof spec.healthKey === 'string' ? spec.healthKey : 'clientContractVersionMismatch';
  return { field, healthKey };
}

function compareClientContractVersion(contract, body) {
  const { field } = versionEchoSpec(contract);
  const source = body && typeof body === 'object' ? body : {};
  if (!Object.prototype.hasOwnProperty.call(source, field)) return 'match';
  const theirs = source[field];
  // 老客户端不带这一格 ⇒ 不算不一致（它压根不知道有这回事）。
  if (theirs === undefined || theirs === null) return 'match';
  if (typeof theirs !== 'number' || !Number.isInteger(theirs)) return 'unreadable';
  return theirs === contract.contractVersion ? 'match' : 'mismatch';
}

/// 这一次请求**带没带**一枚可比的关联键。
///
/// 与 [compareClientContractVersion] 分开，是因为两者答的是**两件事**：判据回答
/// 「带的那枚对不对」，这一格回答「这一发**该不该动收件箱**」。
///
/// ⚠ 为什么要单列一格：收件箱存的是「此刻这台服务器**见过带版本的请求**之后的最后一次
/// 结论」，而 [compareClientContractVersion] 对「没带」答的是 `match` —— 那句话在判据里
/// 是对的（老客户端不该算成不一致），**接上「最后一次」就成了错**：任何一发不带这一格的
/// POST 都会把一台真机刚记下的 `mismatch` 冲成 `match`。而端点收单 / 端点探针的调用方
/// 是 NAS、curl、群晖这些**第三方**，它们永远不会带 `contractVersion`；App 自己的端点干跑
/// 也只发一个空 body。于是只要有人在用端点，这一格就恒为 `match` —— 它存在的全部意义
/// （让「服务器上那份是旧的」可见）被抹平了。
///
/// ⚠ 判据是「**没带 ⇒ 不动**」，不是「没带 ⇒ 记一次 match」：不动与记 match 在
/// `/health` 上长得一模一样（都是 `match` 或都还是原来的值），只有当收件箱里**已经有**
/// 一条真结论时两者才分得开 —— 而那正是本条要保的那一格。
///
/// ⚠ `null` 也算「没带」（JSON 的「没有值」）：第三方 body 里带一个 `contractVersion: null`
/// 不该替别人把结论抹掉。R96 已把契约 `versionEcho._threeVerdicts` 的措辞改齐（null 归
/// `match`，与 [compareClientContractVersion] 同一口径），本函数保留这道判断是为了「不动收件箱」。
function carriesClientContractVersion(contract, body) {
  const { field } = versionEchoSpec(contract);
  const source = body && typeof body === 'object' ? body : {};
  if (!Object.prototype.hasOwnProperty.call(source, field)) return false;
  const theirs = source[field];
  return theirs !== undefined && theirs !== null;
}

/// 同步响应码表（`_` 开头的说明键与 `indistinguishable` 都不算码）。
function statusCodes(contract) {
  const table = contract.statusCodes || {};
  const out = {};
  for (const [key, value] of Object.entries(table)) {
    if (key.startsWith('_') || key === 'indistinguishable') continue;
    if (typeof value === 'number') out[key] = value;
  }
  return out;
}

function statusCode(contract, name) {
  const value = statusCodes(contract)[name];
  if (value === undefined) {
    // B33：这是契约缺一格，不是代码 bug —— 必须按种类判（否则 app.js 会 throw 成整站崩）。
    throw shapeError(`状态码表里没有 ${name}（新增状态必须先改契约文件）`);
  }
  return value;
}

function isReceipt(contract, name) {
  return (contract.receipts || []).includes(name);
}

/// 签名的规范化字节顺序：**顺序本身就是协议**，换序即换签名。
function canonicalOrder(contract) {
  return (contract.signature && contract.signature.canonicalOrder) || [];
}

/// 「这一步能作用于谁」的规则名单（契约 `clientEvents.selfOnlyRules`）。
/// 名单从契约读、代码里不写第二份：写死了，将来契约新增一条规则时的表现是
/// 「名单上有、实现里没分支」，而那不会报错 —— 第一片的判据就是这么瞎的。
function selfOnlyRules(contract) {
  const rules = (contract.clientEvents || {}).selfOnlyRules;
  if (!Array.isArray(rules) || rules.length === 0) {
    // 与 statusCode 同一条纪律（B33）：契约缺名单是可降级的 SHAPE，不是代码 bug。
    throw shapeError(
      '契约缺 clientEvents.selfOnlyRules（不补默认名单：补了就等于在代码里发明一种作用范围）',
    );
  }
  if (rules.some((rule) => typeof rule !== 'string' || rule === '')) {
    throw shapeError(`clientEvents.selfOnlyRules 的元素必须是非空字符串：${JSON.stringify(rules)}`);
  }
  if (new Set(rules).size !== rules.length) {
    throw shapeError(`clientEvents.selfOnlyRules 有重复项：${JSON.stringify(rules)}`);
  }
  return rules.slice();
}

/// 字段容错的别名表（title / body）。首项就是规范名。
function aliasesFor(contract, field) {
  const list = (contract.fieldTolerance || {})[field] || [];
  return list;
}

/// 沿点分路径在**外部载荷**里取值（`text.content` 这种嵌一层的正文）。
/// 每一段都只认 own property —— 与 `resolvePath` 同一条纪律，而且这里的输入完全来自请求：
/// `{"text":{"constructor":…}}` 不该顺着原型链摸到东西去。走到非对象上就停手回 undefined。
function readAliasPath(source, path) {
  let node = source;
  for (const key of String(path).split('.')) {
    if (node === null || typeof node !== 'object') return undefined;
    if (!Object.prototype.hasOwnProperty.call(node, key)) return undefined;
    node = node[key];
  }
  return node;
}

/// 按契约的"取第一个非空"规则从外部载荷里取一个规范字段。
/// 这是本模块唯一真正跑在请求路径上的函数：每接一个新平台都要改服务端，
/// 就是因为没有这一层（别名表可以扩，代码不用动）。
///
/// ⚠ **值是对象或数组时跳过这一档、继续往下找别名**，不许 `String(v)` 兜底。
///   钉钉／企业微信的形状是 `{"msgtype":"text","text":{"content":"…"}}`：顶层那个
///   `text` 是个对象，转成字符串就是 `[object Object]`，而 intake 那道闸是"标题正文
///   **都**空才拒" ⇒ 一半是乱码就放行，用户收到的是一条标题写着 `[object Object]`
///   的通知。宁可少取一档，也不要把容器当值。
function pickField(contract, field, source) {
  const aliases = aliasesFor(contract, field);
  const pick = aliases.length > 0 ? aliases : [field];
  for (const key of pick) {
    const value = readAliasPath(source, key);
    if (value === null || value === undefined) continue;
    if (typeof value === 'object') continue;
    const text = typeof value === 'string' ? value : String(value);
    if (text.trim() !== '') return text;
  }
  return '';
}

/// 按点分路径取契约里的值：`pairRequest.ttlSecondsFrom`、`pair.levelCeilingFrom` 这类
/// 「一个键引用另一个键」的关系就靠它解析，省得在代码里再写一份秒数或档位。
/// 取不到返回 undefined —— 调用方必须自己判并抛，这里**不补默认值**：
/// "引用没解析到就按一个常用值办"正是本仓反复见过的那类静默（skew 那两个旋钮就是它）。
/// 用 hasOwnProperty 而不是 `in`：契约文件是部署侧可以被人手改的，
/// `ttlSecondsFrom: "constructor"` 这种输入不该顺着原型链拿到东西。
/// ⚠ B34：这一层**缺键与中间节点形状错不可区分** —— 下面那个条件把「节点是 null / 不是对象」
///   与「节点没有这个键」三种情况合并成一个 `undefined`。实测把 `presence` 改成字符串与把
///   `presence` 删掉，两端产出**一字不差的同一组诊断**（服务端同一句 SHAPE、Dart 同样 19 条）。
///   要区分就得让 resolvePath 能报「中间节点不是对象」，那会改到两端所有取数口的诊断文案；
///   这两组诊断今天没有生产读者（只有测试在读），维护者 2026-12-13 拍板**改口径、不改实现**。
function resolvePath(contract, dotted) {
  let node = contract;
  for (const key of String(dotted === undefined ? '' : dotted).split('.')) {
    if (!node || typeof node !== 'object' || !Object.prototype.hasOwnProperty.call(node, key)) {
      return undefined;
    }
    node = node[key];
  }
  return node;
}

module.exports = {
  SUPPORTED_MAJOR,
  REQUIRED_STATUS_CODES,
  CONTRACT_FILE,
  CONTRACT_MISSING,
  CONTRACT_UNPARSEABLE,
  CONTRACT_UNSUPPORTED,
  CONTRACT_SHAPE,
  shapeError,
  isContractAvailabilityError,
  loadContract,
  assertSupported,
  statusCodes,
  statusCode,
  isReceipt,
  canonicalOrder,
  selfOnlyRules,
  resolvePath,
  aliasesFor,
  pickField,
  versionEchoSpec,
  compareClientContractVersion,
  carriesClientContractVersion,
};
