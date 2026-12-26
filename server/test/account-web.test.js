'use strict';

// 官网个人中心 server/public/account.js 前端行为测试：
// 不依赖 jsdom，用 Node 内置 vm + 最小 DOM 桩跑真实脚本，验证后台轮询/手动刷新不清空用户表单草稿。

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ACCOUNT_JS = path.join(__dirname, '..', 'public', 'account.js');

class FakeNode {
  constructor() {
    this.parentNode = null;
  }

  get isConnected() {
    let cur = this;
    while (cur) {
      if (cur.__isDocumentRoot) return true;
      cur = cur.parentNode;
    }
    return false;
  }

  contains(other) {
    let cur = other;
    while (cur) {
      if (cur === this) return true;
      cur = cur.parentNode;
    }
    return false;
  }
}

class FakeText extends FakeNode {
  constructor(text) {
    super();
    this.nodeType = 3;
    this._text = String(text);
  }

  get textContent() {
    return this._text;
  }

  set textContent(v) {
    this._text = String(v);
  }
}

class FakeElement extends FakeNode {
  constructor(tag) {
    super();
    this.tagName = String(tag).toUpperCase();
    this.localName = String(tag).toLowerCase();
    this.nodeType = 1;
    this.children = [];
    this.attributes = {};
    this.dataset = {};
    this.listeners = {};
    this.className = '';
    this.value = '';
    this.hidden = false;
    this.disabled = false;
    this.checked = false;
    this.id = '';
    this.name = '';
    this.type = '';
  }

  get textContent() {
    return this.children.map((c) => c.textContent).join('');
  }

  set textContent(val) {
    for (const c of this.children) c.parentNode = null;
    this.children.length = 0;
    if (val !== '' && val !== null && val !== undefined) {
      const t = new FakeText(String(val));
      t.parentNode = this;
      this.children.push(t);
    }
  }

  appendChild(child) {
    if (child.parentNode) {
      const idx = child.parentNode.children.indexOf(child);
      if (idx >= 0) child.parentNode.children.splice(idx, 1);
    }
    child.parentNode = this;
    this.children.push(child);
    return child;
  }

  append(...nodes) {
    for (const n of nodes) {
      if (n === null || n === undefined || n === false) continue;
      if (Array.isArray(n)) this.append(...n);
      else this.appendChild(n instanceof FakeNode ? n : new FakeText(String(n)));
    }
  }

  setAttribute(name, val) {
    this.attributes[name] = String(val);
    if (name === 'id') this.id = String(val);
    else if (name === 'name') this.name = String(val);
    else if (name === 'type') this.type = String(val);
  }

  getAttribute(name) {
    return Object.prototype.hasOwnProperty.call(this.attributes, name)
      ? this.attributes[name]
      : null;
  }

  addEventListener(type, handler) {
    if (!this.listeners[type]) this.listeners[type] = [];
    this.listeners[type].push(handler);
  }

  removeEventListener(type, handler) {
    if (!this.listeners[type]) return;
    this.listeners[type] = this.listeners[type].filter((h) => h !== handler);
  }
}

function findAll(root, predicate) {
  const out = [];
  function walk(node) {
    if (node.nodeType === 1 && predicate(node)) out.push(node);
    for (const c of node.children || []) walk(c);
  }
  walk(root);
  return out;
}

async function waitFor(cond, label) {
  for (let i = 0; i < 300; i += 1) {
    if (cond()) return;
    await new Promise((resolve) => setImmediate(resolve));
  }
  throw new Error('waitFor timeout: ' + label);
}

