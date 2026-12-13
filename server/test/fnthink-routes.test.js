// 幻念推送 HTTP 入口（#126）的真实请求测试。
//
// 这一批盯的不是"纯函数返回值"（那些在 fnthink-verify / fnthink-events / fnthink-messagestore 里），
// 而是**接上线之后才会出现**的四件事：
//  ① 响应体的形状：失败只回一个 receipt，`reason` 绝不外泄（否则三个入口合起来就是探针）；
//  ② 身份没证明之前的失败**跨原因逐字节同形**（未知设备 / 签名不对 / 状态不可投递）；
//  ③ 表与盘：poll 取走一条之后，消息状态真的推进了、正文真的加密在盘上、ack 之后真的删了；
//  ④ 中间件次序：IP 封锁豁免只豁免这一段，而契约文件缺失时**不许**把 /api/version 一起拖死。
'use strict';

const fs = require('fs');
const http = require('http');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-fnthink-routes-'));
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-routes', 10);
// 64 位十六进制：既是 TOTP 的 AES 密钥格式，也满足正文信封的派生输入下限
process.env.ENCRYPTION_KEY = 'a'.repeat(64);
process.env.RATE_LIMIT_GENERAL_MAX = '100000';
process.env.RATE_LIMIT_AUTH_MAX = '100000';
// 反代拓扑：让 getClientIp 认 X-Forwarded-For，这样本文件才能拿一个**固定的假 IP** 去触发封锁
// （store 没有解封接口，拿测试机的真实 IP 封锁会把后续用例一起毁掉）。
process.env.TRUST_PROXY = '1';

const request = require('supertest');
const app = require('../lib/app');
const store = require('../lib/store');
const {
  loadContract,
  assertSupported,
  canonicalOrder,
  statusCode,
} = require('../lib/fnthink/contract');
const verify = require('../lib/fnthink/verify');
const { windowsFor, endpointKindOf } = require('../lib/fnthink/ratelimit');
const devicestore = require('../lib/fnthink/devicestore');
const messagestore = require('../lib/fnthink/messagestore');

const contract = assertSupported(loadContract());
const SEP = String(contract.signature.separator);
const T0 = Date.now();
// #130-A2：配额窗口也从契约推导，测试里不另写数字（同一条「数字只有一个出处」的规矩）
const windows = windowsFor(contract);

const SENDER = '8K3FJ6QPTM9WZ4VHNS'; // 发送方设备
const TARGET = '7YD4RKQPBM8XZ3VHNT'; // 接收方设备（取货的那台）
const OTHER = '8TQVWZ3XKR5B6YD4HM'; // 与本轮无关的第三台

function keypair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  const der = publicKey.export({ type: 'spki', format: 'der' });
  return { rawBase64: der.subarray(der.length - 32).toString('base64'), privateKey };
}

const senderKey = keypair();
const targetKey = keypair();

function register(addressCode, kp, over) {
  const devices = devicestore.loadDevices();
  devicestore.registerDevice(
    contract,
    devices,
    Object.assign({ addressCode, publicKey: kp.rawBase64, name: 'test' }, over || {}),
    T0,
  );
  devicestore.saveDevices(devices);
}

/// 按契约顺序拼出已签字节并签一次（与客户端同一套规则，不在测试里改字段名）。
function sign(kp, fields) {
  const map = {};
  for (const key of canonicalOrder(contract)) map[key] = fields[key];
  const canonical = verify.canonicalBytes(contract, map);
  return {
    map,
    signature: crypto.sign(null, canonical, kp.privateKey).toString('base64'),
    signedText: canonical.toString('utf8'),
  };
}

function messageBody(over) {
  const fields = Object.assign(
    {
      version: '1',
      type: 'notice',
      target: TARGET,
      ts: String(Math.floor(T0 / 1000)),
      nonce: 'msg-' + crypto.randomBytes(6).toString('hex'),
      body: '机箱温度 63℃',
    },
    over || {},
  );
  const signed = sign(senderKey, fields);
  return {
    sender: SENDER,
    signature: signed.signature,
    fields: signed.map,
    title: '温度告警',
    body: '温度告警' + SEP + '机箱温度 63℃', // 让 title 真的出现在已签字节里（对照用）
  };
}

function eventBody(kind, kp, addressCode, over) {
  const spec = contract.clientEvents[kind];
  const fields = Object.assign(
    {
      version: '1',
      type: spec.messageType,
      target: addressCode,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'ev-' + crypto.randomBytes(6).toString('hex'),
      body: kind === 'ack' ? JSON.stringify({ messageId: 'm_x', result: 'displayed' }) : '',
    },
    over || {},
  );
  const signed = sign(kp, fields);
  return { sender: addressCode, signature: signed.signature, fields: signed.map };
}

beforeAll(() => {
  register(SENDER, senderKey);
  register(TARGET, targetKey);
  register(OTHER, keypair());
  // ⚠ #131 第三片起，登记**不再等于可以互投**：收单判的是被投那台的 grantsBy。
  // 这几条用例讲的是收单/取货/回执，所以先把关系摆好（关系本身那条闸另有一组用例）。
  const devices = devicestore.loadDevices();
  devicestore.approvePeer(contract, devices, TARGET, SENDER, 'L1', [], T0);
  devicestore.approvePeer(contract, devices, SENDER, TARGET, 'L1', [], T0);
});

describe('POST /api/fnthink/message', () => {
  test('合法签名的消息收单：202 + queued + 服务端生成的 messageId', async () => {
    const payload = messageBody();
    const res = await request(app).post('/api/fnthink/message').send(payload).expect(202);
    expect(res.body.receipt).toBe('queued');
    expect(res.body.messageId).toMatch(/^m_/);
    expect(res.body.action).toBe('new');
    const messages = messagestore.loadMessages();
    expect(messages[res.body.messageId]).toBeDefined();
    // 盘上是密文：正文与标题都不该能以明文搜到
    messagestore.saveMessages(messages);
    const raw = fs.readFileSync(messagestore.MESSAGE_FILE, 'utf8');
    expect(raw).not.toContain('机箱温度');
    expect(raw).not.toContain('温度告警');
  });

  test('未配对的地址码与签名不对 ⇒ 响应体逐字节相同（这三个入口不能当枚举器）', async () => {
    const unknown = messageBody();
    unknown.sender = '9ZZZ0123456789ABCDEF';
    const a = await request(app).post('/api/fnthink/message').send(unknown);
    const badSig = messageBody();
    badSig.signature = crypto
      .sign(null, Buffer.from('别的'), keypair().privateKey)
      .toString('base64');
    const b = await request(app).post('/api/fnthink/message').send(badSig);
    const frozen = messageBody();
    // 状态不可投递（revoked）也必须落在同一个形状里
    const devices = devicestore.loadDevices();
    devicestore.setDeviceStatus(contract, devices, SENDER, 'revoked', T0);
    const c = await request(app).post('/api/fnthink/message').send(frozen);
    devicestore.setDeviceStatus(contract, devices, SENDER, 'active', T0);

    expect(a.status).toBe(statusCode(contract, 'forbidden'));
    expect(b.status).toBe(statusCode(contract, 'forbidden'));
    expect(c.status).toBe(statusCode(contract, 'forbidden'));
    expect(JSON.stringify(a.body)).toBe(JSON.stringify(b.body));
    expect(JSON.stringify(a.body)).toBe(JSON.stringify(c.body));
    expect(a.body).toEqual({ receipt: 'rejected_unsigned' });
  });

  test('R41：拒收留痕跨请求累积（同一个人冒充你 N 次，计数就是 N，不是永远停在 1）', async () => {
    // 生产接线每请求 `freshState()`，而这份留痕**落不了盘**（devicestore 那段「故意不落盘」）——
    // 没有共享的那一份时，它每条请求都从 1 起，契约 signature.onFailure.count: true 与
    // 「正在被打的当下能看见」那句注释在生产里都落空。基线用 before 减掉，文件里前面的用例
    // 可能已经记过几笔。
    const before = (devicestore.sharedRejects()[SENDER] || { count: 0 }).count;
    for (let i = 0; i < 3; i += 1) {
      const bad = messageBody();
      bad.signature = crypto
        .sign(null, Buffer.from('别的' + i), keypair().privateKey)
        .toString('base64');
      await request(app)
        .post('/api/fnthink/message')
        .send(bad)
        .expect(statusCode(contract, 'forbidden'));
    }
    const entry = devicestore.sharedRejects()[SENDER];
    expect(entry).toBeDefined();
    expect(entry.count).toBe(before + 3);
    expect(entry.lastReason).toBe('signature');
  });

  test('重复 nonce ⇒ 409（身份已证明，所以才可以说）', async () => {
    const fields = {
      version: '1',
      type: 'notice',
      target: TARGET,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'dup-nonce-1',
      body: 'b',
    };
    const signed = sign(senderKey, fields);
    const body = { sender: SENDER, signature: signed.signature, fields: signed.map };
    await request(app).post('/api/fnthink/message').send(body).expect(202);
    const again = await request(app).post('/api/fnthink/message').send(body);
    expect(again.status).toBe(statusCode(contract, 'duplicate'));
    expect(again.body).toEqual({ receipt: 'duplicate' });
  });

  test('没签在字节里的 title 被丢掉，消息照常收下（不谎报成功也不误判失败）', async () => {
    const base = messageBody();
    const fields = Object.assign({}, base.fields, {
      nonce: 'title-' + crypto.randomBytes(4).toString('hex'),
    });
    const signed = sign(senderKey, fields);
    const res = await request(app)
      .post('/api/fnthink/message')
      .send({ sender: SENDER, signature: signed.signature, fields: signed.map, title: '伪装标题' })
      .expect(202);
    const messages = messagestore.loadMessages();
    const record = messages[res.body.messageId];
    const content = messagestore.decryptBodyFor(contract, process.env.ENCRYPTION_KEY, record.body);
    expect(content.title).toBe('');
    expect(content.body).toBe(fields.body);
  });

  test('多余字段一概不看也不回显（请求里塞 isAdmin 不会出现在响应里）', async () => {
    const base = messageBody();
    const res = await request(app)
      .post('/api/fnthink/message')
      .send(Object.assign({}, base, { isAdmin: true, someOther: 'x' }));
    expect(Object.keys(res.body).sort()).toEqual(
      expect.arrayContaining(['receipt', 'messageId', 'action', 'evicted']),
    );
    expect(res.body.isAdmin).toBeUndefined();
    expect(res.body.someOther).toBeUndefined();
  });
});

