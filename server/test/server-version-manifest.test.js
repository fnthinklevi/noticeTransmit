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
//   拿它做判据只会永远红。版本号才是那条"跟随发版版本（pubspec）"的判据。

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const { pathToFileURL } = require('url');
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
const { discoverRuntimeFiles, runtimeFileSetDrift } = require('../tools/runtime_files.cjs');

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

  test('名单覆盖全部运行时文件：lib 递归子目录（含 lib/account）漏登/多登都会判红', () => {
    const discovered = discoverRuntimeFiles(SERVER_ROOT);
    expect(discovered).toEqual([...set.files].sort());
    expect(discovered).toEqual(
      expect.arrayContaining([
        'server.js',
        'lib/account/config.js',
        'lib/account/db.js',
        'lib/routes/account.js',
        'package.json',
        'package-lock.json',
        'protocol/fnthink-v1.json',
      ]),
    );

    // 模拟新增 lib 子目录文件未登记：应被 missing 点出来。
    const omitted = runtimeFileSetDrift(
      SERVER_ROOT,
      set.files.filter((rel) => rel !== 'lib/account/config.js'),
    );
    expect(omitted.missing).toEqual(['lib/account/config.js']);
    expect(omitted.unexpected).toEqual([]);

    // 名单若误把范围外的静态站资源加进来：应被 unexpected 点出来。
    const outside = runtimeFileSetDrift(SERVER_ROOT, [...set.files, 'public/account.js']);
    expect(outside.missing).toEqual([]);
    expect(outside.unexpected).toEqual(['public/account.js']);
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

  test('清单版本号与根 pubspec 发版版本一致（打 tag 前即可统一盖章）', () => {
    const pubspec = fs.readFileSync(path.resolve(SERVER_ROOT, '..', 'pubspec.yaml'), 'utf8');
    const match = pubspec.match(/^version:\s*([^\s#]+)/m);
    expect(match).toBeTruthy();
    expect(manifest.version).toBe(`v${match[1].split('+')[0]}`);
  });

  test('版本解析优先级：SERVER_VERSION → --version → pubspec → 清单兜底（不依赖 git tag）', () => {
    const helper = pathToFileURL(path.join(SERVER_ROOT, 'tools', 'server_version.mjs')).href;
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-server-version-resolve-'));
    const pubspecPath = path.join(tmp, 'pubspec.yaml');
    const manifestPath = path.join(tmp, 'server-manifest.json');
    fs.writeFileSync(pubspecPath, 'name: tmp\nversion: 1.6.13+222\n', 'utf8');
    fs.writeFileSync(manifestPath, `${JSON.stringify({ version: 'v1.6.12' })}\n`, 'utf8');
    const resolve = (overrides = {}) => {
      const args = { argv: [], env: {}, pubspecPath, manifestPath, ...overrides };
      const code = `import { resolveServerVersion } from ${JSON.stringify(helper)}; process.stdout.write(resolveServerVersion(${JSON.stringify(args)}));`;
      return execFileSync(process.execPath, ['--input-type=module', '-e', code], {
        encoding: 'utf8',
      });
    };
    expect(resolve({ env: { SERVER_VERSION: 'v9.9.9' }, argv: ['--version', 'v8.8.8'] })).toBe(
      'v9.9.9',
    );
    expect(resolve({ argv: ['--version=8.8.8'] })).toBe('v8.8.8');
    expect(resolve()).toBe('v1.6.13');
    fs.rmSync(pubspecPath);
    expect(resolve()).toBe('v1.6.12');
    fs.rmSync(manifestPath);
    expect(resolve()).toBe('v0.0.0');
  });

  test('/health 报的是真结论：version 一致、status=match、drifted 为空', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.serverVersion).toBe(manifest.version);
    expect(res.body.serverVersionStatus).toBe('match');
    expect(res.body.serverVersionFiles).toBe(set.files.length);
    expect(res.body.serverVersionDrifted).toEqual([]);
  });

  // R95 修了「头块没变但 meta 落后却不落盘」；R97 补它的两个可读性缺口：
  //   ① `--check` 只报「过期」不点名 ⇒ 运维只能全量重盖章去猜是哪一格；
  //   ② 补写路径打印「已写 0 个文件的头块」⇒ 读起来像什么都没干，而补的其实是 meta。
  // 这一例对**真脚本**跑一遍（在临时副本里把某一格的 `version` 改旧，头块文本保持正确）：
  // 只有「meta 的这一格旧了、头块已经是对的」才能落在「changes 为空、meta 过期」那条路径上
  // —— 改 hash 不行，那会让 fileVersion +1、头块跟着变，落进另一条路。
  test('R97：--check 报 meta 落后要点名是哪一格；补写路径说清补的是 meta', () => {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-stamp-'));
    fs.copyFileSync(
      path.resolve(SERVER_ROOT, '..', 'pubspec.yaml'),
      path.join(tmp, 'pubspec.yaml'),
    );
    const copy = path.join(tmp, 'server');
    const copyFile = (rel) => {
      const dst = path.join(copy, rel);
      fs.mkdirSync(path.dirname(dst), { recursive: true });
      fs.copyFileSync(path.join(SERVER_ROOT, rel), dst);
      return dst;
    };
    for (const rel of set.files) copyFile(rel);
    for (const rel of [
      'tools/stamp_server_headers.mjs',
      'tools/server_version.mjs',
      'tools/server_file_set.json',
      'tools/server_file_meta.json',
      'server-manifest.json',
    ]) {
      copyFile(rel);
    }

    // 先让副本从工作区现状归一：工作区可能有别的队列在途的改动（头块还没盖章），
    // 那不是本例要测的东西，归一之后「头块都对、只有 meta 落后」这条路才干净。
    const script = path.join(copy, 'tools', 'stamp_server_headers.mjs');
    const run = (args) => {
      try {
        return {
          ok: true,
          out: execFileSync(process.execPath, [script, ...args], { encoding: 'utf8' }),
        };
      } catch (e) {
        return { ok: false, out: `${e.stdout || ''}${e.stderr || ''}` };
      }
    };
    expect(run([]).ok).toBe(true);
    expect(run(['--check']).ok).toBe(true);

    const metaPath = path.join(copy, 'tools', 'server_file_meta.json');
    const meta = JSON.parse(fs.readFileSync(metaPath, 'utf8'));
    const rel = 'lib/app.js';
    // 只把这一格的 version 改旧：头块里写的是当前版本（对的）⇒ 头块不用动，只有 meta 落后。
    meta[rel] = { ...meta[rel], version: 'v1.6.9' };
    fs.writeFileSync(metaPath, `${JSON.stringify(meta, null, 2)}\n`, 'utf8');

    const check = run(['--check']);
    expect(check.ok).toBe(false);
    // ① 必须点名那一格，且明确说是 meta 而不是头块
    expect(check.out).toContain('tools/server_file_meta.json 与正文不符');
    expect(check.out).toContain(rel);
    expect(check.out).not.toContain('个文件的头块缺失或过期');

    // ② 写盘时不许说「已写 0 个文件的头块」
    const write = run([]);
    expect(write.ok).toBe(true);
    expect(write.out).toContain('头块无变化；已补写 tools/server_file_meta.json');
    expect(write.out).not.toContain('已写 0 个文件的头块');
    // 补写后同一份副本必须回到绿（否则这条修复只是换了个说法）
    expect(run(['--check']).ok).toBe(true);

    // ③ 只差「序列化形态」（键序 / 缩进）时不许编一个格名出来：内容等价、重写即一致。
    //    必须从盘上重新读 —— 上一步写回的是修好的那份，内存里那份还带着刚才的篡改。
    const repaired = JSON.parse(fs.readFileSync(metaPath, 'utf8'));
    fs.writeFileSync(metaPath, `${JSON.stringify(repaired, null, 4)}\n`, 'utf8');
    const shape = run(['--check']);
    expect(shape.ok).toBe(false);
    expect(shape.out).toContain('序列化形态不一致');
    expect(shape.out).not.toContain('与正文不符');
    expect(run([]).ok).toBe(true);
    expect(run(['--check']).ok).toBe(true);
  });
});