async function bootDashboard({
  initialRequests,
  initialDevices,
  totpEnabled = false,
  onTrust,
  onConfirmationPoll,
  onTotpSetup,
} = {}) {
  const app = new FakeElement('div');
  app.id = 'app';
  const byId = { app };
  for (const id of ['brandName', 'langToggle', 'homeLink', 'footerText']) {
    const el = new FakeElement('div');
    el.id = id;
    byId[id] = el;
  }

  const documentElement = new FakeElement('html');
  const body = new FakeElement('body');
  body.__isDocumentRoot = true;
  body.parentNode = documentElement;
  body.append(app);
  for (const id of ['brandName', 'langToggle', 'homeLink', 'footerText']) body.append(byId[id]);

  const document = {
    documentElement,
    body,
    head: new FakeElement('head'),
    title: '',
    createElement: (tag) => new FakeElement(tag),
    createTextNode: (text) => new FakeText(text),
    getElementById: (id) => {
      if (byId[id]) return byId[id];
      const found = findAll(body, (el) => el.id === id);
      return found.length ? found[0] : null;
    },
  };

  const timers = [];
  const fakeSetTimeout = (fn, ms) => {
    const t = { fn, ms, cancelled: false };
    timers.push(t);
    return t;
  };
  const fakeClearTimeout = (t) => {
    if (t && typeof t === 'object') t.cancelled = true;
  };

  const serverState = {
    requests: initialRequests.slice(),
    devices: initialDevices || [
      {
        addressCode: 'DEVADDRESSCODE0001',
        displayName: '手机A',
        boundAt: 1700000000000,
        role: 'owner',
      },
      {
        addressCode: 'DEVADDRESSCODE0002',
        displayName: '手机B',
        boundAt: 1700000001000,
        role: 'owner',
      },
    ],
  };
  const fetchCalls = [];
  const fakeFetch = async (url, opts = {}) => {
    fetchCalls.push({ url, method: opts.method || 'GET', body: opts.body });
    let body = { ok: true };
    if (url.startsWith('/api/account/config')) {
      body = { ok: true, captcha: { provider: 'off', configured: false } };
    } else if (url.startsWith('/api/account/me')) {
      body = {
        ok: true,
        account: {
          id: 'acct-uuid-1',
          username: 'alice',
          email: 'alice@example.test',
          emailVerifiedAt: 1700000000000,
          totpEnabled,
        },
      };
    } else if (
      url.startsWith('/api/account/devices/') &&
      url.endsWith('/trust') &&
      (opts.method || 'GET') === 'POST'
    ) {
      const parsed = opts.body ? JSON.parse(opts.body) : {};
      const res = onTrust
        ? await onTrust({ url, body: parsed })
        : {
            status: 200,
            body: {
              ok: true,
              trusted: parsed.trusted === true,
              role: parsed.trusted ? 'trusted' : 'owner',
            },
          };
      return {
        ok: res.status >= 200 && res.status < 300,
        status: res.status,
        json: async () => res.body,
      };
    } else if (url.startsWith('/api/account/confirmations/')) {
      const data = onConfirmationPoll
        ? await onConfirmationPoll(url)
        : { ok: true, confirmation: { id: 'conf-default', status: 'approved' } };
      return { ok: true, status: 200, json: async () => data };
    } else if (url.startsWith('/api/account/totp/setup') && onTotpSetup) {
      const res = await onTotpSetup();
      body = { ok: true, ...(res || {}) };
    } else if (url.startsWith('/api/account/devices')) {
      body = { ok: true, devices: serverState.devices, serverTime: Date.now() };
    } else if (url.startsWith('/api/account/archive/status')) {
      body = {
        ok: true,
        unlocked: false,
        total: 0,
        mailConfigured: true,
        retentionDays: 7,
        maxRecords: 200,
      };
    } else if (url.startsWith('/api/account/requests')) {
      body = { ok: true, requests: serverState.requests };
    } else {
      throw new Error('unexpected fetch url: ' + url);
    }
    return { ok: true, status: 200, json: async () => body };
  };

  const sandbox = {
    document,
    location: {
      href: 'https://notice.fnthink.test/account.html',
      origin: 'https://notice.fnthink.test',
      protocol: 'https:',
      host: 'notice.fnthink.test',
      hostname: 'notice.fnthink.test',
      pathname: '/account.html',
      search: '',
      hash: '',
      reload: () => {},
    },
    history: { replaceState: () => {} },
    localStorage: {
      _m: {},
      getItem(k) {
        return Object.prototype.hasOwnProperty.call(this._m, k) ? this._m[k] : null;
      },
      setItem(k, v) {
        this._m[k] = String(v);
      },
      removeItem(k) {
        delete this._m[k];
      },
    },
    Node: FakeNode,
    URL,
    URLSearchParams,
    fetch: fakeFetch,
    setTimeout: fakeSetTimeout,
    clearTimeout: fakeClearTimeout,
    setInterval: () => ({}),
    clearInterval: () => {},
    console: { log: () => {}, warn: () => {}, error: () => {} },
  };
  sandbox.window = sandbox;
  sandbox.confirm = () => true;

  const context = vm.createContext(sandbox);
  vm.runInContext(fs.readFileSync(ACCOUNT_JS, 'utf8'), context, {
    filename: 'account.js',
  });

  const pwInput = () => findAll(app, (el) => el.name === 'currentPassword')[0];
  await waitFor(() => Boolean(pwInput()), 'dashboard password input rendered');

  return { app, body, timers, serverState, fetchCalls, pwInput, langToggle: byId.langToggle };
}