describe('POST /api/fnthink/poll', () => {
  test('取货即心跳：lastSeenAt 落盘、正文解密、带 serverTime', async () => {
    const base = messageBody();
    const posted = await request(app).post('/api/fnthink/message').send(base).expect(202);

    const res = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    const mine = res.body.messages.find((m) => m.messageId === posted.body.messageId);
    expect(mine).toBeDefined();
    expect(mine.body).toBe(base.fields.body);
    expect(res.body.serverTime).toBeGreaterThan(0);
    expect(res.body.pending).toBeGreaterThanOrEqual(0);

    const devices = devicestore.loadDevices();
    expect(devices[TARGET].lastSeenAt).toBeGreaterThan(0);
    // poll 之后消息进了 delivering（还没有 ack）
    const messages = messagestore.loadMessages();
    expect(messages[posted.body.messageId].state).toBe('delivering');
    expect(messages[posted.body.messageId].attempts).toBe(1);
  });

  test('poll 回的每条消息，键恰好是契约 messageFields 那份名单，且 sender 真有值', async () => {
    const base = messageBody();
    const posted = await request(app).post('/api/fnthink/message').send(base).expect(202);

    const res = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    const mine = res.body.messages.find((m) => m.messageId === posted.body.messageId);
    // 逐字节比名单，不是"包含"：多回一列（存盘元数据）与少回一列（收件表没数据可灌）
    // 在这里都是同一种红 —— 而 T47 那张表读的就是这一份形状。
    expect(Object.keys(mine).sort()).toEqual([...contract.clientEvents.poll.messageFields].sort());
    expect(mine.sender).toBe(SENDER);
  });

  test('T226：端点形态的来源应用名随 poll 回到设备（此前断在投影这一步）', async () => {
    // 端点入口把 appName 封进正文信封后，poll 投影若不带这一格，设备侧 `app_name`
    // 永远是空串 —— 表现是 webhook 收件只显示标题与正文（2026-11-21 实测）。
    const messages = messagestore.loadMessages();
    const queued = messagestore.enqueue(
      contract,
      messages,
      {
        sender: 'endpoint:ep_7',
        device: TARGET,
        type: 'notice',
        item: '',
        title: '构建完成',
        body: '3 分 12 秒',
        appName: 'GitHub Actions',
      },
      Date.now(),
      process.env.ENCRYPTION_KEY,
    );
    messagestore.saveMessages(messages);

    const res = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    const mine = res.body.messages.find((m) => m.messageId === queued.message.messageId);
    expect(mine).toBeDefined();
    expect(mine.appName).toBe('GitHub Actions');
  });

  test('poll 别人的队列 ⇒ 拒绝，且响应里没有任何一条别人的消息', async () => {
    const fields = {
      version: '1',
      type: contract.clientEvents.poll.messageType,
      target: TARGET, // 用 OTHER 的钥匙签，但 target 填 TARGET
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'steal-' + crypto.randomBytes(4).toString('hex'),
      body: '',
    };
    const signed = sign(targetKey, fields);
    const res = await request(app)
      .post('/api/fnthink/poll')
      .send({ sender: OTHER, signature: signed.signature, fields: signed.map });
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });

  test('拿消息的签名来 poll ⇒ 事件类型不对（跨接口冒用在 HTTP 层同样被挡）', async () => {
    const base = messageBody();
    const res = await request(app)
      .post('/api/fnthink/poll')
      .send({ sender: SENDER, signature: base.signature, fields: base.fields });
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('缺一个签字段 ⇒ 与"未知设备"同形，不透露到底是哪一项没齐', async () => {
    const good = eventBody('poll', targetKey, TARGET);
    const broken = Object.assign({}, good, { fields: Object.assign({}, good.fields) });
    delete broken.fields.nonce;
    broken.sender = '9ZZZ0123456789ABCDEF';
    const res = await request(app).post('/api/fnthink/poll').send(broken);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });
});

describe('POST /api/fnthink/poll 长轮询（T185）', () => {
  // 用一台**独立设备**：poll 的配额按设备地址计，挤进前面那些用例的桶里会被 429 干扰。
  const LONG = '9PQRSTVWXYZ2345678';
  const longKey = keypair();
  const waitHeader = String(contract.presence.longPoll.requestHeader);
  const longPollHeader = String(contract.presence.longPoll.responseHeader);

  beforeAll(() => {
    register(LONG, longKey);
    const devices = devicestore.loadDevices();
    // 让 SENDER 能投给 LONG（长轮询要验的是「消息到达时提前返回」）。
    devicestore.approvePeer(contract, devices, LONG, SENDER, 'L1', [], T0);
    devicestore.saveDevices(devices);
  });

  test('不带等待头 ⇒ 立刻回答（手动「立即收取」与旧客户端走这一支）', async () => {
    const t0 = Date.now();
    const res = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', longKey, LONG))
      .expect(200);
    expect(Date.now() - t0).toBeLessThan(1000);
    expect(res.headers[longPollHeader]).toBeUndefined();
    expect(res.body.messages).toEqual([]);
  });

  test('带等待头、无货 ⇒ hold 到超时，且回识别头', async () => {
    const t0 = Date.now();
    const res = await request(app)
      .post('/api/fnthink/poll')
      .set(waitHeader, '1')
      .send(eventBody('poll', longKey, LONG))
      .expect(200);
    const elapsed = Date.now() - t0;
    expect(elapsed).toBeGreaterThanOrEqual(850);
    expect(res.headers[longPollHeader]).toBe('1');
    expect(res.body.messages).toEqual([]);
  });

  test('T217-A：poll 的 close 处理器接在 requeueOnAbortedResponse 上（短 poll 也挂）', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/fnthink/routes.js'), 'utf8');
    const start = src.indexOf("router.post(\n  '/poll'");
    const end = src.indexOf('// ── GET /stream', start);
    expect(start).toBeGreaterThanOrEqual(0);
    expect(end).toBeGreaterThan(start);
    const poll = src.slice(start, end);
    expect(poll).toContain('requeueOnAbortedResponse');
    expect(poll).toContain('lastTaken = dispatched.taken.map');
    expect(poll).toContain("res.on('close'");
    // close 监听必须在 if (waitMs > 0) 之前：短 poll 也会丢响应。
    expect(poll.indexOf("res.on('close'")).toBeLessThan(poll.indexOf('if (waitMs > 0)'));
  });

  test('B45：/receipts 的 close 处理器只按「响应没写完」退回（证据位已删）', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/fnthink/routes.js'), 'utf8');
    const start = src.indexOf("router.post(\n  '/receipts'");
    const end = src.indexOf('// ── GET /stream', start);
    expect(start).toBeGreaterThanOrEqual(0);
    expect(end).toBeGreaterThan(start);
    const receipts = src.slice(start, end);
    expect(receipts).toContain('unmarkReceiptsOnAbortedResponse');
    expect(receipts).toContain("res.on('close'");
    // B45：那两个证据位（finish 时刻 + Connection 豁免）已删 —— Node 22 下它们不可观测，
    // 留着就会有人以为那条 2s 窗口还在，或者"修一修"把豁免位补回来。
    expect(receipts).not.toContain('respondedAt');
    expect(receipts).not.toContain('connectionClose');
  });

  test('B45：真实 keep-alive 的 poll 不再把刚交出去的消息退回', async () => {
    // 全仓此前**没有一条真实 keep-alive 的 poll**：supertest 两种写法都发 `Connection: close`，
    // 而旧实现那条 2s 窗口在 Node 22 下对**每一发正常完成的响应**都成立（finish 与 close
    // 同一毫秒）⇒ 直连部署 / 上游开 keepalive 的反代上，每一发 poll 都会把消息退回 `queued`、
    // `attempts` 不变地重投，`maxAttempts` 用满转 `waiting_online`：整条投递链废掉。
    // 这条用例用真 http.Agent({keepAlive}) 发一发，断言消息仍停在 `delivering`。
    const posted = await request(app)
      .post('/api/fnthink/message')
      .send(messageBody({ body: 'keep-alive 对照正文' }))
      .expect(202);
    const messageId = posted.body.messageId;
    expect(messageId).toBeTruthy();

    const agent = new http.Agent({ keepAlive: true, maxSockets: 1 });
    const server = app.listen(0);
    try {
      await new Promise((resolve) => server.once('listening', resolve));
      const port = server.address().port;
      const payload = JSON.stringify(eventBody('poll', targetKey, TARGET));
      const got = await new Promise((resolve, reject) => {
        const req = http.request(
          {
            host: '127.0.0.1',
            port,
            path: '/api/fnthink/poll',
            method: 'POST',
            agent,
            headers: {
              'content-type': 'application/json',
              'content-length': String(Buffer.byteLength(payload)),
            },
          },
          (res) => {
            let buf = '';
            res.on('data', (chunk) => (buf += chunk));
            res.on('end', () => resolve({ statusCode: res.statusCode, text: buf }));
          },
        );
        req.on('error', reject);
        req.end(payload);
      });
      expect(got.statusCode).toBe(200);
      expect(JSON.parse(got.text).messages.map((m) => m.messageId)).toContain(messageId);

      // 给 close 处理器留足时间（它在 finish 同一毫秒就触发，这里只多不用少）。
      await new Promise((r) => setTimeout(r, 250));

      const messages = messagestore.loadMessages();
      expect(messages[messageId].state).toBe('delivering');
      expect(messages[messageId].attempts).toBe(1);

      // 收拾干净：ack 成终态，免得 5s ack 窗在别的用例里把它退回 `queued`。
      messagestore.advanceMessage(contract, messages, messageId, 'ack_ok', { now: Date.now() });
      messagestore.saveMessages(messages);
    } finally {
      agent.destroy();
      await new Promise((resolve) => server.close(resolve));
    }
  });

  test('hold 期间来一条消息 ⇒ 立刻醒来并把它交回去（不等到超时）', async () => {
    const pending = (async () =>
      await request(app)
        .post('/api/fnthink/poll')
        .set(waitHeader, '3')
        .send(eventBody('poll', longKey, LONG))
        .expect(200))();
    // 等 waiter 真的登记上（它是一个请求内的临时状态，没登记前发消息会白等一个超时）。
    await new Promise((r) => setTimeout(r, 150));
    const posted = await request(app)
      .post('/api/fnthink/message')
      .send(messageBody({ target: LONG }))
      .expect(202);
    const t0 = Date.now();
    const res = await pending;
    expect(Date.now() - t0).toBeLessThan(2500);
    expect(res.body.messages.map((m) => m.messageId)).toContain(posted.body.messageId);
  });

  test('普通 poll 带门铃支持位（客户端只有看到它才许换票）', async () => {
    const res = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', longKey, LONG))
      .expect(200);
    expect(res.headers[String(contract.presence.stream.supportHeader)]).toBe('1');
  });

  test('换票：带 ticketRequestHeader ⇒ 只回票，不取货、不 hold（T185 第二步）', async () => {
    const spec = contract.presence.stream;
    const res = await request(app)
      .post('/api/fnthink/poll')
      .set(String(spec.ticketRequestHeader), '1')
      .send(eventBody('poll', longKey, LONG))
      .expect(200);
    expect(typeof res.body[spec.ticketField]).toBe('string');
    expect(res.body[spec.ticketField].length).toBeGreaterThan(16);
    expect(res.body[spec.ticketExpiresField]).toBeGreaterThan(Date.now());
    // 换票不取货：响应里没有 messages / pending 那些取货字段。
    expect(res.body.messages).toBeUndefined();
    expect(res.body.pending).toBeUndefined();
    expect(res.headers[String(contract.presence.longPoll.responseHeader)]).toBeUndefined();
  });

  test('SSE：建流即补一发 wake；消息落盘再收第二发（门铃不投递）', async () => {
    const http = require('http');
    const { issueTicket } = require('../lib/fnthink/streams');
    const spec = contract.presence.stream;
    const ticket = issueTicket(LONG, 5000);
    const server = app.listen(0);
    let sseReq = null;
    let streamStatus = null;
    let streamHeaders = null;
    try {
      const port = server.address().port;
      let connectedSeen = false;
      let wakeCount = 0;
      let connectedResolve;
      let initialWakeResolve;
      let secondWakeResolve;
      const connected = new Promise((r) => (connectedResolve = r));
      // 建流窗口：换票那一发 /poll 只发票不取货，客户端要靠建流时补的这发 wake
      // 才去立刻 poll。没有它，窗口里到达的消息只能等 safetyPollSeconds（60s）。
      const initialWake = new Promise((r) => (initialWakeResolve = r));
      const secondWake = new Promise((r) => (secondWakeResolve = r));
      sseReq = http.get(
        {
          port,
          path: spec.path,
          headers: { [spec.ticketHeader]: ticket },
        },
        (res) => {
          // 状态与响应头先存下来，等连接收干净（finally）之后再断言：写在回调里时一旦变红，
          // 这条 SSE 连接就没人收，jest 会挂住不退（2026-12-12 变异自检时实测到）。
          streamStatus = res.statusCode;
          streamHeaders = res.headers;
          let buf = '';
          res.on('data', (chunk) => {
            buf += chunk.toString('utf8');
            if (!connectedSeen && buf.includes(': connected')) {
              connectedSeen = true;
              connectedResolve();
            }
            const seen = (buf.match(/event: wake/g) || []).length;
            if (seen > wakeCount) {
              wakeCount = seen;
              if (wakeCount >= 1) initialWakeResolve();
              if (wakeCount >= 2) {
                secondWakeResolve();
                res.destroy();
              }
            }
          });
        },
      );
      sseReq.on('error', () => {
        // destroy 之后的 ECONNRESET 是预期的。
      });
      await connected;
      await initialWake;
      await request(app)
        .post('/api/fnthink/message')
        .send(messageBody({ target: LONG }))
        .expect(202);
      await secondWake;
      // 门铃不投递：消息仍在队列里，下一次 poll 才取走（本用例只验 wake 到了）。
      const messages = messagestore.loadMessages();
      const queued = Object.values(messages).filter(
        (m) => m.device === LONG && m.state === contract.delivery.initialState,
      );
      expect(queued.length).toBeGreaterThan(0);
    } finally {
      if (sseReq) sseReq.destroy();
      server.close();
    }
    expect(streamStatus).toBe(200);
    expect(String(streamHeaders['content-type'])).toContain('text/event-stream');
    // 组 7・7.7 判据②：反代缓冲头。少了 X-Accel-Buffering: no，nginx 会把整条流攒在
    // 缓冲区里（客户端一个 event 都收不到）；no-transform 则是给会改写响应体的边缘用的。
    // 这个用例**直连 app**，测不出"反代缓冲"那一档，所以把头钉在这里。
    expect(streamHeaders['x-accel-buffering']).toBe('no');
    expect(String(streamHeaders['cache-control'])).toContain('no-cache');
    expect(String(streamHeaders['cache-control'])).toContain('no-transform');
  }, 15000);

  test('SSE 建流必须先 flushHeaders（响应头不必等第一个 event）', () => {
    // 组 7・7.7 判据② 的另一半：反代与边缘是**看到响应头**才决定"这条流不缓冲"的，
    // 而 `: connected` 那一发紧跟在后面 —— 头若被 Node 攒到第一次 write 才发，边缘就可能
    // 先按普通响应处理。行为用例测不出这一档（头与首帧几乎同时到），所以按源码钉。
    const src = fs.readFileSync(path.join(__dirname, '..', 'lib', 'fnthink', 'routes.js'), 'utf8');
    const at = src.indexOf("'X-Accel-Buffering': 'no'");
    expect(at).toBeGreaterThan(0);
    const block = src.slice(at, at + 400);
    expect(block).toContain('res.flushHeaders()');
    expect(block).toContain("res.write(': connected");
  });

  test('请求一到就刷新 lastSeenAt（不能等 hold 结束才算心跳）', async () => {
    const before = devicestore.loadDevices()[LONG].lastSeenAt;
    const pending = (async () =>
      await request(app)
        .post('/api/fnthink/poll')
        .set(waitHeader, '1')
        .send(eventBody('poll', longKey, LONG))
        .expect(200))();
    await new Promise((r) => setTimeout(r, 150));
    const during = devicestore.loadDevices()[LONG].lastSeenAt;
    expect(during).toBeGreaterThan(before);
    await pending;
  });
});

describe('POST /api/fnthink/ack', () => {
  test('ack displayed ⇒ 进 delivered 并立刻释放正文；回执随后只被 poll 取走一次', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const messageId = posted.body.messageId;
    await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);

    const ack = await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', targetKey, TARGET, {
          body: JSON.stringify({ messageId, result: 'displayed' }),
        }),
      )
      .expect(200);
    expect(ack.body.state).toBe('delivered');
    const messages = messagestore.loadMessages();
    expect(messages[messageId].body).toBeUndefined(); // 送达即删正文
    // P2-1：设备报的是 `displayed`，存的就该是 `displayed`。
    // 原来这里存的是 `delivered`（`resultToEvent` 把两个词都推进 `ack_ok`，而回执取自
    // `step.receipt`），于是「用户看见了」与「只是进了收件表」在协议层再也分不开。
    expect(messages[messageId].receipt).toBe('displayed');

    // 回执的收件人是**发送方**（不是刚 ack 的那台设备）：TARGET 取自己的队列取不到它，
    // 要 SENDER 来 poll 才会拿到这条。
    const withReceipt = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', senderKey, SENDER))
      .expect(200);
    expect(JSON.stringify(withReceipt.body.receipts)).toContain(messageId);
    // T105 片③：只有 id 与词的话，发送侧那句「对端接收时间」永远无值可填。
    const firstReceipt = withReceipt.body.receipts.find((r) => r.messageId === messageId);
    expect(firstReceipt.at).toBeGreaterThan(0);
    // P2-1：发送端能看见**设备报的是哪个词**（这就是「已展示」与「已送达」可分的现场）。
    expect(firstReceipt.receipt).toBe('displayed');
    const second = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', senderKey, SENDER))
      .expect(200);
    expect(JSON.stringify(second.body.receipts)).not.toContain(messageId);
  });

  // ── P2-1：`displayed` 与 `delivered` 在协议层必须分得开 ─────────────────
  //
  // 状态机只有「送达了」一个结论（`ack_ok`），但**设备报的是哪个词**是另一件事：
  // 显示成功报 `displayed`，显示失败报 `delivered`（`fnthink_receive_loop` 的不变量 ⑤）。
  // 原来两者在服务端被压成同一个词，发送端永远看不到区别。
  test('P2-1 报 delivered 的存 delivered：两个词各存各的，不互相冒充', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const messageId = posted.body.messageId;
    await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', targetKey, TARGET, {
          body: JSON.stringify({ messageId, result: 'delivered' }),
        }),
      )
      .expect(200);
    expect(messagestore.loadMessages()[messageId].receipt).toBe('delivered');

    const poll = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', senderKey, SENDER))
      .expect(200);
    const row = poll.body.receipts.find((r) => r.messageId === messageId);
    expect(row.receipt).toBe('delivered');
  });

  test('P2-1 迟到的重复 ack 不改已经存下的那个词', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const messageId = posted.body.messageId;
    await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', targetKey, TARGET, {
          body: JSON.stringify({ messageId, result: 'displayed' }),
        }),
      )
      .expect(200);
    // 第二次 ack 是"迟到的重复"：状态机判 ignored，回执那一格不许被改口
    // （那次改口会让「谁最后说了什么」变成"谁最后到"）。
    await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', targetKey, TARGET, {
          body: JSON.stringify({ messageId, result: 'delivered' }),
        }),
      )
      .expect(200);
    expect(messagestore.loadMessages()[messageId].receipt).toBe('displayed');
  });

  test('ack 一条不属于我的消息 ⇒ 拒绝（不能替别人把消息标成已送达）', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const ack = eventBody('ack', targetKey, TARGET, {
      body: JSON.stringify({ messageId: 'not-a-real-id', result: 'displayed' }),
    });
    const res = await request(app).post('/api/fnthink/ack').send(ack);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
    void posted;
  });

  test('messageId 用 __proto__ ⇒ 干净拒绝，不通过也不 500', async () => {
    const ack = eventBody('ack', targetKey, TARGET, {
      body: JSON.stringify({ messageId: '__proto__', result: 'displayed' }),
    });
    const res = await request(app).post('/api/fnthink/ack').send(ack);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('device 与 target 不是同一台 ⇒ 拒绝（表里那条是发给别人的）', async () => {
    // 先造一条"发给 OTHER"的消息，再用 TARGET 去 ack 它
    // 这条测的是 ack 的归属，不是配对闸 ⇒ 把关系摆好（OTHER 允许 SENDER 投它）。
    const devices = devicestore.loadDevices();
    devicestore.approvePeer(contract, devices, OTHER, SENDER, 'L1', [], Date.now());
    const fields = {
      version: '1',
      type: 'notice',
      target: OTHER,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'other-' + crypto.randomBytes(4).toString('hex'),
      body: '给别人的消息',
    };
    const signed = sign(senderKey, fields);
    const posted = await request(app)
      .post('/api/fnthink/message')
      .send({ sender: SENDER, signature: signed.signature, fields: signed.map })
      .expect(202);

    const ack = eventBody('ack', targetKey, TARGET, {
      body: JSON.stringify({ messageId: posted.body.messageId, result: 'displayed' }),
    });
    const res = await request(app).post('/api/fnthink/ack').send(ack);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(messagestore.loadMessages()[posted.body.messageId].state).toBe('queued');
  });

  describe('按发送方计的配额（#130-A2）', () => {
    // 本 describe 用一台**专属设备**：配额计数是按地址累计的，借用别的用例用过的地址，
    // 结果就取决于用例执行顺序 —— 那种"有时候红"的守卫比没有守卫更糟。
    const FRESH = '9ZQ4RKQPBM8XZ3VHNF';
    const freshKey = keypair();
    // 隔离性用**另一台专属设备**验：TARGET 在本文件前面的用例里已经 poll 过若干次，
    // 借它的计数就等于让这条断言依赖用例顺序。
    const FRESH2 = '9BM8XZ3VHNF4RKQPZQ';
    const fresh2Key = keypair();

    test('同一台设备超了轮询额度 ⇒ 429（契约给的码 + 空 body），另一台不受牵连', async () => {
      register(FRESH, freshKey);
      const per = windows.pollPerMinute; // 从 presence 推导出来的那个数（不是这里另写的）
      for (let i = 0; i < per; i++) {
        const ok = await request(app)
          .post('/api/fnthink/poll')
          .send(eventBody('poll', freshKey, FRESH));
        expect(ok.status).toBe(200);
      }
      const over = await request(app)
        .post('/api/fnthink/poll')
        .send(eventBody('poll', freshKey, FRESH));
      expect(over.status).toBe(statusCode(contract, 'rateLimited'));
      expect(over.body).toEqual({});
      expect(Number(over.headers['retry-after'])).toBeGreaterThan(0);

      // ⚠ 要害在这一条：**同一时刻、同一个源 IP** 的另一台设备照常取货。
      // 按 IP 计的实现会在这里一起 429 —— 那正是 A1 收成 6/分时 7 条用例红的形状。
      register(FRESH2, fresh2Key);
      const other = await request(app)
        .post('/api/fnthink/poll')
        .send(eventBody('poll', fresh2Key, FRESH2));
      expect(other.status).toBe(200);
    });
  });

  test('设备报 expired（服务端自己的决定）⇒ 拒绝', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    const ack = eventBody('ack', targetKey, TARGET, {
      body: JSON.stringify({ messageId: posted.body.messageId, result: 'expired' }),
    });
    const res = await request(app).post('/api/fnthink/ack').send(ack);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
  });
});

