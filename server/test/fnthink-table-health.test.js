'use strict';

/**
 * B60-O1 ~ O3：表读不了时，不能只在某条请求上冒 500。
 *
 * O1 启动期可见：坏版本表不拖死进程，但启动日志第一屏与 `/health` 都要有读数；
 * O2 爆炸半径收窄：`devices` 坏了，`/fnthink/messages` 仍要能列出消息，并显式标降级；
 * O3 错误可分流：表版本错误给稳定代号，不再与普通代码 bug 共用无差别 500。
 *
 * 这里**故意在 require app 之前**写下坏表：启动探针只在模块加载时跑一次。
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-b60-health-'));
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-b60-health', 10);
process.env.ENCRYPTION_KEY = 'e'.repeat(64);
process.env.RATE_LIMIT_AUTH_MAX = '100000';
process.env.RATE_LIMIT_GENERAL_MAX = '100000';

const DATA_DIR = process.env.DATA_DIR;
const DEVICE_FILE = path.join(DATA_DIR, 'fnthink_devices.json');
// 合法 JSON、但是未来版本：loadTable 会抛 FNTHINK_TABLE_VERSION。
fs.writeFileSync(DEVICE_FILE, JSON.stringify({ version: 99, devices: {} }));

// 启动探针的日志要能被断言；只在 require app 这一段截住，避免污染测试输出。
const errorSpy = jest.spyOn(console, 'error').mockImplementation(() => {});
const app = require('../lib/app');
const request = require('supertest');
const startupLogs = errorSpy.mock.calls.map((args) => args.map(String).join(' '));
errorSpy.mockRestore();

const ADMIN_TOKEN = 'test-admin-token-for-b60-health';

describe('B60-O1/O2/O3：表坏了要可见、可降级、可分流', () => {
  let sessionId = null;

  beforeAll(async () => {
    const login = await request(app).post('/api/admin/login').send({ token: ADMIN_TOKEN });
    expect(login.status).toBe(200);
    sessionId = login.body.sessionId;
  });

  test('O1：启动日志第一屏点名坏表，进程照常起来', () => {
    expect(
      startupLogs.some((line) => line.includes('表自检失败') && line.includes('devices')),
    ).toBe(true);
    expect(
      startupLogs.some((line) => line.includes('表自检：devices') && line.includes('继续启动')),
    ).toBe(true);
  });

  test('O1：/health 仍 200，并报出哪张表坏了、稳定 code 是什么', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
    expect(res.body.fnthinkTables).toBeTruthy();
    expect(res.body.fnthinkTables.ok).toBe(false);
    const devices = res.body.fnthinkTables.tables.find((t) => t.name === 'devices');
    expect(devices).toMatchObject({ ok: false, code: 'FNTHINK_TABLE_VERSION' });
    // 健康读数不端绝对路径：表名 + code 足够定位，路径只进日志。
    expect(JSON.stringify(res.body.fnthinkTables)).not.toContain(DATA_DIR);
  });

  test('O2：devices 坏了，消息列表照常返回，并显式标设备数据降级', async () => {
    const res = await request(app)
      .get('/api/admin/fnthink/messages')
      .set('x-session-id', sessionId);
    expect(res.status).toBe(200);
    expect(res.body.code).toBe(0);
    expect(res.body.data.devicesUnavailable).toBe(true);
    expect(res.body.data.devicesError).toBe('FNTHINK_TABLE_VERSION');
    expect(Array.isArray(res.body.data.messages)).toBe(true);
    // 消息本身可读：空表就是 0 条，不是被设备表连带成 500。
    expect(res.body.data.total).toBe(0);
  });

  test('O3：读设备表的入口仍 500，但带稳定代号，且不泄露路径', async () => {
    const res = await request(app).get('/api/admin/fnthink/devices').set('x-session-id', sessionId);
    expect(res.status).toBe(500);
    expect(res.body.code).toBe(-5);
    expect(res.body.error).toBe('fnthink_table_version');
    expect(JSON.stringify(res.body)).not.toContain(DATA_DIR);
  });

  test('O3：同步 throw 漏到全局错误处理器，也走同一稳定代号', async () => {
    const express = require('express');
    const { errorMiddleware } = require('../lib/middleware');
    const probe = express();
    probe.get('/boom', () => {
      const e = new Error('version mismatch');
      e.code = 'FNTHINK_TABLE_VERSION';
      throw e;
    });
    probe.use(errorMiddleware);
    const res = await request(probe).get('/boom');
    expect(res.status).toBe(500);
    expect(res.body.code).toBe(-5);
    expect(res.body.error).toBe('fnthink_table_version');
    expect(res.body.error).not.toContain('version mismatch');
  });
});

describe('B59 观察：存储损坏对外同样给稳定代号', () => {
  // 与表版本错同族：都是数据/部署坏了，不该落进无差别 500 —— 否则客户端分不出
  // 「等重启修数据」和「代码 bug 重试无用」，运维也只能翻日志猜。
  test('errorMiddleware：FNTHINK_STORE_CORRUPT ⇒ error=fnthink_store_corrupt，不带路径', async () => {
    const express = require('express');
    const { errorMiddleware } = require('../lib/middleware');
    const probe = express();
    probe.get('/boom', () => {
      const e = new Error(`读取失败（文件存在但不可解析）: ${DATA_DIR}/totp.json`);
      e.code = 'FNTHINK_STORE_CORRUPT';
      throw e;
    });
    probe.use(errorMiddleware);
    const spy = jest.spyOn(console, 'error').mockImplementation(() => {});
    const res = await request(probe).get('/boom');
    spy.mockRestore();
    expect(res.status).toBe(500);
    expect(res.body).toMatchObject({ code: -5, error: 'fnthink_store_corrupt' });
    // 路径只在日志里，不进响应体（development 也不漏）。
    expect(JSON.stringify(res.body)).not.toContain(DATA_DIR);
  });

  test('asyncHandler：同样落到同一个稳定代号', async () => {
    const express = require('express');
    const { asyncHandler, errorMiddleware } = require('../lib/middleware');
    const probe = express();
    probe.get(
      '/boom',
      asyncHandler(async () => {
        const e = new Error('totp.json 不可解析');
        e.code = 'FNTHINK_STORE_CORRUPT';
        throw e;
      }),
    );
    probe.use(errorMiddleware);
    const spy = jest.spyOn(console, 'error').mockImplementation(() => {});
    const res = await request(probe).get('/boom');
    spy.mockRestore();
    expect(res.status).toBe(500);
    expect(res.body).toMatchObject({ code: -5, error: 'fnthink_store_corrupt' });
    expect(JSON.stringify(res.body)).not.toContain('totp.json');
  });

  test('普通代码 bug 不被误标成存储损坏', async () => {
    const express = require('express');
    const { errorMiddleware } = require('../lib/middleware');
    const probe = express();
    probe.get('/boom', () => {
      throw new Error('TypeError: x is not a function');
    });
    probe.use(errorMiddleware);
    const spy = jest.spyOn(console, 'error').mockImplementation(() => {});
    const res = await request(probe).get('/boom');
    spy.mockRestore();
    expect(res.status).toBe(500);
    expect(res.body.error).toBeUndefined();
  });
});