describe('官网个人中心 account.js 快捷请求轮询与表单草稿保护', () => {
  const pendingReq = (id) => ({
    id,
    kind: 'message',
    senderAddressCode: 'DEVADDRESSCODE0001',
    targetAddressCode: 'DEVADDRESSCODE0002',
    payload: { text: '第一条消息' },
    status: 'pending',
    result: null,
    errorCode: null,
    createdAt: 1700000000000,
    updatedAt: 1700000000000,
  });

  test('有待处理请求时每 3 秒轮询只更新请求列表，不清空改密密码、快捷草稿与下拉选择', async () => {
    const page = await bootDashboard({ initialRequests: [pendingReq('req-1')] });
    const { app, timers, serverState } = page;

    const pwBefore = page.pwInput();
    pwBefore.value = 'DraftPass!234';
    const textArea = findAll(app, (el) => el.localName === 'textarea' && el.name === 'text')[0];
    expect(textArea).toBeTruthy();
    textArea.value = '还没发出去的草稿';
    const senderSel = findAll(
      app,
      (el) => el.localName === 'select' && el.name === 'senderAddressCode',
    )[0];
    expect(senderSel).toBeTruthy();
    senderSel.value = 'DEVADDRESSCODE0002';

    // 改成已完成后触发 3s 定时器回调：验证请求列表确实刷新到了新状态
    serverState.requests = [
      {
        ...pendingReq('req-1'),
        status: 'completed',
        result: { ok: true, echo: '完成回声123' },
      },
    ];
    const pollTimer = timers.filter((t) => !t.cancelled && t.ms === 3000).pop();
    expect(pollTimer).toBeTruthy();
    await pollTimer.fn();

    expect(app.textContent).toContain('完成回声123');
    expect(app.textContent).toContain('已完成');
    expect(app.contains(pwBefore)).toBe(true);
    expect(pwBefore.value).toBe('DraftPass!234');
    expect(app.contains(textArea)).toBe(true);
    expect(textArea.value).toBe('还没发出去的草稿');
    expect(app.contains(senderSel)).toBe(true);
    expect(senderSel.value).toBe('DEVADDRESSCODE0002');
  });

  test('手动点击快捷请求刷新按钮同样只刷新列表、不冲掉正在填写的密码与草稿', async () => {
    const page = await bootDashboard({ initialRequests: [pendingReq('req-1')] });
    const { app, serverState } = page;

    const pwBefore = page.pwInput();
    pwBefore.value = 'ManualDraft!99';
    const textArea = findAll(app, (el) => el.localName === 'textarea' && el.name === 'text')[0];
    textArea.value = '手刷前草稿';

    const refreshBtn = findAll(
      app,
      (el) =>
        el.localName === 'button' &&
        (el.textContent === '刷新列表' || el.textContent === 'Refresh'),
    )[0];
    expect(refreshBtn).toBeTruthy();

    serverState.requests = [{ ...pendingReq('req-1'), status: 'failed', errorCode: 'switch_off' }];
    const clickHandlers = refreshBtn.listeners.click || [];
    expect(clickHandlers).toHaveLength(1);
    await clickHandlers[0]({ preventDefault: () => {} });

    expect(app.textContent).toContain('switch_off');
    expect(app.contains(pwBefore)).toBe(true);
    expect(pwBefore.value).toBe('ManualDraft!99');
    expect(app.contains(textArea)).toBe(true);
    expect(textArea.value).toBe('手刷前草稿');
  });
});

