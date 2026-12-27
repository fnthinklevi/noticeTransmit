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
    this.files = [];
    this.scrollCalls = [];
    this.clickCount = 0;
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

  insertBefore(child, ref) {
    if (child.parentNode) {
      const oldIdx = child.parentNode.children.indexOf(child);
      if (oldIdx >= 0) child.parentNode.children.splice(oldIdx, 1);
    }
    child.parentNode = this;
    const idx = ref ? this.children.indexOf(ref) : -1;
    if (idx >= 0) this.children.splice(idx, 0, child);
    else this.children.push(child);
    return child;
  }

  click() {
    this.clickCount += 1;
    for (const handler of this.listeners.click || []) handler({ preventDefault: () => {} });
  }

  scrollIntoView(options) {
    this.scrollCalls.push(options || {});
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
  initialAvatarVersion = 0,
  initialHasAvatar = false,
  onTrust,
  onConfirmationPoll,
  onTotpSetup,
  onAvatarUpload,
  onAvatarReset,
  avatarEncode,
  onConfirm,
  extraGlobals,
  onUpdateInterval,
  onRefreshDevices,
  initialArchive,
  onArchiveStatus,
  onRefreshArchive,
  onRecoverCodes,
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
    createElement: (tag) => {
      const el = new FakeElement(tag);
      if (String(tag).toLowerCase() === 'canvas') {
        el.width = 0;
        el.height = 0;
        el.fillRects = [];
        el.drawCalls = [];
        el.toDataUrlCalls = [];
        el.ctx = {
          fillStyle: '',
          fillRect: (...args) => el.fillRects.push({ args, fillStyle: el.ctx.fillStyle }),
          drawImage: (...args) => el.drawCalls.push(args),
        };
        el.getContext = () => el.ctx;
        el.toDataURL = (mime, quality) => {
          el.toDataUrlCalls.push({ mime, quality });
          if (avatarEncode) return avatarEncode(el, mime, quality);
          return 'data:image/jpeg;base64,' + Buffer.from('avatar-jpeg').toString('base64');
        };
      }
      return el;
    },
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
    avatarVersion: Number(initialAvatarVersion) || 0,
    avatarPresent: Boolean(initialHasAvatar),
  };
  const archiveState = {
    unlocked: Boolean(initialArchive && initialArchive.unlocked),
    expiresAt: (initialArchive && initialArchive.expiresAt) || null,
    total:
      initialArchive && typeof initialArchive.total === 'number' ? initialArchive.total : undefined,
    items: Array.isArray(initialArchive && initialArchive.items)
      ? initialArchive.items.slice()
      : [],
    totpEnabled: Boolean(initialArchive && initialArchive.totpEnabled),
    serverTime: initialArchive && initialArchive.serverTime,
    lastTtlMinutes: null,
  };
  const fetchCalls = [];
  const fakeFetch = async (url, opts = {}) => {
    fetchCalls.push({ url, method: opts.method || 'GET', body: opts.body });
    let body = { ok: true };
    const method = opts.method || 'GET';
    if (url.startsWith('/api/account/config')) {
      body = { ok: true, captcha: { provider: 'off', configured: false } };
    } else if (url.startsWith('/api/account/me/avatar')) {
      if (method === 'POST') {
        const parsed = opts.body ? JSON.parse(opts.body) : {};
        const res = onAvatarUpload
          ? await onAvatarUpload({ url, method, body: parsed })
          : {
              status: 200,
              body: {
                ok: true,
                avatarVersion: serverState.avatarVersion + 1,
                mime: parsed.mime,
                size: parsed.imageBase64 ? Math.floor(parsed.imageBase64.length * 0.75) : 0,
              },
            };
        if (res.status >= 200 && res.status < 300 && res.body && res.body.ok) {
          serverState.avatarVersion = Number(res.body.avatarVersion);
          serverState.avatarPresent = true;
        }
        return {
          ok: res.status >= 200 && res.status < 300,
          status: res.status,
          json: async () => res.body,
        };
      }
      if (method === 'DELETE') {
        const res = onAvatarReset
          ? await onAvatarReset({ url, method })
          : {
              status: 200,
              body: { ok: true, avatarVersion: serverState.avatarVersion + 1 },
            };
        if (res.status >= 200 && res.status < 300 && res.body && res.body.ok) {
          serverState.avatarVersion = Number(res.body.avatarVersion);
          serverState.avatarPresent = false;
        }
        return {
          ok: res.status >= 200 && res.status < 300,
          status: res.status,
          json: async () => res.body,
        };
      }
      return {
        ok: false,
        status: 404,
        json: async () => ({ ok: false, error: 'avatar_not_set' }),
      };
    } else if (url.startsWith('/api/account/me')) {
      body = {
        ok: true,
        account: {
          id: 'acct-uuid-1',
          username: 'alice',
          email: 'alice@example.test',
          emailVerifiedAt: 1700000000000,
          totpEnabled,
          avatarVersion: serverState.avatarVersion,
          hasAvatar: serverState.avatarPresent,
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
    } else if (url.startsWith('/api/account/totp/recovery-codes/regenerate') && method === 'POST') {
      const parsed = opts.body ? JSON.parse(opts.body) : {};
      const res = onRecoverCodes
        ? await onRecoverCodes(parsed)
        : { status: 200, body: { ok: true, recoveryCodes: [] } };
      return {
        ok: res.status >= 200 && res.status < 300,
        status: res.status,
        json: async () => res.body,
      };
    } else if (url.startsWith('/api/account/totp/setup') && onTotpSetup) {
      const res = await onTotpSetup();
      body = { ok: true, ...(res || {}) };
    } else if (
      url.startsWith('/api/account/devices/') &&
      url.endsWith('/report-interval') &&
      (opts.method || 'GET') === 'PATCH'
    ) {
      const parsed = opts.body ? JSON.parse(opts.body) : {};
      const custom = onUpdateInterval ? await onUpdateInterval(parsed) : null;
      if (custom) {
        return {
          ok: custom.status >= 200 && custom.status < 300,
          status: custom.status,
          json: async () => custom.body,
        };
      }
      const code = decodeURIComponent(url.split('/api/account/devices/')[1].split('/')[0]);
      const dev = serverState.devices.find((d) => d.addressCode === code);
      if (dev) dev.reportIntervalSec = parsed.reportIntervalSec;
      body = { ok: true, addressCode: code, reportIntervalSec: parsed.reportIntervalSec };
    } else if (url.startsWith('/api/account/devices') && (opts.method || 'GET') === 'GET') {
      if (onRefreshDevices) await onRefreshDevices(serverState);
      body = { ok: true, devices: serverState.devices, serverTime: Date.now() };
    } else if (url.startsWith('/api/account/archive/status')) {
      if (onArchiveStatus) await onArchiveStatus(archiveState);
      body = {
        ok: true,
        unlocked: archiveState.unlocked,
        expiresAt: archiveState.unlocked ? archiveState.expiresAt : null,
        total:
          typeof archiveState.total === 'number' ? archiveState.total : archiveState.items.length,
        mailConfigured: true,
        totpEnabled: Boolean(archiveState.totpEnabled),
        retentionDays: 7,
        maxRecords: 200,
        serverTime:
          typeof archiveState.serverTime === 'number' ? archiveState.serverTime : Date.now(),
        minTtlMinutes: 5,
        maxTtlMinutes: 1440,
        defaultTtlMinutes: 15,
      };
    } else if (url.startsWith('/api/account/archive/unlock') && method === 'POST') {
      const parsed = opts.body ? JSON.parse(opts.body) : {};
      if (parsed.method === 'email' && !parsed.code) {
        body = { ok: true, sent: true, cooldownSeconds: 60, expiresInSeconds: 600 };
      } else if (parsed.code === '000000') {
        return {
          ok: false,
          status: 400,
          json: async () => ({ ok: false, error: 'invalid_archive_code' }),
        };
      } else {
        const ttl = parsed.ttlMinutes === undefined ? 15 : parsed.ttlMinutes;
        if (!Number.isInteger(ttl) || ttl < 5 || ttl > 1440) {
          return {
            ok: false,
            status: 400,
            json: async () => ({ ok: false, error: 'invalid_archive_ttl' }),
          };
        }
        archiveState.unlocked = true;
        archiveState.expiresAt = Date.now() + ttl * 60000;
        archiveState.lastTtlMinutes = ttl;
        body = {
          ok: true,
          unlocked: true,
          expiresAt: archiveState.expiresAt,
          ttlMinutes: ttl,
          serverTime: Date.now(),
        };
      }
    } else if (url.startsWith('/api/account/archive/lock') && method === 'POST') {
      archiveState.unlocked = false;
      archiveState.expiresAt = null;
      body = { ok: true };
    } else if (url.startsWith('/api/account/archive?') || url.endsWith('/api/account/archive')) {
      if (!archiveState.unlocked) {
        return {
          ok: false,
          status: 403,
          json: async () => ({ ok: false, error: 'archive_locked' }),
        };
      }
      if (onRefreshArchive) await onRefreshArchive(archiveState);
      body = {
        ok: true,
        items: archiveState.items,
        hasMore: false,
        accessExpiresAt: archiveState.expiresAt,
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
  sandbox.confirm = () => (onConfirm ? onConfirm() : true);
  if (extraGlobals) Object.assign(sandbox, extraGlobals);

  const context = vm.createContext(sandbox);
  vm.runInContext(fs.readFileSync(ACCOUNT_JS, 'utf8'), context, {
    filename: 'account.js',
  });

  const pwInput = () => findAll(app, (el) => el.name === 'currentPassword')[0];
  await waitFor(() => Boolean(pwInput()), 'dashboard password input rendered');

  return {
    app,
    body,
    timers,
    serverState,
    archiveState,
    storage: sandbox.localStorage,
    fetchCalls,
    pwInput,
    langToggle: byId.langToggle,
  };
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

function extractBalancedLiteral(src, marker) {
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
      if (depth === 0) return src.slice(openBrace, i + 1);
    }
  }
  throw new Error('unclosed literal for ' + marker);
}

function extractFunctionSource(src, name) {
  const marker = 'function ' + name + '(';
  const start = src.indexOf(marker);
  expect(start).toBeGreaterThanOrEqual(0);
  const open = src.indexOf('{', start);
  let depth = 0;
  let quote = null;
  let escaped = false;
  let lineComment = false;
  let blockComment = false;
  for (let i = open; i < src.length; i += 1) {
    const ch = src[i];
    const next = src[i + 1];
    if (lineComment) {
      if (ch === '\n') lineComment = false;
      continue;
    }
    if (blockComment) {
      if (ch === '*' && next === '/') {
        blockComment = false;
        i += 1;
      }
      continue;
    }
    if (quote) {
      if (escaped) escaped = false;
      else if (ch === '\\') escaped = true;
      else if (ch === quote) quote = null;
      continue;
    }
    if (ch === '/' && next === '/') {
      lineComment = true;
      i += 1;
      continue;
    }
    if (ch === '/' && next === '*') {
      blockComment = true;
      i += 1;
      continue;
    }
    if (ch === "'" || ch === '"' || ch === '`') {
      quote = ch;
      continue;
    }
    if (ch === '{') depth += 1;
    else if (ch === '}') {
      depth -= 1;
      if (depth === 0) return src.slice(start, i + 1);
    }
  }
  throw new Error('unclosed function ' + name);
}

function avatarHelpersContext() {
  const src = fs.readFileSync(ACCOUNT_JS, 'utf8');
  const parts = [
    'const AVATAR_MAX_BYTES = 65536;',
    'const AVATAR_OUTPUT_SIZE = 256;',
    extractFunctionSource(src, 'computeSquareCrop'),
    extractFunctionSource(src, 'extractBase64FromDataUrl'),
    extractFunctionSource(src, 'base64DecodedBytes'),
    extractFunctionSource(src, 'avatarQualitySteps'),
    extractFunctionSource(src, 'selectAvatarJpeg'),
    '({ computeSquareCrop, extractBase64FromDataUrl, base64DecodedBytes, avatarQualitySteps, selectAvatarJpeg })',
  ];
  return vm.runInNewContext(parts.join('\n'));
}

describe('官网个人中心头像展示、压缩与上传/恢复默认', () => {
  test('I18N 中英键集合一致，footer / registerSub 补齐头像说明与确认文案', () => {
    const src = fs.readFileSync(ACCOUNT_JS, 'utf8');
    const i18n = vm.runInNewContext('(' + extractBalancedLiteral(src, 'const I18N =') + ')');
    expect(Object.keys(i18n.en).sort()).toEqual(Object.keys(i18n.zh).sort());
    for (const key of [
      'avatar',
      'avatarHint',
      'avatarChange',
      'avatarReset',
      'avatarResetConfirm',
      'avatarUploading',
      'avatarUpdated',
      'avatarResetDone',
      'avatarInputTooLarge',
      'avatarInputType',
      'avatarReadFailed',
      'avatarJumpHint',
    ]) {
      expect(i18n.zh[key]).toBeTruthy();
      expect(i18n.en[key]).toBeTruthy();
    }
    expect(i18n.zh.footer).toContain('头像');
    expect(i18n.en.footer.toLowerCase()).toContain('avatar');
    expect(i18n.zh.registerSub).toContain('头像');
    expect(i18n.en.registerSub.toLowerCase()).toContain('avatar');
  });

  test('头像纯函数：居中裁剪、data URL 提取与质量阶梯降级', () => {
    const {
      computeSquareCrop,
      extractBase64FromDataUrl,
      base64DecodedBytes,
      avatarQualitySteps,
      selectAvatarJpeg,
    } = avatarHelpersContext();

    expect(computeSquareCrop(600, 400)).toEqual({
      sx: 100,
      sy: 0,
      side: 400,
      targetSize: 256,
    });
    expect(computeSquareCrop(300, 800)).toEqual({
      sx: 0,
      sy: 250,
      side: 300,
      targetSize: 256,
    });
    expect(computeSquareCrop(256, 256)).toEqual({
      sx: 0,
      sy: 0,
      side: 256,
      targetSize: 256,
    });
    expect(extractBase64FromDataUrl('data:image/jpeg;base64,QUJD')).toBe('QUJD');
    expect(extractBase64FromDataUrl('no-comma')).toBe('');
    expect(base64DecodedBytes('QUJD')).toBe(3);
    expect(base64DecodedBytes('')).toBe(0);
    expect(avatarQualitySteps()).toEqual([0.85, 0.75, 0.65]);

    const b64 = (bytes) => Buffer.alloc(bytes).toString('base64');
    const calls = [];
    const canvas = {
      toDataURL: (mime, quality) => {
        calls.push({ mime, quality });
        const bytes = quality === 0.85 ? 70000 : quality === 0.75 ? 67000 : 64000;
        return 'data:image/jpeg;base64,' + b64(bytes);
      },
    };
    const picked = selectAvatarJpeg(canvas, 65536);
    expect(calls.map((c) => c.quality)).toEqual([0.85, 0.75, 0.65]);
    expect(calls.every((c) => c.mime === 'image/jpeg')).toBe(true);
    expect(picked.quality).toBe(0.65);
    expect(picked.bytes).toBe(64000);

    const firstFitsCalls = [];
    const canvasFits = {
      toDataURL: (mime, quality) => {
        firstFitsCalls.push(quality);
        return 'data:image/jpeg;base64,' + b64(30000);
      },
    };
    expect(selectAvatarJpeg(canvasFits, 65536).quality).toBe(0.85);
    expect(firstFitsCalls).toEqual([0.85]);

    const allTooBigCanvas = {
      toDataURL: () => 'data:image/jpeg;base64,' + b64(90000),
    };
    expect(selectAvatarJpeg(allTooBigCanvas, 65536).quality).toBe(0.65);
  });

  test('初始无头像：三处显示首字母圆块，不请求 /me/avatar，恢复默认隐藏，顶栏头像可滚动定位', async () => {
    const page = await bootDashboard({ initialRequests: [] });
    const { app, body, fetchCalls } = page;
    const topAvatar = findAll(body, (el) => el.id === 'topAvatar')[0];
    expect(topAvatar).toBeTruthy();
    expect(topAvatar.hidden).toBe(false);
    const topIdx = body.children.indexOf(topAvatar);
    const langIdx = body.children.indexOf(page.langToggle);
    expect(topIdx).toBeGreaterThanOrEqual(0);
    expect(topIdx).toBeLessThan(langIdx);

    const fallbacks = findAll(body, (el) => el.className.includes('avatar-fallback'));
    expect(fallbacks).toHaveLength(3); // 顶栏 + 问候区 + 账号卡
    expect(fallbacks.every((el) => el.textContent === 'A')).toBe(true);
    const toneClasses = fallbacks.map((el) =>
      el.className.split(' ').find((c) => c.startsWith('avatar-tone-')),
    );
    expect(toneClasses.every((c) => Boolean(c))).toBe(true);
    expect(new Set(toneClasses).size).toBe(1);
    expect(findAll(body, (el) => el.className.includes('avatar-img'))).toHaveLength(0);
    expect(fetchCalls.some((c) => c.url.includes('/me/avatar'))).toBe(false);

    const resetBtn = findAll(app, (el) => el.className.includes('avatar-reset-btn'))[0];
    expect(resetBtn).toBeTruthy();
    expect(resetBtn.hidden).toBe(true);
    const changeBtn = findAll(
      app,
      (el) => el.localName === 'button' && el.textContent === '更换头像',
    )[0];
    expect(changeBtn).toBeTruthy();
    const fileInput = findAll(app, (el) => el.localName === 'input' && el.type === 'file')[0];
    expect(fileInput).toBeTruthy();
    expect(fileInput.getAttribute('accept')).toBe('image/jpeg,image/png,image/webp');
    expect(fileInput.hidden).toBe(true);

    const row = findAll(app, (el) => el.id === 'accountAvatarRow')[0];
    expect(row).toBeTruthy();
    await topAvatar.listeners.click[0]();
    expect(row.scrollCalls).toEqual([{ behavior: 'smooth', block: 'center' }]);
  });

  test('有头像：按 avatarVersion 加载图片，失败回退首字母并隐藏恢复默认', async () => {
    const page = await bootDashboard({
      initialRequests: [],
      initialAvatarVersion: 2,
      initialHasAvatar: true,
    });
    const { app, body } = page;
    const imgs = findAll(body, (el) => el.className === 'avatar-img');
    expect(imgs).toHaveLength(3);
    for (const img of imgs) {
      expect(img.getAttribute('src')).toBe('/api/account/me/avatar?v=2');
      expect(img.listeners.error).toHaveLength(1);
    }
    const resetBtn = findAll(app, (el) => el.className.includes('avatar-reset-btn'))[0];
    expect(resetBtn.hidden).toBe(false);

    // 顶栏小头像加载失败：局部回退首字母圆块
    imgs[2].listeners.error[0]();
    expect(findAll(body, (el) => el.className === 'avatar-img')).toHaveLength(2);
    const topWrap = findAll(body, (el) => el.className === 'avatar avatar-xs')[0];
    expect(topWrap).toBeTruthy();
    expect(findAll(topWrap, (el) => el.className.includes('avatar-fallback'))[0].textContent).toBe(
      'A',
    );

    // 账号卡大图报错同样回退，并隐藏「恢复默认」
    const largeImg = findAll(app, (el) => el.className === 'avatar-img')[1];
    largeImg.listeners.error[0]();
    expect(findAll(body, (el) => el.className.includes('avatar-fallback'))).toHaveLength(2);
    expect(resetBtn.hidden).toBe(true);
  });

  test('选择文件上传：createImageBitmap 解码、居中裁剪白底压缩、更新版本号并刷新三处头像', async () => {
    const uploadCalls = [];
    let closed = false;
    let seenFile = null;
    let bitmap = null;
    const canvases = [];
    const page = await bootDashboard({
      initialRequests: [],
      onAvatarUpload: async (call) => {
        uploadCalls.push(call);
        return {
          status: 200,
          body: {
            ok: true,
            avatarVersion: 7,
            mime: call.body.mime,
            size: 123,
          },
        };
      },
      avatarEncode: (canvas, mime, quality) => {
        canvases.push({ canvas, mime, quality });
        return 'data:image/jpeg;base64,' + Buffer.from('avatar-jpeg').toString('base64');
      },
      extraGlobals: {
        createImageBitmap: async (file) => {
          seenFile = file;
          bitmap = {
            width: 600,
            height: 400,
            close: () => {
              closed = true;
            },
          };
          return bitmap;
        },
      },
    });
    const { app, body, serverState } = page;
    const changeBtn = findAll(
      app,
      (el) => el.localName === 'button' && el.textContent === '更换头像',
    )[0];
    const fileInput = findAll(app, (el) => el.localName === 'input' && el.type === 'file')[0];
    changeBtn.listeners.click[0]();
    expect(fileInput.clickCount).toBe(1);

    const file = { type: 'image/jpeg', size: 200000, name: 'photo.jpg' };
    fileInput.value = 'C:\\fakepath\\photo.jpg';
    fileInput.files = [file];
    fileInput.listeners.change[0]();

    await waitFor(() => uploadCalls.length === 1, 'avatar upload request');
    await waitFor(
      () =>
        findAll(
          body,
          (el) =>
            el.className === 'avatar-img' &&
            el.getAttribute('src') === '/api/account/me/avatar?v=7',
        ).length === 3,
      'avatar refreshed with version 7',
    );

    expect(seenFile).toBe(file);
    expect(closed).toBe(true);
    expect(uploadCalls[0].url).toBe('/api/account/me/avatar');
    expect(uploadCalls[0].method).toBe('POST');
    expect(uploadCalls[0].body).toEqual({
      imageBase64: Buffer.from('avatar-jpeg').toString('base64'),
      mime: 'image/jpeg',
    });
    expect(canvases).toHaveLength(1);
    expect(canvases[0].mime).toBe('image/jpeg');
    expect(canvases[0].quality).toBe(0.85);
    const canvas = canvases[0].canvas;
    expect(canvas.width).toBe(256);
    expect(canvas.height).toBe(256);
    expect(canvas.ctx.fillStyle).toBe('#ffffff');
    expect(canvas.fillRects).toEqual([{ args: [0, 0, 256, 256], fillStyle: '#ffffff' }]);
    expect(canvas.drawCalls).toEqual([[bitmap, 100, 0, 400, 400, 0, 0, 256, 256]]);
    expect(fileInput.value).toBe('');
    expect(serverState.avatarVersion).toBe(7);
    expect(serverState.avatarPresent).toBe(true);
    expect(findAll(app, (el) => el.className === 'notice ok')[0].textContent).toBe('头像已更新。');
    const newReset = findAll(app, (el) => el.className.includes('avatar-reset-btn'))[0];
    expect(newReset.hidden).toBe(false);
  });

  test('上传失败：显示错误码文案、保留原头像与按钮可用状态', async () => {
    let uploads = 0;
    const page = await bootDashboard({
      initialRequests: [],
      initialAvatarVersion: 2,
      initialHasAvatar: true,
      onAvatarUpload: async () => {
        uploads += 1;
        return {
          status: 400,
          body: { ok: false, error: 'invalid_avatar', message: 'bad avatar' },
        };
      },
      extraGlobals: {
        createImageBitmap: async () => ({ width: 64, height: 64 }),
      },
    });
    const { app, body } = page;
    const changeBtn = findAll(
      app,
      (el) => el.localName === 'button' && el.textContent === '更换头像',
    )[0];
    const fileInput = findAll(app, (el) => el.localName === 'input' && el.type === 'file')[0];
    fileInput.files = [{ type: 'image/png', size: 1000 }];
    fileInput.listeners.change[0]();
    await waitFor(() => uploads === 1, 'avatar upload error response');
    await waitFor(() => {
      const infoCard = findAll(app, (el) => el.className === 'card account-info-card')[0];
      const errBox = findAll(infoCard, (el) => el.className.includes('form-error'))[0];
      return errBox && !errBox.hidden && errBox.textContent.includes('头像图片格式无效或已损坏');
    }, 'avatar upload error rendered');

    expect(findAll(body, (el) => el.className === 'avatar-img')).toHaveLength(3);
    expect(
      findAll(body, (el) => el.className === 'avatar-img').every(
        (img) => img.getAttribute('src') === '/api/account/me/avatar?v=2',
      ),
    ).toBe(true);
    expect(changeBtn.disabled).toBe(false);
    expect(findAll(app, (el) => el.className.includes('avatar-reset-btn'))[0].hidden).toBe(false);
  });

  test('恢复默认：确认后 DELETE、隐藏恢复默认并回到首字母圆块；取消不请求', async () => {
    const confirms = [];
    const deletes = [];
    const page = await bootDashboard({
      initialRequests: [],
      initialAvatarVersion: 3,
      initialHasAvatar: true,
      onConfirm: () => {
        confirms.push('confirm');
        return true;
      },
      onAvatarReset: async (call) => {
        deletes.push(call);
        return { status: 200, body: { ok: true, avatarVersion: 4 } };
      },
    });
    const { app, body, serverState } = page;
    const resetBtn = findAll(app, (el) => el.className.includes('avatar-reset-btn'))[0];
    resetBtn.listeners.click[0]();
    await waitFor(() => deletes.length === 1, 'avatar delete request');
    await waitFor(
      () => findAll(body, (el) => el.className.includes('avatar-fallback')).length === 3,
      'avatar fallback after reset',
    );
    expect(confirms).toHaveLength(1);
    expect(deletes[0]).toEqual({ url: '/api/account/me/avatar', method: 'DELETE' });
    expect(serverState.avatarVersion).toBe(4);
    expect(serverState.avatarPresent).toBe(false);
    expect(findAll(body, (el) => el.className === 'avatar-img')).toHaveLength(0);
    expect(findAll(app, (el) => el.className === 'notice ok')[0].textContent).toBe(
      '已恢复默认头像。',
    );
    expect(findAll(app, (el) => el.className.includes('avatar-reset-btn'))[0].hidden).toBe(true);

    // 取消确认不发 DELETE
    const cancels = [];
    const page2 = await bootDashboard({
      initialRequests: [],
      initialAvatarVersion: 3,
      initialHasAvatar: true,
      onConfirm: () => {
        cancels.push('cancel');
        return false;
      },
      onAvatarReset: async (call) => {
        deletes.push(call);
        return { status: 200, body: { ok: true, avatarVersion: 4 } };
      },
    });
    const reset2 = findAll(page2.app, (el) => el.className.includes('avatar-reset-btn'))[0];
    reset2.listeners.click[0]();
    await new Promise((resolve) => setImmediate(resolve));
    expect(cancels).toHaveLength(1);
    expect(deletes).toHaveLength(1);
    expect(findAll(page2.body, (el) => el.className === 'avatar-img')).toHaveLength(3);

    // 恢复默认后重新加载：版本号仍递增，但 hasAvatar=false 时不应请求头像图片
    const page3 = await bootDashboard({
      initialRequests: [],
      initialAvatarVersion: 4,
      initialHasAvatar: false,
    });
    expect(findAll(page3.body, (el) => el.className === 'avatar-img')).toHaveLength(0);
    expect(findAll(page3.body, (el) => el.className.includes('avatar-fallback'))).toHaveLength(3);
    expect(findAll(page3.app, (el) => el.className.includes('avatar-reset-btn'))[0].hidden).toBe(
      true,
    );
    expect(page3.fetchCalls.some((c) => c.url.includes('/me/avatar'))).toBe(false);
  });

  test('无 createImageBitmap 时回退 FileReader + Image；非法类型与超大文件直接拒绝', async () => {
    const uploads = [];
    const canvases = [];
    let imageSrc = '';
    class FakeFileReader {
      readAsDataURL() {
        this.result = 'data:image/png;base64,' + Buffer.from('png-bytes').toString('base64');
        if (this.onload) this.onload();
      }
    }
    class FakeImage {
      constructor() {
        this.naturalWidth = 300;
        this.naturalHeight = 500;
      }
      set src(value) {
        imageSrc = String(value);
        if (typeof this.onload === 'function') this.onload();
      }
      get src() {
        return imageSrc;
      }
    }
    const page = await bootDashboard({
      initialRequests: [],
      onAvatarUpload: async (call) => {
        uploads.push(call);
        return { status: 200, body: { ok: true, avatarVersion: 1, mime: call.body.mime, size: 9 } };
      },
      avatarEncode: (canvas, mime, quality) => {
        canvases.push({ canvas, mime, quality });
        return 'data:image/jpeg;base64,' + Buffer.from('fallback-jpeg').toString('base64');
      },
      extraGlobals: { FileReader: FakeFileReader, Image: FakeImage },
    });
    const { app } = page;
    const fileInput = findAll(app, (el) => el.localName === 'input' && el.type === 'file')[0];

    fileInput.files = [{ type: 'image/webp', size: 1000 }];
    fileInput.listeners.change[0]();
    await waitFor(() => uploads.length === 1, 'FileReader fallback upload');
    expect(imageSrc.startsWith('data:image/png;base64,')).toBe(true);
    expect(canvases).toHaveLength(1);
    const drawArgs = canvases[0].canvas.drawCalls[0];
    expect(drawArgs.slice(1)).toEqual([0, 100, 300, 300, 0, 0, 256, 256]);

    // 非白名单类型直接拒绝，不发起上传
    await waitFor(
      () => findAll(page.body, (el) => el.className === 'avatar-img').length === 3,
      're-render after upload',
    );
    const fileInput2 = findAll(app, (el) => el.localName === 'input' && el.type === 'file')[0];
    fileInput2.files = [{ type: 'image/gif', size: 100 }];
    fileInput2.listeners.change[0]();
    await waitFor(
      () => app.textContent.includes('仅支持 JPG、PNG 或 WebP 图片。'),
      'invalid avatar type',
    );
    expect(uploads).toHaveLength(1);

    const fileInput3 = findAll(app, (el) => el.localName === 'input' && el.type === 'file')[0];
    fileInput3.files = [{ type: 'image/jpeg', size: 10 * 1024 * 1024 + 1 }];
    fileInput3.listeners.change[0]();
    await waitFor(() => app.textContent.includes('所选图片超过 10MB'), 'avatar file too large');
    expect(uploads).toHaveLength(1);
  });
});

describe('设备状态上报频率自定义与立即刷新（网页个人中心）', () => {
  test('展示当前上报频率（默认 1 分钟），立即刷新原地更新快照且不清空改密与备注草稿', async () => {
    const { app, body, fetchCalls } = await bootDashboard({
      initialRequests: [],
      initialDevices: [
        {
          addressCode: 'DEVADDRESSCODE0001',
          displayName: '小米15',
          boundAt: 1700000000000,
          role: 'owner',
          statusVisible: true,
          reportIntervalSec: 60,
          status: {
            updatedAt: 1798305000000,
            data: { batteryLevel: 80, capturedAtMs: 1798305000000 },
          },
        },
      ],
    });

    const intervalInput = findAll(body, (el) => el.className === 'snapshot-report-input')[0];
    const unitSelect = findAll(body, (el) => el.className === 'snapshot-report-unit')[0];
    expect(intervalInput.value).toBe('1');
    expect(unitSelect.value).toBe('min');

    // 在改密框与备注框填草稿，验证刷新后不被整页 render 冲掉
    const pwdFieldInputs = findAll(
      body,
      (el) => el.localName === 'input' && el.type === 'password',
    );
    const draftPw = pwdFieldInputs[1];
    draftPw.value = 'DraftPass123';
    const aliasInput = findAll(
      body,
      (el) => el.getAttribute && el.getAttribute('maxlength') === '40',
    )[0];
    aliasInput.value = '还没保存的备注';

    const refreshBtn = findAll(
      body,
      (el) => el.dataset && el.dataset.action === 'refresh-snapshot',
    )[0];
    expect(refreshBtn).toBeTruthy();
    expect(refreshBtn.textContent).toBe('立即刷新');
    await refreshBtn.listeners.click[0]();
    await waitFor(
      () =>
        refreshBtn.disabled === false &&
        findAll(body, (el) => el.className === 'snapshot-feedback notice ok')[0].hidden === false,
      'refresh done',
    );

    expect(draftPw.value).toBe('DraftPass123');
    expect(aliasInput.value).toBe('还没保存的备注');
    const getDeviceCalls = fetchCalls.filter(
      (c) => c.url.startsWith('/api/account/devices') && c.method === 'GET',
    );
    expect(getDeviceCalls.length).toBeGreaterThanOrEqual(2);
  });

  test('点击立即刷新拉取新上报数据并更新电量与「更新于」行，英文界面同样生效', async () => {
    let bump = false;
    const { body, langToggle } = await bootDashboard({
      initialRequests: [],
      initialDevices: [
        {
          addressCode: 'DEVADDRESSCODE0001',
          displayName: 'PhoneA',
          boundAt: 1700000000000,
          role: 'owner',
          statusVisible: true,
          reportIntervalSec: 300,
          status: {
            updatedAt: 1798305000000,
            data: { batteryLevel: 50, capturedAtMs: 1798305000000 },
          },
        },
      ],
      onRefreshDevices: async (st) => {
        if (bump) {
          st.devices[0].status = {
            updatedAt: Date.now(),
            data: { batteryLevel: 93, capturedAtMs: Date.now() },
          };
          st.devices[0].reportIntervalSec = 600;
        }
      },
    });
    const initialSnap = findAll(body, (el) => el.className === 'snapshot')[0];
    expect(initialSnap.textContent).toContain('50%');

    bump = true;
    const refreshBtn = findAll(
      body,
      (el) => el.dataset && el.dataset.action === 'refresh-snapshot',
    )[0];
    await refreshBtn.listeners.click[0]();
    await waitFor(
      () => findAll(body, (el) => el.className === 'snapshot')[0].textContent.includes('93%'),
      'new battery',
    );
    const snapText = findAll(body, (el) => el.className === 'snapshot')[0].textContent;
    expect(snapText).toContain('更新于');
    // 用户输入了一半未保存的频率值时，后台刷新不覆盖正在输入的数字
    const intervalInput = findAll(body, (el) => el.className === 'snapshot-report-input')[0];
    intervalInput.value = '45';
    await intervalInput.listeners.input[0]();
    await refreshBtn.listeners.click[0]();
    await waitFor(
      () =>
        findAll(body, (el) => el.className === 'snapshot-feedback notice ok')[0].hidden === false,
      'second refresh',
    );
    expect(intervalInput.value).toBe('45');

    // 切英文界面验证英文标签与提示
    await langToggle.listeners.click[0]();
    await waitFor(
      () =>
        findAll(body, (el) => el.dataset && el.dataset.action === 'refresh-snapshot').length > 0 &&
        findAll(body, (el) => el.dataset.action === 'refresh-snapshot')[0].textContent ===
          'Refresh now',
      'en refresh btn',
    );
    expect(findAll(body, (el) => el.className === 'snapshot-report-label')[0].textContent).toBe(
      'Report interval',
    );
  });

  test('自定义上报频率：分钟/秒换算提交到服务端，越界值本地拦截不发请求并给中英错误提示', async () => {
    const { body, langToggle, fetchCalls } = await bootDashboard({ initialRequests: [] });

    const getForm = () => findAll(body, (el) => el.className === 'snapshot-report-bar')[0];
    const getInput = () => findAll(body, (el) => el.className === 'snapshot-report-input')[0];
    const getUnit = () => findAll(body, (el) => el.className === 'snapshot-report-unit')[0];

    // 提交 30 秒
    getInput().value = '30';
    getUnit().value = 'sec';
    await getForm().listeners.submit[0]({ preventDefault: () => {} });
    await waitFor(
      () =>
        findAll(body, (el) => el.className === 'snapshot-feedback notice ok')[0].hidden === false,
      'save 30s',
    );
    let patchCalls = fetchCalls.filter(
      (c) => c.method === 'PATCH' && c.url.endsWith('/report-interval'),
    );
    expect(patchCalls).toHaveLength(1);
    expect(JSON.parse(patchCalls[0].body)).toEqual({ reportIntervalSec: 30 });

    // 输入 2.5 分钟 -> 150 秒（非整分钟显示成秒）
    getInput().value = '2.5';
    getUnit().value = 'min';
    await getForm().listeners.submit[0]({ preventDefault: () => {} });
    await waitFor(
      () =>
        fetchCalls.filter((c) => c.method === 'PATCH' && c.url.endsWith('/report-interval'))
          .length === 2,
      'save 2.5m',
    );
    patchCalls = fetchCalls.filter(
      (c) => c.method === 'PATCH' && c.url.endsWith('/report-interval'),
    );
    expect(JSON.parse(patchCalls[1].body)).toEqual({ reportIntervalSec: 150 });

    // 越界：10 秒拦截、不发 PATCH，界面显示中文错误
    getInput().value = '10';
    getUnit().value = 'sec';
    await getForm().listeners.submit[0]({ preventDefault: () => {} });
    expect(
      fetchCalls.filter((c) => c.method === 'PATCH' && c.url.endsWith('/report-interval')),
    ).toHaveLength(2);
    const errBoxZh = findAll(
      body,
      (el) =>
        el.className === 'form-error notice error' &&
        !el.hidden &&
        el.textContent.includes('30 到 3600'),
    )[0];
    expect(errBoxZh).toBeTruthy();

    // 切英文再触发 500 分钟越界 -> 英文提示
    await langToggle.listeners.click[0]();
    await waitFor(
      () => findAll(body, (el) => el.className === 'snapshot-report-bar').length > 0,
      'en form',
    );
    findAll(body, (el) => el.className === 'snapshot-report-input')[0].value = '500';
    findAll(body, (el) => el.className === 'snapshot-report-unit')[0].value = 'min';
    await findAll(body, (el) => el.className === 'snapshot-report-bar')[0].listeners.submit[0]({
      preventDefault: () => {},
    });
    const errBoxEn = findAll(
      body,
      (el) =>
        el.className === 'form-error notice error' &&
        !el.hidden &&
        el.textContent.includes('between 30 and 3600'),
    )[0];
    expect(errBoxEn).toBeTruthy();
    expect(
      fetchCalls.filter((c) => c.method === 'PATCH' && c.url.endsWith('/report-interval')),
    ).toHaveLength(2);
  });
});

describe('网页只读收信：解锁有效期可调、剩余有效期/到期时间与立即刷新', () => {
  const archiveItem = (id, title) => ({
    id,
    archiveId: id,
    title,
    body: '正文-' + id,
    appName: '微信',
    packageName: 'com.tencent.mm',
    deviceName: '手机A',
    postedAt: 1798300000000,
    receivedAt: 1798300000000,
  });

  test('纯函数：解锁有效期限定 5 分钟–24 小时、剩余有效期格式与中英文案齐全', () => {
    const src = fs.readFileSync(ACCOUNT_JS, 'utf8');
    const parts = [
      'const ARCHIVE_TTL_MIN_MINUTES = 5;',
      'const ARCHIVE_TTL_MAX_MINUTES = 24 * 60;',
      extractFunctionSource(src, 'archiveTtlToMinutes'),
      extractFunctionSource(src, 'formatArchiveRemaining'),
      '({ archiveTtlToMinutes, formatArchiveRemaining })',
    ];
    const { archiveTtlToMinutes, formatArchiveRemaining } = vm.runInNewContext(parts.join('\n'));
    expect(archiveTtlToMinutes('5', 'min')).toBe(5);
    expect(archiveTtlToMinutes('15', 'min')).toBe(15);
    expect(archiveTtlToMinutes('1440', 'min')).toBe(1440);
    expect(archiveTtlToMinutes('24', 'hour')).toBe(1440);
    expect(archiveTtlToMinutes('2', 'hour')).toBe(120);
    expect(archiveTtlToMinutes('4', 'min')).toBeNull();
    expect(archiveTtlToMinutes('1441', 'min')).toBeNull();
    expect(archiveTtlToMinutes('25', 'hour')).toBeNull();
    expect(archiveTtlToMinutes('1.5', 'hour')).toBeNull();
    expect(archiveTtlToMinutes('', 'min')).toBeNull();
    expect(archiveTtlToMinutes('abc', 'min')).toBeNull();
    expect(formatArchiveRemaining(15 * 60 * 1000)).toBe('15:00');
    expect(formatArchiveRemaining(59 * 60 * 1000 + 59000)).toBe('59:59');
    expect(formatArchiveRemaining(60 * 60 * 1000)).toBe('1:00:00');
    expect(formatArchiveRemaining(24 * 60 * 60 * 1000 - 1000)).toBe('23:59:59');
    expect(formatArchiveRemaining(-5)).toBe('00:00');

    const i18n = vm.runInNewContext('(' + extractBalancedLiteral(src, 'const I18N =') + ')');
    expect(Object.keys(i18n.en).sort()).toEqual(Object.keys(i18n.zh).sort());
    for (const key of [
      'archiveTimeLeftLabel',
      'archiveExpiresAtLabel',
      'archiveUnlockedNotice',
      'archiveUnlockExpired',
      'archiveTtlLabel',
      'archiveTtlHint',
      'archiveRefreshedCount',
      'archiveRefreshedEmpty',
      'archiveTtlUnitMin',
      'archiveTtlUnitHour',
    ]) {
      expect(i18n.zh[key]).toBeTruthy();
      expect(i18n.en[key]).toBeTruthy();
    }
    expect(i18n.zh.archiveLockedHint).toContain('5 分钟至 24 小时');
    expect(i18n.zh.archiveLockedHint).not.toContain('15 分钟');
    expect(i18n.en.archiveLockedHint).not.toContain('15 minutes');
    expect(i18n.zh.archiveUnlocked).toBe('已解锁');
    expect(i18n.en.archiveUnlocked).toBe('Unlocked');
  });

  test('未解锁时默认有效期 15 分钟：越界本地拦截不发请求；选择 2 小时提交 ttlMinutes=120 并记住偏好，解锁后显示剩余有效期与到期时间', async () => {
    const { body, fetchCalls, storage } = await bootDashboard({
      initialRequests: [],
      totpEnabled: true,
    });
    const ttlInput = findAll(body, (el) => el.className === 'archive-ttl-input')[0];
    const ttlUnit = findAll(body, (el) => el.className === 'archive-ttl-unit')[0];
    expect(ttlInput.value).toBe('15');
    expect(ttlUnit.value).toBe('min');
    expect(body.textContent).toContain('5 分钟至 24 小时');

    // 4 分钟低于下限 → 本地拦截，不发解锁请求
    ttlInput.value = '4';
    ttlInput.listeners.input[0]();
    const emailCode = findAll(body, (el) => el.name === 'archiveEmailCode')[0];
    emailCode.value = '123456';
    const emailForm = findAll(body, (el) => el.className === 'archive-email-form')[0];
    await emailForm.listeners.submit[0]({ preventDefault: () => {} });
    expect(fetchCalls.filter((c) => c.url.startsWith('/api/account/archive/unlock'))).toHaveLength(
      0,
    );
    expect(
      findAll(
        body,
        (el) =>
          el.className === 'form-error notice error' &&
          !el.hidden &&
          el.textContent.includes('5 到 1440'),
      )[0],
    ).toBeTruthy();

    // 改成 2 小时 → 解锁请求带 ttlMinutes=120
    ttlInput.value = '2';
    ttlUnit.value = 'hour';
    ttlUnit.listeners.change[0]();
    await emailForm.listeners.submit[0]({ preventDefault: () => {} });
    await waitFor(
      () => findAll(body, (el) => el.className === 'badge ok' && el.textContent === '已解锁')[0],
      'unlocked archive card',
    );
    const unlockCalls = fetchCalls.filter((c) => c.url.startsWith('/api/account/archive/unlock'));
    expect(unlockCalls).toHaveLength(1);
    expect(JSON.parse(unlockCalls[0].body)).toEqual({
      method: 'email',
      code: '123456',
      ttlMinutes: 120,
    });
    expect(storage.getItem('fn_archive_unlock_ttl')).toBe('{"value":"2","unit":"hour"}');
    const remaining = findAll(body, (el) => el.className === 'archive-remaining')[0];
    expect(remaining.textContent).toMatch(/^(2:00:00|1:59:5\d)$/);
    const expiresEl = findAll(body, (el) => el.className === 'archive-expires-at')[0];
    expect(expiresEl.textContent).not.toBe('—');
    expect(expiresEl.textContent).toMatch(/\d{1,2}:\d{2}/);
    const refreshBtn = findAll(
      body,
      (el) => el.dataset && el.dataset.action === 'refresh-archive',
    )[0];
    expect(refreshBtn.textContent).toBe('立即刷新');

    // 重新锁定后回到解锁表单，并沿用记住的 2 小时
    const lockBtn = findAll(body, (el) => el.type === 'button' && el.textContent === '重新锁定')[0];
    await lockBtn.listeners.click[0]();
    await waitFor(
      () => findAll(body, (el) => el.className === 'archive-ttl-input').length > 0,
      'locked again',
    );
    expect(findAll(body, (el) => el.className === 'archive-ttl-input')[0].value).toBe('2');
    expect(findAll(body, (el) => el.className === 'archive-ttl-unit')[0].value).toBe('hour');
  });

  test('已解锁卡片展示剩余有效期、到期时间与立即刷新：刷新原地更新列表不清空草稿，英文界面标签同步', async () => {
    let bump = false;
    const expiresAt = Date.now() + 15 * 60 * 1000;
    const { body, fetchCalls, langToggle } = await bootDashboard({
      initialRequests: [],
      initialArchive: { unlocked: true, expiresAt, items: [] },
      onRefreshArchive: async (st) => {
        if (bump) st.items = [archiveItem('a-new', '新归档')];
      },
    });
    const remaining = findAll(body, (el) => el.className === 'archive-remaining')[0];
    expect(remaining.textContent).toBe('15:00');
    expect(body.textContent).toContain('暂无归档记录。');
    expect(body.textContent).toContain('剩余解锁有效期');
    expect(body.textContent).toContain('到期时间');
    const expiresEl = findAll(body, (el) => el.className === 'archive-expires-at')[0];
    expect(expiresEl.textContent).not.toBe('—');

    // 在改密框留下草稿，立即刷新不得整页 render 清空它
    const pwdInputs = findAll(body, (el) => el.localName === 'input' && el.type === 'password');
    const draftPw = pwdInputs[1];
    draftPw.value = 'DraftPass123';

    bump = true;
    const refreshBtn = findAll(
      body,
      (el) => el.dataset && el.dataset.action === 'refresh-archive',
    )[0];
    await refreshBtn.listeners.click[0]();
    await waitFor(
      () =>
        findAll(body, (el) => el.className === 'notice ok archive-feedback')[0].hidden === false,
      'archive refreshed',
    );
    const feedback = findAll(body, (el) => el.className === 'notice ok archive-feedback')[0];
    expect(feedback.textContent).toBe('已刷新，共 1 条归档。');
    expect(body.textContent).toContain('新归档');
    expect(draftPw.value).toBe('DraftPass123');
    expect(findAll(body, (el) => el.className === 'archive-item')).toHaveLength(1);
    expect(
      fetchCalls.filter((c) => c.url.startsWith('/api/account/archive/status')).length,
    ).toBeGreaterThanOrEqual(2);
    expect(
      fetchCalls.filter((c) => c.url.startsWith('/api/account/archive?limit=50')).length,
    ).toBeGreaterThanOrEqual(2);

    // 切英文界面验证英文标签与按钮
    await langToggle.listeners.click[0]();
    await waitFor(
      () =>
        findAll(body, (el) => el.dataset && el.dataset.action === 'refresh-archive').length > 0 &&
        findAll(body, (el) => el.dataset.action === 'refresh-archive')[0].textContent ===
          'Refresh now',
      'en archive controls',
    );
    expect(body.textContent).toContain('Unlock time left');
    expect(body.textContent).toContain('Expires at');
    let archiveCard = findAll(body, (el) => el.className === 'archive-remaining')[0].parentNode;
    while (archiveCard && archiveCard.className !== 'card') archiveCard = archiveCard.parentNode;
    expect(archiveCard).toBeTruthy();
    expect(findAll(archiveCard, (el) => el.className === 'badge ok')[0].textContent).toBe(
      'Unlocked',
    );
  });

  test('剩余解锁有效期每秒递减；到期后自动重拉状态回到锁定态并提示重新解锁', async () => {
    const intervals = [];
    let fakeNow = 1800000000000;
    let expireNow = false;
    class FakeDate extends Date {
      constructor(...args) {
        if (args.length === 0) super(fakeNow);
        else super(...args);
      }
      static now() {
        return fakeNow;
      }
    }
    const { body } = await bootDashboard({
      initialRequests: [],
      initialArchive: {
        unlocked: true,
        expiresAt: fakeNow + 65 * 1000,
        items: [],
        serverTime: fakeNow,
      },
      onArchiveStatus: async (st) => {
        if (expireNow) {
          st.unlocked = false;
          st.expiresAt = null;
        }
      },
      extraGlobals: {
        Date: FakeDate,
        setInterval: (fn, ms) => {
          const t = { fn, ms, cleared: false };
          intervals.push(t);
          return t;
        },
        clearInterval: (t) => {
          if (t && typeof t === 'object') t.cleared = true;
        },
      },
    });
    const remaining = () => findAll(body, (el) => el.className === 'archive-remaining')[0];
    expect(remaining().textContent).toBe('01:05');
    expect(intervals).toHaveLength(1);
    expect(intervals[0].ms).toBe(1000);

    fakeNow += 2000;
    intervals[0].fn();
    expect(remaining().textContent).toBe('01:03');

    fakeNow += 64 * 1000;
    expireNow = true;
    intervals[0].fn();
    await waitFor(
      () => body.textContent.includes('解锁已过期，请重新验证解锁。'),
      'archive expired notice',
    );
    expect(intervals[0].cleared).toBe(true);
    expect(findAll(body, (el) => el.className === 'archive-ttl-input').length).toBe(1);
    expect(findAll(body, (el) => el.className === 'archive-remaining').length).toBe(0);
  });
});

describe('官网个人中心二步验证·找回恢复码', () => {
  const newCodes = [
    'AAAAA-BBBBB',
    'CCCCC-DDDDD',
    'EEEEE-FFFFF',
    'GGGGG-HHHHH',
    'IIIII-JJJJJ',
    'KKKKK-LLLLL',
    'MMMMM-NNNNN',
    'OOOOO-PPPPP',
  ];

  test('已开启 TOTP 时提供找回恢复码表单：用当前 6 位动态码重发 8 枚并展示一次性恢复码框，错误动态码本地化报错，英文标签同步', async () => {
    let seen = null;
    let fail = false;
    const { body, fetchCalls, langToggle } = await bootDashboard({
      initialRequests: [],
      totpEnabled: true,
      onRecoverCodes: async (parsed) => {
        seen = parsed;
        if (fail) return { status: 400, body: { ok: false, error: 'invalid_2fa_code' } };
        return { status: 200, body: { ok: true, recoveryCodes: newCodes } };
      },
    });
    const recoverForm = findAll(body, (el) => el.className === 'totp-recover-form')[0];
    expect(recoverForm).toBeTruthy();
    const recoverInput = findAll(body, (el) => el.name === 'totpRecoveryCode')[0];
    expect(recoverInput).toBeTruthy();
    expect(body.textContent).toContain('找回恢复码');
    expect(body.textContent).toContain('重新生成 8 枚新恢复码');
    // 原有关闭二步验证表单仍在
    expect(
      findAll(body, (el) => el.localName === 'button' && el.textContent === '关闭二步验证').length,
    ).toBe(1);

    // 错误动态码：服务端拒绝并显示本地化错误，不出现恢复码框
    fail = true;
    recoverInput.value = '000000';
    await recoverForm.listeners.submit[0]({ preventDefault: () => {} });
    expect(seen).toEqual({ code: '000000' });
    expect(
      findAll(
        body,
        (el) =>
          el.className === 'form-error notice error' &&
          !el.hidden &&
          el.textContent.includes('不正确'),
      )[0],
    ).toBeTruthy();
    expect(findAll(body, (el) => el.className === 'recovery-box')).toHaveLength(0);

    // 正确动态码：重发 8 枚恢复码，顶部出现一次性恢复码框与复制/已保存按钮
    fail = false;
    recoverInput.value = '123456';
    await recoverForm.listeners.submit[0]({ preventDefault: () => {} });
    await waitFor(
      () => findAll(body, (el) => el.className === 'recovery-box').length === 1,
      'recovery box after regenerate',
    );
    expect(seen).toEqual({ code: '123456' });
    const box = findAll(body, (el) => el.className === 'recovery-box')[0];
    const codeEls = findAll(box, (el) => el.localName === 'code');
    expect(codeEls).toHaveLength(8);
    expect(codeEls[0].textContent).toBe(newCodes[0]);
    expect(box.textContent).toContain('请立即保存恢复码');
    expect(body.textContent).toContain('恢复码已重新生成，请立即保存。');
    expect(findAll(body, (el) => el.name === 'totpRecoveryCode')).toHaveLength(1);
    expect(
      fetchCalls.filter((c) => c.url.startsWith('/api/account/totp/recovery-codes/regenerate')),
    ).toHaveLength(2);

    // 切英文后表单标签与提示同步
    await langToggle.listeners.click[0]();
    await waitFor(
      () => findAll(body, (el) => el.textContent === 'Recover recovery codes').length > 0,
      'en recovery form',
    );
    expect(body.textContent).toContain('Authenticator code (6 digits)');
    expect(
      findAll(
        body,
        (el) => el.localName === 'button' && el.textContent === 'Recover recovery codes',
      ).length,
    ).toBe(1);
  });
});
