'use strict';

// 首页「English / 中文」切换按钮真实点击回归测试。
// 背景（2026-12-27）：首页重构把按钮上的 onclick="window._i18n.toggleLang()" 删掉了，
// 而 i18n.js 只导出 toggleLang 却没绑 click 事件，导致右上角点「English」完全无反应。
// 本测试不依赖 jsdom，用 Node 内置 vm + 最小 DOM 桩同时跑真实的 account-entry.js 与 i18n.js，
// 对按钮派发 click 事件，验证正文、按钮文案、账号入口标签、<html lang> 与 localStorage 双向切换。

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const PUBLIC_DIR = path.join(__dirname, '..', 'public');
const INDEX_HTML = fs.readFileSync(path.join(PUBLIC_DIR, 'index.html'), 'utf8');
const I18N_SRC = fs.readFileSync(path.join(PUBLIC_DIR, 'i18n.js'), 'utf8');
const ACCOUNT_ENTRY_SRC = fs.readFileSync(path.join(PUBLIC_DIR, 'account-entry.js'), 'utf8');

class FakeNode {
  constructor() {
    this.parentNode = null;
    this.listeners = {};
  }

  addEventListener(type, fn) {
    (this.listeners[type] || (this.listeners[type] = [])).push(fn);
  }

  dispatch(type) {
    for (const fn of this.listeners[type] || []) {
      fn({ type, target: this });
    }
  }
}

class FakeText extends FakeNode {
  constructor(text) {
    super();
    this.nodeType = 3;
    this.nodeValue = String(text);
  }

  get textContent() {
    return this.nodeValue;
  }

  set textContent(v) {
    this.nodeValue = String(v);
  }
}

function makeElement(tag, observers) {
  const el = new FakeNode();
  el.tagName = String(tag).toUpperCase();
  el.nodeType = 1;
  el.childNodes = [];
  el.attributes = {};
  el.id = '';
  el.disabled = false;
  el.className = '';

  el.appendChild = (child) => {
    child.parentNode = el;
    el.childNodes.push(child);
    return child;
  };
  el.appendText = (text) => el.appendChild(new FakeText(text));

  Object.defineProperty(el, 'textContent', {
    get() {
      return el.childNodes.map((c) => c.textContent).join('');
    },
    set(v) {
      for (const c of el.childNodes) c.parentNode = null;
      el.childNodes = [];
      if (v !== '' && v !== null && v !== undefined) {
        el.appendChild(new FakeText(v));
      }
    },
  });

  Object.defineProperty(el, 'lang', {
    get() {
      return el.attributes.lang || '';
    },
    set(v) {
      el.attributes.lang = String(v);
      notifyLangObservers();
    },
  });

  function notifyLangObservers() {
    if (!observers) return;
    queueMicrotask(() => {
      for (const o of observers) {
        if (
          o.target === el &&
          (!o.options.attributeFilter || o.options.attributeFilter.includes('lang'))
        ) {
          o.callback([]);
        }
      }
    });
  }

  el.setAttribute = (name, val) => {
    el.attributes[name] = String(val);
    if (name === 'id') el.id = String(val);
    if (name === 'lang') notifyLangObservers();
  };
  el.getAttribute = (name) =>
    Object.prototype.hasOwnProperty.call(el.attributes, name) ? el.attributes[name] : null;
  el.hasAttribute = (name) => Object.prototype.hasOwnProperty.call(el.attributes, name);
  el.click = () => {
    if (!el.disabled) el.dispatch('click');
  };
  return el;
}

function collectTextNodes(node, out) {
  if (node.nodeType === 3) out.push(node);
  for (const c of node.childNodes || []) collectTextNodes(c, out);
  return out;
}

function collectElements(node, out) {
  if (node.nodeType === 1) out.push(node);
  for (const c of node.childNodes || []) collectElements(c, out);
  return out;
}

// 从 index.html 真实 <button ... id="langToggle" ...> 标签读取属性，避免测试桩与页面结构脱节。
function extractLangToggleTag() {
  const m = INDEX_HTML.match(/<button\b[^>]*\bid="langToggle"[^>]*>([\s\S]*?)<\/button>/);
  if (!m) throw new Error('index.html 里找不到 id="langToggle" 的按钮');
  return { tag: m[0], innerText: m[1].trim() };
}

