'use strict';

// T-SV：服务端版本清单的守卫（片1+片2）。
//
// 这一族要钉的只有三件事，其余都是推论：
//  ① **名单就是唯一真值**：清单的键集合 == `tools/server_file_set.json`，不多不少 ——
//     少一个 = 有人绕开清单加了运行时文件；多一个 = 清单里留着已删的文件。
//  ② **每个被纳入的文件都带着头块，且版本号与清单一致**：这是"文件自己说自己是谁"与
//     "清单说它是谁"的唯一一次对账。JSON 没有注释语法，头块是顶层 `_file`。
//  ③ **`/health` 报的 match 是真算出来的**：直接打接口，要求 status=match 且 drifted 为空。
//
// ⚠ 不断言 `commit`：它取的是生成清单那一刻的 HEAD，而测试跑在提交之后（HEAD 已经变了），
//   拿它做判据只会永远红。版本号才是那条"跟随 tag"的判据。

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-server-version-'));
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-server-version', 10);
process.env.ENCRYPTION_KEY = 'd'.repeat(64);

const request = require('supertest');

const app = require('../lib/app');
const manifest = require('../server-manifest.json');
const set = require('../tools/server_file_set.json');

const SERVER_ROOT = path.resolve(__dirname, '..');

describe('服务端版本清单（T-SV）', () => {
  test('清单与名单是同一份：键集合相等、哈希是 64 位十六进制、fileCount 对得上', () => {
    const listed = [...set.files].sort();
    const inManifest = Object.keys(manifest.files).sort();
    expect(inManifest).toEqual(listed);
    expect(manifest.fileCount).toBe(listed.length);
    for (const [rel, hash] of Object.entries(manifest.files)) {
      expect(`${rel}:${/^[0-9a-f]{64}$/.test(hash)}`).toBe(`${rel}:true`);
    }
    expect(typeof manifest.version).toBe('string');
    expect(manifest.version.startsWith('v')).toBe(true);
  });

  test('每个文件自己带着头块，且 `version` 与清单一致（JSON 用 `_file`）', () => {
    const offenders = [];
    for (const rel of set.files) {
      const text = fs.readFileSync(path.resolve(SERVER_ROOT, rel), 'utf8');
      const version = rel.endsWith('.json')
        ? (() => {
            try {
              const parsed = JSON.parse(text);
              return parsed._file && parsed._file.version;
            } catch {
              return null;
            }
          })()
        : (text.match(/^\/\* @fnthink-file[\s\S]*?@version\s+(\S+)/) || [])[1];
      if (version !== manifest.version) offenders.push(`${rel} → ${version || '缺头块'}`);
    }
    expect(offenders).toEqual([]);
  });

  test('/health 报的是真结论：version 一致、status=match、drifted 为空', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.serverVersion).toBe(manifest.version);
    expect(res.body.serverVersionStatus).toBe('match');
    expect(res.body.serverVersionFiles).toBe(set.files.length);
    expect(res.body.serverVersionDrifted).toEqual([]);
  });
});