describe('中间件次序与降级', () => {
  const BLOCKED_IP = '203.0.113.77'; // RFC5737 的文档 IP，不会被真设备用到

  test('豁免表：只免 fnthink 这一段，相邻路径不误免', () => {
    expect(store.ipBlockExempt('/api/fnthink/poll')).toBe(true);
    expect(store.ipBlockExempt('/api/fnthink')).toBe(true);
    expect(store.ipBlockExempt('/api/version')).toBe(true);
    expect(store.ipBlockExempt('/health')).toBe(true);
    expect(store.ipBlockExempt('/api/admin/version')).toBe(false);
    // ⚠ 这条是写用例时抓到的：判据原来只写 startsWith(prefix)，于是**前缀相似**的
    //  /api/fnthinkx 也一起被免掉封锁 —— 豁免面悄悄变大，而且没有任何一行代码会报错。
    expect(store.ipBlockExempt('/api/fnthinkx/poll')).toBe(false);
    expect(store.ipBlockExempt('/api/versionx')).toBe(false);
  });

  test('IP 被封锁时：/api/fnthink 仍可通，/api/admin 被挡（豁免只管这一段）', async () => {
    store.blockIp(BLOCKED_IP);
    const admin = await request(app)
      .get('/api/admin/version')
      .set('X-Forwarded-For', BLOCKED_IP)
      .expect(403);
    expect(admin.body.blocked).toBe(true);

    // fnthink 的 poll 会因为签名不过而 403，但那**不是封锁**：封锁回的是 code:-3 + blocked:true
    const poll = await request(app)
      .post('/api/fnthink/poll')
      .set('X-Forwarded-For', BLOCKED_IP)
      .send({});
    expect(poll.status).toBe(statusCode(contract, 'forbidden'));
    expect(poll.body.code).toBeUndefined();
    expect(poll.body).toEqual({ receipt: 'rejected_unsigned' });

    // 而前缀相似的未豁免路径必须仍然被挡（证明收紧后的判据真的走通了中间件，不只是单测里对）
    const similar = await request(app)
      .get('/api/fnthinkx/anything')
      .set('X-Forwarded-For', BLOCKED_IP);
    expect(similar.body.blocked).toBe(true);
  });

  test('契约文件找不到 ⇒ /api/fnthink 明确 503，而 /api/version 照常 200', async () => {
    // 部署侧的契约在 server/protocol/；只覆盖代码而漏了它就会出现这条降级。
    // 那种情况下这条链必须在**自己这一段**失败，不能把更新检查一起拖死。
    const prev = process.env.FNTHINK_CONTRACT;
    process.env.FNTHINK_CONTRACT = path.join(process.env.DATA_DIR, 'definitely-missing-v1.json');
    jest.resetModules();
    try {
      const degraded = require('../lib/app');
      const down = await request(degraded).post('/api/fnthink/poll').send({});
      expect(down.status).toBe(503);
      expect(down.body).toEqual({ error: 'fnthink_protocol_unavailable' });
      const alive = await request(degraded)
        .get('/api/version/check?version=1.0.0&build=1&platform=android')
        .expect(200);
      expect(alive.body.code).toBe(0); // 更新检查这条链完全没被连累（它才是全 App 的命脉）
    } finally {
      if (prev === undefined) delete process.env.FNTHINK_CONTRACT;
      else process.env.FNTHINK_CONTRACT = prev;
      jest.resetModules();
    }
  });
});

