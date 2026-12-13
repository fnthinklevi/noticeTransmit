// T155：客户端契约版本的**关联键**（`contractVersion` ↔ 服务器那份）。
//
// 要抓的是一件事：**server/ 里只换了代码、server/protocol/ 里还是上一批那份**。
// 那份部署的第一个症状不是崩溃，是"一切照常，只是有几条消息发不出去" ——
// 于是它能一直挂着。本文件钉的三条就是让它**可见**的那三格。
//
// ⚠ 三条纪律来自一次真实回归（第一版把收件箱放在 `fnthink/routes.js`，
//   `/health` 那边去 require 它 ⇒ `routes.js` 顶层读契约 `alerts` 段 ⇒
//   旧契约部署下崩在 `app.js` 的 try/catch 之外，把 A1 修好的
//   「只降级协议面、更新面照常」从背后绕过去）。
//   第三条守卫就是那次回归的墓碑 —— 它红过一次，不许它再绿回去。

'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-ver-echo-'));
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-version-echo', 10);
process.env.ENCRYPTION_KEY = 'e'.repeat(64);
// R37 那组要真打端点收单 / 端点探针；supertest 是明文 http ⇒ 开逃生阀
// （「没开时拒」由 fnthink-endpoint-intake.test.js 单独钉）。
process.env.FNTHINK_ALLOW_INSECURE_ENDPOINT = '1';

const request = require('supertest');

const contractModule = require('../lib/fnthink/contract');
const versionEcho = require('../lib/fnthink/version_echo');
const contract = contractModule.assertSupported(contractModule.loadContract());
const { field, healthKey } = contractModule.versionEchoSpec(contract);
const app = require('../lib/app');

beforeEach(() => versionEcho.reset());

