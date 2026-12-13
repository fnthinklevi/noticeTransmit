// 契约缺格 ⇒ 503 的两条链（B33 回执①②）。
//
// 1) 启动期：`statusCodes` 缺一个协议面会读的名字（这里删 `forbidden`），`assertSupported`
//    在启动闸就拦下，协议面整段降级为 503 —— 不是 500（`asyncHandler` 以前一律 500），
//    也不是整站崩（那会拖死 `/api/version` 与管理后台）。
// 2) 请求期：万一有启动闸覆盖不到的读取点抛了带标签的 SHAPE，`asyncHandler` /
//    `errorMiddleware` 也必须答成与启动降级同一套 503，且正文不带契约文案
//    （development 下也一样 —— 契约坏了的细节只进日志，不发给公网）。
//
// ⚠ 必须在 require('../lib/app') **之前**设 FNTHINK_CONTRACT：契约路径在 contract.js
//   模块加载时就定下来了。

'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

// 用 development：专门让"500 分支会带 err.message"那一格可观察 ——
// 503 那一格必须不带任何契约文案。
process.env.NODE_ENV = 'development';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-fnthink-gates-'));
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-gates', 10);
process.env.ENCRYPTION_KEY = 'e'.repeat(64);

const repoContract = JSON.parse(
  fs.readFileSync(path.join(__dirname, '../protocol/fnthink-v1.json'), 'utf8'),
);
const broken = JSON.parse(JSON.stringify(repoContract));
// 只缺一格：契约其余部分照旧完整，走的确实是"内容缺这台服务端要读的数"那一类。
delete broken.statusCodes.forbidden;
const contractDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-fnthink-gates-contract-'));
const brokenFile = path.join(contractDir, 'fnthink-v1.json');
fs.writeFileSync(brokenFile, JSON.stringify(broken));
process.env.FNTHINK_CONTRACT = brokenFile;

const express = require('express');
const request = require('supertest');
const app = require('../lib/app');
const { asyncHandler, errorMiddleware } = require('../lib/middleware');
const { shapeError } = require('../lib/fnthink/contract');

describe('契约缺 statusCodes 一格 ⇒ 启动闸拦下、协议面 503', () => {
  test('协议面答 503 + fnthink_protocol_unavailable，不是 500', async () => {
    const res = await request(app).post('/api/fnthink/poll').send({});
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ error: 'fnthink_protocol_unavailable' });
  });

  test('更新面与健康面照常活着（降级的是协议面这一段，不是整站）', async () => {
    const health = await request(app).get('/health');
    expect(health.status).toBe(200);
    const check = await request(app)
      .get('/api/version/check')
      .query({ version: '1.5.76', build: '116', channel: 'default' });
    expect(check.status).toBeLessThan(500);
    expect(check.body.code).toBeDefined();
  });

  test('管理面照常应答（未登录 401，不是进程没起来）', async () => {
    const res = await request(app).get('/api/admin/fnthink/alerts');
    expect(res.status).toBe(401);
  });

  test('启动清单为空：横幅不许报"开了"而其实没开', () => {
    expect(app.get('fnthinkEndpoints')).toEqual([]);
  });
});

describe('请求期的契约标签也答 503（asyncHandler / errorMiddleware）', () => {
  function withAsyncHandler(fn) {
    const mini = express();
    mini.get('/x', asyncHandler(fn));
    mini.use(errorMiddleware);
    return mini;
  }

  test('asyncHandler：标签 ⇒ 503，正文只有 fnthink_protocol_unavailable', async () => {
    const res = await request(
      withAsyncHandler(async () => {
        throw shapeError('statusCodes.forbidden 缺失');
      }),
    ).get('/x');
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ error: 'fnthink_protocol_unavailable' });
  });

  test('asyncHandler：代码 bug 仍是 500（不许把 bug 伪装成部署问题）', async () => {
    const res = await request(
      withAsyncHandler(async () => {
        throw new ReferenceError('x is not defined');
      }),
    ).get('/x');
    expect(res.status).toBe(500);
  });

  test('errorMiddleware：漏到全局处理器的标签也答 503', async () => {
    const mini = express();
    mini.get('/y', (req, res, next) => next(shapeError('契约缺 selfOnlyRules')));
    mini.use(errorMiddleware);
    const res = await request(mini).get('/y');
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ error: 'fnthink_protocol_unavailable' });
  });
});