describe('源码守卫', () => {
  test('routes.js 不写死 4xx 状态码，也不把 reason 放进响应', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/fnthink/routes.js'), 'utf8');
    const code = src
      .split('\n')
      .filter((l) => !l.trim().startsWith('//'))
      .join('\n');
    expect(code).not.toMatch(/status\(\s*4\d\d/);
    expect(code).not.toMatch(/\.json\(\{\s*reason/);
    // 状态码只能来自契约表
    expect(code).toContain('statusCode(contract,');
  });

  test('降级 catch 只咽契约类错误，代码 bug 必须继续抛', () => {
    const appSrc = fs.readFileSync(path.join(__dirname, '../lib/app.js'), 'utf8');
    // 这一条是被实测逼出来的：app.js 漏了 `require('./store')` 时抛 ReferenceError，
    // 当时的 catch 把它吞成 503 + 一句"请把契约文件放到 server/protocol/"，
    // 于是**代码 bug 伪装成部署问题**，测试里只看到一串莫名 503。
    expect(appSrc).toContain('isContractAvailabilityError(e)');
    expect(appSrc).toContain('throw e;');
    const {
      isContractAvailabilityError,
      CONTRACT_MISSING,
      CONTRACT_UNSUPPORTED,
    } = require('../lib/fnthink/contract');
    expect(
      isContractAvailabilityError(Object.assign(new Error('x'), { code: CONTRACT_MISSING })),
    ).toBe(true);
    expect(
      isContractAvailabilityError(Object.assign(new Error('x'), { code: CONTRACT_UNSUPPORTED })),
    ).toBe(true);
    expect(isContractAvailabilityError(new ReferenceError('store is not defined'))).toBe(false);
    expect(isContractAvailabilityError(new SyntaxError('bad js'))).toBe(false);
  });

  test('IP 封锁豁免只有一处白名单（中间件不许再抄一份前缀）', () => {
    const middleware = fs.readFileSync(path.join(__dirname, '../lib/middleware.js'), 'utf8');
    const storeSrc = fs.readFileSync(path.join(__dirname, '../lib/store.js'), 'utf8');
    expect(middleware).toContain('store.ipBlockExempt(');
    // 判据只许写在 store.IP_BLOCK_EXEMPT_PREFIXES 里；中间件里再出现任何一条路径前缀
    // 就是第二份白名单 —— 两处各写一份的结局是"加了路由忘了加豁免"，而那看起来像推送坏了。
    expect(middleware).not.toMatch(/'\/api\/version'/);
    expect(middleware).not.toMatch(/'\/health'/);
    expect(storeSrc).toContain('IP_BLOCK_EXEMPT_PREFIXES');
  });

  test('配对授权的两把咽喉各只有一处，而关系列名在 lib 下一次都不出现', () => {
    // 三件事一起钉：① 写授权只有 approvePeer、删授权只有 revokePeer，各自的**调用点**都在
    //   设备表那一侧（T130 片2 之后 approvePeer 多了 `grantPairLegs` 这一个上层入口，
    //   调用点因此收进同一个文件 —— 两处写一段和一段两处写，后者才是这份守卫要挡的）；
    // ② 那一列叫什么**只从契约来**（pairing.relationshipField）；③ 名单在 lib 下没有第四处写法。
    // 为什么是源码守卫而不是行为用例：今天列名就是 `grantsBy`，写死的读法与契约的读法**回一样的数**，
    // 行为上分不出来 —— 只有把契约那一列改名时才见分晓，而那一次改名在真机上表现为
    // "所有已配对发送方一夜之间全被拒"（见 relationshipField 函数头）。
    const libRoot = path.join(__dirname, '..', 'lib');
    const libRootResolved = path.resolve(libRoot);
    const files = [];
    const walk = (dir) => {
      // 归属检查（T-sec）：walk 只许待在 lib/ 里 —— 目录树由 readdir 给出，
      // 这一道把"路径逃出根"从形状上排除，而不是靠调用方的自觉。
      const root = path.resolve(dir);
      if (root !== libRootResolved && !root.startsWith(libRootResolved + path.sep)) {
        throw new Error(`遍历越出 lib/：${dir}`);
      }
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const p = path.join(dir, entry.name);
        if (entry.isDirectory()) walk(p);
        else if (entry.name.endsWith('.js')) files.push(p);
      }
    };
    walk(libRoot);
    const strip = (s) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
    const rel = (p) => path.relative(libRoot, p).replace(/\\/g, '/');
    const reads = new Map(files.map((p) => [rel(p), strip(fs.readFileSync(p, 'utf8'))]));

    // 列名字面量：一处都不许有（含 routes 那句 peersGrantingMe、devicestore 建记录那一段）
    const column = contract.pairing.relationshipField;
    const offenders = [...reads.entries()]
      .filter(([, c]) => c.includes(column))
      .map(([name]) => name);
    expect(offenders).toEqual([]);

    // 咽喉的调用点：定义与调用都在 devicestore（一次确认两段 = 同一处咽喉被调两次），
    // 上层入口 `grantPairLegs` 只被 pairstore 叫一次；别处一处都没有。
    const callSites = (fn) =>
      [...reads.entries()]
        .filter(([, c]) => c.includes(`function ${fn}(`) || new RegExp(`\\b${fn}\\(`).test(c))
        .map(([name, c]) => [name, (c.match(new RegExp(`\\b${fn}\\(`, 'g')) || []).length])
        .sort();
    // T174：第三处调用同在本文件 —— `updatePeerGrant` 改已有关系时复用同一个写入咽喉
    // （它只多做一件事：先确认关系存在；不存在就不写）。调用点仍全在 devicestore。
    expect(callSites('approvePeer')).toEqual([['fnthink/devicestore.js', 4]]);
    expect(callSites('grantPairLegs')).toEqual([
      ['fnthink/devicestore.js', 1],
      ['fnthink/pairstore.js', 1],
    ]);
    expect(callSites('revokePeer')).toEqual([
      ['fnthink/devicestore.js', 1],
      ['fnthink/routes.js', 1],
    ]);
    // 授权列的直接写法（`<对象>[列名] = …` 这类）只存在于 devicestore 那两个咽喉里：
    // 列名从契约取，所以这里查的是**形状**，不是列名。
    const writers = [...reads.entries()]
      .filter(
        ([name, c]) =>
          name !== 'fnthink/devicestore.js' &&
          /\bgrantsBy\b|\[relationshipField\(contract\)\]\s*=/.test(c),
      )
      .map(([name]) => name);
    expect(writers).toEqual([]);
  });
});

// ── #131 第二片 2B：把公网面开到"还没有配对关系"的那一侧 ──
// 这三条入口与上面三条的差别只有一点：签名者**可能还不在设备表里**（register），
// 或者这一步的结果不该变成任何授权（pair）。所以这里的用例几乎全围着"同形"与"什么都没给出去"写。
describe('POST /api/fnthink/register、/pair-arm、/pair', () => {
  const CODE = 'ABCDEFGHJKMNPQRSTVWX'; // 20 位 Crockford（不含 I L O U），合法形状
  const CODE2 = 'BDEFGHJKMNPQRSTVWX23'; // 第二枚（20 位）：另一条用例自己挂、自己消耗
  const NEW = '2CF4GHJKMNPQRSTVWX'; // 18 位，本轮没登记过的新设备
  const newKey = keypair();
  const requesterKey = keypair();
  const requesterCode = '7J8KMPQRSTVWX99966'; // ⚠ 不能含 I L O U —— 上一版这里写了 "KL M"，
  // 结果 /register 直接判非法地址码，后面三条用例全都红在"身份没证明"那一步（403 而不是 401）。

  function registerBody(addressCode, kp, over) {
    const fields = Object.assign(
      {
        version: '1',
        type: contract.clientEvents.register.messageType,
        target: addressCode,
        ts: String(Math.floor(Date.now() / 1000)),
        nonce: 'rg-' + crypto.randomBytes(6).toString('hex'),
        body: '',
      },
      over || {},
    );
    const signed = sign(kp, fields);
    return {
      sender: addressCode,
      publicKey: kp.rawBase64,
      name: '测试机',
      signature: signed.signature,
      fields: signed.map,
    };
  }

  function armBody(kp, addressCode, code) {
    const fields = {
      version: '1',
      type: contract.clientEvents.pairArm.messageType,
      target: addressCode,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'pa-' + crypto.randomBytes(6).toString('hex'),
      body: JSON.stringify({ pairingCode: code }),
    };
    const signed = sign(kp, fields);
    return { sender: addressCode, signature: signed.signature, fields: signed.map };
  }

  function pairBody(kp, requester, target, code, level) {
    const fields = {
      version: '1',
      type: contract.clientEvents.pair.messageType,
      target,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'pc-' + crypto.randomBytes(6).toString('hex'),
      body: JSON.stringify({ pairingCode: code, level }),
    };
    const signed = sign(kp, fields);
    return { sender: requester, signature: signed.signature, fields: signed.map };
  }

  test('/register 新设备：200，但登记不给任何授权（没有 level 可回，关系表是空的）', async () => {
    const res = await request(app)
      .post('/api/fnthink/register')
      .send(registerBody(NEW, newKey))
      .expect(200);
    expect(res.body.addressCode).toBe(NEW);
    // 旧版这里回 `level`（取自发送方自己那行），那就是"登记即许可"的接口面孔。
    expect(res.body.level).toBeUndefined();
    expect(res.body.peersGrantingMe).toBe(0);
    // 不回显公钥、不回显任何摘要：设备要确认的只是"这行记上了"。
    expect(JSON.stringify(res.body)).not.toContain(newKey.rawBase64);
    const rec = devicestore.loadDevices()[NEW];
    expect(rec).toBeDefined();
    expect(rec.grant).toBeUndefined();
    expect(rec.grantsBy).toEqual({});
  });

  test('/register 的三种身份前失败逐字节同形，且正文里不出现地址码', async () => {
    const wrongKeyShape = registerBody('3D4GHJKMNPQRSTVWX9', keypair());
    wrongKeyShape.publicKey = '不是合法的-base64';
    const a = await request(app).post('/api/fnthink/register').send(wrongKeyShape);

    const badSignature = registerBody('4E5GHJKMNPQRSTVWX9', keypair());
    badSignature.signature = crypto
      .sign(null, Buffer.from('别的'), keypair().privateKey)
      .toString('base64');
    const b = await request(app).post('/api/fnthink/register').send(badSignature);

    // 已经绑过另一把钥匙的地址码：registerDevice 抛的那条错误**带着地址码文本**，
    // 冒到 errorMiddleware 就成了"这个码存在且绑过别人"—— 必须塌回同一句话。
    const swap = registerBody(SENDER, keypair());
    const c = await request(app).post('/api/fnthink/register').send(swap);

    for (const r of [a, b, c]) {
      expect(r.status).toBe(statusCode(contract, 'forbidden'));
      expect(r.body).toEqual({ receipt: 'rejected_unsigned' });
      expect(JSON.stringify(r.body)).not.toContain(SENDER);
    }
  });

  test('/register 顶层带 privateKey：连"是谁"都不必回答，同形丢弃', async () => {
    const body = registerBody('5F6GHJKMNPQRSTVWX9', keypair());
    body.privateKey = crypto.randomBytes(32).toString('base64');
    const res = await request(app).post('/api/fnthink/register').send(body);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });

  test('/pair-arm：200 只回过期时间，盘上只有摘要（明文口令一个字节都不落）', async () => {
    const res = await request(app)
      .post('/api/fnthink/pair-arm')
      .send(armBody(targetKey, TARGET, CODE))
      .expect(200);
    expect(res.body.armed).toBe(true);
    expect(res.body.ttlSeconds).toBe(contract.identity.pairingCode.ttlSeconds);
    expect(JSON.stringify(res.body)).not.toContain(CODE);
    const raw = fs.readFileSync(devicestore.DEVICE_FILE, 'utf8');
    expect(raw).not.toContain(CODE);
    expect(raw).toContain('digest');
  });

  test('/pair-arm 未登记的地址码 ⇒ 与签名不对同形（这条入口不许是枚举器）', async () => {
    const unknown = await request(app)
      .post('/api/fnthink/pair-arm')
      .send(armBody(keypair(), '6G7HJKMNPQRSTVWX99', CODE));
    const badSig = armBody(targetKey, TARGET, CODE);
    badSig.signature = crypto
      .sign(null, Buffer.from('别的'), keypair().privateKey)
      .toString('base64');
    const wrong = await request(app).post('/api/fnthink/pair-arm').send(badSig);
    expect(unknown.status).toBe(statusCode(contract, 'forbidden'));
    expect(JSON.stringify(unknown.body)).toBe(JSON.stringify(wrong.body));
  });

  test('/pair 走完：202 只留一条待确认请求，TARGET 的授权一点没变', async () => {
    // 请求方也要先登记（这一步的钥匙从设备表取）。
    await request(app)
      .post('/api/fnthink/register')
      .send(registerBody(requesterCode, requesterKey))
      .expect(200);
    await request(app)
      .post('/api/fnthink/pair-arm')
      .send(armBody(targetKey, TARGET, CODE));

    const before = devicestore.loadDevices()[TARGET].grant;
    const res = await request(app)
      .post('/api/fnthink/pair')
      .send(pairBody(requesterKey, requesterCode, TARGET, CODE, 'L1'))
      .expect(statusCode(contract, 'queued'));
    expect(res.body.requestId).toMatch(/^pr_/);
    expect(res.body.status).toBe(contract.pairRequest.initialStatus);
    expect(JSON.stringify(res.body)).not.toContain(CODE);

    // 服务端从不批准：授权与配对前逐字相同（autoApprove=false 的执行处）。
    const after = devicestore.loadDevices()[TARGET].grant;
    expect(JSON.stringify(after)).toBe(JSON.stringify(before));

    // A 下一次 poll 能看见它（键名来自契约 pairRequest.pollKey）。
    const poll = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    const incoming = poll.body[contract.pairRequest.pollKey];
    expect(incoming).toHaveLength(1);
    expect(incoming[0].requester).toBe(requesterCode);
    expect(incoming[0].requesterPublicKey).toBe(requesterKey.rawBase64);
    // 响应键集合与契约 `clientEvents.poll.returns` **逐字相等**（两个方向都算，所以名单里
    // 多一项少一项都红）：只查"声明的都出现"，路由多回一项没人管 —— 设备按名单设计解析器，
    // 那一块永远解析不到，而它恰好可能是这一面唯一的新数据；只查"出现的都声明"，契约多列
    // 一项而路由没挂也照样过 —— 设备读一个不存在的键，屏幕上那一格空着且没人报错。
    expect(Object.keys(poll.body).sort()).toEqual([...contract.clientEvents.poll.returns].sort());
  });

  test('/pair 消耗即失效：口令只能用一次，且"没挂过"与"已消耗"逐字节同形', async () => {
    const asker = keypair();
    const askerCode = '8KMNPQRSTVWX999777';
    await request(app)
      .post('/api/fnthink/register')
      .send(registerBody(askerCode, asker))
      .expect(200);

    // ① 一台从未挂过口令的设备（OTHER 在 beforeAll 里登记过，但没 arm）：
    //    上一版这里误用了 TARGET —— 它在前一条用例里已经挂上口令，于是这条测的是"配对成功"。
    const neverArmed = await request(app)
      .post('/api/fnthink/pair')
      .send(pairBody(asker, askerCode, OTHER, CODE, 'L1'));
    expect(neverArmed.status).toBe(statusCode(contract, 'unauthorized'));

    // ② 挂一枚新的、成功配掉它，再用同一枚配第二次 ⇒ 必须与①同一个形状。
    await request(app)
      .post('/api/fnthink/pair-arm')
      .send(armBody(targetKey, TARGET, CODE2))
      .expect(200);
    const first = await request(app)
      .post('/api/fnthink/pair')
      .send(pairBody(asker, askerCode, TARGET, CODE2, 'L1'));
    expect(first.status).toBe(statusCode(contract, 'queued'));
    const second = await request(app)
      .post('/api/fnthink/pair')
      .send(pairBody(asker, askerCode, TARGET, CODE2, 'L1'));

    expect(second.status).toBe(statusCode(contract, 'unauthorized'));
    expect(JSON.stringify(second.body)).toBe(JSON.stringify(neverArmed.body));
    expect(neverArmed.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('/pair 想直接要 L3 ⇒ 拒（免本地确认的上限从契约引用，不是这里写死的）', async () => {
    await request(app)
      .post('/api/fnthink/pair-arm')
      .send(armBody(targetKey, TARGET, CODE2));
    const res = await request(app)
      .post('/api/fnthink/pair')
      .send(pairBody(requesterKey, requesterCode, TARGET, CODE2, 'L3'));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });
});

// ── #131 第三片：配对关系真的能拦住收单，而 pairConfirm 是唯一一次授权写入 ──
// 前两片的"链"其实没有授权出口，收单读的是发送方自己那一行 ⇒ 登记即许可。这一组钉的是"关系才是许可"。
describe('POST /api/fnthink/pair-confirm 与"没配对就投不进去"', () => {
  const CODE = 'DEFGHJKMNPQRSTVWX234';
  const ALICE = 'ADFGHJKMNPQRSTVWX9'; // A：被投的那台，做决定的人
  const BOB = 'BEFGHJKMNPQRSTVWX2'; // B：想投给 A 的那台
  const MALLORY = 'CEFGHJKMNPQRSTVWX3'; // 第三台：想替 A 答应这次配对
  const aliceKey = keypair();
  const bobKey = keypair();
  const malloryKey = keypair();

  function regBody(addressCode, kp) {
    const fields = {
      version: '1',
      type: contract.clientEvents.register.messageType,
      target: addressCode,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'rc-' + crypto.randomBytes(6).toString('hex'),
      body: '',
    };
    const signed = sign(kp, fields);
    return {
      sender: addressCode,
      publicKey: kp.rawBase64,
      name: '第三片用例',
      signature: signed.signature,
      fields: signed.map,
    };
  }

  function evBody(kind, kp, sender, target, payloadObj) {
    const spec = contract.clientEvents[kind];
    const fields = {
      version: '1',
      type: spec.messageType,
      target,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'e3-' + crypto.randomBytes(6).toString('hex'),
      body: payloadObj === undefined ? '' : JSON.stringify(payloadObj),
    };
    const signed = sign(kp, fields);
    return { sender, signature: signed.signature, fields: signed.map };
  }

  function msgBody(fromKp, from, to, text) {
    const fields = {
      version: '1',
      type: 'notice',
      target: to,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'm3-' + crypto.randomBytes(6).toString('hex'),
      body: text,
    };
    const signed = sign(fromKp, fields);
    return { sender: from, signature: signed.signature, fields: signed.map };
  }

  /// L2 动作那一发：`item` 在请求体顶层，而它**必须出现在已签字节里**（verify 的 unsigned-item
  /// 那一条），所以把它写进 body 文本里再签 —— 与设备端 `_wireItem` 走的是同一形状。
  function actionBody(fromKp, from, to, item) {
    const fields = {
      version: '1',
      type: 'action',
      target: to,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'act-' + crypto.randomBytes(6).toString('hex'),
      body: '执行 ' + item,
    };
    const signed = sign(fromKp, fields);
    return { sender: from, signature: signed.signature, fields: signed.map, item };
  }

  /// 挂口令 + 配对，返回 requestId（每条用例自己走一遍，别共用一条已消耗的关系）。
  async function pairUp(armCode, askerKp, askerCode, level) {
    await request(app)
      .post('/api/fnthink/pair-arm')
      .send(evBody('pairArm', aliceKey, ALICE, ALICE, { pairingCode: armCode }))
      .expect(200);
    const res = await request(app)
      .post('/api/fnthink/pair')
      .send(evBody('pair', askerKp, askerCode, ALICE, { pairingCode: armCode, level }))
      .expect(statusCode(contract, 'queued'));
    expect(res.body.requestId).toMatch(/^pr_/);
    return res.body.requestId;
  }

  beforeAll(async () => {
    for (const [c, kp] of [
      [ALICE, aliceKey],
      [BOB, bobKey],
      [MALLORY, malloryKey],
    ]) {
      await request(app).post('/api/fnthink/register').send(regBody(c, kp)).expect(200);
    }
  });

  test('没配对 ⇒ 收单 403，而且消息表里不会多出一条（不静默丢，也不无谓留）', async () => {
    const before = Object.keys(messagestore.loadMessages()).length;
    const res = await request(app)
      .post('/api/fnthink/message')
      .send(msgBody(bobKey, BOB, ALICE, '验证码 481902'));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
    // 旧版这里是 202 + 一条永远没人能取走的记录（target 不在任何关系里），
    // 七天之后 ttl_elapsed —— 那是"无谓留"，不是"收下待投"。
    expect(Object.keys(messagestore.loadMessages()).length).toBe(before);
  });

  test('A 确认 ⇒ 两段都落进表：B 投 A 能进，A 投 B 也立刻能进（T130 片2 双写）', async () => {
    const requestId = await pairUp(CODE, bobKey, BOB, 'L1');

    // 别人拿同一个 requestId 替 A 答应 ⇒ 拒（requestId 猜不到不是判据，归属才是）。
    const impostor = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', malloryKey, MALLORY, ALICE, {
          requestId,
          decision: 'approved',
          level: 'L1',
        }),
      );
    expect(impostor.status).toBe(statusCode(contract, 'forbidden'));
    expect(impostor.body).toEqual({ receipt: 'rejected_capability' });

    const ok = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: 'approved',
          level: 'L1',
        }),
      )
      .expect(200);
    // 状态名取自契约（路由与测试都不写 'approved' 字面量）。
    expect(ok.body.status).toBe(contract.clientEvents.pairConfirm.approveDecision);
    // 回执里那个 grantedLevel 仍是**正向**那一段（A 收下的那一档）：这一发是 A 签的，
    // 它该看得见的是"我给出去了多少"；反向那一段住在 B 的行上，由 B 自己判。
    expect(ok.body.grantedLevel).toBe('L1');

    const devices = devicestore.loadDevices();
    expect(devices[ALICE].grantsBy[BOB].maxLevel).toBe('L1');
    // 反向那一段现在**有**了，而且住在 B 自己那一行上（契约 relationshipStoredOn 钉的是
    // "一段住在哪一行"，不是"一次确认创建几段"）。写成 `devices[ALICE].grantsBy[ALICE]`
    // 就是"A 允许 A 投给 A"，而收单查的是 target 的行 ⇒ 两段里的一段谁都不判，等于没写。
    expect(devices[BOB].grantsBy[ALICE].maxLevel).toBe('L1');
    expect(devices[BOB].grantsBy[ALICE].items).toEqual([]);

    await request(app)
      .post('/api/fnthink/message')
      .send(msgBody(bobKey, BOB, ALICE, '验证码 481902'))
      .expect(202);
    // 反方向的这一发就是 T130 那行记的实测现象的出口：以前 A 点完同意，自己投过去仍是 403。
    await request(app)
      .post('/api/fnthink/message')
      .send(msgBody(aliceKey, ALICE, BOB, 'A 投给 B'))
      .expect(202);
  });

  test('同一条请求只能被处理一次，第二次不改写授权（revision 仍为 1）', async () => {
    const CODE2 = 'EFGHJKMNPQRSTVWX2345';
    const requestId = await pairUp(CODE2, bobKey, BOB, 'L1');
    const first = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: 'approved',
          level: 'L1',
        }),
      )
      .expect(200);
    expect(first.body.grantedLevel).toBe('L1');
    const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy[BOB]);

    const second = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: 'approved',
          level: 'L2',
        }),
      );
    expect(second.status).toBe(statusCode(contract, 'forbidden'));
    // ⚠ 这条断的是"一次点头不能反复用"：第二次若还生效，A 早已划掉的发送方会被请回来。
    expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy[BOB])).toBe(before);
  });

  test('A 说不 ⇒ 请求关掉、关系不写，B 仍然投不进去', async () => {
    const CODE3 = 'FGHJKMNPQRSTVWX23456';
    const requestId = await pairUp(CODE3, malloryKey, MALLORY, 'L1');
    const res = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, MALLORY, {
          requestId,
          decision: 'denied',
          level: 'L1',
        }),
      )
      .expect(200);
    expect(res.body.status).toBe('denied');
    expect(res.body.grantedLevel).toBeNull();
    expect(devicestore.loadDevices()[ALICE].grantsBy[MALLORY]).toBeUndefined();
    const blocked = await request(app)
      .post('/api/fnthink/message')
      .send(msgBody(malloryKey, MALLORY, ALICE, '借过一次'));
    expect(blocked.status).toBe(statusCode(contract, 'forbidden'));
  });

  test('确认时想直接给 L3 ⇒ 拒，且不留下任何授权变化', async () => {
    const CODE4 = 'GHJKMNPQRSTVWX234567';
    const requestId = await pairUp(CODE4, bobKey, BOB, 'L1');
    const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy);
    const res = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: 'approved',
          level: 'L3',
        }),
      );
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);
  });

  // ── T134 片2：勾选表从答复一路写到授权表，并被收单那一步真的读到 ──────────
  // 上面那几条证的是"关系能不能建"；这两条证的是建起来之后**里面真的有东西可比**。
  // 在片2 之前 `approvePeer` 恒写 `items: []`，于是 L2/L3 那一段永远停在 `item:<x>`，
  // 而两端日志都能自证清白 —— 那是"配对成功却什么都发不动"最难查的一种静默。
  const APPROVE_WORD = contract.clientEvents.pairConfirm.approveDecision;

  test('勾了 alert:ring ⇒ 那一条 L2 动作现在真收得进来；没勾的那条照旧 403', async () => {
    const requestId = await pairUp('NPQRSTVWX23456789012', bobKey, BOB, 'L2');
    const confirmed = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: APPROVE_WORD,
          level: 'L2',
          items: ['alert:ring'],
        }),
      )
      .expect(200);
    expect(confirmed.body.grantedLevel).toBe('L2');
    expect(devicestore.loadDevices()[ALICE].grantsBy[BOB].items).toEqual(['alert:ring']);

    const ringing = await request(app)
      .post('/api/fnthink/message')
      .send(actionBody(bobKey, BOB, ALICE, 'alert:ring'));
    expect(ringing.status).toBe(statusCode(contract, 'queued'));

    // 对照：同一份关系、同一个档位，只是那一项没勾过 —— 不能因为"表里现在有清单"就全放开。
    const notPicked = await request(app)
      .post('/api/fnthink/message')
      .send(actionBody(bobKey, BOB, ALICE, 'listener:start'));
    expect(notPicked.status).toBe(statusCode(contract, 'forbidden'));
    expect(notPicked.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('词表外的勾选在 HTTP 面上回 400，且那条请求没被顺手关掉（A 改一下还能再答一次）', async () => {
    const requestId = await pairUp('PQRSTVWX234567890123', bobKey, BOB, 'L1');
    const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy);
    const rejected = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: APPROVE_WORD,
          level: 'L1',
          items: ['wipe_everything'],
        }),
      );
    expect(rejected.status).toBe(
      statusCode(contract, contract.clientEvents.pairConfirm.unknownItemStatus),
    );
    // 对外仍只有那一个通用回执：reason 不进响应体（契约 failureMessageShape = single-generic）。
    expect(rejected.body).toEqual({ receipt: 'rejected_capability' });
    expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);

    const retry = await request(app)
      .post('/api/fnthink/pair-confirm')
      .send(
        evBody('pairConfirm', aliceKey, ALICE, BOB, {
          requestId,
          decision: APPROVE_WORD,
          level: 'L1',
          items: [],
        }),
      )
      .expect(200);
    expect(retry.body.status).toBe(APPROVE_WORD);
  });

  test('授权写入只有一处咽喉（approvePeer）：pairstore 走 grantPairLegs，路由不自己碰 grantsBy', () => {
    const routesSrc = fs.readFileSync(path.join(__dirname, '../lib/fnthink/routes.js'), 'utf8');
    const pairSrc = fs.readFileSync(path.join(__dirname, '../lib/fnthink/pairstore.js'), 'utf8');
    const code = (s) => s.replace(/\/\/[^\n]*/g, '');
    expect(code(routesSrc)).not.toMatch(/grantsBy\s*=/);
    expect(code(pairSrc)).not.toMatch(/grantsBy\s*\[/);
    // T130 片2 之后请求表叫的是**上一层**那个入口：两段各写哪一行、反向带不带清单是设备表的事。
    // 这里两头都断：pairstore 只许调 grantPairLegs，且不许绕过它直接够 approvePeer ——
    // 否则"一次确认两段"会变成两处各写一段，而两处规则迟早分叉成"一段继承另一段的清单"。
    expect(code(pairSrc)).toMatch(/grantPairLegs\(/);
    expect(code(pairSrc)).not.toMatch(/approvePeer\(/);
  });

  // ── #156 T31 B 片第一片：撤销那一发 ────────────────────────────────
  // 嵌套在本块里而不是另起一个 describe：设备登记、一次性口令与 pairUp/evBody/msgBody 这套夹具
  // 都在这里，抄第二份的代价是两份夹具从下一次改动起各自漂。
  describe('POST /api/fnthink/pair-revoke：A 把 B 从自己的名单里划掉', () => {
    // 同意那一个词从契约读（路由认的就是它，测试写死字面量会在状态改名时假绿）。
    const APPROVE = contract.clientEvents.pairConfirm.approveDecision;
    const CR5 = 'HJKMNPQRSTVWX2345678';
    const CR6 = 'JKMNPQRSTVWX23456789';
    const CR7 = 'KMNPQRSTVWX234567890';
    const CR8 = 'MNPQRSTVWX2345678901';

    /// 把 A→B 摆回"已授权 L1"：上面每条用例各消耗一枚口令，撤销那条用例又把它划掉了。
    async function pairAtoB(code) {
      const requestId = await pairUp(code, bobKey, BOB, 'L1');
      await request(app)
        .post('/api/fnthink/pair-confirm')
        .send(
          evBody('pairConfirm', aliceKey, ALICE, BOB, {
            requestId,
            decision: APPROVE,
            level: 'L1',
          }),
        )
        .expect(200);
    }

    test('A 撤销 ⇒ B 立刻投不进来，而 A 已经收下的那条一条不少（只停投递，不删历史）', async () => {
      await pairAtoB(CR5);
      await request(app)
        .post('/api/fnthink/message')
        .send(msgBody(bobKey, BOB, ALICE, '撤销前那条'))
        .expect(202);
      const kept = Object.keys(messagestore.loadMessages()).length;

      const res = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', aliceKey, ALICE, BOB, { peerAddress: BOB }))
        .expect(200);
      expect(res.body.revoked).toBe(true);
      expect(res.body.serverTime).toBeGreaterThan(0);
      expect(devicestore.loadDevices()[ALICE].grantsBy[BOB]).toBeUndefined();

      const blocked = await request(app)
        .post('/api/fnthink/message')
        .send(msgBody(bobKey, BOB, ALICE, '撤销后那条'));
      expect(blocked.status).toBe(statusCode(contract, 'forbidden'));
      expect(blocked.body).toEqual({ receipt: 'rejected_capability' });
      // ⚠ 撤销改的是"以后还让不让投"，不是"以前投过的东西"。在这里顺手清队列的表现很具体：
      //   A 点下撤销的那一瞬间，他屏幕上正看着的那条详情就没了 —— 而 revocation 那一节说的不是这个。
      expect(Object.keys(messagestore.loadMessages()).length).toBe(kept);
    });

    test('撤销只停「别人往 A 投」那一段：A 自己确认时双写的那一段原样留着（各撤各的）', async () => {
      await pairAtoB(CR6);
      const afterConfirm = devicestore.loadDevices();
      // T130 片2 之后这一段**不再需要 B 也点一次同意**：A 那一发确认就把它写进了 B 的行。
      // 上一片（片1 之前）这里还要手工再走一遍"B 挂口令、A 握手、B 确认"，那一整段现在
      // 只剩一个作用——证明两次确认不会把同一行写成两本账，所以留一条对照就够。
      expect(afterConfirm[BOB].grantsBy[ALICE].maxLevel).toBe('L1');
      expect(afterConfirm[BOB].grantsBy[ALICE].items).toEqual([]);

      const otherSide = JSON.stringify(devicestore.loadDevices()[BOB].grantsBy);
      const res = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', aliceKey, ALICE, BOB, { peerAddress: BOB }))
        .expect(200);
      expect(res.body.revoked).toBe(true);
      expect(devicestore.loadDevices()[ALICE].grantsBy[BOB]).toBeUndefined();
      // ⚠ 这一段断的是"划掉不许带走另一段"：B 的行一个字节都不动。一次划掉两段的话，
      //   对面屏幕上那行还挂着"已配对"而它收到的一切从此 403 —— 两边各拿一份说不清的账，
      //   而契约 `revokeDirection` 说得很明白：只执行签名者自己那一段。
      expect(JSON.stringify(devicestore.loadDevices()[BOB].grantsBy)).toBe(otherSide);
      // 于是 A→B 这一发照样收单（反向那一段还在），而 B→A 从此进不来。
      await request(app)
        .post('/api/fnthink/message')
        .send(msgBody(aliceKey, ALICE, BOB, '我投给 B 仍然能进'))
        .expect(202);
      const back = await request(app)
        .post('/api/fnthink/message')
        .send(msgBody(bobKey, BOB, ALICE, '反过来那条该被挡'));
      expect(back.status).toBe(statusCode(contract, 'forbidden'));
    });

    test('反向那一段不继承勾选：A 勾了 alert:ring，A 往 M 发动作仍是 403（而通知能进）', async () => {
      // 这一条是这一片的安全边界，单独一条钉死：双写把**档位**对称了，没有把**清单**对称过去。
      // 把正向那份 items 复制进对面的行 = A 替 M 在勾选那一屏点了头，而 M 从没勾过任何一项
      //（契约 reverseGrantItems=empty 的执行处）。
      // ⚠ 这一条用的是 MALLORY 而不是 BOB：BOB 那一行上给 A 的授权在本文件前面那次确认里已经
      //   建起来了，而反向那一发**只创建不覆盖**（见下一条）—— 换个人才能看到"新建"那一条路径。
      const requestId = await pairUp(CR8, malloryKey, MALLORY, 'L2');
      await request(app)
        .post('/api/fnthink/pair-confirm')
        .send(
          evBody('pairConfirm', aliceKey, ALICE, MALLORY, {
            requestId,
            decision: APPROVE,
            level: 'L2',
            items: ['alert:ring'],
          }),
        )
        .expect(200);
      const devices = devicestore.loadDevices();
      expect(devices[ALICE].grantsBy[MALLORY].items).toEqual(['alert:ring']);
      expect(devices[MALLORY].grantsBy[ALICE].maxLevel).toBe('L2');
      expect(devices[MALLORY].grantsBy[ALICE].items).toEqual([]);

      // A 投 M 的动作：档位够（L2），清单里没有那一项 ⇒ 拒。
      const action = await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(aliceKey, ALICE, MALLORY, 'alert:ring'));
      expect(action.status).toBe(statusCode(contract, 'forbidden'));
      expect(action.body).toEqual({ receipt: 'rejected_capability' });
      // 同一段授权下的 L1 通知照投：这一段的意义就是"互发通知"，不是"什么都能发"。
      await request(app)
        .post('/api/fnthink/message')
        .send(msgBody(aliceKey, ALICE, MALLORY, 'A 的通知'))
        .expect(202);
      // 对照：正向那一段里勾过的那一项，M 投给 A 仍然收得进来。
      await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(malloryKey, MALLORY, ALICE, 'alert:ring'))
        .expect(statusCode(contract, 'queued'));
    });

    test('两台各确认一次：后一发不抹掉先前那一发的勾选（反向只创建、不覆盖）', async () => {
      const CR9 = 'QRSTVWX234567890ABCD';
      const CR10 = 'RSTVWX234567890ABCDE';
      // 第一发：A 确认 M 的请求，并勾上 alert:ring ⇒ M 那一行上给 A 的授权被**创建**（清单空）。
      const first = await pairUp(CR9, malloryKey, MALLORY, 'L2');
      await request(app)
        .post('/api/fnthink/pair-confirm')
        .send(
          evBody('pairConfirm', aliceKey, ALICE, MALLORY, {
            requestId: first,
            decision: APPROVE,
            level: 'L2',
            items: ['alert:ring'],
          }),
        )
        .expect(200);
      expect(devicestore.loadDevices()[MALLORY].grantsBy[ALICE].items).toEqual([]);

      // 第二发：M 挂口令、A 去握手、**M 自己**确认并勾上 listener:start。
      await request(app)
        .post('/api/fnthink/pair-arm')
        .send(evBody('pairArm', malloryKey, MALLORY, MALLORY, { pairingCode: CR10 }))
        .expect(200);
      const asked = await request(app)
        .post('/api/fnthink/pair')
        .send(evBody('pair', aliceKey, ALICE, MALLORY, { pairingCode: CR10, level: 'L2' }))
        .expect(statusCode(contract, 'queued'));
      await request(app)
        .post('/api/fnthink/pair-confirm')
        .send(
          evBody('pairConfirm', malloryKey, MALLORY, ALICE, {
            requestId: asked.body.requestId,
            decision: APPROVE,
            level: 'L2',
            items: ['listener:start'],
          }),
        )
        .expect(200);

      const devices = devicestore.loadDevices();
      // M 自己那一发是**正向**（它那一行归它决定）：整份换成这一次的 ⇒ listener:start。
      expect(devices[MALLORY].grantsBy[ALICE].items).toEqual(['listener:start']);
      // 而这一发的反向打在 A 那一行上：那一段已经由 A 自己确认过 ⇒ 一个字都不动。
      // ⚠ 这条断的就是"覆盖"那个方向：抹成空清单也是改动，而改 A 那一行的权限不在 M 这一次点击里。
      expect(devices[ALICE].grantsBy[MALLORY].items).toEqual(['alert:ring']);
      // 两端各看得见的还是自己勾过的那一项：A→M 的 alert:ring 不再能进（M 这次没勾它），
      // 而 M→A 的 alert:ring 照旧能进。
      const wide = await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(aliceKey, ALICE, MALLORY, 'alert:ring'));
      expect(wide.status).toBe(statusCode(contract, 'forbidden'));
      await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(malloryKey, MALLORY, ALICE, 'alert:ring'))
        .expect(statusCode(contract, 'queued'));
    });

    test('载荷里的 peerAddress 与签名的 target 不一致 ⇒ 拒，名单分毫不动（两个来源只能有一个算数）', async () => {
      await pairAtoB(CR7);
      const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy);

      // 签的是 B，载荷写 M：若取载荷，A 划掉的就是那个**没被签名覆盖**的地址
      const one = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', aliceKey, ALICE, BOB, { peerAddress: MALLORY }));
      expect(one.status).toBe(statusCode(contract, 'forbidden'));
      expect(one.body).toEqual({ receipt: 'rejected_capability' });
      expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);

      // 反方向也一样：签的是 M，载荷写 B ⇒ 同样拒。若这里"取载荷"能成，
      // 一次关于第三方的签名就变成了划掉 B 的凭证 —— 而验签验的是那个第三方。
      const two = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', aliceKey, ALICE, MALLORY, { peerAddress: BOB }));
      expect(two.status).toBe(statusCode(contract, 'forbidden'));
      expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);
      expect(devicestore.loadDevices()[ALICE].grantsBy[BOB].maxLevel).toBe('L1');
    });

    test('MALLORY 替不了 A：它的撤销只落在自己名单上，而撤一条本来没有的回 200 revoked:false', async () => {
      // 上一条件的最后一次"拒"留下了 A→B，这里用它当被保护的样本。
      const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy);
      const res = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', malloryKey, MALLORY, BOB, { peerAddress: BOB }))
        .expect(200);
      // 幂等：MALLORY 的名单里本来就没有 BOB ⇒ 目标状态已达成，不是失败。
      // 回 403/404 的话，设备侧把"服务器那边本来没有"当成撤销没成，于是本机那一行留着不删 —— 两边各说一段。
      expect(res.body.revoked).toBe(false);
      expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);
      expect(devicestore.loadDevices()[ALICE].grantsBy[BOB].maxLevel).toBe('L1');
      // ⚠ 这一条判的是"被删那份名单的主键从哪来"：永远是**签名者**，不是载荷里那个地址。
      //   改成载荷当主键，这台服务就多了一个"替别人划名单"的口，而它对外与一次正常撤销同一句话。
    });

    test('撤销"我自己" ⇒ 拒：target 必须是对端，且不许等于本机', async () => {
      const res = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', aliceKey, ALICE, ALICE, { peerAddress: ALICE }));
      expect(res.status).toBe(statusCode(contract, 'forbidden'));
      expect(res.body).toEqual({ receipt: 'rejected_capability' });
      // 这条与上一条是一对：peerAddress==target 时载荷那关是过的，拦住它的只有
      // selfOnlyRules 里"且不许等于自己"那一半 —— 少了它，一台设备能给自己挂一条
      // 永远撤不掉的"名单"，而界面上看着像配了人。
    });

    test('顶层带 privateKey：与"是谁都没答出来"同形（mayNotCarry 这一发也管）', async () => {
      await pairAtoB(CR7);
      const body = evBody('pairRevoke', aliceKey, ALICE, BOB, { peerAddress: BOB });
      body.privateKey = crypto.randomBytes(32).toString('base64');
      const res = await request(app).post('/api/fnthink/pair-revoke').send(body);
      expect(res.status).toBe(statusCode(contract, 'forbidden'));
      expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
      expect(devicestore.loadDevices()[ALICE].grantsBy[BOB].maxLevel).toBe('L1');
    });

    test('未登记的那台来撤销 ⇒ 与签名不对同形（这一发不是地址码枚举器）', async () => {
      const stranger = keypair();
      const unknown = await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', stranger, '9MNPQRSTVWX2345678', BOB, { peerAddress: BOB }));
      const badSig = evBody('pairRevoke', aliceKey, ALICE, BOB, { peerAddress: BOB });
      badSig.signature = crypto
        .sign(null, Buffer.from('别的'), keypair().privateKey)
        .toString('base64');
      const forged = await request(app).post('/api/fnthink/pair-revoke').send(badSig);
      expect(unknown.status).toBe(forged.status);
      expect(unknown.body).toEqual(forged.body);
    });
  });

  // ── T174：配对之后改一份已存在的授权 ───────────────────────────────
  describe('POST /api/fnthink/pair-grant-update：改「B 能在我这儿做什么」', () => {
    const APPROVE = contract.clientEvents.pairConfirm.approveDecision;
    // 一次性口令一枚只够一次配对：这个 describe 里每条用例各用一枚。
    const C1 = 'PQRSTVWX234567890ABC';
    const C3 = 'RSTVWX234567890ABCDE';
    const C4 = 'STVWX234567890ABCDEF';
    const C5 = 'TVWX234567890ABCDEFG';
    const C6 = 'VWX234567890ABCDEFGH';

    /// 摆回「A 已把 B 写成 L2 + alert:ring」。
    async function pairAtoBWithAlert(code) {
      const requestId = await pairUp(code, bobKey, BOB, 'L2');
      await request(app)
        .post('/api/fnthink/pair-confirm')
        .send(
          evBody('pairConfirm', aliceKey, ALICE, BOB, {
            requestId,
            decision: APPROVE,
            level: 'L2',
            items: ['alert:ring'],
          }),
        )
        .expect(200);
    }

    function grantBody(kp, from, target, payload) {
      return evBody('pairGrantUpdate', kp, from, target, {
        peerAddress: payload.peerAddress,
        level: payload.level,
        items: payload.items,
      });
    }

    test('A 把清单清空 ⇒ B 的动作立刻 403；再加回来 ⇒ 立刻恢复（服务端按新清单执行）', async () => {
      await pairAtoBWithAlert(C1);
      await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(bobKey, BOB, ALICE, 'alert:ring'))
        .expect(statusCode(contract, 'queued'));

      const cleared = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(grantBody(aliceKey, ALICE, BOB, { peerAddress: BOB, level: 'L2', items: [] }))
        .expect(200);
      expect(cleared.body.updated).toBe(true);
      expect(cleared.body.items).toEqual([]);
      expect(cleared.body.level).toBe('L2');
      expect(cleared.body.revision).toBeGreaterThan(0);

      const denied = await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(bobKey, BOB, ALICE, 'alert:ring'));
      expect(denied.status).toBe(statusCode(contract, 'forbidden'));
      expect(denied.body).toEqual({ receipt: 'rejected_capability' });

      const restored = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(
          grantBody(aliceKey, ALICE, BOB, {
            peerAddress: BOB,
            level: 'L2',
            items: ['alert:ring'],
          }),
        )
        .expect(200);
      expect(restored.body.updated).toBe(true);
      expect(restored.body.items).toEqual(['alert:ring']);
      await request(app)
        .post('/api/fnthink/message')
        .send(actionBody(bobKey, BOB, ALICE, 'alert:ring'))
        .expect(statusCode(contract, 'queued'));
    });

    test('关系不存在 ⇒ updated:false，且不凭空造出一段授权（撤销之后只能重新配对）', async () => {
      const before = JSON.stringify(devicestore.loadDevices()[MALLORY].grantsBy);
      const res = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(
          grantBody(malloryKey, MALLORY, BOB, {
            peerAddress: BOB,
            level: 'L2',
            items: ['alert:ring'],
          }),
        )
        .expect(200);
      expect(res.body.updated).toBe(false);
      expect(res.body.items).toBeUndefined();
      expect(JSON.stringify(devicestore.loadDevices()[MALLORY].grantsBy)).toBe(before);
      expect(devicestore.loadDevices()[MALLORY].grantsBy[BOB]).toBeUndefined();
    });

    test('撤销之后改授权 ⇒ updated:false，不把已划掉的对端请回来', async () => {
      await pairAtoBWithAlert(C3);
      await request(app)
        .post('/api/fnthink/pair-revoke')
        .send(evBody('pairRevoke', aliceKey, ALICE, BOB, { peerAddress: BOB }))
        .expect(200);
      const res = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(
          grantBody(aliceKey, ALICE, BOB, {
            peerAddress: BOB,
            level: 'L2',
            items: ['alert:ring'],
          }),
        )
        .expect(200);
      expect(res.body.updated).toBe(false);
      expect(devicestore.loadDevices()[ALICE].grantsBy[BOB]).toBeUndefined();
      const blocked = await request(app)
        .post('/api/fnthink/message')
        .send(msgBody(bobKey, BOB, ALICE, '撤销后那条'));
      expect(blocked.status).toBe(statusCode(contract, 'forbidden'));
    });

    test('载荷地址与签名 target 不一致 ⇒ 403，名单分毫不动', async () => {
      await pairAtoBWithAlert(C4);
      const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy);
      const res = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(
          grantBody(aliceKey, ALICE, BOB, {
            peerAddress: MALLORY,
            level: 'L2',
            items: [],
          }),
        );
      expect(res.status).toBe(statusCode(contract, 'forbidden'));
      expect(res.body).toEqual({ receipt: 'rejected_capability' });
      expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);
    });

    test('词表外的清单 ⇒ 400（与本机拼错时可自己修的那一类同形）', async () => {
      await pairAtoBWithAlert(C5);
      const before = JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy);
      const res = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(
          grantBody(aliceKey, ALICE, BOB, {
            peerAddress: BOB,
            level: 'L2',
            items: ['not-an-item'],
          }),
        );
      expect(res.status).toBe(statusCode(contract, 'badRequest'));
      expect(JSON.stringify(devicestore.loadDevices()[ALICE].grantsBy)).toBe(before);
    });

    test('L3 不许从这一发进来（服务端看不到本机认证）', async () => {
      await pairAtoBWithAlert(C6);
      const res = await request(app)
        .post('/api/fnthink/pair-grant-update')
        .send(grantBody(aliceKey, ALICE, BOB, { peerAddress: BOB, level: 'L3', items: [] }));
      expect(res.status).toBe(statusCode(contract, 'forbidden'));
      expect(res.body).toEqual({ receipt: 'rejected_capability' });
    });
  });
});

