/* @fnthink-file
 * @file        server/lib/account/db.js
 * @fileVersion 1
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
  updated_at INTEGER NOT NULL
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
}

module.exports = { getDb, closeDb, pruneExpired };