describe('官网个人中心可信设备授予/取消表单', () => {
  test('首台可信设备在设备卡输密码提交：调用专用会话路由并局部更新卡片，不冲掉改密草稿', async () => {
    const calls = [];
    const page = await bootDashboard({
      initialRequests: [],
      totpEnabled: false,
      onTrust: async (call) => {
        calls.push(call);
        return {
          status: 200,
          body: { ok: true, trusted: call.body.trusted, role: 'trusted' },
        };
      },
    });
    const { app } = page;
    page.pwInput().value = 'ChangePwDraft!88';
    const otherAlias = findAll(
      app,
      (el) => el.localName === 'input' && el.value === '' && el.getAttribute('maxlength') === '40',
    )[1];
    if (otherAlias) otherAlias.value = '另一台设备的别名草稿';

    const trustForm = findAll(
      app,
      (el) => el.localName === 'form' && el.dataset.trustFor === 'DEVADDRESSCODE0001',
    )[0];
    expect(trustForm).toBeTruthy();
    expect(trustForm.hidden).toBe(true);
    const pw = findAll(trustForm, (el) => el.name === 'trustPassword')[0];
    expect(pw).toBeTruthy();
    expect(findAll(trustForm, (el) => el.name === 'trustCode')).toHaveLength(0);

    const openBtn = findAll(
      app,
      (el) =>
        el.dataset &&
        el.dataset.action === 'toggle-trust-editor' &&
        el.textContent === '设为可信设备',
    )[0];
    expect(openBtn).toBeTruthy();
    await openBtn.listeners.click[0]({ preventDefault: () => {} });
    expect(trustForm.hidden).toBe(false);

    pw.value = 'TrustPass!123';
    await trustForm.listeners.submit[0]({ preventDefault: () => {} });

    expect(calls).toHaveLength(1);
    expect(calls[0].url).toBe('/api/account/devices/DEVADDRESSCODE0001/trust');
    expect(calls[0].body).toEqual({ trusted: true, password: 'TrustPass!123' });
    expect(trustForm.hidden).toBe(true);
    expect(openBtn.textContent).toBe('取消可信');
    expect(app.textContent).toContain('可信设备状态已更新。');
    expect(page.pwInput().value).toBe('ChangePwDraft!88');
    if (otherAlias) expect(otherAlias.value).toBe('另一台设备的别名草稿');
  });

  test('已有可信设备时网页开启返回 428：自动等待可信手机批准后带 confirmationId 重试，TOTP 码随重试带上', async () => {
    const calls = [];
    const confirmPolls = [];
    const page = await bootDashboard({
      initialRequests: [],
      totpEnabled: true,
      onTrust: async (call) => {
        calls.push(call);
        if (!call.body.confirmationId) {
          return {
            status: 428,
            body: {
              ok: false,
              error: 'trusted_confirmation_required',
              confirmationId: 'conf-trust-1',
              action: 'device_trust_grant',
              summary: 'DEVADDRESSCODE0001 设为可信设备',
              expiresAt: Date.now() + 60000,
            },
          };
        }
        return { status: 200, body: { ok: true, trusted: true, role: 'trusted' } };
      },
      onConfirmationPoll: async (url) => {
        confirmPolls.push(url);
        return {
          ok: true,
          confirmation: { id: 'conf-trust-1', status: 'approved' },
        };
      },
    });
    const { app, timers } = page;
    const trustForm = findAll(
      app,
      (el) => el.localName === 'form' && el.dataset.trustFor === 'DEVADDRESSCODE0001',
    )[0];
    const pw = findAll(trustForm, (el) => el.name === 'trustPassword')[0];
    const codeInput = findAll(trustForm, (el) => el.name === 'trustCode')[0];
    expect(pw && codeInput).toBeTruthy();
    pw.value = 'TrustPass!123';
    codeInput.value = '654321';

    const done = trustForm.listeners.submit[0]({ preventDefault: () => {} });
    let settled = false;
    done.then(
      () => {
        settled = true;
      },
      () => {
        settled = true;
      },
    );
    for (let i = 0; i < 200 && !settled; i += 1) {
      await new Promise((resolve) => setImmediate(resolve));
      const pendingTimer = timers.find((t) => !t.cancelled);
      if (pendingTimer) {
        pendingTimer.cancelled = true;
        pendingTimer.fn();
      }
    }
    await done;
    expect(settled).toBe(true);

    expect(calls).toHaveLength(2);
    expect(calls[0].body).toEqual({
      trusted: true,
      password: 'TrustPass!123',
      code: '654321',
    });
    expect(calls[1].body).toEqual({
      trusted: true,
      password: 'TrustPass!123',
      code: '654321',
      confirmationId: 'conf-trust-1',
    });
    expect(confirmPolls.length).toBeGreaterThan(0);
    expect(confirmPolls[0]).toBe('/api/account/confirmations/conf-trust-1');
    expect(app.textContent).toContain('可信设备状态已更新。');
  });
});