// ── T42「接收端自己建端点」那一格的服务端那一半 ──────────────────────
// 以前只有管理面能铸一条入口（要 admin token），而自部署的用户拿 token 做的事比"给自家 NAS
// 建一把口令"多得多。这一发把这件事收到设备面：**只从签名认 owner、口令服务端生成、明文只回一次**。
describe('POST /api/fnthink/endpoint-create（接收端给自己建一条入口）', () => {
  const ENDER = 'ENDE7RABQKPZ3STVWX'; // 自己建端点的那台
  const NEIGHBOR = 'MNPQRSTVWX2KJH4G7D'; // 另一台：它的名下不该多出任何东西
  const endKey = keypair();
  const otherKey = keypair();

  function createBody(kp, sender, target, payloadObj) {
    return eventBody('endpointCreate', kp, sender, {
      target,
      body: payloadObj === undefined ? '' : JSON.stringify(payloadObj),
    });
  }

  beforeAll(() => {
    register(ENDER, endKey);
    register(NEIGHBOR, otherKey);
  });

  test('建一个 ⇒ 200 回 id 与一把口令，而盘上只有摘要（明文不留副本）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(endKey, ENDER, ENDER, { name: '自家 NAS' }))
      .expect(200);
    expect(res.body.endpointId).toMatch(/^ep_/);
    expect(res.body.secret).toHaveLength(contract.identity.endpointSecret.length);
    const row = devicestore.loadEndpoints()[res.body.endpointId];
    expect(row.owner).toBe(ENDER);
    expect(row.name).toBe('自家 NAS');
    expect(row.secretDigest).toBeTruthy();
    expect(JSON.stringify(row)).not.toContain(res.body.secret);
    // 落盘那份也不许有明文：这一张表会跟着备份走。
    const raw = fs.readFileSync(devicestore.ENDPOINT_FILE, 'utf8');
    expect(raw).not.toContain(res.body.secret);
  });

  test('回的那把口令是真能用的：拿它走那条入口 ⇒ 收单进队列', async () => {
    const created = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(endKey, ENDER, ENDER, { name: '能用的那把' }))
      .expect(200);
    const pushed = await request(app)
      .post(`/api/fnthink/p/${created.body.endpointId}`)
      .set({ Authorization: `Bearer ${created.body.secret}` })
      // 那一发标成走 https：口令类入口对明文是**先拒不给细节**（endpointintake ①），
      // 这里要证的是"回出去的这把口令能用"，不是把那根红线在本文件里关掉。
      .set({ 'x-forwarded-proto': 'https' })
      .send({ title: '机箱温度', body: '63℃' });
    expect(pushed.status).toBe(statusCode(contract, 'queued'));
  });

  test('owner 只能从签名来：载荷里塞 owner 不认（键名单只有 name）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(endKey, ENDER, ENDER, { name: 'x', owner: NEIGHBOR }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('口令不许设备自带：载荷里带 secret ⇒ 拒，且一个端点都没多出来', async () => {
    const before = Object.keys(devicestore.loadEndpoints()).length;
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(endKey, ENDER, ENDER, { name: 'x', secret: 'A'.repeat(32) }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
    // 这一条不是洁癖：设备自带口令等于把"选一把多强的口令"交给最不方便负责它的一端，
    // 而服务端只会照单收下 —— 泄露的是这台实例。
    expect(Object.keys(devicestore.loadEndpoints()).length).toBe(before);
  });

  test('替别人建 ⇒ 拒：target 必须是本机（建的是自己的入口，不是别人的）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(endKey, ENDER, NEIGHBOR, { name: '替别人' }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    const owners = Object.values(devicestore.loadEndpoints()).map((r) => r.owner);
    expect(owners).not.toContain(NEIGHBOR);
  });

  test('到每台上限 ⇒ 契约给的那一档 + 空 body，而已有的端点一条没被挤掉', async () => {
    const max = contract.endpoint.perDeviceMax;
    const before = Object.values(devicestore.loadEndpoints()).filter(
      (r) => r.owner === NEIGHBOR && r.status === contract.endpoint.usableStatus,
    ).length;
    for (let i = 0; i < max - before; i += 1) {
      await request(app)
        .post('/api/fnthink/endpoint-create')
        .send(createBody(otherKey, NEIGHBOR, NEIGHBOR, { name: `第 ${i} 把` }))
        .expect(200);
    }
    const over = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(otherKey, NEIGHBOR, NEIGHBOR, { name: '多出来的那把' }));
    expect(over.status).toBe(statusCode(contract, 'rateLimited'));
    expect(over.body).toEqual({});
    const after = Object.values(devicestore.loadEndpoints()).filter(
      (r) => r.owner === NEIGHBOR && r.status === contract.endpoint.usableStatus,
    ).length;
    // 挤掉一次 = 某台 NAS 的定时任务从此静默失效（与设备表到上限不覆盖同一条红线）。
    expect(after).toBe(max);
  });

  test('顶层带 privateKey ⇒ 与"是谁都没答出来"同形（mayNotCarry 这一发也管）', async () => {
    const body = createBody(endKey, ENDER, ENDER, { name: '带钥匙来' });
    body.privateKey = crypto.randomBytes(32).toString('base64');
    const res = await request(app).post('/api/fnthink/endpoint-create').send(body);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });

  test('未登记的那台 ⇒ 与签名不对逐字节同形（这一发不许是地址码枚举器）', async () => {
    const unknown = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(createBody(keypair(), 'ZZZ7RABQKPZ3STVWXQ', 'ZZZ7RABQKPZ3STVWXQ', { name: '没登记' }));
    const badSig = createBody(endKey, ENDER, ENDER, { name: '真设备' });
    badSig.signature = crypto
      .sign(null, Buffer.from('别的'), keypair().privateKey)
      .toString('base64');
    const forged = await request(app).post('/api/fnthink/endpoint-create').send(badSig);
    expect(unknown.status).toBe(forged.status);
    expect(unknown.body).toEqual(forged.body);
  });
});

