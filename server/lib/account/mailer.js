/* @fnthink-file
 * @file        server/lib/account/mailer.js
 * @fileVersion 6
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-27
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
// 邮件语言由站点级 ACCOUNT_MAIL_LOCALE 决定（zh / en，缺省或非法值按 zh），
// 与站点域名、请求头、账号资料无关；每封邮件的主题/纯文本/HTML 都按同一语言生成。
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

function resolveLocale(locale) {
  return config.mailLocale(locale);
}

function htmlLayout(locale, title, paragraphs, actionText, actionUrl, footnote) {
  const body = paragraphs
    .map((p) => `<p style="margin:0 0 14px;color:#334155;line-height:1.7">${escapeHtml(p)}</p>`)
    .join('');
  const button = actionUrl
    ? `<p style="margin:22px 0"><a href="${escapeHtml(actionUrl)}" style="display:inline-block;padding:12px 20px;border-radius:10px;background:#467cfd;color:#ffffff;text-decoration:none;font-weight:600">${escapeHtml(actionText || (locale === 'en' ? 'Continue' : '继续'))}</a></p>`
    : '';
  const note = footnote
    ? `<p style="margin:18px 0 0;color:#64748b;font-size:13px;line-height:1.6">${escapeHtml(footnote)}</p>`
    : '';
  return `<!doctype html><html><body style="margin:0;padding:24px;background:#f1f5f9;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI','PingFang SC','Microsoft YaHei',sans-serif"><div style="max-width:560px;margin:0 auto;background:#ffffff;border-radius:14px;padding:28px"><h2 style="margin:0 0 18px;color:#0f172a;font-size:20px">${escapeHtml(title)}</h2>${body}${button}${note}</div></body></html>`;
}

// 每封模板都返回 { subject, text, title, paragraphs, actionText, actionUrl, footnote }。
// 中文文案保持与旧版逐字一致（历史测试与邮件内容连续）；英文与中文同结构、同信息量。
const MAIL_TEMPLATES = {
  zh: {
    verifyEmail: ({ username, link }) => ({
      subject: '请验证你的通知推送助手账号邮箱',
      text: `你好 ${username}：\n\n请在 30 分钟内点击下面的链接完成邮箱验证：\n${link}\n\n如果这不是你本人的操作，请忽略本邮件。`,
      title: '验证你的邮箱',
      paragraphs: [`你好 ${username}：`, '请在 30 分钟内点击下方按钮完成邮箱验证。'],
      actionText: '验证邮箱',
      actionUrl: link,
      footnote: '如果这不是你本人的操作，请忽略本邮件。链接仅可使用一次。',
    }),
    resetEmail: ({ username, link }) => ({
      subject: '重置你的通知推送助手账号密码',
      text: `你好 ${username}：\n\n请在 30 分钟内点击下面的链接重置密码：\n${link}\n\n如果这不是你本人的操作，请忽略本邮件，你的密码不会被更改。`,
      title: '重置账号密码',
      paragraphs: [`你好 ${username}：`, '请在 30 分钟内点击下方按钮重置密码。'],
      actionText: '重置密码',
      actionUrl: link,
      footnote: '如果这不是你本人的操作，请忽略本邮件，你的密码不会被更改。链接仅可使用一次。',
    }),
    emailChangeConfirm: ({ username, newEmail, link }) => ({
      subject: '确认更换通知推送助手账号邮箱',
      text: `你好 ${username}：\n\n你正在将账号邮箱更换为 ${newEmail}。请在 30 分钟内点击下面的链接确认：\n${link}\n\n如果这不是你本人的操作，请忽略本邮件。`,
      title: '确认更换邮箱',
      paragraphs: [
        `你好 ${username}：`,
        `你正在将账号邮箱更换为 ${newEmail}。请在 30 分钟内点击下方按钮确认。`,
      ],
      actionText: '确认更换邮箱',
      actionUrl: link,
      footnote:
        '如果这不是你本人的操作，请忽略本邮件。确认后旧邮箱会收到安全通知，所有已登录会话会被退出。',
    }),
    emailChangedNotice: ({ username, oldEmail, newEmail }) => ({
      subject: '你的通知推送助手账号邮箱已更改',
      text: `你好 ${username}：\n\n你的账号邮箱已由 ${oldEmail} 更改为 ${newEmail}。所有旧会话已被退出。\n\n如果这不是你本人的操作，请尽快通过“忘记密码”重置密码并联系站点管理员。`,
      title: '账号邮箱已更改',
      paragraphs: [
        `你好 ${username}：`,
        `你的账号邮箱已由 ${oldEmail} 更改为 ${newEmail}。所有已登录会话已被退出。`,
      ],
      actionText: '',
      actionUrl: '',
      footnote: '如果这不是你本人的操作，请尽快通过“忘记密码”重置密码并联系站点管理员。',
    }),
    accountDeletedNotice: ({ username }) => ({
      subject: '你的通知推送助手账号已注销',
      text: `你好 ${username}：\n\n你的通知推送助手账号已成功注销，全部会话已退出、全部设备绑定已解除，账号数据已按注销流程清理。\n\n设备自身的推送、配对与授权不受影响。如果这不是你本人的操作，请尽快联系站点管理员。`,
      title: '账号已注销',
      paragraphs: [
        `你好 ${username}：`,
        '你的通知推送助手账号已成功注销，全部会话已退出、全部设备绑定已解除，账号数据已按注销流程清理。',
        '设备自身的推送、配对与授权不受影响。',
      ],
      actionText: '',
      actionUrl: '',
      footnote: '如果这不是你本人的操作，请尽快联系站点管理员。',
    }),
    loginNotice: ({ username, when, sourceIp, ua }) => ({
      subject: '通知推送助手账号登录提醒',
      text: `你好 ${username}：\n\n你的通知推送助手账号刚刚登录：\n时间：${when}\nIP：${sourceIp}\n设备：${ua}\n\n如果这不是你本人的操作，请立即修改账号密码；如已启用二步验证，请检查恢复码是否泄露。`,
      title: '账号登录提醒',
      paragraphs: [
        `你好 ${username}：`,
        '你的通知推送助手账号刚刚登录。',
        `时间：${when}`,
        `IP：${sourceIp}`,
        `设备：${ua}`,
      ],
      actionText: '',
      actionUrl: '',
      footnote:
        '如果这不是你本人的操作，请立即修改账号密码；如已启用二步验证，请检查恢复码是否泄露。',
    }),
    archiveAccessCode: ({ username, code, minutes }) => ({
      subject: '通知推送助手网页收信验证码',
      text: `你好 ${username}：\n\n你正在解锁网页只读收信，验证码是：${code}\n\n${minutes} 分钟内有效，仅可使用一次。如果这不是你本人的操作，请忽略本邮件，并考虑修改账号密码。`,
      title: '网页只读收信验证码',
      paragraphs: [
        `你好 ${username}：`,
        `你正在解锁网页只读收信，请在 ${minutes} 分钟内输入下面的验证码（仅可使用一次）：`,
        `验证码：${code}`,
      ],
      actionText: '',
      actionUrl: '',
      footnote: '如果这不是你本人的操作，请忽略本邮件，并考虑修改账号密码。',
    }),
  },
  en: {
    verifyEmail: ({ username, link }) => ({
      subject: 'Verify your NoticeTransmit account email',
      text: `Hello ${username},\n\nPlease click the link below within 30 minutes to verify your email:\n${link}\n\nIf you did not request this, you can ignore this email.`,
      title: 'Verify your email',
      paragraphs: [
        `Hello ${username},`,
        'Click the button below within 30 minutes to verify your email.',
      ],
      actionText: 'Verify email',
      actionUrl: link,
      footnote:
        'If you did not request this, you can ignore this email. The link can only be used once.',
    }),
    resetEmail: ({ username, link }) => ({
      subject: 'Reset your NoticeTransmit account password',
      text: `Hello ${username},\n\nPlease click the link below within 30 minutes to reset your password:\n${link}\n\nIf you did not request this, you can ignore this email; your password will not be changed.`,
      title: 'Reset account password',
      paragraphs: [
        `Hello ${username},`,
        'Click the button below within 30 minutes to reset your password.',
      ],
      actionText: 'Reset password',
      actionUrl: link,
      footnote:
        'If you did not request this, you can ignore this email; your password will not be changed. The link can only be used once.',
    }),
    emailChangeConfirm: ({ username, newEmail, link }) => ({
      subject: 'Confirm your NoticeTransmit account email change',
      text: `Hello ${username},\n\nYou are changing your account email to ${newEmail}. Please click the link below within 30 minutes to confirm:\n${link}\n\nIf you did not request this, you can ignore this email.`,
      title: 'Confirm email change',
      paragraphs: [
        `Hello ${username},`,
        `You are changing your account email to ${newEmail}. Click the button below within 30 minutes to confirm.`,
      ],
      actionText: 'Confirm email change',
      actionUrl: link,
      footnote:
        'If you did not request this, you can ignore this email. After confirmation, a security notice will be sent to your old email and all signed-in sessions will be signed out.',
    }),
    emailChangedNotice: ({ username, oldEmail, newEmail }) => ({
      subject: 'Your NoticeTransmit account email has been changed',
      text: `Hello ${username},\n\nYour account email has been changed from ${oldEmail} to ${newEmail}. All previous sessions have been signed out.\n\nIf you did not request this, please reset your password via "Forgot password" and contact the site administrator as soon as possible.`,
      title: 'Account email changed',
      paragraphs: [
        `Hello ${username},`,
        `Your account email has been changed from ${oldEmail} to ${newEmail}. All signed-in sessions have been signed out.`,
      ],
      actionText: '',
      actionUrl: '',
      footnote:
        'If you did not request this, please reset your password via "Forgot password" and contact the site administrator as soon as possible.',
    }),
    accountDeletedNotice: ({ username }) => ({
      subject: 'Your NoticeTransmit account has been deleted',
      text: `Hello ${username},\n\nYour NoticeTransmit account has been deleted. All sessions have been signed out, all device bindings have been removed, and account data has been cleaned up according to the deletion process.\n\nNotifications, pairing, and authorizations on your devices are not affected. If you did not request this, please contact the site administrator as soon as possible.`,
      title: 'Account deleted',
      paragraphs: [
        `Hello ${username},`,
        'Your NoticeTransmit account has been deleted. All sessions have been signed out, all device bindings have been removed, and account data has been cleaned up according to the deletion process.',
        'Notifications, pairing, and authorizations on your devices are not affected.',
      ],
      actionText: '',
      actionUrl: '',
      footnote:
        'If you did not request this, please contact the site administrator as soon as possible.',
    }),
    loginNotice: ({ username, when, sourceIp, ua }) => ({
      subject: 'NoticeTransmit account sign-in notice',
      text: `Hello ${username},\n\nYour NoticeTransmit account was just signed in:\nTime: ${when}\nIP: ${sourceIp}\nDevice: ${ua}\n\nIf you did not request this, please change your account password immediately; if two-step verification is enabled, check whether your recovery codes have been exposed.`,
      title: 'Account sign-in notice',
      paragraphs: [
        `Hello ${username},`,
        'Your NoticeTransmit account was just signed in.',
        `Time: ${when}`,
        `IP: ${sourceIp}`,
        `Device: ${ua}`,
      ],
      actionText: '',
      actionUrl: '',
      footnote:
        'If you did not request this, please change your account password immediately; if two-step verification is enabled, check whether your recovery codes have been exposed.',
    }),
    archiveAccessCode: ({ username, code, minutes }) => ({
      subject: 'NoticeTransmit web inbox verification code',
      text: `Hello ${username},\n\nYou are unlocking read-only web inbox access. Your verification code is: ${code}\n\nIt is valid for ${minutes} minutes and can only be used once. If you did not request this, you can ignore this email and consider changing your account password.`,
      title: 'Web read-only inbox verification code',
      paragraphs: [
        `Hello ${username},`,
        `You are unlocking read-only web inbox access. Enter the verification code below within ${minutes} minutes (single use only):`,
        `Verification code: ${code}`,
      ],
      actionText: '',
      actionUrl: '',
      footnote:
        'If you did not request this, you can ignore this email and consider changing your account password.',
    }),
  },
};

function buildMail(kind, vars, locale) {
  const lang = resolveLocale(locale);
  const template = MAIL_TEMPLATES[lang][kind](vars);
  return {
    locale: lang,
    subject: template.subject,
    text: template.text,
    html: htmlLayout(
      lang,
      template.title,
      template.paragraphs,
      template.actionText,
      template.actionUrl,
      template.footnote,
    ),
  };
}

async function sendMail({ to, subject, text, html, locale }) {
  const lang = resolveLocale(locale);
  const smtp = config.smtpConfig(lang);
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

async function sendVerifyEmail({ to, username, link, locale }) {
  const mail = buildMail('verifyEmail', { username, link }, locale);
  return sendMail({ to, ...mail });
}

async function sendResetEmail({ to, username, link, locale }) {
  const mail = buildMail('resetEmail', { username, link }, locale);
  return sendMail({ to, ...mail });
}

async function sendEmailChangeConfirm({ to, username, newEmail, link, locale }) {
  const mail = buildMail('emailChangeConfirm', { username, newEmail, link }, locale);
  return sendMail({ to, ...mail });
}

async function sendEmailChangedNotice({ to, username, oldEmail, newEmail, locale }) {
  const mail = buildMail('emailChangedNotice', { username, oldEmail, newEmail }, locale);
  return sendMail({ to, ...mail });
}

async function sendAccountDeletedNotice({ to, username, locale }) {
  const mail = buildMail('accountDeletedNotice', { username }, locale);
  return sendMail({ to, ...mail });
}

async function sendLoginNotice({ to, username, time, ip, userAgent, locale }) {
  const lang = resolveLocale(locale);
  const when = new Date(Number.isFinite(Number(time)) ? Number(time) : Date.now()).toISOString();
  const sourceIp = String(ip || (lang === 'en' ? 'unknown' : '未知')).slice(0, 128);
  const ua = String(userAgent || (lang === 'en' ? 'unknown' : '未知')).slice(0, 200);
  const mail = buildMail('loginNotice', { username, when, sourceIp, ua }, lang);
  return sendMail({ to, ...mail });
}

async function sendArchiveAccessCode({ to, username, code, minutes = 10, locale }) {
  const mail = buildMail('archiveAccessCode', { username, code, minutes }, locale);
  return sendMail({ to, ...mail });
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
