'use strict';

// GitHub Pages 是纯静态站，没有 /api/account/* 后端：
// 1. 部署工作流必须用 server/github-pages/account.html 覆盖账号页，并移除 account.js；
// 2. 站点选择页必须只导流到中国站 / 全球站，不发起账号接口请求，且中英文完整；
// 3. 首页 account-entry.js 在 *.github.io 上不探测 /api/account/me。

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.join(__dirname, '..', '..');
const WORKFLOW_PATH = path.join(ROOT, '.github', 'workflows', 'deploy-pages.yml');
const TEMPLATE_PATH = path.join(ROOT, 'server', 'github-pages', 'account.html');
const ENTRY_PATH = path.join(ROOT, 'server', 'public', 'account-entry.js');

const WORKFLOW = fs.readFileSync(WORKFLOW_PATH, 'utf8');
const TEMPLATE = fs.readFileSync(TEMPLATE_PATH, 'utf8');
const ENTRY = fs.readFileSync(ENTRY_PATH, 'utf8');

function extractInlineScript(html) {
  const matches = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)];
  if (matches.length !== 1) throw new Error('站点选择页应有且仅有一段内联脚本');
  return matches[0][1];
}

function runPicker({ savedLang = null } = {}) {
  const store = new Map();
  if (savedLang) store.set('lang', savedLang);

  const nodes = [];
  for (const m of TEMPLATE.matchAll(/data-i18n="([^"]+)"/g)) {
    nodes.push({
      key: m[1],
      textContent: '',
      getAttribute(name) {
        return name === 'data-i18n' ? this.key : null;
      },
    });
  }

  const langToggle = {
    textContent: '',
    attrs: {},
    listeners: {},
    setAttribute(name, value) {
      this.attrs[name] = String(value);
    },
    addEventListener(type, fn) {
      (this.listeners[type] || (this.listeners[type] = [])).push(fn);
    },
    click() {
      for (const fn of this.listeners.click || []) fn();
    },
  };

  const sandbox = {
    localStorage: {
      getItem(k) {
        return store.has(k) ? store.get(k) : null;
      },
      setItem(k, v) {
        store.set(String(k), String(v));
      },
    },
    document: {
      title: '',
      documentElement: { lang: '' },
      getElementById(id) {
        return id === 'langToggle' ? langToggle : null;
      },
      querySelectorAll(selector) {
        return selector === '[data-i18n]' ? nodes : [];
      },
    },
  };

  vm.runInNewContext(extractInlineScript(TEMPLATE), sandbox);
  return { sandbox, nodes, langToggle, store };
}

describe('GitHub Pages 账号登录页替换为站点选择页', () => {
  test('部署工作流覆盖 account.html 并移除账号脚本，且模板改动会触发部署', () => {
    expect(WORKFLOW).toContain("- 'server/github-pages/**'");
    const copyPublic = WORKFLOW.indexOf('cp -r server/public/* _pages/');
    const override = WORKFLOW.indexOf('cp server/github-pages/account.html _pages/account.html');
    const removeScript = WORKFLOW.indexOf('rm -f _pages/account.js');
    expect(copyPublic).toBeGreaterThan(-1);
    expect(override).toBeGreaterThan(copyPublic);
    expect(removeScript).toBeGreaterThan(copyPublic);
  });

  test('站点选择页只导流到官方两站，不包含账号 API 或账号脚本引用', () => {
    expect(TEMPLATE).toContain('href="https://notice.fnthink.com/account.html"');
    expect(TEMPLATE).toContain('href="https://notice.fnthink.top/account.html"');
    const inlineCode = extractInlineScript(TEMPLATE)
      .replace(/\/\/[^\n]*/g, '')
      .replace(/\/\*[\s\S]*?\*\//g, '');
    expect(inlineCode).not.toMatch(/\/api\/account/);
    expect(inlineCode).not.toMatch(/\bfetch\s*\(|XMLHttpRequest/);
    expect(TEMPLATE).not.toContain('src="account.js"');
    expect(TEMPLATE).toContain('data-i18n="chinaTitle"');
    expect(TEMPLATE).toContain('data-i18n="globalTitle"');
  });

  test('站点选择页中英文完整，默认中文，点击按钮可切到英文再切回', () => {
    const { sandbox, nodes, langToggle, store } = runPicker();
    expect(sandbox.document.documentElement.lang).toBe('zh-CN');
    expect(sandbox.document.title).toBe('通知推送助手 · 选择登录站点');
    expect(langToggle.textContent).toBe('English');
    for (const node of nodes) {
      expect(node.textContent).toMatch(/[\u4e00-\u9fff]/);
    }

    langToggle.click();
    expect(store.get('lang')).toBe('en');
    expect(sandbox.document.documentElement.lang).toBe('en');
    expect(sandbox.document.title).toBe('NoticeTransmit · Choose a sign-in site');
    expect(langToggle.textContent).toBe('中文');
    for (const node of nodes) {
      expect(node.textContent).not.toMatch(/[\u4e00-\u9fff]/);
    }

    langToggle.click();
    expect(store.get('lang')).toBe('zh');
    expect(sandbox.document.documentElement.lang).toBe('zh-CN');
  });

  test('已保存英文偏好时直接显示英文', () => {
    const { sandbox, nodes } = runPicker({ savedLang: 'en' });
    expect(sandbox.document.documentElement.lang).toBe('en');
    const map = Object.fromEntries(nodes.map((n) => [n.key, n.textContent]));
    expect(map.chinaTitle).toBe('China site');
    expect(map.globalTitle).toBe('Global site');
  });

  test('account-entry.js 在 GitHub Pages 上不请求 /api/account/me，官方站仍探测登录态', async () => {
    function runEntry(hostname) {
      const calls = [];
      const makeEl = () => ({ textContent: '' });
      const elements = {
        accountNavLabel: makeEl(),
        accountMobileLink: makeEl(),
        accountFootLink: makeEl(),
      };
      class MutationObserver {
        observe() {}
      }
      const sandbox = {
        location: { hostname },
        localStorage: { getItem: () => null },
        document: {
          getElementById(id) {
            return elements[id] || null;
          },
          documentElement: {},
        },
        MutationObserver,
        fetch(url) {
          calls.push(url);
          return Promise.resolve({ ok: false });
        },
      };
      sandbox.window = sandbox;
      vm.runInNewContext(ENTRY, sandbox);
      return { calls, elements };
    }

    const pages = runEntry('fnthinklevi.github.io');
    expect(pages.calls).toEqual([]);
    expect(pages.elements.accountNavLabel.textContent).toBe('账号登录');

    const official = runEntry('notice.fnthink.com');
    expect(official.calls).toEqual(['/api/account/me']);
  });
});
