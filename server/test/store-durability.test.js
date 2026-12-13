'use strict';

/**
 * B59：落盘无 fsync + 坏文件被当空表再落盘。
 *
 * 两条独立缺陷，一起钉：
 * 1. `writeJsonFile` 原来只写 `.tmp` → chmod → rename，数据块没 fsync。rename 只保证
 *    "旧文件 / 新文件"二选一，不保证新内容已经落盘 —— 掉电后可能留下零字节或截半文件。
 * 2. `readJsonFile` 解析失败只 console.error 后回 defaultValue；`loadTable` 于是把截半的
 *    表读成 `{}`，下一次 save 再把 `{}` 写回去，"损坏"被永久确认成"清空"。
 *
 * 修法：write → fsync(数据) → rename → fsync(目录，POSIX)；`readJsonFile` 默认
 * fail-closed（坏文件抛 `FNTHINK_STORE_CORRUPT`，原样留在盘上），只有可重建的
 * sessions / 限流窗口显式传 `{ onCorrupt: 'default' }`。幻念五张表、TOTP、封锁表、
 * 失败计数、版本文件都走默认这条。
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

// ========== 测试环境（必须在任何 require 之前设置） ==========
process.env.NODE_ENV = 'test';
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-b59', 10);
const DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-b59-durability-'));
process.env.DATA_DIR = DATA_DIR;

const store = require('../lib/store');
const table = require('../lib/fnthink/table');

describe('B59：落盘持久化与坏文件 fail-closed', () => {
  beforeEach(() => {
    for (const f of fs.readdirSync(DATA_DIR)) {
      fs.rmSync(path.join(DATA_DIR, f), { recursive: true, force: true });
    }
  });

  test('writeJsonFile 在 rename 之前 fsync 数据（掉电窗口顺序）', () => {
    const target = path.join(DATA_DIR, 'durable.json');
    const order = [];
    const realFsync = fs.fsyncSync;
    const realRename = fs.renameSync;
    fs.fsyncSync = (fd) => {
      order.push('fsync');
      return realFsync(fd);
    };
    fs.renameSync = (from, to) => {
      order.push('rename');
      return realRename(from, to);
    };
    try {
      expect(store.writeJsonFile(target, { a: 1 })).toBe(true);
    } finally {
      fs.fsyncSync = realFsync;
      fs.renameSync = realRename;
    }
    expect(order[0]).toBe('fsync');
    expect(order).toContain('rename');
    expect(order.indexOf('fsync')).toBeLessThan(order.indexOf('rename'));
    expect(JSON.parse(fs.readFileSync(target, 'utf8'))).toEqual({ a: 1 });
    expect(fs.existsSync(target + '.tmp')).toBe(false);
  });

  test('fsync 失败 ⇒ 不 rename、旧文件原样、返回 false', () => {
    const target = path.join(DATA_DIR, 'old.json');
    fs.writeFileSync(target, JSON.stringify({ old: true }), 'utf8');
    const realFsync = fs.fsyncSync;
    fs.fsyncSync = () => {
      const err = new Error('模拟掉盘');
      err.code = 'EIO';
      throw err;
    };
    try {
      expect(store.writeJsonFile(target, { new: true })).toBe(false);
    } finally {
      fs.fsyncSync = realFsync;
    }
    expect(JSON.parse(fs.readFileSync(target, 'utf8'))).toEqual({ old: true });
    expect(fs.existsSync(target + '.tmp')).toBe(false);
  });

  test('readJsonFile 默认 fail-closed；只有显式 onCorrupt:default 才回默认值', () => {
    const file = path.join(DATA_DIR, 'corrupt.json');
    fs.writeFileSync(file, '{坏', 'utf8');
    expect(() => store.readJsonFile(file, { fallback: true })).toThrow(
      expect.objectContaining({ code: store.STORE_CORRUPT_CODE, path: file }),
    );
    expect(store.readJsonFile(file, { fallback: true }, { onCorrupt: 'default' })).toEqual({
      fallback: true,
    });
    // 文件不存在是首次启动，不是损坏：两条路径都回默认值
    expect(store.readJsonFile(path.join(DATA_DIR, 'absent.json'), null)).toBeNull();
    expect(
      store.readJsonFile(path.join(DATA_DIR, 'absent.json'), null, { onCorrupt: 'default' }),
    ).toBeNull();
  });

  test('totp 配置损坏不再静默关掉 2FA（fail-closed）', () => {
    fs.writeFileSync(store.TOTP_FILE, '{坏', 'utf8');
    expect(() => store.getTotpConfig()).toThrow(
      expect.objectContaining({ code: store.STORE_CORRUPT_CODE, path: store.TOTP_FILE }),
    );
    expect(fs.readFileSync(store.TOTP_FILE, 'utf8')).toBe('{坏');
  });

  test('B59 现场：messages 表截半不再回空表，文件原样不被覆盖', () => {
    const file = path.join(DATA_DIR, 'fnthink_messages.json');
    fs.writeFileSync(
      file,
      JSON.stringify({ version: 1, messages: { m1: { body: 'A' }, m2: { body: 'B' } } }),
      'utf8',
    );
    const raw = fs.readFileSync(file, 'utf8');
    const truncated = raw.slice(0, Math.floor(raw.length / 2));
    fs.writeFileSync(file, truncated, 'utf8');

    expect(() => table.loadTable(file, 'messages')).toThrow(
      expect.objectContaining({ code: store.STORE_CORRUPT_CODE, path: file }),
    );
    // 关键：读失败没有触发任何写，损坏现场保留，两行还能被人工/工具捞回来
    expect(fs.readFileSync(file, 'utf8')).toBe(truncated);
    expect(fs.existsSync(file + '.tmp')).toBe(false);
  });

  test('零字节文件同样视为损坏，不回空表', () => {
    const file = path.join(DATA_DIR, 'fnthink_endpoints.json');
    fs.writeFileSync(file, '', 'utf8');
    expect(() => table.loadTable(file, 'endpoints')).toThrow(
      expect.objectContaining({ code: store.STORE_CORRUPT_CODE }),
    );
    expect(fs.statSync(file).size).toBe(0);
  });

  test('文件不存在仍回空表（首次启动不是损坏）', () => {
    expect(table.loadTable(path.join(DATA_DIR, 'absent.json'), 'messages')).toEqual({});
  });

  test('正常写入：内容完整、无 .tmp 残留', () => {
    const file = path.join(DATA_DIR, 'roundtrip.json');
    expect(table.saveTable(file, 'messages', { m: { body: 'x' } })).toEqual({
      m: { body: 'x' },
    });
    expect(JSON.parse(fs.readFileSync(file, 'utf8'))).toEqual({
      version: 1,
      messages: { m: { body: 'x' } },
    });
    expect(fs.existsSync(file + '.tmp')).toBe(false);
  });

  test('B59 回执①：server.js 的 2FA 诊断被 try/catch 包住，totp 损坏不拖死整站', () => {
    const src = fs.readFileSync(path.join(__dirname, '../server.js'), 'utf8');
    const at = src.indexOf('const diag = store.getTotpConfig();');
    expect(at).toBeGreaterThan(-1);
    const start = src.lastIndexOf('// 启动时输出 2FA 配置诊断', at);
    const end = src.indexOf('DISABLE_IP_BLOCKING', at);
    expect(start).toBeGreaterThan(-1);
    expect(end).toBeGreaterThan(at);
    const block = src.slice(start, end);
    expect(block).toMatch(/try\s*\{/);
    expect(block).toMatch(/catch\s*\(e\)\s*\{/);
    expect(block).toContain('二步验证诊断没跑起来');
    expect(block).toContain('服务继续启动');
    // ⚠ 位置锚定（2026-12-13 补）：只查「块里有 try/catch」是假绿 —— 把那句读 totp 的调用
    // 挪到 try 之前、try 里留一句别名，上面四条文本判据一条都不动，缺陷已经回来了
    // （实测如此）。必须钉住「那一句确实落在 try 与 catch 之间」。
    const tryAt = block.search(/try\s*\{/);
    const catchAt = block.search(/catch\s*\(e\)\s*\{/);
    const callAt = block.indexOf('const diag = store.getTotpConfig();');
    expect(callAt).toBeGreaterThan(tryAt);
    expect(callAt).toBeLessThan(catchAt);
  });
});

describe('B62：敏感状态文件按 0600 落盘', () => {
  beforeEach(() => {
    for (const f of fs.readdirSync(DATA_DIR)) {
      fs.rmSync(path.join(DATA_DIR, f), { recursive: true, force: true });
    }
  });

  /// 量「这一次写有没有显式 chmod 0600」：`writeJsonFile` 只在传了 mode 时才 chmod，
  /// 所以 Windows 上（stat 恒 666）也能量到意图，不必把整条用例跳过。
  const chmodModesFor = (fn) => {
    const spy = jest.spyOn(fs, 'chmodSync');
    try {
      fn();
      return spy.mock.calls.map((c) => c[1]);
    } finally {
      spy.mockRestore();
    }
  };

  test('会话 / 封锁表 / 失败计数 / 限流表 / TOTP 五处落盘都带 0600', () => {
    expect(store.SENSITIVE_FILE_MODE).toBe(0o600);

    store.sessions['b62-probe'] = {
      createdAt: Date.now(),
      authenticated: true,
      twoFAVerified: false,
    };
    expect(chmodModesFor(() => store.saveSessions())).toContain(0o600);

    expect(
      chmodModesFor(() =>
        store.saveBlockedIPs([{ ip: '203.0.113.7', unblockTime: Date.now() + 60000 }]),
      ),
    ).toContain(0o600);

    expect(chmodModesFor(() => store.saveFailedAttempts({}))).toContain(0o600);

    store.rateLimitStore['198.51.100.9:static'] = { count: 1, windowStart: Date.now() };
    expect(chmodModesFor(() => store.saveRateLimitStore())).toContain(0o600);

    expect(
      chmodModesFor(() => store.saveTotpConfig({ enabled: false, secret: '', recoveryCodes: [] })),
    ).toContain(0o600);

    delete store.sessions['b62-probe'];
    delete store.rateLimitStore['198.51.100.9:static'];
  });

  test('POSIX 上真读落盘权限（Windows 的 stat.mode 恒 666，跳过这一格）', () => {
    store.sessions['b62-probe'] = {
      createdAt: Date.now(),
      authenticated: true,
      twoFAVerified: false,
    };
    store.saveSessions();
    store.saveBlockedIPs([{ ip: '203.0.113.8', unblockTime: Date.now() + 60000 }]);
    store.saveFailedAttempts({});
    store.saveTotpConfig({ enabled: false, secret: '', recoveryCodes: [] });
    delete store.sessions['b62-probe'];

    if (process.platform === 'win32') return;
    for (const f of [
      store.SESSIONS_FILE,
      store.BLOCK_FILE,
      store.FAILED_ATTEMPTS_FILE,
      store.TOTP_FILE,
    ]) {
      expect(fs.statSync(f).mode & 0o777).toBe(0o600);
    }
  });

  test('版本文件那一处（routes/version.js）**故意不带** mode', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/routes/version.js'), 'utf8');
    // B62 回执②：版本文件是入库的公开内容（Pages 会复制成 _pages/api/version.json），
    // 打 0600 零收益、还会让生产机换用户 `git pull` 时 unlink 重建失败。
    const call = src.match(/store\.writeJsonFile\(store\.VERSION_FILE,[^;]*?\);/);
    expect(call).not.toBeNull();
    expect(call[0]).not.toMatch(/\bmode\b/);
    expect(src).toContain('B62 回执②');
  });

  test('敏感文件只有一份清单，且 store.js 里没有裸写 *_FILE', () => {
    const src = fs.readFileSync(path.join(__dirname, '../lib/store.js'), 'utf8');

    // （a）清单本身：五个文件，路径与常量一一对上。
    expect(store.SENSITIVE_FILES).toEqual([
      store.RATE_LIMIT_FILE,
      store.SESSIONS_FILE,
      store.BLOCK_FILE,
      store.FAILED_ATTEMPTS_FILE,
      store.TOTP_FILE,
    ]);

    // （b）兜底：源码里**每一个** `writeJsonFile(<*_FILE>, ...)` 都必须显式带 mode。
    // 不认具体常量名 —— 将来新增一张表、用新名字裸写，这条就会红（B62 回执③）。
    const code = src
      .split('\n')
      .filter((l) => !/^\s*(\/\/|\/\*|\*)/.test(l))
      .join('\n');
    const calls = code.match(/writeJsonFile\(\s*[A-Z_]+_FILE\s*,[\s\S]*?\);/g) || [];
    expect(calls.length).toBeGreaterThanOrEqual(6);
    for (const c of calls) expect(c).toContain('mode: SENSITIVE_FILE_MODE');

    // （c）反向：每个 `*_FILE` 常量要么进清单，要么在豁免名单里写明理由。
    // 漏登记 = 它永远不会被启动期收紧、也不会被 (b) 之外任何检查覆盖。
    const declared = (src.match(/^const [A-Z_]+_FILE = path\.join\(/gm) || []).map(
      (m) => m.match(/^const ([A-Z_]+_FILE)/)[1],
    );
    const exempt = ['VERSION_FILE', 'LEGACY_VERSION_FILE'];
    const nonExempt = declared.filter((n) => !exempt.includes(n));
    expect(nonExempt.length).toBe(store.SENSITIVE_FILES.length);
    for (const name of nonExempt) expect(store.SENSITIVE_FILES).toContain(store[name]);
  });

  test('启动期把存量的多余权限收紧（回执①：totp.json 不会长期停在 0644）', () => {
    // 五个文件的路径都在清单里（Windows 下收紧函数是 no-op，这一条跨平台都成立）。
    expect(store.SENSITIVE_FILES).toHaveLength(5);
    expect(() => store.tightenSensitiveFiles()).not.toThrow();

    if (process.platform === 'win32') return;

    // 造一张"升级前留下的" 0644 totp.json：启动期扫盘必须把它收到 0600。
    fs.writeFileSync(store.TOTP_FILE, '{"enabled":false}', 'utf8');
    fs.chmodSync(store.TOTP_FILE, 0o644);
    store.tightenSensitiveFiles();
    expect(fs.statSync(store.TOTP_FILE).mode & 0o777).toBe(0o600);

    // 已经是对的就不再碰盘（不给每次启动都留一次无谓 chmod）。
    const spy = jest.spyOn(fs, 'chmodSync');
    try {
      store.tightenSensitiveFiles();
      expect(spy).not.toHaveBeenCalled();
    } finally {
      spy.mockRestore();
    }
  });
});
