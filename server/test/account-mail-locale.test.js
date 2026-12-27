'use strict';

// 账号事务邮件语言：站点级 ACCOUNT_MAIL_LOCALE=zh|en（缺省/非法值按 zh）。
// 用 mock SMTP transport 捕获邮件，不发真实邮件；这里同时覆盖注册端到端与全部 7 类模板。

const fs = require('fs');
const os = require('os');
const path = require('path');
const bcrypt = require('bcryptjs');

process.env.NODE_ENV = 'test';
process.env.PORT = '0';
process.env.DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'nt-account-mail-locale-'));
process.env.ACCOUNT_DATA_DIR = path.join(process.env.DATA_DIR, 'account-test');
process.env.ADMIN_TOKEN_HASH = bcrypt.hashSync('test-admin-token-for-mail-locale', 10);
process.env.ENCRYPTION_KEY = 'c'.repeat(64);
process.env.RATE_LIMIT_GENERAL_MAX = '100000';
process.env.RATE_LIMIT_AUTH_MAX = '100000';
process.env.TRUST_PROXY = '1';
process.env.ACCOUNT_SITE_URL = 'https://notice.example.test';
process.env.ACCOUNT_REGISTRATION_MODE = 'open';
process.env.CAPTCHA_PROVIDER = 'off';
delete process.env.CAPTCHA_SECRET;
delete process.env.CAPTCHA_SITE_KEY;
delete process.env.CAPTCHA_VERIFY_URL;
process.env.SMTP_HOST = 'smtp.example.test';
process.env.SMTP_PORT = '465';
process.env.SMTP_SECURE = 'true';
process.env.SMTP_USER = 'sender@example.test';
process.env.SMTP_PASSWORD = 'smtp-secret';
process.env.SMTP_FROM = 'sender@example.test';
process.env.SMTP_FROM_NAME = '通知推送助手';

const request = require('supertest');
const app = require('../lib/app');
const mailer = require('../lib/account/mailer');
const config = require('../lib/account/config');

let outbox = [];
let ipCounter = 0;

function newIp() {
  ipCounter += 1;
  return `10.${Math.floor(ipCounter / 250) + 1}.${ipCounter % 250}.10`;
}

mailer._setTransportFactoryForTests((options) => ({
  sendMail: async (message) => {
    outbox.push({ options, message });
    return { messageId: 'mock-' + outbox.length };
  },
}));

function lastMail() {
  return outbox[outbox.length - 1];
}

beforeEach(() => {
  outbox = [];
  process.env.ACCOUNT_MAIL_LOCALE = '';
  process.env.SMTP_FROM_NAME = '通知推送助手';
});

test('邮件语言配置：缺省/非法值按 zh，en/zh 支持大小写与地区后缀', () => {
  expect(config.mailLocale()).toBe('zh');
  process.env.ACCOUNT_MAIL_LOCALE = 'EN-us';
  expect(config.mailLocale()).toBe('en');
  process.env.ACCOUNT_MAIL_LOCALE = 'zh_CN';
  expect(config.mailLocale()).toBe('zh');
  process.env.ACCOUNT_MAIL_LOCALE = 'fr';
  expect(config.mailLocale()).toBe('zh');
  expect(config.mailLocale('en')).toBe('en');
  expect(config.mailLocale('zh-TW')).toBe('zh');
});

test('中文默认保持旧邮件文案（验证邮件）', async () => {
  await mailer.sendVerifyEmail({
    to: 'zh@example.test',
    username: '小明',
    link: 'https://notice.example.test/account.html?verify=zh-token',
  });
  const message = lastMail().message;
  expect(message.subject).toBe('请验证你的通知推送助手账号邮箱');
  expect(message.text).toContain('请在 30 分钟内点击下面的链接完成邮箱验证');
  expect(message.html).toContain('验证你的邮箱');
  expect(message.from).toEqual({ name: '通知推送助手', address: 'sender@example.test' });
});

