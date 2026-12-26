/* @fnthink-file
 * @file        server/lib/account/mailer.js
 * @fileVersion 4
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-26
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

'use strict';

// 账号体系事务邮件：通用标准 SMTP，不绑定任何服务商。
//
// 配置完全来自环境变量（SMTP_HOST / SMTP_PORT / SMTP_SECURE / SMTP_USER /
// SMTP_PASSWORD / SMTP_FROM / SMTP_FROM_NAME），任何服务商都按这七项填。
// 生产走 nodemailer；测试可通过 _setTransportFactoryForTests 注入假 transport，
// 不引入额外的“测试模式”后门。

const nodemailer = require('nodemailer');
const config = require('./config');

let transportFactory = null;

function buildTransportOptions() {
  const smtp = config.smtpConfig();
  return {
    host: smtp.host,
    port: smtp.port,
    secure: smtp.secure,
    auth: {
      user: smtp.user,
      pass: smtp.pass,
    },
    connectionTimeout: 10000,
    greetingTimeout: 10000,
    socketTimeout: 20000,
  };
}

function isConfigured() {
  return config.smtpConfig().configured;
}

function _setTransportFactoryForTests(factory) {
  transportFactory = typeof factory === 'function' ? factory : null;
}

function _resetTransportFactoryForTests() {
  transportFactory = null;
}

function escapeHtml(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

async function sendMail({ to, subject, text, html }) {
  const smtp = config.smtpConfig();
  if (!smtp.configured) {
    const err = new Error('SMTP 未配置');
    err.code = 'MAIL_NOT_CONFIGURED';
    throw err;
  }
  const options = buildTransportOptions();
  const transport = transportFactory
    ? transportFactory(options)
    : nodemailer.createTransport(options);
  const from = smtp.fromName ? { name: smtp.fromName, address: smtp.from } : smtp.from;
  return transport.sendMail({ from, to, subject, text, html });
}

function htmlLayout(title, paragraphs, actionText, actionUrl, footnote) {
  const body = paragraphs
    .map((p) => `<p style="margin:0 0 14px;color:#334155;line-height:1.7">${escapeHtml(p)}</p>`)
    .join('');
  const button = actionUrl
    ? `<p style="margin:22px 0"><a href="${escapeHtml(actionUrl)}" style="display:inline-block;padding:12px 20px;border-radius:10px;background:#467cfd;color:#ffffff;text-decoration:none;font-weight:600">${escapeHtml(actionText || '继续')}</a></p>`
    : '';
  const note = footnote
    ? `<p style="margin:18px 0 0;color:#64748b;font-size:13px;line-height:1.6">${escapeHtml(footnote)}</p>`
    : '';
  return `<!doctype html><html><body style="margin:0;padding:24px;background:#f1f5f9;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI','PingFang SC','Microsoft YaHei',sans-serif"><div style="max-width:560px;margin:0 auto;background:#ffffff;border-radius:14px;padding:28px"><h2 style="margin:0 0 18px;color:#0f172a;font-size:20px">${escapeHtml(title)}</h2>${body}${button}${note}</div></body></html>`;
}

async function sendVerifyEmail({ to, username, link }) {
  const subject = '请验证你的通知推送助手账号邮箱';
  const text = `你好 ${username}：\n\n请在 30 分钟内点击下面的链接完成邮箱验证：\n${link}\n\n如果这不是你本人的操作，请忽略本邮件。`;
  const html = htmlLayout(
    '验证你的邮箱',
    [`你好 ${username}：`, '请在 30 分钟内点击下方按钮完成邮箱验证。'],
    '验证邮箱',
    link,
    '如果这不是你本人的操作，请忽略本邮件。链接仅可使用一次。',
  );
  return sendMail({ to, subject, text, html });
}

async function sendResetEmail({ to, username, link }) {
  const subject = '重置你的通知推送助手账号密码';
  const text = `你好 ${username}：\n\n请在 30 分钟内点击下面的链接重置密码：\n${link}\n\n如果这不是你本人的操作，请忽略本邮件，你的密码不会被更改。`;
  const html = htmlLayout(
    '重置账号密码',
    [`你好 ${username}：`, '请在 30 分钟内点击下方按钮重置密码。'],
    '重置密码',
    link,
    '如果这不是你本人的操作，请忽略本邮件，你的密码不会被更改。链接仅可使用一次。',
  );
  return sendMail({ to, subject, text, html });
}

async function sendEmailChangeConfirm({ to, username, newEmail, link }) {
  const subject = '确认更换通知推送助手账号邮箱';
  const text = `你好 ${username}：\n\n你正在将账号邮箱更换为 ${newEmail}。请在 30 分钟内点击下面的链接确认：\n${link}\n\n如果这不是你本人的操作，请忽略本邮件。`;
  const html = htmlLayout(
    '确认更换邮箱',
    [`你好 ${username}：`, `你正在将账号邮箱更换为 ${newEmail}。请在 30 分钟内点击下方按钮确认。`],
    '确认更换邮箱',
    link,
    '如果这不是你本人的操作，请忽略本邮件。确认后旧邮箱会收到安全通知，所有已登录会话会被退出。',
  );
  return sendMail({ to, subject, text, html });
}

async function sendEmailChangedNotice({ to, username, oldEmail, newEmail }) {
  const subject = '你的通知推送助手账号邮箱已更改';
  const text = `你好 ${username}：\n\n你的账号邮箱已由 ${oldEmail} 更改为 ${newEmail}。所有旧会话已被退出。\n\n如果这不是你本人的操作，请尽快通过“忘记密码”重置密码并联系站点管理员。`;
  const html = htmlLayout(
    '账号邮箱已更改',
    [
      `你好 ${username}：`,
      `你的账号邮箱已由 ${oldEmail} 更改为 ${newEmail}。所有已登录会话已被退出。`,
    ],
    '',
    '',
    '如果这不是你本人的操作，请尽快通过“忘记密码”重置密码并联系站点管理员。',
  );
  return sendMail({ to, subject, text, html });
}

async function sendAccountDeletedNotice({ to, username }) {
  const subject = '你的通知推送助手账号已注销';
  const text = `你好 ${username}：\n\n你的通知推送助手账号已成功注销，全部会话已退出、全部设备绑定已解除，账号数据已按注销流程清理。\n\n设备自身的推送、配对与授权不受影响。如果这不是你本人的操作，请尽快联系站点管理员。`;
  const html = htmlLayout(
    '账号已注销',
    [
      `你好 ${username}：`,
      '你的通知推送助手账号已成功注销，全部会话已退出、全部设备绑定已解除，账号数据已按注销流程清理。',
      '设备自身的推送、配对与授权不受影响。',
    ],
    '',
    '',
    '如果这不是你本人的操作，请尽快联系站点管理员。',
  );
  return sendMail({ to, subject, text, html });
}

async function sendLoginNotice({ to, username, time, ip, userAgent }) {
  const subject = '通知推送助手账号登录提醒';
  const when = new Date(Number.isFinite(Number(time)) ? Number(time) : Date.now()).toISOString();
  const sourceIp = String(ip || '未知').slice(0, 128);
  const ua = String(userAgent || '未知').slice(0, 200);
  const text = `你好 ${username}：\n\n你的通知推送助手账号刚刚登录：\n时间：${when}\nIP：${sourceIp}\n设备：${ua}\n\n如果这不是你本人的操作，请立即修改账号密码；如已启用二步验证，请检查恢复码是否泄露。`;
  const html = htmlLayout(
    '账号登录提醒',
    [
      `你好 ${username}：`,
      `你的通知推送助手账号刚刚登录。`,
      `时间：${when}`,
      `IP：${sourceIp}`,
      `设备：${ua}`,
    ],
    '',
    '',
    '如果这不是你本人的操作，请立即修改账号密码；如已启用二步验证，请检查恢复码是否泄露。',
  );
  return sendMail({ to, subject, text, html });
}

async function sendArchiveAccessCode({ to, username, code, minutes = 10 }) {
  const subject = '通知推送助手网页收信验证码';
  const text = `你好 ${username}：\n\n你正在解锁网页只读收信，验证码是：${code}\n\n${minutes} 分钟内有效，仅可使用一次。如果这不是你本人的操作，请忽略本邮件，并考虑修改账号密码。`;
  const html = htmlLayout(
    '网页只读收信验证码',
    [
      `你好 ${username}：`,
      `你正在解锁网页只读收信，请在 ${minutes} 分钟内输入下面的验证码（仅可使用一次）：`,
      `验证码：${code}`,
    ],
    '',
    '',
    '如果这不是你本人的操作，请忽略本邮件，并考虑修改账号密码。',
  );
  return sendMail({ to, subject, text, html });
}

module.exports = {
  buildTransportOptions,
  isConfigured,
  sendMail,
  sendVerifyEmail,
  sendResetEmail,
  sendEmailChangeConfirm,
  sendEmailChangedNotice,
  sendAccountDeletedNotice,
  sendLoginNotice,
  sendArchiveAccessCode,
  _setTransportFactoryForTests,
  _resetTransportFactoryForTests,
};