describe('官网个人中心 ERR 错误码词典覆盖', () => {
  function evalObjectLiteral(src, marker) {
    const start = src.indexOf(marker);
    expect(start).toBeGreaterThanOrEqual(0);
    const openBrace = src.indexOf('{', start);
    let depth = 0;
    let quote = null;
    let escaped = false;
    for (let i = openBrace; i < src.length; i += 1) {
      const ch = src[i];
      if (quote) {
        if (escaped) escaped = false;
        else if (ch === '\\') escaped = true;
        else if (ch === quote) quote = null;
        continue;
      }
      if (ch === "'" || ch === '"' || ch === '`') {
        quote = ch;
        continue;
      }
      if (ch === '{') depth += 1;
      else if (ch === '}') {
        depth -= 1;
        if (depth === 0) {
          return vm.runInNewContext('(' + src.slice(openBrace, i + 1) + ')');
        }
      }
    }
    throw new Error('unclosed literal for ' + marker);
  }

  test('ERR 中英键集合一致，且覆盖服务端账号路由全部错误码', () => {
    const webSrc = fs.readFileSync(ACCOUNT_JS, 'utf8');
    const routesSrc = fs.readFileSync(
      path.join(__dirname, '..', 'lib', 'routes', 'account.js'),
      'utf8',
    );
    const err = evalObjectLiteral(webSrc, 'const ERR =');

    const zhKeys = Object.keys(err.zh).sort();
    const enKeys = Object.keys(err.en).sort();
    expect(enKeys).toEqual(zhKeys);

    const codes = new Set();
    for (const m of routesSrc.matchAll(/fail\(\s*res\s*,\s*\d+\s*,\s*'([^']+)'/g)) {
      codes.add(m[1]);
    }
    for (const m of routesSrc.matchAll(/code:\s*'([a-z0-9_]+)'/g)) {
      codes.add(m[1]);
    }
    const missingZh = [...codes]
      .filter((c) => !Object.prototype.hasOwnProperty.call(err.zh, c))
      .sort();
    const missingEn = [...codes]
      .filter((c) => !Object.prototype.hasOwnProperty.call(err.en, c))
      .sort();
    expect(missingZh).toEqual([]);
    expect(missingEn).toEqual([]);
    expect(err.zh.invalid_archive).toBeTruthy();
    expect(err.en.invalid_archive).toBeTruthy();
    expect(err.zh.request_expired).toBeTruthy();
    expect(err.en.request_expired).toBeTruthy();
  });
});