describe('契约版本关联键', () => {
  test('键名两侧都从契约读，不许各写一个字面量', () => {
    expect(typeof field).toBe('string');
    expect(field.length).toBeGreaterThan(0);
    expect(typeof healthKey).toBe('string');
    expect(healthKey).not.toBe(field);
    // ⚠ 这里只能断**本侧**的读口：Dart 侧那个（`contract.versionEchoField`）
    //   要在 `test/services/fnthink_receiver_service_test.dart` 里断 ——
    //   JS 侧引用一个只有 Dart 才有的属性，测出来的是"我敲错了一个名字"。
    //   两侧读的是契约 `versionEcho` 同一段；跨语言那一半由 Dart 那条用例钉。
    expect(contract.versionEcho.field).toBe(field);
    expect(contract.versionEcho.healthKey).toBe(healthKey);
    expect(contract.versionEcho.reportOn).toBe('/health');
  });

  test('没收到过任何带版本的请求 ⇒ /health 回 null（不是 false）', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body[healthKey]).toBeNull();
  });

  test('三档分得开：不一致 / 读不出来 / 一致，不折成同一个值', async () => {
    // 一致：直接喂收件箱，不走 HTTP —— 这条测的是判据本身。
    versionEcho.note(
      contractModule.compareClientContractVersion(contract, { [field]: contract.contractVersion }),
      1,
    );
    expect(versionEcho.read()).toEqual({ verdict: 'match' });

    // 不一致：客户端报一个别的数。
    versionEcho.note(
      contractModule.compareClientContractVersion(contract, {
        [field]: contract.contractVersion + 7,
      }),
      contract.contractVersion + 7,
    );
    expect(versionEcho.read()).toEqual({ verdict: 'mismatch' });

    // 读不出来：带了但不是可比的形状。折进 mismatch 就与"客户端在说谎"同形了。
    versionEcho.note(contractModule.compareClientContractVersion(contract, { [field]: '1' }), '1');
    expect(versionEcho.read()).toEqual({ verdict: 'unreadable' });
  });

  test('老客户端不带这一格 ⇒ 不算不一致（它压根不知道有这回事）', () => {
    expect(contractModule.compareClientContractVersion(contract, {})).toBe('match');
    expect(contractModule.compareClientContractVersion(contract, undefined)).toBe('match');
    expect(contractModule.compareClientContractVersion(contract, { [field]: null })).toBe('match');
    // R96：`null` 归 match 已是契约口径（见下一条）。与 `carries` 配对 —— 后者回答的是
    // 「这一发该不该动收件箱」，两者都判「没带」才不会把真机记下的 mismatch 冲掉。
    expect(contractModule.carriesClientContractVersion(contract, {})).toBe(false);
    expect(contractModule.carriesClientContractVersion(contract, { [field]: null })).toBe(false);
    expect(contractModule.carriesClientContractVersion(contract, { [field]: 1 })).toBe(true);
  });

  // B29 的墓碑：R96 之前契约文句把 null 列进 unreadable 的举例、实现判 match、用例钉实现 ——
  // 三处两套口径。定稿是实现那一侧（JSON 的 null 就是「没有值」），R96 已把契约措辞改齐。
  // R98：这条守卫从「钉两条字面串」改成判据式 —— 原来只认「字符串、null、对象」那一串，
  // 换成「（字符串、null、布尔、对象）；null 归 match」那种自相矛盾的写法就拦不住（变异自检 0 红）。
  test('契约文句把 null 归在 match（与实现同一口径，不许再分叉）', () => {
    const why = contract.versionEcho._threeVerdicts;
    // ① 必须显式声明 null 归 match。
    expect(why).toMatch(/null\s*归\s*match/);
    // ② 「第三档」那句的举例里不许再有 null（举例 = 第三档之后的第一组括号），
    //    且那一格必须还在 —— 否则这条守卫等于没钉。
    const third = why.split('第三档')[1] || '';
    const examples = (third.match(/（[^）]*）/) || [])[0];
    expect(examples).toBeTruthy();
    expect(examples).not.toMatch(/null/);
    // ③ 「null 归 match」之前那一段（讲三档与举例的部分）不许出现 null ——
    //    拦「既把 null 列进第三档、又声明 null 归 match」的自相矛盾。
    expect(why.split(/null\s*归\s*match/)[0]).not.toMatch(/null/);
  });

  // R98：契约 `_threeVerdicts` 点名的「不是可比的形状」逐个钉住。此前只有「字符串」那一格
  // 有用例 —— 把布尔 / 对象 / 数组 / 浮点改成 match 都是 0 红（而契约措辞正是这么写的）。
  test('「带了但不是可比的形状」逐个落 unreadable（字符串 / 布尔 / 对象 / 数组 / 浮点）', () => {
    const cases = [
      ['字符串', '1'],
      ['布尔 true', true],
      ['布尔 false', false],
      ['对象', { a: 1 }],
      ['数组', [1]],
      ['浮点', 1.5],
    ];
    expect(
      cases.map(([name, value]) => [
        name,
        contractModule.compareClientContractVersion(contract, { [field]: value }),
      ]),
    ).toEqual(cases.map(([name]) => [name, 'unreadable']));
    // 「带了」只问带没带：这些形状照样动收件箱（把结论记成 unreadable）。
    expect(
      cases.map(([name, value]) => [
        name,
        contractModule.carriesClientContractVersion(contract, { [field]: value }),
      ]),
    ).toEqual(cases.map(([name]) => [name, true]));
    // 反过来：只有整数可比 —— 相等 match、不等 mismatch。
    expect(
      contractModule.compareClientContractVersion(contract, { [field]: contract.contractVersion }),
    ).toBe('match');
    expect(
      contractModule.compareClientContractVersion(contract, {
        [field]: contract.contractVersion + 7,
      }),
    ).toBe('mismatch');
  });

  test('收件箱只回 verdict，不把客户端自报的值原样吐出去', () => {
    versionEcho.note('mismatch', { evil: 'payload' });
    expect(versionEcho.read()).toEqual({ verdict: 'mismatch' });
    expect(JSON.stringify(versionEcho.read())).not.toContain('evil');
  });

  // ── 那次回归的墓碑 ──────────────────────────────────────────────────────
  //
  // ⚠ 第一版把收件箱放在 `fnthink/routes.js`，`lib/routes/version.js` 去 require 它。
  //   `routes.js` 的**模块顶层**要构造 `createSenderQuota()`，而那一构造读契约的
  //   `alerts` 段 ⇒ 「server/protocol/ 是上一批那份」的部署下，`version.js` 崩在启动，
  //   `/health` 与整个更新面一起死 —— 而 A1 那次事故修好的口径恰恰是"只降级协议面"。
  //
  // ⚠ 判据是**行为**（旧契约下 `/health` 仍 200），不是"某个文件不许 require 某个文件"：
  //   后者会把重构也拦下来（那个依赖未必永远不正当），而前者正是那次事故的口径本身。
  test('旧契约部署下 /health 仍然活着（收件箱不许把降级机制绕过去）', () => {
    const stale = { ...contract };
    delete stale.alerts;
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-ver-echo-stale-'));
    const file = path.join(dir, 'fnthink-v1.json');
    fs.writeFileSync(file, JSON.stringify(stale));
    // ⚠ 必须另起一个进程：契约路径在 `contract.js` 模块加载时就定下来了，
    //   同一进程里改 FNTHINK_CONTRACT 等于没改（这正是这份部署文档一路在防的形状）。
    const { spawnSync } = require('child_process');
    const script = `
      process.env.NODE_ENV='test'; process.env.PORT='0';
      process.env.DATA_DIR=require('fs').mkdtempSync(require('path').join(require('os').tmpdir(),'nt-ve-'));
      process.env.ADMIN_TOKEN_HASH=require('bcryptjs').hashSync('t',10);
      process.env.ENCRYPTION_KEY='e'.repeat(64);
      process.env.FNTHINK_CONTRACT=${JSON.stringify(file)};
      const request=require('supertest'); const app=require(${JSON.stringify(require.resolve('../lib/app'))});
      request(app).get('/health').then(r=>{
        process.stdout.write(JSON.stringify({status:r.status,body:r.body}));
        process.exit(0);
      }).catch(e=>{process.stdout.write(JSON.stringify({error:String(e)}));process.exit(1);});
    `;
    const out = spawnSync(process.execPath, ['-e', script], { encoding: 'utf8' });
    const parsed = JSON.parse(out.stdout);
    expect(parsed.error).toBeUndefined();
    expect(parsed.status).toBe(200);
    expect(parsed.body[healthKey]).toBeNull();
  });
});