test('英文站点注册端到端：验证邮件为英文，发件人名默认 NoticeTransmit', async () => {
  process.env.ACCOUNT_MAIL_LOCALE = 'en';
  process.env.SMTP_FROM_NAME = '';
  const res = await request(app)
    .post('/api/account/register')
    .set('X-Forwarded-For', newIp())
    .send({
      username: 'mail_locale_user',
      email: 'mail.locale@example.test',
      password: 'Str0ng!Passw0rd',
    });
  expect(res.status).toBe(201);
  const message = lastMail().message;
  expect(message.subject).toBe('Verify your NoticeTransmit account email');
  expect(message.text).toContain('Please click the link below within 30 minutes');
  expect(message.text).toContain('account.html?verify=');
  expect(message.text).not.toMatch(/[\u4e00-\u9fff]/);
  expect(message.html).toContain('Verify your email');
  expect(message.html).toContain('Verify email');
  expect(message.html).toContain('account.html?verify=');
  expect(message.from).toEqual({ name: 'NoticeTransmit', address: 'sender@example.test' });
});

test('英文模板覆盖全部 7 类账号邮件，保留占位变量且主题/正文不含中文', async () => {
  process.env.ACCOUNT_MAIL_LOCALE = 'en';
  process.env.SMTP_FROM_NAME = 'Custom Sender';
  const link = 'https://notice.example.test/account.html?verify=en-token';
  await mailer.sendVerifyEmail({ to: 'a@example.test', username: 'Alice', link });
  await mailer.sendResetEmail({ to: 'a@example.test', username: 'Alice', link });
  await mailer.sendEmailChangeConfirm({
    to: 'new@example.test',
    username: 'Alice',
    newEmail: 'new@example.test',
    link,
  });
  await mailer.sendEmailChangedNotice({
    to: 'old@example.test',
    username: 'Alice',
    oldEmail: 'old@example.test',
    newEmail: 'new@example.test',
  });
  await mailer.sendAccountDeletedNotice({ to: 'a@example.test', username: 'Alice' });
  await mailer.sendLoginNotice({
    to: 'a@example.test',
    username: 'Alice',
    time: Date.UTC(2026, 11, 27, 8, 0, 0),
    ip: '203.0.113.9',
    userAgent: 'JestMail/1.0',
  });
  await mailer.sendArchiveAccessCode({
    to: 'a@example.test',
    username: 'Alice',
    code: 'K7M2QP',
    minutes: 10,
  });

  expect(outbox).toHaveLength(7);
  const subjects = outbox.map((entry) => entry.message.subject);
  expect(subjects).toEqual([
    'Verify your NoticeTransmit account email',
    'Reset your NoticeTransmit account password',
    'Confirm your NoticeTransmit account email change',
    'Your NoticeTransmit account email has been changed',
    'Your NoticeTransmit account has been deleted',
    'NoticeTransmit account sign-in notice',
    'NoticeTransmit web inbox verification code',
  ]);
  for (const entry of outbox) {
    const message = entry.message;
    expect(message.text).not.toMatch(/[\u4e00-\u9fff]/);
    expect(message.html).not.toContain('验证邮箱');
    expect(message.html).not.toContain('重置密码');
    expect(message.from).toEqual({ name: 'Custom Sender', address: 'sender@example.test' });
  }
  expect(outbox[0].message.text).toContain(link);
  expect(outbox[1].message.text).toContain(link);
  expect(outbox[2].message.text).toContain('new@example.test');
  expect(outbox[2].message.text).toContain(link);
  expect(outbox[3].message.text).toContain('old@example.test');
  expect(outbox[3].message.text).toContain('new@example.test');
  expect(outbox[4].message.text).toContain('has been deleted');
  expect(outbox[5].message.text).toContain('2026-12-27T08:00:00.000Z');
  expect(outbox[5].message.text).toContain('IP: 203.0.113.9');
  expect(outbox[5].message.text).toContain('Device: JestMail/1.0');
  expect(outbox[6].message.text).toContain('K7M2QP');
  expect(outbox[6].message.text).toContain('10 minutes');
});
