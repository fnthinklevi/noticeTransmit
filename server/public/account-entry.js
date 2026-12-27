// 官网首页账号入口：桌面顶栏 / 移动菜单 / 页脚三处。
// 登录后把入口文案从「账号登录 / Sign in」切到「个人中心 / Account」。
// 无 Cookie 可读（会话 Cookie 是 HttpOnly），只通过同源 /api/account/me 判断登录态。
(function () {
  'use strict';

  var navLabel = document.getElementById('accountNavLabel');
  var mobileLink = document.getElementById('accountMobileLink');
  var footLink = document.getElementById('accountFootLink');
  if (!navLabel) return;

  var loggedIn = false;
  // GitHub Pages 是纯静态镜像：没有 /api/account/me，账号页也是站点选择页，
  // 不发起登录态探测，避免首页控制台出现 404。
  var isGithubPages = /\.github\.io$/i.test(location.hostname);

  function currentLang() {
    var saved = null;
    try {
      saved = localStorage.getItem('lang');
    } catch (_) {
      saved = null;
    }
    if (saved === 'en' || saved === 'zh') return saved;
    if (typeof window._i18nDomainLang === 'function') {
      return window._i18nDomainLang(location.hostname);
    }
    return /\.top$/i.test(location.hostname) ? 'en' : 'zh';
  }

  function applyLabels() {
    var en = currentLang() === 'en';
    navLabel.textContent = loggedIn ? (en ? 'Account' : '个人中心') : en ? 'Sign in' : '账号登录';
    if (mobileLink) {
      mobileLink.textContent = loggedIn ? (en ? 'Account' : '个人中心') : en ? 'Sign in' : '账号登录';
    }
    if (footLink) {
      footLink.textContent = loggedIn ? (en ? 'Account' : '个人中心') : en ? 'Sign in' : '账号登录';
    }
  }

  applyLabels();
  if (!isGithubPages) {
    fetch('/api/account/me', {
      credentials: 'same-origin',
      headers: { Accept: 'application/json' },
    })
      .then(function (res) {
        if (res.ok) loggedIn = true;
        applyLabels();
      })
      .catch(function () {
        applyLabels();
      });
  }

  // i18n.js 切换语言时会改 <html lang> 并重写文本节点；等它跑完再校正一次入口文案。
  new MutationObserver(applyLabels).observe(document.documentElement, {
    attributes: true,
    attributeFilter: ['lang'],
  });
})();