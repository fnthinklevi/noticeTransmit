'use strict';

/**
 * B60：幻念五张表的表头 `version` 写了没人读。
 *
 * 原行为：`loadTable` 只判「有没有这个 key、是不是对象」，`version` 一个字节都不看。
 * 后果不是"读错"，而是**静默当空表**：未来版本写下的表被旧进程读成 `{}`，下一次
 * `saveTable` 再把它按 v1 覆盖回去 —— 数据没了，而且没有任何一处报错。
 *
 * 判据只收版本这一格：读不到文件仍回空表（首次启动），版本不认识必须抛带 code 的
 * 错误，不许降级成空表。载荷形状（key 是字符串 / 数组）仍按 B59/B60 的旧口径回空表，
 * 不在本次范围（B61 的读数一致性用例钉着它）。
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

// ========== 测试环境（必须在任何 require 之前设置） ==========
process.env.NODE_ENV = 'test';
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-b60', 10);
const DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-b60-table-'));
process.env.DATA_DIR = DATA_DIR;

const table = require('../lib/fnthink/table');
const devicestore = require('../lib/fnthink/devicestore');

function writeRaw(name, content) {
  const file = path.join(DATA_DIR, name);
  fs.writeFileSync(file, content);
  return file;
}

function writeJson(name, data) {
  return writeRaw(name, JSON.stringify(data));
}

describe('B60：表头 version 要读', () => {
  beforeEach(() => {
    for (const f of fs.readdirSync(DATA_DIR)) {
      fs.rmSync(path.join(DATA_DIR, f), { force: true });
    }
  });

  test('version=1 照常读出载荷（不误伤正常表）', () => {
    const file = writeJson('ok.json', { version: 1, devices: { dev1: { addressCode: 'A' } } });
    expect(table.loadTable(file, 'devices')).toEqual({ dev1: { addressCode: 'A' } });
  });

  test('saveTable 写下的 version 与 loadTable 认的是同一格（读写同源）', () => {
    const file = path.join(DATA_DIR, 'roundtrip.json');
    table.saveTable(file, 'devices', { dev1: { addressCode: 'A' } });
    const raw = JSON.parse(fs.readFileSync(file, 'utf8'));
    expect(raw.version).toBe(table.TABLE_VERSION);
    expect(table.loadTable(file, 'devices')).toEqual({ dev1: { addressCode: 'A' } });
  });

  test('version=99 ⇒ 抛 FNTHINK_TABLE_VERSION，不当空表', () => {
    const file = writeJson('v99.json', { version: 99, devices: { dev1: {} } });
    let caught = null;
    try {
      table.loadTable(file, 'devices');
    } catch (e) {
      caught = e;
    }
    expect(caught).not.toBeNull();
    expect(caught.code).toBe(table.TABLE_VERSION_CODE);
    expect(caught.message).toContain('version=99');
    expect(caught.message).toContain(`只认 ${table.TABLE_VERSION}`);
  });

  test('缺 version ⇒ 同样拒绝（没有"老文件"这条豁免）', () => {
    const file = writeJson('no-version.json', { devices: { dev1: {} } });
    expect(() => table.loadTable(file, 'devices')).toThrow(
      expect.objectContaining({ code: table.TABLE_VERSION_CODE }),
    );
  });

  test('version 写成字符串 "1" 不算（严格相等，不做隐式转换）', () => {
    const file = writeJson('string-version.json', { version: '1', devices: {} });
    expect(() => table.loadTable(file, 'devices')).toThrow(
      expect.objectContaining({ code: table.TABLE_VERSION_CODE }),
    );
  });

  test('文件不存在 ⇒ 空表（首次启动不是损坏）', () => {
    const file = path.join(DATA_DIR, 'not-created-yet.json');
    expect(table.loadTable(file, 'devices')).toEqual({});
  });

  test('version=1 但没有这个 key ⇒ 空表（还没存过）', () => {
    const file = writeJson('no-key.json', { version: 1 });
    expect(table.loadTable(file, 'devices')).toEqual({});
  });

  test('真实调用方 devicestore.loadDevices 不再把未知版本读成空表', () => {
    writeJson(path.basename(devicestore.DEVICE_FILE), { version: 99, devices: {} });
    expect(() => devicestore.loadDevices()).toThrow(
      expect.objectContaining({ code: table.TABLE_VERSION_CODE }),
    );
  });

  test('B60-O4 / B59-②：isIdempotentRegister 不把表版本或坏文件咽成「不幂等」', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/app.js'), 'utf8');
    const body = src.slice(
      src.indexOf('const isIdempotentRegister'),
      src.indexOf('const fnthinkLimiter'),
    );
    expect(body).toContain('table.isTableReadError(e)');
    expect(body).toContain('if (table.isTableReadError(e)) throw e;');
    expect(body).not.toMatch(/catch\s*\(_\)\s*\{\s*return false;/);
  });

  test('isTableReadError 同时认表版本与坏文件，其它错误不误判', () => {
    const versionErr = new Error('version');
    versionErr.code = table.TABLE_VERSION_CODE;
    const corruptErr = new Error('corrupt');
    corruptErr.code = 'FNTHINK_STORE_CORRUPT';
    expect(table.isTableReadError(versionErr)).toBe(true);
    expect(table.isTableReadError(corruptErr)).toBe(true);
    expect(table.isTableReadError(new Error('other'))).toBe(false);
    expect(table.isTableReadError(null)).toBe(false);
  });
});
