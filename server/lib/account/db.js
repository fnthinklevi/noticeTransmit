/* @fnthink-file
 * @file        server/lib/account/db.js
 * @fileVersion 7
 * @version     v1.6.14
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-27
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

'use strict';

// 账号体系 SQLite 存储（Node 内置 node:sqlite，WAL）。
//
// 两站各自一份库：默认 <DATA_DIR>/account/account.sqlite；可用 ACCOUNT_DATA_DIR 或
// ACCOUNT_DB_FILE 覆盖。这里只建表、不写种子数据；所有时间戳统一为毫秒 epoch。

const fs = require('fs');
const { DatabaseSync } = require('node:sqlite');
const config = require('./config');

let db = null;

const SCHEMA = `
CREATE TABLE IF NOT EXISTS accounts (
  id TEXT PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'active')),
  email_verified_at INTEGER,
  totp_secret_enc TEXT,
  totp_pending_enc TEXT,
  totp_enabled_at INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  avatar_version INTEGER NOT NULL DEFAULT 0
);

-- 可选头像（仅本人会话可读；图片字节独立成表，避免 currentSession JOIN accounts 时反复带出大字段）
CREATE TABLE IF NOT EXISTS account_avatars (
  account_id TEXT PRIMARY KEY,
  mime TEXT NOT NULL CHECK (mime IN ('image/png', 'image/jpeg')),
  data BLOB NOT NULL,
  version INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS email_tokens (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id TEXT NOT NULL,
  purpose TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  email TEXT,
  new_email TEXT,
  expires_at INTEGER NOT NULL,
  consumed_at INTEGER,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_email_tokens_account ON email_tokens(account_id, purpose, created_at);

CREATE TABLE IF NOT EXISTS sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  revoked_at INTEGER,
  last_seen_at INTEGER,
  ip TEXT,
  user_agent TEXT,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_sessions_account ON sessions(account_id, revoked_at);

CREATE TABLE IF NOT EXISTS login_risk (
  bucket TEXT PRIMARY KEY,
  failures INTEGER NOT NULL DEFAULT 0,
  window_started_at INTEGER NOT NULL,
  locked_until INTEGER,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS login_challenges (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  expires_at INTEGER NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  consumed_at INTEGER,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_login_challenges_account ON login_challenges(account_id, consumed_at);

CREATE TABLE IF NOT EXISTS recovery_codes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id TEXT NOT NULL,
  code_hash TEXT NOT NULL,
  used_at INTEGER,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_recovery_codes_account ON recovery_codes(account_id, used_at);

CREATE TABLE IF NOT EXISTS account_devices (
  account_id TEXT NOT NULL,
  address_code TEXT NOT NULL,
  display_name TEXT NOT NULL DEFAULT '',
  role TEXT NOT NULL DEFAULT 'owner',
  status_visible INTEGER NOT NULL DEFAULT 1,
  status_report_interval_sec INTEGER NOT NULL DEFAULT 60,
  same_account_l1 INTEGER NOT NULL DEFAULT 0,
  archive_enabled INTEGER NOT NULL DEFAULT 0,
  bound_at INTEGER NOT NULL,
  bound_by TEXT,
  revoked_at INTEGER,
  PRIMARY KEY (account_id, address_code),
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_account_devices_active
  ON account_devices(address_code) WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS device_status_latest (
  address_code TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  status_json TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS bind_nonces (
  scope TEXT NOT NULL,
  address_code TEXT NOT NULL,
  nonce TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (scope, address_code, nonce)
);
CREATE INDEX IF NOT EXISTS idx_bind_nonces_expires ON bind_nonces(expires_at);

CREATE TABLE IF NOT EXISTS captcha_tokens (
  token_hash TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  consumed_at INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_captcha_tokens_expires ON captcha_tokens(expires_at);

CREATE TABLE IF NOT EXISTS audit_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id TEXT,
  event TEXT NOT NULL,
  ip TEXT,
  user_agent TEXT,
  detail TEXT,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_audit_log_account ON audit_log(account_id, created_at);

-- 第三期：网页只读收信归档（服务端托管，AES-256-GCM 静态加密）
CREATE TABLE IF NOT EXISTS device_archives (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id TEXT NOT NULL,
  address_code TEXT NOT NULL,
  archive_uid TEXT NOT NULL,
  payload_enc TEXT NOT NULL,
  occurred_at INTEGER NOT NULL,
  received_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  UNIQUE (account_id, address_code, archive_uid),
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_device_archives_account ON device_archives(account_id, id DESC);
CREATE INDEX IF NOT EXISTS idx_device_archives_expires ON device_archives(expires_at);

-- 归档只读解锁（按会话限时有效：5 分钟–24 小时可调，默认 15 分钟）
CREATE TABLE IF NOT EXISTS archive_access (
  session_id INTEGER PRIMARY KEY,
  account_id TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_archive_access_expires ON archive_access(expires_at);

-- 归档邮箱验证码失败保护（连续失败 5 次锁 15 分钟）
CREATE TABLE IF NOT EXISTS archive_code_guards (
  account_id TEXT PRIMARY KEY,
  failures INTEGER NOT NULL DEFAULT 0,
  locked_until INTEGER,
  updated_at INTEGER NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);

-- 第三期：同账号快捷发信 / 快捷 L1 待执行请求（真正发消息仍由发送端设备签名走 /api/fnthink/*）
CREATE TABLE IF NOT EXISTS same_account_requests (
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  sender_address_code TEXT NOT NULL,
  target_address_code TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('message', 'l1')),
  payload_json TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'dispatched', 'completed', 'failed')),
  result_json TEXT,
  error_code TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_same_account_requests_account ON same_account_requests(account_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_same_account_requests_sender ON same_account_requests(sender_address_code, status, created_at);

-- 第三期：可信设备确认（敏感操作额外设备确认）
CREATE TABLE IF NOT EXISTS trusted_confirmations (
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  action TEXT NOT NULL,
  summary TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'consumed', 'expired')),
  created_at INTEGER NOT NULL,
  decided_at INTEGER,
  decided_by TEXT,
  expires_at INTEGER NOT NULL,
  consumed_at INTEGER,
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_trusted_confirmations_account ON trusted_confirmations(account_id, status, created_at);
`;

function getDb() {
  if (db) return db;
  const file = config.accountDbPath();
  fs.mkdirSync(config.accountDataDir(), { recursive: true });
  db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL;');
  db.exec('PRAGMA busy_timeout = 5000;');
  db.exec('PRAGMA foreign_keys = ON;');
  db.exec(SCHEMA);
  // 老库增量补列（只向前兼容，不重建表、不动历史行）。
  const accountColumns = db.prepare('PRAGMA table_info(accounts)').all();
  if (!accountColumns.some((column) => column.name === 'avatar_version')) {
    db.exec('ALTER TABLE accounts ADD COLUMN avatar_version INTEGER NOT NULL DEFAULT 0');
  }
  // 老库增量补列（只向前兼容，不重建表、不动历史行）：状态上报间隔秒数，默认 60 秒保持原行为。
  const deviceColumns = db.prepare('PRAGMA table_info(account_devices)').all();
  if (!deviceColumns.some((column) => column.name === 'status_report_interval_sec')) {
    db.exec(
      'ALTER TABLE account_devices ADD COLUMN status_report_interval_sec INTEGER NOT NULL DEFAULT 60',
    );
  }
  return db;
}

function closeDb() {
  if (!db) return;
  try {
    db.close();
  } catch (_) {
    // 关闭失败不覆盖调用方正在处理的错误
  }
  db = null;
}

/// 顺手清理明显过期的行，避免一次性 token / nonce 表无限增长。
function pruneExpired(now) {
  const d = getDb();
  const cutoff = now - 24 * 60 * 60 * 1000;
  d.prepare('DELETE FROM email_tokens WHERE expires_at < ?').run(cutoff);
  d.prepare('DELETE FROM captcha_tokens WHERE expires_at < ?').run(now - 60 * 1000);
  d.prepare('DELETE FROM bind_nonces WHERE expires_at < ?').run(now);
  d.prepare('DELETE FROM login_challenges WHERE expires_at < ?').run(cutoff);
  d.prepare('DELETE FROM sessions WHERE expires_at < ?').run(now - 30 * 24 * 60 * 60 * 1000);
  d.prepare('DELETE FROM device_archives WHERE expires_at < ?').run(now);
  d.prepare('DELETE FROM archive_access WHERE expires_at < ?').run(now);
  d.prepare(
    "DELETE FROM email_tokens WHERE purpose = 'archive_code' AND (expires_at < ? OR consumed_at IS NOT NULL)",
  ).run(now);
  // 同账号快捷请求：过期仍未完成的标 failed(expired)，超过 24 小时的终态记录清理掉。
  d.prepare(
    "UPDATE same_account_requests SET status = 'failed', error_code = 'expired', updated_at = ? WHERE status IN ('pending', 'dispatched') AND expires_at < ?",
  ).run(now, now);
  d.prepare('DELETE FROM same_account_requests WHERE created_at < ?').run(
    now - 24 * 60 * 60 * 1000,
  );
  d.prepare(
    "UPDATE trusted_confirmations SET status = 'expired' WHERE status = 'pending' AND expires_at < ?",
  ).run(now);
  d.prepare('DELETE FROM trusted_confirmations WHERE created_at < ?').run(
    now - 24 * 60 * 60 * 1000,
  );
  d.prepare('DELETE FROM archive_code_guards WHERE updated_at < ?').run(now - 24 * 60 * 60 * 1000);
  // 安全审计保留 90 天：原实现从不清理 audit_log，长期运行 SQLite 无限增长。
  d.prepare('DELETE FROM audit_log WHERE created_at < ?').run(now - 90 * 24 * 60 * 60 * 1000);
}

module.exports = { getDb, closeDb, pruneExpired };