describe('个人中心设备状态快照本地化显示', () => {
  const userScreenshotStatus = {
    updatedAt: 1798305315571,
    data: {
      batteryCharging: false,
      batteryChargingState: 'not_charging',
      batteryLevel: 86,
      batteryTemperatureC: 33.9,
      brand: 'Xiaomi',
      capturedAtMs: 1798305315571,
      cellularSignalDbm: -90,
      cellularSignalLevel: 2,
      memoryAvailableMb: 5811.3,
      memoryTotalMb: 15113.5,
      model: '2410DPN6CC',
      network: 'cellular',
      networkDownKbps: 18742,
      networkMetered: true,
      networkUpKbps: 11393,
      networkValidated: true,
      online: true,
      osVersion: '17',
      sdkInt: 37,
      storageFreeMb: 42234.7,
      storageTotalMb: 490276,
      uptimeSeconds: 58296,
    },
  };

  function makeDeviceWithStatus(data, updatedAt = 1798305315571) {
    return [
      {
        addressCode: 'DEVADDRESSCODE0001',
        registeredName: '小米15',
        displayName: '小米15',
        boundAt: 1798300000000,
        role: 'trusted',
        presence: 'online',
        status: { updatedAt, data },
      },
    ];
  }

  function snapshotMap(app) {
    const card = findAll(app, (el) => el.className === 'device-item')[0];
    expect(card).toBeTruthy();
    const out = {};
    for (const row of findAll(card, (el) => el.className === 'snapshot-row')) {
      const dt = row.children[0].textContent;
      const dd = row.children[1].textContent;
      out[dt] = dd;
    }
    return out;
  }

  test('按用户截图数据用中文标签与格式化值显示，不再露原始 JSON 键/枚举码/毫秒时间戳', async () => {
    const { app } = await bootDashboard({
      initialRequests: [],
      initialDevices: makeDeviceWithStatus(userScreenshotStatus.data),
    });
    const m = snapshotMap(app);

    expect(m['品牌']).toBe('Xiaomi');
    expect(m['型号']).toBe('2410DPN6CC');
    expect(m['系统版本']).toBe('Android 17（API 37）');
    expect(m['网络']).toBe('蜂窝数据');
    expect(m['网络可用']).toBe('是');
    expect(m['按流量计费']).toBe('是');
    expect(m['下行带宽']).toBe('18.7 Mbps');
    expect(m['上行带宽']).toBe('11.4 Mbps');
    expect(m['蜂窝信号强度']).toBe('-90 dBm');
    expect(m['蜂窝信号格数']).toBe('2 / 4');
    expect(m['电量']).toBe('86%');
    expect(m['充电状态']).toBe('未充电');
    expect(m['正在充电']).toBeUndefined(); // 三档状态已表达，不重复两行
    expect(m['电池温度']).toBe('33.9℃');
    expect(m['存储空间']).toBe(
      `已用 ${((490276 - 42234.7) / 1024).toFixed(1)} GB / 共 ${(490276 / 1024).toFixed(1)} GB`,
    );
    expect(m['内存']).toBe(
      `可用 ${(5811.3 / 1024).toFixed(1)} GB / 共 ${(15113.5 / 1024).toFixed(1)} GB`,
    );
    expect(m['已运行时长']).toBe('16 小时 11 分');
    expect(m['在线状态']).toBe('在线');
    expect(m['采集时间']).toBe(
      new Date(1798305315571).toLocaleString('zh-CN', {
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      }),
    );

    const rawKeys = [
      'batteryCharging',
      'batteryChargingState',
      'batteryLevel',
      'batteryTemperatureC',
      'capturedAtMs',
      'networkDownKbps',
      'uptimeSeconds',
    ];
    for (const k of rawKeys) expect(m[k]).toBeUndefined();
    for (const rawVal of ['not_charging', 'cellular', '1798305315571', '58296']) {
      expect(Object.values(m)).not.toContain(rawVal);
    }
  });

  test('点击 English 切英文、再点切回中文，快照标签和枚举全部跟随语言', async () => {
    const { app, langToggle } = await bootDashboard({
      initialRequests: [],
      initialDevices: makeDeviceWithStatus(userScreenshotStatus.data),
    });
    await langToggle.listeners.click[0]();
    let m = snapshotMap(app);
    expect(m['Brand']).toBe('Xiaomi');
    expect(m['Model']).toBe('2410DPN6CC');
    expect(m['System version']).toBe('Android 17 (API 37)');
    expect(m['Network']).toBe('Cellular');
    expect(m['Internet reachable']).toBe('Yes');
    expect(m['Metered connection']).toBe('Yes');
    expect(m['Downlink bandwidth']).toBe('18.7 Mbps');
    expect(m['Uplink bandwidth']).toBe('11.4 Mbps');
    expect(m['Cellular signal']).toBe('-90 dBm');
    expect(m['Signal level']).toBe('2 / 4');
    expect(m['Battery']).toBe('86%');
    expect(m['Charging status']).toBe('Not charging');
    expect(m['Battery temperature']).toBe('33.9°C');
    expect(m['Storage']).toBe(
      `${((490276 - 42234.7) / 1024).toFixed(1)} GB used of ${(490276 / 1024).toFixed(1)} GB`,
    );
    expect(m['Memory']).toBe(
      `${(5811.3 / 1024).toFixed(1)} GB free of ${(15113.5 / 1024).toFixed(1)} GB`,
    );
    expect(m['Uptime']).toBe('16 h 11 m');
    expect(m['Status']).toBe('Online');
    for (const label of Object.keys(m)) expect(label).not.toMatch(/[\u4e00-\u9fff]/);

    await langToggle.listeners.click[0]();
    m = snapshotMap(app);
    expect(m['充电状态']).toBe('未充电');
    expect(m['系统版本']).toBe('Android 17（API 37）');
  });

  test('充电三档、网络枚举、缺一半容量字段与未知字段的兜底显示', async () => {
    const { app } = await bootDashboard({
      initialRequests: [],
      initialDevices: makeDeviceWithStatus({
        batteryCharging: true,
        batteryLevel: 100,
        network: 'wifi',
        charging_state_unused: 'ignored',
        brightnessPercent: 60,
        brightnessMode: 'auto',
        storageFreeMb: 1024,
        uptimeSeconds: 90000,
        futureMetric: 42,
        extraFlag: true,
        nullableExtra: null,
        capturedAtMs: null,
        model: '',
      }),
    });
    const m = snapshotMap(app);
    expect(m['正在充电']).toBe('是');
    expect(m['电量']).toBe('100%');
    expect(m['网络']).toBe('Wi-Fi');
    expect(m['屏幕亮度']).toBe('60%（自动）');
    expect(m['可用存储']).toBe('1.0 GB');
    expect(m['总存储']).toBeUndefined();
    expect(m['已运行时长']).toBe('1 天 1 小时 0 分');
    expect(m['futureMetric']).toBe('42');
    expect(m['extraFlag']).toBe('是');
    expect(m['nullableExtra']).toBe('—');
    expect(m['采集时间']).toBeUndefined();
    expect(m['型号']).toBeUndefined();

    // 三档枚举全映射
    const { app: app2 } = await bootDashboard({
      initialRequests: [],
      initialDevices: makeDeviceWithStatus({
        batteryChargingState: 'full',
        network: 'none',
      }),
    });
    const m2 = snapshotMap(app2);
    expect(m2['充电状态']).toBe('已充满');
    expect(m2['网络']).toBe('未联网');
  });
});