// ── T42 第七片的读口那一发：只看自己的入口 ─────────────────────────────
describe('POST /api/fnthink/endpoint-list（只读，且按 owner 过滤）', () => {
  const LISTA = 'KSTA7RABQKPZ3STVWX';
  const LISTB = 'KSTB7RABQKPZ3STVWX';
  const keyA = keypair();
  const keyB = keypair();

  function listBody(kp, sender, target, payloadObj) {
    return eventBody('endpointList', kp, sender, {
      target,
      body: payloadObj === undefined ? '{}' : JSON.stringify(payloadObj),
    });
  }

  beforeAll(() => {
    register(LISTA, keyA);
    register(LISTB, keyB);
  });

  test('列自己的 ⇒ 公览字段都在，而口令、摘要、逐条调用日志一个都不在', async () => {
    const made = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(
        eventBody('endpointCreate', keyA, LISTA, { body: JSON.stringify({ name: '要看的那把' }) }),
      )
      .expect(200);
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keyA, LISTA, LISTA))
      .expect(200);
    const mine = res.body.endpoints.find((e) => e.id === made.body.endpointId);
    expect(mine).toBeTruthy();
    expect(mine.name).toBe('要看的那把');
    expect(mine.status).toBe(contract.endpoint.usableStatus);
    expect(mine.owner).toBe(LISTA);
    // ⚠ 这三样是这一发最要紧的负向断言：明文口令只出现过一次（给了就该没人再知道），
    //   摘要是"能离线验猜测的靶子"，而逐条调用日志是运维面看的（带上它这一发就变成日志读口）。
    expect(res.body.endpoints.every((e) => e.calls === undefined)).toBe(true);
    const raw = JSON.stringify(res.body);
    expect(raw).not.toContain(made.body.secret);
    expect(raw).not.toContain('secretDigest');
    expect(raw).not.toContain('rotatedFrom');
  });

  test('别人名下的一条都不出现（这一发不是入口枚举器）', async () => {
    await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(
        eventBody('endpointCreate', keyB, LISTB, { body: JSON.stringify({ name: 'B 自己的' }) }),
      )
      .expect(200);
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keyA, LISTA, LISTA))
      .expect(200);
    expect(res.body.endpoints.map((e) => e.owner).every((o) => o === LISTA)).toBe(true);
    expect(JSON.stringify(res.body)).not.toContain('B 自己的');
  });

  test('已吊销的也在名单里，带 status（看不见停了哪条，就没法决定要不要重建）', async () => {
    const made = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(
        eventBody('endpointCreate', keyA, LISTA, { body: JSON.stringify({ name: '要停的那把' }) }),
      )
      .expect(200);
    const endpoints = devicestore.loadEndpoints();
    devicestore.revokeEndpoint(contract, endpoints, made.body.endpointId, Date.now());
    devicestore.saveEndpoints(endpoints);
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keyA, LISTA, LISTA))
      .expect(200);
    const row = res.body.endpoints.find((e) => e.id === made.body.endpointId);
    expect(row.status).toBe(contract.endpoint.revokedStatus);
  });

  test('顺序在这一处定一次：新的在前，设备照着这份显示', async () => {
    const first = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(
        eventBody('endpointCreate', keyA, LISTA, { body: JSON.stringify({ name: '先建的那把' }) }),
      )
      .expect(200);
    // 5ms 的间隔不是等异步，是让两行的 `createdAt` 真的不一样 —— 不然这条断言在两个
    // 相同时间戳上永远绿，而"永远绿"在那种场合就是"没测"。
    await new Promise((resolve) => setTimeout(resolve, 5));
    const second = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(
        eventBody('endpointCreate', keyA, LISTA, { body: JSON.stringify({ name: '后建的那把' }) }),
      )
      .expect(200);
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keyA, LISTA, LISTA))
      .expect(200);
    const ids = res.body.endpoints.map((e) => e.id);
    // 设备侧不再自己排第二次：两条排序口径早晚分叉，而分叉那天没人报错。
    expect(ids.indexOf(second.body.endpointId)).toBeLessThan(ids.indexOf(first.body.endpointId));
  });

  test('这一发的载荷必须为空：带 name 就拒（不靠"看一眼 body 是不是空串"）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keyA, LISTA, LISTA, { name: '多带的' }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('target 写成别人 ⇒ 拒（列的是自己的入口，不是替别人查）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keyA, LISTA, LISTB));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('未登记与签名不对逐字节同形', async () => {
    const unknown = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(listBody(keypair(), 'YYY7RABQKPZ3STVWXQ', 'YYY7RABQKPZ3STVWXQ'));
    const badSig = listBody(keyA, LISTA, LISTA);
    badSig.signature = crypto
      .sign(null, Buffer.from('别的'), keypair().privateKey)
      .toString('base64');
    const forged = await request(app).post('/api/fnthink/endpoint-list').send(badSig);
    expect(unknown.status).toBe(forged.status);
    expect(unknown.body).toEqual(forged.body);
  });
});

