'use strict';

// Android 原生登录/找回密码用的人机验证小页（由 App 内 WebView 打开）。
// 只做一件事：按 /api/account/config 的配置挂载当前站点的验证码组件，拿到 token 后
// 通过 Flutter 的 JavaScriptChannel (`window.AccountCaptcha.postMessage`) 回传。
// 两站（.com / .top）各自部署、各自配置，本页不硬编码任何 provider。
(function () {
  const slot = document.getElementById('slot');
  const scriptCache = new Map();

  function post(payload) {
    try {
      const text = JSON.stringify(payload);
      if (window.AccountCaptcha && typeof window.AccountCaptcha.postMessage === 'function') {
        window.AccountCaptcha.postMessage(text);
      }
    } catch (_) {
      /* 忽略回传异常 */
    }
  }

  function fail(code) {
    post({ error: code || 'captcha_unavailable' });
    if (slot) {
      slot.textContent = '';
      const div = document.createElement('div');
      div.className = 'msg';
      div.textContent = 'Verification is unavailable. Please close and try again.';
      slot.appendChild(div);
    }
  }

  function loadScript(src) {
    if (!src) return Promise.reject(new Error('missing script'));
    if (scriptCache.has(src)) return scriptCache.get(src);
    const p = new Promise((resolve, reject) => {
      const s = document.createElement('script');
      s.src = src;
      s.async = true;
      s.onload = () => resolve();
      s.onerror = () => reject(new Error('script load failed'));
      document.head.appendChild(s);
    });
    scriptCache.set(src, p);
    p.catch(() => scriptCache.delete(src));
    return p;
  }

  async function mount() {
    let cfg;
    try {
      const res = await fetch('/api/account/config', { credentials: 'omit' });
      cfg = await res.json();
    } catch (_) {
      return fail('captcha_config_failed');
    }
    const cap = (cfg && cfg.captcha) || {};
    if (!cap.configured || cap.provider === 'off') return fail('captcha_unconfigured');
    if (!slot) return fail('captcha_slot_missing');
    slot.textContent = '';
    try {
      if (cap.provider === 'cap') {
        window.CAP_CUSTOM_WASM_URL = '/cap-wasm/cap_wasm_bg.wasm';
        window.CAP_CUSTOM_HASHWX_URL = '/cap-wasm/hashwx.wasm';
        window.CAP_PAKO_URL = '/cap-pako.js';
        await loadScript('/cap-widget.js');
        const widget = document.createElement('cap-widget');
        widget.setAttribute('data-cap-api-endpoint', cap.apiEndpoint || '/api/account/captcha/');
        widget.setAttribute('data-cap-theme', 'dark');
        widget.addEventListener('solve', (event) => {
          const token = (event && event.detail && event.detail.token) || widget.token || '';
          if (token) post({ token });
        });
        slot.appendChild(widget);
      } else if (cap.provider === 'turnstile' || cap.provider === 'hcaptcha') {
        await loadScript(cap.scriptUrl);
        const host = document.createElement('div');
        slot.appendChild(host);
        if (cap.provider === 'turnstile') {
          if (!window.turnstile) return fail('captcha_script_unavailable');
          window.turnstile.render(host, {
            sitekey: cap.siteKey,
            theme: 'dark',
            callback: (token) => token && post({ token }),
            'expired-callback': () => post({ error: 'captcha_expired' }),
            'error-callback': () => post({ error: 'captcha_failed' }),
          });
        } else {
          if (!window.hcaptcha) return fail('captcha_script_unavailable');
          window.hcaptcha.render(host, {
            sitekey: cap.siteKey,
            theme: 'dark',
            callback: (token) => token && post({ token }),
            'expired-callback': () => post({ error: 'captcha_expired' }),
            'error-callback': () => post({ error: 'captcha_failed' }),
          });
        }
      } else {
        fail('captcha_unsupported');
      }
    } catch (_) {
      fail('captcha_load_failed');
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mount);
  } else {
    mount();
  }
})();