function createHarness({
  savedLang = null,
  storageThrows = false,
  hostname = 'notice.fnthink.com',
} = {}) {
  const observers = [];
  const store = new Map();
  if (savedLang) store.set('lang', savedLang);

  const docListeners = {};
  const html = makeElement('html', observers);
  const body = makeElement('body', observers);
  const head = makeElement('head', observers);
  html.appendChild(head);
  html.appendChild(body);

  const metaDesc = makeElement('meta', observers);
  metaDesc.setAttribute('name', 'description');
  metaDesc.setAttribute('content', '原始描述');
  head.appendChild(metaDesc);

  const h1 = makeElement('h1', observers);
  h1.appendText('让每条通知，');
  h1.appendChild(makeElement('br', observers));
  const span = makeElement('span', observers);
  span.appendText('抵达每个平台');
  h1.appendChild(span);
  body.appendChild(h1);

  const nav = makeElement('nav', observers);
  for (const t of ['功能', '幻念推送', '远程控制', '工作原理']) {
    const a = makeElement('a', observers);
    a.appendText(t);
    nav.appendChild(a);
  }
  body.appendChild(nav);

  const btnTag = extractLangToggleTag();
  const langBtn = makeElement('button', observers);
  langBtn.setAttribute('id', 'langToggle');
  langBtn.setAttribute('type', 'button');
  langBtn.id = 'langToggle';
  const inlineOnclick = /onclick="([^"]+)"/.exec(btnTag.tag);
  if (inlineOnclick) {
    langBtn.addEventListener('click', () => vm.runInContext(inlineOnclick[1], context));
  }
  langBtn.appendText(btnTag.innerText);
  body.appendChild(langBtn);

  const accountNavLabel = makeElement('span', observers);
  accountNavLabel.id = 'accountNavLabel';
  accountNavLabel.appendText('账号登录');
  body.appendChild(accountNavLabel);

  const accountMobileLink = makeElement('a', observers);
  accountMobileLink.id = 'accountMobileLink';
  accountMobileLink.appendText('账号登录');
  body.appendChild(accountMobileLink);

  const accountFootLink = makeElement('a', observers);
  accountFootLink.id = 'accountFootLink';
  accountFootLink.appendText('账号登录');
  body.appendChild(accountFootLink);

  // 放在 <script> 里的中文不应被翻译
  const scriptEl = makeElement('script', observers);
  scriptEl.appendText('var x = "中文脚本内容";');
  body.appendChild(scriptEl);

  const byId = {
    langToggle: langBtn,
    accountNavLabel,
    accountMobileLink,
    accountFootLink,
  };

  const localStorage = {
    getItem(k) {
      if (storageThrows) throw new Error('SecurityError: storage blocked');
      return store.has(k) ? store.get(k) : null;
    },
    setItem(k, v) {
      if (storageThrows) throw new Error('SecurityError: storage blocked');
      store.set(k, String(v));
    },
  };

  class MutationObserver {
    constructor(cb) {
      this.callback = cb;
      this.target = null;
      this.options = {};
    }
    observe(target, options) {
      this.target = target;
      this.options = options || {};
      observers.push(this);
    }
  }

  const documentObj = {
    body,
    head,
    documentElement: html,
    readyState: 'interactive',
    getElementById(id) {
      return byId[id] || null;
    },
    createTreeWalker(root) {
      const nodes = collectTextNodes(root, []);
      let idx = 0;
      return {
        nextNode() {
          return idx < nodes.length ? nodes[idx++] : null;
        },
      };
    },
    querySelectorAll(selector) {
      const attrs = [...selector.matchAll(/\[([a-zA-Z-]+)\]/g)].map((m) => m[1]);
      if (attrs.length === 0) return [];
      return collectElements(body, []).filter((el) => attrs.some((a) => el.hasAttribute(a)));
    },
    querySelector(selector) {
      if (selector === 'meta[name="description"]') return metaDesc;
      return null;
    },
    addEventListener(type, fn) {
      (docListeners[type] || (docListeners[type] = [])).push(fn);
    },
  };

  const sandbox = {
    console,
    localStorage,
    MutationObserver,
    queueMicrotask,
    NodeFilter: { SHOW_TEXT: 4 },
    document: documentObj,
    location: { hostname, href: `https://${hostname}/` },
    fetch: () => Promise.resolve({ ok: false }),
    setTimeout,
    clearTimeout,
  };
  sandbox.window = sandbox;
  const context = vm.createContext(sandbox);

  return {
    context,
    btn: langBtn,
    h1,
    nav,
    span,
    accountNavLabel,
    accountMobileLink,
    accountFootLink,
    scriptEl,
    metaDesc,
    html,
    store,
    runDomContentLoaded() {
      for (const fn of docListeners.DOMContentLoaded || []) fn();
    },
  };
}