describe('POST /api/fnthink/endpoint-revoke（接收端关掉自己名下的一条入口）', () => {
  const RVA = 'KSTE7RABQKPZ3STVWX';
  const RVB = 'KSTF7RABQKPZ3STVWX';
  const keyA = keypair();
  const keyB = keypair();

  function revokeBody(kp, sender, target, payloadObj) {
    return eventBody('endpointRevoke', kp, sender, {
      target,
      body: payloadObj === undefined ? '{}' : JSON.stringify(payloadObj),
    });
  }

  async function makeEndpoint(kp, code, name) {
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(eventBody('endpointCreate', kp, code, { body: JSON.stringify({ name }) }))
      .expect(200);
    return res.body;
  }

  beforeAll(() => {
    register(RVA, keyA);
    register(RVB, keyB);
  });

  test('关掉自己那把 ⇒ revoked:true，而那一行还在表里（只是不再收信）', async () => {
    const made = await makeEndpoint(keyA, RVA, '要关掉的那把');
    const res = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: made.endpointId }))
      .expect(200);
    expect(res.body.revoked).toBe(true);
    expect(res.body.endpointId).toBe(made.endpointId);
    const record = devicestore.loadEndpoints()[made.endpointId];
    // 吊销是翻状态，不是删行：删掉那一行，"我什么时候关的、关的是哪个"就没人答得上了，
    // 而 /endpoint-list 也再列不出它（用户看到的会是"凭空少了一把"）。
    expect(record.status).toBe(contract.endpoint.revokedStatus);
    expect(record.revokedAt).toBeGreaterThan(0);
  });

  test('再关一次是幂等的：revoked:false + 200，不是失败', async () => {
    const made = await makeEndpoint(keyA, RVA, '关两次的');
    await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: made.endpointId }))
      .expect(200);
    const again = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: made.endpointId }))
      .expect(200);
    expect(again.body.revoked).toBe(false);
    expect(devicestore.loadEndpoints()[made.endpointId].status).toBe(
      contract.endpoint.revokedStatus,
    );
  });

  test('别人的那把与"根本没这个 id"逐字节同形，而别人的那把没被关掉', async () => {
    const theirs = await makeEndpoint(keyB, RVB, 'B 的那把');
    const notYours = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: theirs.endpointId }));
    const notExist = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: 'ep_does_not_exist' }));
    expect(notYours.status).toBe(statusCode(contract, 'forbidden'));
    expect(notYours.status).toBe(notExist.status);
    expect(notYours.body).toEqual(notExist.body);
    // 同形之外还要问一句"那把还好吗"：探测器不只靠响应形状，也靠副作用有没有发生。
    expect(devicestore.loadEndpoints()[theirs.endpointId].status).toBe(
      contract.endpoint.usableStatus,
    );
  });

  test('载荷名单只认 endpointId：多带一个键就拒（"顺手把口令带来证明"是最想当然的写法）', async () => {
    const made = await makeEndpoint(keyA, RVA, '多带键的');
    const res = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(
        revokeBody(keyA, RVA, RVA, {
          endpointId: made.endpointId,
          secret: made.secret,
        }),
      );
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
    expect(devicestore.loadEndpoints()[made.endpointId].status).toBe(
      contract.endpoint.usableStatus,
    );
  });

  test('顶层带 privateKey ⇒ 与"是谁都没答出来"同形（禁带字段排第一，连身份都不必回答）', async () => {
    const body = revokeBody(keyA, RVA, RVA, { endpointId: 'ep_any' });
    body.privateKey = crypto.randomBytes(32).toString('base64');
    const res = await request(app).post('/api/fnthink/endpoint-revoke').send(body);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });

  test('target 写成别人 ⇒ 拒（这一发关的是自己的入口，不是替别人关闸）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVB, { endpointId: 'ep_any' }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('endpointId 是空串 ⇒ 拒，且表一行都不动', async () => {
    const before = Object.keys(devicestore.loadEndpoints()).length;
    const res = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: '' }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
    expect(Object.keys(devicestore.loadEndpoints()).length).toBe(before);
  });

  test('响应里没有口令、也没有摘要（连刚关掉那把的都不给）', async () => {
    const made = await makeEndpoint(keyA, RVA, '看响应的');
    const res = await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: made.endpointId }))
      .expect(200);
    const raw = JSON.stringify(res.body);
    expect(raw).not.toContain(made.secret);
    expect(raw).not.toContain('secretDigest');
    expect(raw).not.toContain('rotatedFrom');
    expect(Object.keys(res.body).sort()).toEqual(['endpointId', 'revoked', 'serverTime']);
  });

  test('吊销之后 /endpoint-list 继续把它列出来（写口与读口说的是同一件事）', async () => {
    const made = await makeEndpoint(keyA, RVA, '关完要看得见的');
    await request(app)
      .post('/api/fnthink/endpoint-revoke')
      .send(revokeBody(keyA, RVA, RVA, { endpointId: made.endpointId }))
      .expect(200);
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(
        eventBody('endpointList', keyA, RVA, {
          target: RVA,
          body: '{}',
        }),
      )
      .expect(200);
    const row = res.body.endpoints.find((e) => e.id === made.endpointId);
    expect(row).toBeTruthy();
    expect(row.status).toBe(contract.endpoint.revokedStatus);
  });
});

describe('POST /api/fnthink/endpoint-rotate（换那把入口的口令，旧口令进宽限期）', () => {
  const RTA = 'KSTG7RABQKPZ3STVWX';
  const RTB = 'KSTH7RABQKPZ3STVWX';
  const keyA = keypair();
  const keyB = keypair();

  function rotateBody(kp, sender, target, payloadObj) {
    return eventBody('endpointRotate', kp, sender, {
      target,
      body: payloadObj === undefined ? '{}' : JSON.stringify(payloadObj),
    });
  }

  async function makeEndpoint(kp, code, name) {
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(eventBody('endpointCreate', kp, code, { body: JSON.stringify({ name }) }))
      .expect(200);
    return res.body;
  }

  beforeAll(() => {
    register(RTA, keyA);
    register(RTB, keyB);
  });

  test('换成功 ⇒ 新明文只在这一次给出，而旧那把的摘要进宽限期', async () => {
    const made = await makeEndpoint(keyA, RTA, '要换的那把');
    const before = devicestore.loadEndpoints()[made.endpointId].secretDigest;
    const res = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTA, { endpointId: made.endpointId }))
      .expect(200);
    const graceMs = contract.endpoint.rotation.graceSeconds * 1000;
    expect(res.body.rotated).toBe(true);
    expect(res.body.endpointId).toBe(made.endpointId);
    expect(res.body.secret).toBeTruthy();
    expect(res.body.secret).not.toBe(made.secret);
    expect(res.body.secret).toHaveLength(contract.identity.endpointSecret.length);
    // 旧的那把什么时候算死 —— 用户决定"现在就去改 NAS 还是等一等"的唯一依据。
    expect(Math.abs(res.body.rotatingUntil - (Date.now() + graceMs))).toBeLessThan(10_000);
    const after = devicestore.loadEndpoints()[made.endpointId];
    expect(after.secretDigest).not.toBe(before);
    expect(after.rotatedFrom.secretDigest).toBe(before);
    expect(after.rotatedFrom.validUntil).toBe(res.body.rotatingUntil);
    // 而响应里除那把新明文之外没有第二份可比对的东西。
    const raw = JSON.stringify(res.body);
    expect(raw).not.toContain('secretDigest');
    expect(raw).not.toContain('rotatedFrom');
    expect(raw).not.toContain('calls');
    expect(raw).not.toContain(made.secret);
  });

  test('别人名下那把与"根本没这个 id"同形，而别人的摘要没被动过', async () => {
    const theirs = await makeEndpoint(keyB, RTB, 'B 的那把');
    const beforeDigest = devicestore.loadEndpoints()[theirs.endpointId].secretDigest;
    const notYours = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTA, { endpointId: theirs.endpointId }));
    const notExist = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTA, { endpointId: 'ep_nope_not_here' }));
    expect(notYours.status).toBe(statusCode(contract, 'forbidden'));
    expect(notYours.status).toBe(notExist.status);
    expect(notYours.body).toEqual(notExist.body);
    expect(devicestore.loadEndpoints()[theirs.endpointId].secretDigest).toBe(beforeDigest);
  });

  test('已吊销的那一把 ⇒ rotated:false + 200，不复活也不冒 500', async () => {
    const made = await makeEndpoint(keyA, RTA, '关过又想买');
    const endpoints = devicestore.loadEndpoints();
    devicestore.revokeEndpoint(contract, endpoints, made.endpointId, Date.now());
    devicestore.saveEndpoints(endpoints);
    const res = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTA, { endpointId: made.endpointId }))
      .expect(200);
    expect(res.body.rotated).toBe(false);
    expect(res.body.secret).toBeUndefined();
    const row = devicestore.loadEndpoints()[made.endpointId];
    expect(row.status).toBe(contract.endpoint.revokedStatus);
    expect(row.rotatedFrom).toBeNull();
  });

  test('轮换之后列表里那把仍可用，而 rotatingUntil 跟着出来（旧口令什么时候死要看得见）', async () => {
    const made = await makeEndpoint(keyA, RTA, '看完截止的');
    const rotated = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTA, { endpointId: made.endpointId }))
      .expect(200);
    const res = await request(app)
      .post('/api/fnthink/endpoint-list')
      .send(eventBody('endpointList', keyA, RTA, { target: RTA, body: '{}' }))
      .expect(200);
    const row = res.body.endpoints.find((e) => e.id === made.endpointId);
    expect(row.rotatingUntil).toBe(rotated.body.rotatingUntil);
    expect(row.status).toBe(contract.endpoint.usableStatus);
    expect(JSON.stringify(res.body)).not.toContain('secretDigest');
  });

  test('载荷名单只认 endpointId：宽限期不许由客户端改（带 graceSeconds / secret 都拒）', async () => {
    const made = await makeEndpoint(keyA, RTA, '想自带参数的');
    const before = devicestore.loadEndpoints()[made.endpointId].secretDigest;
    for (const extra of [{ graceSeconds: 0 }, { secret: 'ABCDEFGHIJKLMNOP2345678901' }]) {
      const res = await request(app)
        .post('/api/fnthink/endpoint-rotate')
        .send(rotateBody(keyA, RTA, RTA, { endpointId: made.endpointId, ...extra }));
      expect(res.status).toBe(statusCode(contract, 'forbidden'));
      expect(res.body).toEqual({ receipt: 'rejected_capability' });
    }
    // 那把还是原来那把：两次尝试都没换掉任何东西（"多带的键我先看一眼再忽略"就是这里要防的）。
    expect(devicestore.loadEndpoints()[made.endpointId].secretDigest).toBe(before);
  });

  test('target 写成别人 ⇒ 拒（换的是自己的入口）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTB, { endpointId: 'ep_any' }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('endpointId 是空串 ⇒ 拒，且一张表都不动', async () => {
    const before = JSON.stringify(devicestore.loadEndpoints());
    const res = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(rotateBody(keyA, RTA, RTA, { endpointId: '' }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(JSON.stringify(devicestore.loadEndpoints())).toBe(before);
  });

  test('顶层带 privateKey ⇒ 与"是谁都没答出来"同形（禁带字段排第一）', async () => {
    const body = rotateBody(keyA, RTA, RTA, { endpointId: 'ep_any' });
    body.privateKey = crypto.randomBytes(32).toString('base64');
    const res = await request(app).post('/api/fnthink/endpoint-rotate').send(body);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });

  test('未登记与签名不对逐字节同形（这一发不是端点 id 枚举器）', async () => {
    const unknown = await request(app)
      .post('/api/fnthink/endpoint-rotate')
      .send(
        rotateBody(keypair(), 'YYY7RABQKPZ3STVWXQ', 'YYY7RABQKPZ3STVWXQ', {
          endpointId: 'ep_any',
        }),
      );
    const badSig = rotateBody(keyA, RTA, RTA, { endpointId: 'ep_any' });
    badSig.signature = crypto
      .sign(null, Buffer.from('别的'), keypair().privateKey)
      .toString('base64');
    const forged = await request(app).post('/api/fnthink/endpoint-rotate').send(badSig);
    expect(unknown.status).toBe(forged.status);
    expect(unknown.body).toEqual(forged.body);
  });
});