// ── R37：没带关联键的那一发**不许动收件箱** ────────────────────────────────
//
// 收件箱存的是「见过带版本的请求之后的最后一次结论」，而判据对「没带」答的是 `match`
// —— 两句话各自都对，接上「最后一次」就成了错：任何一发不带这一格的 POST 都会把一台
// 真机刚记下的 `mismatch` 冲成 `match`。而端点收单 / 端点探针的调用方是 NAS、curl、
// 群晖这些**第三方**，永远不会带 `contractVersion`；App 自己的端点干跑也只发空 body。
// 于是只要有人在用端点，这一格就恒为 `match` —— 它存在的全部意义被抹平了。
describe('没带关联键的那一发不动收件箱（R37）', () => {
  const OWNER = '8K3FJ6QPTM9WZ4VHNS';
  let endpointId;
  let endpointSecret;

  beforeAll(() => {
    const ds = require('../lib/fnthink/devicestore');
    const crypto = require('crypto');
    const { publicKey } = crypto.generateKeyPairSync('ed25519');
    const der = publicKey.export({ type: 'spki', format: 'der' });
    const devices = ds.loadDevices();
    ds.registerDevice(
      contract,
      devices,
      {
        addressCode: OWNER,
        publicKey: der.subarray(der.length - 32).toString('base64'),
        name: '本机',
      },
      Date.now(),
    );
    ds.saveDevices(devices);
    const endpoints = ds.loadEndpoints();
    const ep = ds.createEndpoint(contract, endpoints, { owner: OWNER, name: 'NAS' }, Date.now());
    ds.saveEndpoints(endpoints);
    endpointId = ep.id;
    endpointSecret = ep.secret;
  });

  test('判据：没带 / undefined / null ⇒ 不算「带了」；其余形状都算带了', () => {
    const carries = (body) => contractModule.carriesClientContractVersion(contract, body);
    expect(carries({})).toBe(false);
    expect(carries(undefined)).toBe(false);
    expect(carries(null)).toBe(false);
    expect(carries({ [field]: undefined })).toBe(false);
    expect(carries({ [field]: null })).toBe(false);
    // 「带了」只问带没带，不问对不对 —— 形状不对的那些交给判据报 unreadable。
    expect(carries({ [field]: 1 })).toBe(true);
    expect(carries({ [field]: 99 })).toBe(true);
    expect(carries({ [field]: '1' })).toBe(true);
    expect(carries({ [field]: { evil: 1 } })).toBe(true);
    expect(carries({ [field]: false })).toBe(true);
    expect(carries({ [field]: 0 })).toBe(true);
  });

  test('开机之后来一发不带关联键的 POST ⇒ 收件箱仍是 null（不是 match）', async () => {
    await request(app).post('/api/fnthink/poll').send({ fields: {} });
    const res = await request(app).get('/health');
    expect(res.body[healthKey]).toBeNull();
  });

  test('⚠ 真机记下 mismatch 之后，第三方端点收单**不许**把它冲成 match', async () => {
    // 1. 一台带着旧版的设备来过。
    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: 99, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');

    // 2. 一个第三方（NAS / curl / 群晖）往端点里丢了一条 —— 它永远不会带 contractVersion。
    const ingress = await request(app)
      .post(`/api/fnthink/p/${endpointId}/${endpointSecret}`)
      .send({ title: 'NAS', body: '硬盘满了' });
    expect(ingress.status).toBe(202);

    // 3. 这一格必须还是 mismatch —— 冲成 match 就是本条要防的那件事。
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');
  });

  test('端点探针（App 自己的干跑，body 是空的）同样不动', async () => {
    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: 99, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');

    const probe = await request(app)
      .post(`/api/fnthink/p/${endpointId}/probe`)
      .set('authorization', `Bearer ${endpointSecret}`)
      .send({});
    expect(probe.status).toBe(200);
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');
  });

  // R98（B29 的 HTTP 面）：带 `contractVersion: null` 的那一发同样**不动**收件箱。
  // 此前这一格只有纯函数面的 `carries(null) === false` 钉着 —— 把路由层那道判断绕开
  // （让 null 照样 note）全绿，而真实行为是「null 与没带同义、不许冲掉真结论」。
  test('⚠ 带 contractVersion: null 的那一发同样不动收件箱（HTTP 面）', async () => {
    // 1. 开机后第一发就是 null ⇒ 还没见过带版本的请求（不是 match）。
    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: null, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBeNull();
    // 2. 真机记下 mismatch 之后，带 null 的那一发不许把它冲成 match。
    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: 99, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');
    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: null, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');
  });

  test('带了的照旧记：match / mismatch / unreadable 三档经 HTTP 各走一遍', async () => {
    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: contract.contractVersion, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('match');

    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: contract.contractVersion + 7, fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('mismatch');

    await request(app)
      .post('/api/fnthink/poll')
      .send({ [field]: '1', fields: {} });
    expect((await request(app).get('/health')).body[healthKey]).toBe('unreadable');
  });
});