const flushMicrotasks = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('首页语言切换按钮点击行为', () => {
  test('index.html 保留落地页守卫要求的 data-i18n 导航标记，脚本不依赖它们切语言', () => {
    expect(INDEX_HTML).toContain('<a href="#fnthink" data-i18n="nav.fnthink">');
    expect(INDEX_HTML).toContain('<a href="#remote" data-i18n="nav.remote">');
  });

  test('点击 English 切到英文，再点一次完整还原中文（含账号入口标签与脚本隔离）', async () => {
    const h = createHarness();
    // 页面真实加载顺序：account-entry.js 在前，i18n.js 在后
    vm.runInContext(ACCOUNT_ENTRY_SRC, h.context);
    vm.runInContext(I18N_SRC, h.context);
    h.runDomContentLoaded();
    await flushMicrotasks();

    expect(h.html.lang).toBe('zh-CN');
    expect(h.btn.textContent).toBe('English');
    expect(h.btn.getAttribute('data-lang-bound')).toBe('1');

    // 真实用户点击：只派发 click 事件，不直接调用 window._i18n
    h.btn.click();
    await flushMicrotasks();

    expect(h.html.lang).toBe('en');
    expect(h.store.get('lang')).toBe('en');
    expect(h.btn.textContent).toBe('中文');
    expect(h.h1.textContent).not.toMatch(/[\u4e00-\u9fff]/);
    expect(h.span.textContent).toBe('on every platform.');
    const navEn = h.nav.childNodes.map((a) => a.textContent);
    expect(navEn).toEqual(['Features', 'Fnthink Push', 'Remote Control', 'How It Works']);
    expect(h.accountNavLabel.textContent).toBe('Sign in');
    expect(h.accountMobileLink.textContent).toBe('Sign in');
    expect(h.accountFootLink.textContent).toBe('Sign in');
    expect(h.scriptEl.textContent).toBe('var x = "中文脚本内容";');

    // 再点一次切回中文：必须完整还原，不能残留英文
    h.btn.click();
    await flushMicrotasks();

    expect(h.html.lang).toBe('zh-CN');
    expect(h.store.get('lang')).toBe('zh');
    expect(h.btn.textContent).toBe('English');
    expect(h.h1.textContent).toBe('让每条通知，抵达每个平台');
    const navZh = h.nav.childNodes.map((a) => a.textContent);
    expect(navZh).toEqual(['功能', '幻念推送', '远程控制', '工作原理']);
    expect(h.accountNavLabel.textContent).toBe('账号登录');
    expect(h.accountMobileLink.textContent).toBe('账号登录');
    expect(h.accountFootLink.textContent).toBe('账号登录');
  });

  test('.top 域名默认英文首屏后，点按钮能切到中文并再切回英文', async () => {
    const h = createHarness({ hostname: 'notice.fnthink.top' });
    vm.runInContext(I18N_SRC, h.context);
    h.runDomContentLoaded();
    await flushMicrotasks();

    expect(h.html.lang).toBe('en');
    expect(h.btn.textContent).toBe('中文');
    expect(h.h1.textContent).not.toMatch(/[\u4e00-\u9fff]/);

    h.btn.click();
    await flushMicrotasks();
    expect(h.html.lang).toBe('zh-CN');
    expect(h.btn.textContent).toBe('English');
    expect(h.h1.textContent).toBe('让每条通知，抵达每个平台');

    h.btn.click();
    await flushMicrotasks();
    expect(h.html.lang).toBe('en');
    expect(h.btn.textContent).toBe('中文');
    expect(h.h1.textContent).toBe('Every notification,on every platform.');
  });

  test('localStorage 被禁用抛异常时仍能点击切换语言', async () => {
    const h = createHarness({ storageThrows: true });
    expect(() => {
      vm.runInContext(I18N_SRC, h.context);
      h.runDomContentLoaded();
    }).not.toThrow();
    await flushMicrotasks();

    h.btn.click();
    await flushMicrotasks();
    expect(h.html.lang).toBe('en');
    expect(h.btn.textContent).toBe('中文');
    expect(h.h1.textContent).toBe('Every notification,on every platform.');
  });

  test('重复触发 DOMContentLoaded 不会给按钮绑两个监听器导致点一次翻两次', async () => {
    const h = createHarness();
    vm.runInContext(I18N_SRC, h.context);
    h.runDomContentLoaded();
    h.runDomContentLoaded();
    await flushMicrotasks();

    expect(h.btn.getAttribute('data-lang-bound')).toBe('1');
    h.btn.click();
    await flushMicrotasks();
    expect(h.html.lang).toBe('en');
    expect(h.btn.textContent).toBe('中文');
  });
});