// ── T106 片①：非侵入探针（POST /probe）────────────────────────────────────
// 这一组盯的是三件"接上线才会出现"的事：
//  ① 结论走 **200 正文**而不是失败 —— '没配对' 是一个合法的探针结论（红灯），不是协议错误；
//     回 403 会让设备分不清"这条链断了"与"我这一发写错了"，而后者不该被记进健康度。
//  ② **一条都不投**：调完之后队列与回执账都不变。这一发存在的全部理由就是"不打扰对面"。
//  ③ 没配对与那台没登记**同一个形状**：探针不许变成地址码枚举器（登记一把密钥的成本是微秒级）。
describe('POST /api/fnthink/probe（非侵入探针）', () => {
  const peerBody = (kp, addressCode, peer) =>
    eventBody('probe', kp, addressCode, { body: JSON.stringify({ peer }) });

  test('配对过的目标 ⇒ ready:true（绿灯＝这条链在服务端立得住）', async () => {
    const res = await request(app)
      .post('/api/fnthink/probe')
      .send(peerBody(senderKey, SENDER, TARGET))
      .expect(200);
    expect(res.body[contract.clientEvents.probe.readyField]).toBe(true);
    // 响应只有结论与服务端时间两样：多一个键就是这一发悄悄长出了第二条读口
    expect(Object.keys(res.body).sort()).toEqual(
      [contract.clientEvents.probe.readyField, 'serverTime'].sort(),
    );
  });

  test('peer 不是地址码 ⇒ 拒（形状错误与"没配对"是两件事）', async () => {
    // 「那台没配对」是一个合法的探针结论（200 ready:false），而"载荷里那个东西根本不是地址码"
    // 是这一发写错了 —— 两者混成一个形状，设备侧就会把一次客户端 bug 记成"这条路断了"。
    const res = await request(app)
      .post('/api/fnthink/probe')
      .send(peerBody(senderKey, SENDER, '不是地址码'));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('探针一条都不投：调完之后队列与回执账都不变', async () => {
    const snapshot = () => messagestore.loadMessages();
    const ids = () => Object.keys(snapshot()).sort().join('|');
    const receiptsOf = () =>
      JSON.stringify(
        messagestore.receiptsForSender(
          contract,
          snapshot(),
          SENDER,
          Date.now(),
          contract.clientEvents.poll.maxBatchPerPoll,
        ),
      );
    const beforeIds = ids();
    const beforeReceipts = receiptsOf();
    await request(app)
      .post('/api/fnthink/probe')
      .send(peerBody(senderKey, SENDER, TARGET))
      .expect(200);
    expect(ids()).toBe(beforeIds);
    expect(receiptsOf()).toBe(beforeReceipts);
  });

  test('没配对 ⇒ ready:false，而且与"那台没登记"逐字节同形（不是地址码枚举器）', async () => {
    // ⚠ 「没配对」这一支必须挑一台**本组才登记**的设备：这个文件里别的用例给 SENDER 在
    //   OTHER 那台身上开过授权（见上面那条 approvePeer），拿 OTHER 当"没配对"会测到相反的结论。
    const lonely = '8K3FJ6QPTM9WZ4VHSN'; // 与 SENDER 同一批字符、换末尾两位，保证形状合法且没被登记过
    register(lonely, keypair());
    const notPaired = await request(app)
      .post('/api/fnthink/probe')
      .send(peerBody(senderKey, SENDER, lonely))
      .expect(200);
    expect(notPaired.body[contract.clientEvents.probe.readyField]).toBe(false);
    const unknownPeer = await request(app)
      .post('/api/fnthink/probe')
      .send(peerBody(senderKey, SENDER, '9YXW3RQVKPB7MZ2THN'))
      .expect(200);
    expect(unknownPeer.body[contract.clientEvents.probe.readyField]).toBe(false);
    // 形状比的是**两个各自造出来的东西**（同形那条判据要真的比两发响应）
    expect(unknownPeer.body[contract.clientEvents.probe.readyField]).toBe(
      notPaired.body[contract.clientEvents.probe.readyField],
    );
  });

  test('target 写成别人 ⇒ 拒（探针只问本机自己的路）', async () => {
    const res = await request(app)
      .post('/api/fnthink/probe')
      .send(
        eventBody('probe', senderKey, SENDER, {
          target: OTHER,
          body: JSON.stringify({ peer: TARGET }),
        }),
      );
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('载荷名单只认 peer：多带一个键就拒（名单逐字节比）', async () => {
    const res = await request(app)
      .post('/api/fnthink/probe')
      .send(
        eventBody('probe', senderKey, SENDER, {
          body: JSON.stringify({ peer: TARGET, level: 'L1' }),
        }),
      );
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });

  test('顶层带 privateKey ⇒ 与"是谁都没答出来"同形（禁带字段排第一）', async () => {
    const body = peerBody(senderKey, SENDER, TARGET);
    body.privateKey = crypto.randomBytes(32).toString('base64');
    const res = await request(app).post('/api/fnthink/probe').send(body);
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_unsigned' });
  });
});

describe('POST /api/fnthink/receipts（只取回执，T194）', () => {
  // 反方向发一条（TARGET → SENDER）：用来证明这一发**不取货** —— 调用方自己队列里的消息
  // 必须还停在初始状态，等下一次 poll 才被取走。
  const targetSends = () => {
    const fields = {
      version: '1',
      type: 'notice',
      target: SENDER,
      ts: String(Math.floor(Date.now() / 1000)),
      nonce: 'tmsg-' + crypto.randomBytes(6).toString('hex'),
      body: 'hello sender',
    };
    const signed = sign(targetKey, fields);
    return {
      sender: TARGET,
      signature: signed.signature,
      fields: signed.map,
      title: 'hi',
      body: 'hi' + SEP + 'hello sender',
    };
  };

  test('响应键集合与契约逐字相等，且回执只被取走一次', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const messageId = posted.body.messageId;
    await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', targetKey, TARGET, {
          body: JSON.stringify({ messageId, result: 'displayed' }),
        }),
      )
      .expect(200);

    const first = await request(app)
      .post('/api/fnthink/receipts')
      .send(eventBody('receipts', senderKey, SENDER))
      .expect(200);
    expect(Object.keys(first.body).sort()).toEqual(
      [...contract.clientEvents.receipts.returns].sort(),
    );
    expect(first.body.receipts.map((r) => r.messageId)).toContain(messageId);
    const second = await request(app)
      .post('/api/fnthink/receipts')
      .send(eventBody('receipts', senderKey, SENDER))
      .expect(200);
    expect(second.body.receipts.map((r) => r.messageId)).not.toContain(messageId);
  });

  test('不取货：调用方排队里的消息仍是初始状态，下一次 poll 才取走', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(targetSends()).expect(202);
    const messageId = posted.body.messageId;
    await request(app)
      .post('/api/fnthink/receipts')
      .send(eventBody('receipts', senderKey, SENDER))
      .expect(200);
    const messages = messagestore.loadMessages();
    expect(messages[messageId].state).toBe(contract.delivery.initialState);
    const poll = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', senderKey, SENDER))
      .expect(200);
    expect(poll.body.messages.map((m) => m.messageId)).toContain(messageId);
  });

  test('不刷新在场：这一发不是心跳', async () => {
    const before = devicestore.loadDevices()[SENDER].lastSeenAt || 0;
    await new Promise((r) => setTimeout(r, 20));
    await request(app)
      .post('/api/fnthink/receipts')
      .send(eventBody('receipts', senderKey, SENDER))
      .expect(200);
    expect(devicestore.loadDevices()[SENDER].lastSeenAt || 0).toBe(before);
  });

  test('target 写成别人 ⇒ 拒（只能取自己的回执）', async () => {
    const res = await request(app)
      .post('/api/fnthink/receipts')
      .send(eventBody('receipts', senderKey, SENDER, { target: OTHER }));
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });
});

// #126 第二片把"客户端发到哪个 URL"收进契约 `transport.apiPaths`，这一组就是把那张表钉回事实。
// 它必须双向：只查"声明的都挂了"会漏掉挂了两条声明一条；只查"挂了的都声明了"则漏掉
// 声明了却没挂的那条（客户端照着 404 敲一年）。
describe('契约声明的路径 == 实际挂载的路径', () => {
  const mountedPaths = () => [
    ...new Set((app.get('fnthinkEndpoints') || []).map((line) => line.replace(/^[A-Z,]+ /, ''))),
  ];
  const declaredPaths = () => [
    ...Object.entries(contract.transport.apiPaths)
      .filter(([kind]) => !kind.startsWith('_'))
      .map(([, path]) => path),
    contract.endpoint.ingress.pathPattern,
    contract.endpoint.ingress.postBearerPath,
    // T106 片①b：端点档的干跑。它挂在 postBearerPath 之下、尾段是字面量，所以它**不进**
    // transport.apiPaths（那张表只管设备面，混进来等于宣布"设备面路径也可以携带口令"）；
    // 但它同样是"契约声明了一条路径"，漏在这一格里就会变成"声明了却没挂，客户端敲一年 404"。
    contract.endpoint.probe.bearerPath,
    // P0：端点 202 的终态查询（只读，Bearer 口令）。它同样不进 apiPaths，但必须挂上。
    contract.endpoint.status.bearerPath,
    // T185 第二步：SSE 门铃。它不是签名事件（GET + 一次性票），所以也不进 apiPaths
    // （那张表的每一项都要能反查一个 clientEvent），但它同样是一条必须挂上的声明路径。
    contract.presence.stream.path,
  ];

  test('不多不少：挂载清单与契约声明逐条对得上（改任一边都必须同时改另一边）', () => {
    expect(mountedPaths().sort()).toEqual(declaredPaths().sort());
  });

  test('每条设备面路径都能被限流那一层认回它的事件种类（尾段 ↔ 驼峰名的映射不许断）', () => {
    // 认不回来的后果不是报错，是"这个端点被当成未登记 ⇒ 按最紧的一档拦下"，
    // 而那正好是 A1 加这条兜底的初衷 —— 前提是 kind 得算对。
    for (const [kind, path] of Object.entries(contract.transport.apiPaths)) {
      if (kind.startsWith('_') || kind === 'message') continue; // /message 不是 clientEvents 事件
      expect(endpointKindOf(path)).toBe(kind);
    }
  });

  test('路由文件里不出现带前缀的全路径字面量（前缀只由 app.js 挂一次）', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/fnthink/routes.js'), 'utf8');
    // 挂了前缀的路由等于绕开 app.js 那一次挂载 —— 契约 apiPaths 里的全路径就再没人核对了。
    expect(src).not.toMatch(/router\.(get|post)\(\s*['"]\/api\/fnthink/);
    // 端点收单那两条的形状在契约里声明，代码只挂参数化的相对路径
    expect(src).toMatch(/'\/p\/:endpointId\/:secret'/);
  });
});

// ── T190：UnifiedPush 的不透明端点 ─────────────────────────────
// 它复用 /p 的口令、IP、postOnly、owner 与配额，只换"载荷怎么读"这一处：
// 不解析 JSON、不要求标题/正文、空 bytes 也合法（纯唤醒 ping）。
describe('T190 UnifiedPush 不透明端点', () => {
  const UPC = 'KP3FJ6QPTM9WZ4VHNS';
  const upKey = keypair();

  async function makeEndpoint(payload) {
    return request(app)
      .post('/api/fnthink/endpoint-create')
      .send(eventBody('endpointCreate', upKey, UPC, { body: JSON.stringify(payload) }))
      .expect(200);
  }

  function push(created, body, contentType) {
    return request(app)
      .post(`/api/fnthink/p/${created.body.endpointId}`)
      .set({ Authorization: `Bearer ${created.body.secret}` })
      .set({ 'x-forwarded-proto': 'https' })
      .set({ 'Content-Type': contentType || 'application/octet-stream' })
      .send(body);
  }

  beforeAll(() => {
    register(UPC, upKey);
  });

  test('建端点时 kind=unifiedpush ⇒ 回显并在盘上落住', async () => {
    const created = await makeEndpoint({ name: '生态 App', kind: 'unifiedpush' });
    expect(created.body.kind).toBe('unifiedpush');
    expect(devicestore.loadEndpoints()[created.body.endpointId].kind).toBe('unifiedpush');
  });

  test('任意字节 ⇒ 202；poll 拿到 base64、title 空；ack 后正文删', async () => {
    const created = await makeEndpoint({ name: '收字节', kind: 'unifiedpush' });
    const bytes = Buffer.from([0, 1, 2, 250, 251, 252]);
    const pushed = await push(created, bytes);
    expect(pushed.status).toBe(statusCode(contract, 'queued'));

    const polled = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', upKey, UPC))
      .expect(200);
    const message = polled.body.messages.find(
      (m) => m.sender === `endpoint:${created.body.endpointId}`,
    );
    expect(message).toBeTruthy();
    expect(message.title).toBe('');
    expect(message.body).toBe(bytes.toString('base64'));

    await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', upKey, UPC, {
          body: JSON.stringify({ messageId: message.messageId, result: 'delivered' }),
        }),
      )
      .expect(200);
    const record = messagestore.loadMessages()[message.messageId];
    expect(record.state).toBe('delivered');
    expect(record.body).toBeUndefined();
  });

  test('空 bytes 也收（UnifiedPush 的纯唤醒 ping）', async () => {
    const created = await makeEndpoint({ name: '空 ping', kind: 'unifiedpush' });
    const pushed = await push(created, Buffer.alloc(0));
    expect(pushed.status).toBe(statusCode(contract, 'queued'));

    const polled = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', upKey, UPC))
      .expect(200);
    const message = polled.body.messages.find(
      (m) => m.sender === `endpoint:${created.body.endpointId}`,
    );
    expect(message).toBeTruthy();
    expect(message.body).toBe('');
  });

  test('超过 maxPayloadBytes ⇒ 400 且不入队（不截断）', async () => {
    const created = await makeEndpoint({ name: '超长', kind: 'unifiedpush' });
    const over = Buffer.alloc(contract.endpoint.unifiedpush.maxPayloadBytes + 1, 7);
    const before = Object.keys(messagestore.loadMessages()).length;
    const pushed = await push(created, over);
    expect(pushed.status).toBe(statusCode(contract, 'badRequest'));
    expect(Object.keys(messagestore.loadMessages()).length).toBe(before);
  });

  test('GET 到不透明端点 ⇒ 405（字节只能走 POST）', async () => {
    const created = await makeEndpoint({ name: '不做 GET', kind: 'unifiedpush' });
    const res = await request(app)
      .get(`/api/fnthink/p/${created.body.endpointId}/${created.body.secret}`)
      .set({ 'x-forwarded-proto': 'https' });
    expect(res.status).toBe(contract.endpoint.postOnlyMethodStatus);
  });

  test('通知端点收到 octet-stream ⇒ 400，不是 500', async () => {
    const notify = await makeEndpoint({ name: '普通通知' });
    expect(notify.body.kind).toBe('notification');
    const res = await push(notify, Buffer.from([1, 2, 3]));
    expect(res.status).toBe(statusCode(contract, 'badRequest'));
  });

  test('kind 不在 endpoint.kinds 里 ⇒ 拒（白名单）', async () => {
    const res = await request(app)
      .post('/api/fnthink/endpoint-create')
      .send(
        eventBody('endpointCreate', upKey, UPC, {
          body: JSON.stringify({ name: 'x', kind: 'nope' }),
        }),
      );
    expect(res.status).toBe(statusCode(contract, 'forbidden'));
    expect(res.body).toEqual({ receipt: 'rejected_capability' });
  });
});

// ── 写完后 5s 没 ack ⇒ 主动退回（RESPONSE_WRITTEN_ACK_WINDOW_MS）─────────────
//
// 病根：退回原本只有两条路 —— close 处理器（连接断了）与 `requeueUnackedStale`
// （poll 时顺手扫，60s/180s 两档）。后者**只在 poll 进来时才跑**，所以「取走了、ack 丢了、
// 连接却一直好好的」这一档的延迟 = 客户端下一发 poll 什么时候来（2026-12-12 现场量到 76.8 秒）。
//
// ⚠ 放在**文件最后**是刻意的：每一发取到货的 poll 都会 arm 一枚 5 秒定时器，把前面那些
// 用例留下的定时器都压进这一段的等待里；这一段自己那一枚则在文件收尾时还没到点
// （`unref` 过，不会吊住进程）。
//
// ⚠ 用真实等待而不是 fake timers：supertest 走的是真 HTTP，fake timers 会把 socket 的
// keep-alive / 超时那一圈一起假掉，量出来的就不是这条链了。
describe('POST /api/fnthink/poll 写完后 5s 回收窗', () => {
  const settle = () =>
    new Promise((resolve) =>
      setTimeout(resolve, messagestore.RESPONSE_WRITTEN_ACK_WINDOW_MS + 300),
    );

  test('取货后不 ack ⇒ 5s 到点主动退回 queued，下一发 poll 取到同一条且 attempts=2', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const messageId = posted.body.messageId;

    const first = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    expect(first.body.messages.map((m) => m.messageId)).toContain(messageId);
    const taken = messagestore.loadMessages()[messageId];
    expect(taken.state).toBe('delivering');
    expect(taken.attempts).toBe(1);

    await settle();

    // 退回发生在**没有新 poll 进来**的情况下 —— 这正是这一档要消灭的形状。
    expect(messagestore.loadMessages()[messageId].state).toBe(contract.delivery.initialState);

    // 同一轮重新投递：这一条又被取走，attempts 记到 2
    // （重试预算 `limits.deliveryRetryTotal = 2` ⇒ 总共 3 次；烧满转 waiting_online，
    //  而 waiting_online 在 pollableStates 里 ⇒ 下一发 poll 以 peer_online 重新投递，
    //  所以烧预算不会丢消息，最坏多重投一次。）
    const second = await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    expect(second.body.messages.map((m) => m.messageId)).toContain(messageId);
    expect(messagestore.loadMessages()[messageId].attempts).toBe(2);
  }, 20000);

  test('5s 内 ack ⇒ 定时器到点什么都不做（已 ack 的消息不会被重复退回）', async () => {
    const posted = await request(app).post('/api/fnthink/message').send(messageBody()).expect(202);
    const messageId = posted.body.messageId;
    await request(app)
      .post('/api/fnthink/poll')
      .send(eventBody('poll', targetKey, TARGET))
      .expect(200);
    const ack = await request(app)
      .post('/api/fnthink/ack')
      .send(
        eventBody('ack', targetKey, TARGET, {
          body: JSON.stringify({ messageId, result: 'displayed' }),
        }),
      )
      .expect(200);
    expect(ack.body.state).toBe('delivered');

    await settle();

    // 定时器那一格走的是同一个咽喉 `advanceMessage(no_ack)`：终态没有 no_ack 出边 ⇒ ignored，
    // 一个字都不写盘（与「已被 close 处理器退回 queued」那一档是同一种幂等）。
    const after = messagestore.loadMessages()[messageId];
    expect(after.state).toBe('delivered');
    expect(after.attempts).toBe(1);
    expect(after.receipt).toBe('displayed');
  }, 20000);
});