describe('个人中心宽屏网格排版结构', () => {
  test('账号信息两列类与 label-value 成对，安全子块按配对顺序收进 securityGrid', async () => {
    const { app, langToggle } = await bootDashboard({ initialRequests: [] });
    const infoCard = findAll(app, (el) => el.className === 'card account-info-card')[0];
    expect(infoCard).toBeTruthy();
    const dl = infoCard.children.find((c) => c.className === 'kv');
    expect(dl).toBeTruthy();
    expect(dl.children).toHaveLength(10); // 5 对 dt/dd

    const secCard = findAll(app, (el) => el.className === 'card security-card')[0];
    expect(secCard).toBeTruthy();
    const grid = secCard.children.find((c) => c.className === 'security-grid');
    expect(grid).toBeTruthy();
    const cells = grid.children;
    expect(cells).toHaveLength(5);
    const titles = cells.map((c) => c.children[0].textContent);
    expect(titles).toEqual([
      '修改密码',
      '更换邮箱',
      '二步验证（TOTP）',
      '导出账号数据',
      '注销账号',
    ]);
    expect(cells[4].className).toContain('unsafe-zone');
    expect(cells[2].className).not.toContain('span-all');
    expect(grid.className).not.toContain('setup-open');
    // security 卡片内不应再有游离在 securityGrid 之外的 sub-block
    const strayBlocks = findAll(secCard, (el) =>
      el.className.split(' ').includes('sub-block'),
    ).filter((el) => el.parentNode !== grid);
    expect(strayBlocks).toHaveLength(0);

    const descZh = findAll(app, (el) => el.className === 'muted totp-desc')[0];
    expect(descZh.textContent).toBe('开启后，登录与敏感操作需额外输入验证器动态码。');
    await langToggle.listeners.click[0]();
    const descEn = findAll(app, (el) => el.className === 'muted totp-desc')[0];
    expect(descEn.textContent).toBe(
      'After enabling, sign-in and sensitive actions require an authenticator code.',
    );
  });

  test('点击启用二步验证进入扫码态后网格切 setup-open 单列且 totp 块带 span-all', async () => {
    const { app, body } = await bootDashboard({
      initialRequests: [],
      onTotpSetup: async () => ({
        secret: 'JBSWY3DPEHPK3PXP',
        qrCodeDataUrl: 'data:image/png;base64,AAAA',
      }),
    });
    const setupBtn = findAll(
      app,
      (el) =>
        el.localName === 'button' && el.type === 'button' && el.textContent === '启用二步验证',
    )[0];
    expect(setupBtn).toBeTruthy();
    await setupBtn.listeners.click[0]({ preventDefault: () => {} });
    await waitFor(
      () => findAll(body, (el) => el.className === 'security-grid setup-open').length === 1,
      'totp setup grid',
    );

    const grid = findAll(body, (el) => el.className === 'security-grid setup-open')[0];
    expect(grid.children).toHaveLength(5);
    expect(grid.children[2].className).toBe('sub-block security-cell span-all');
    expect(findAll(grid.children[2], (el) => el.className === 'totp-setup')).toHaveLength(1);

    // 切英文后说明与标签同步
    const lt = findAll(body, (el) => el.id === 'langToggle')[0];
    await lt.listeners.click[0]();
    await waitFor(
      () => findAll(body, (el) => el.className === 'security-grid setup-open').length === 1,
      'en setup grid',
    );
    expect(body.textContent).toContain('Scan the QR code or enter the secret');
    expect(body.textContent.split('Scan the QR code or enter the secret').length - 1).toBe(1);
  });
});
