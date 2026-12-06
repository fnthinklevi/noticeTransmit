#!/usr/bin/env node
/**
 * 生成 `server/server-manifest.json`（T-SV 片2）。
 *
 * 这是一份**构建产物**：版本号取仓库当前 tag，commit 取生成时的 HEAD，
 * 逐文件 sha256。运行时由 `lib/serverVersion.js` 读它做自检，`/health` 把结论报出去。
 *
 * 用法：
 *   npm run server:manifest            # 写盘
 *   npm run server:manifest -- --check # 不写盘，只校验现有清单是否与文件一致（CI 用）
 *
 * ⚠ `--check` 比的是**哈希**，不比 generatedAt/commit：那两枚每次生成都会变，
 *   拿它们做判据只会在 CI 上永远红，然后被人关掉。
 * ⚠ 清单本身不在名单里（`server_file_set.json`）—— 否则它算自己的哈希，永远对不上。
 */

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';

const SERVER_ROOT = path.resolve(import.meta.dirname, '..');
const REPO_ROOT = path.resolve(SERVER_ROOT, '..');
const SET_FILE = path.join(SERVER_ROOT, 'tools', 'server_file_set.json');
const OUT_FILE = path.join(SERVER_ROOT, 'server-manifest.json');

const CHECK_ONLY = process.argv.includes('--check');

function git(args) {
  try {
    return execFileSync('git', args, { cwd: REPO_ROOT, encoding: 'utf8' }).trim();
  } catch {
    return '';
  }
}

function fallbackVersion() {
  // 浅克隆没有 tag（CI 默认 fetch-depth:1）：退回现有清单那一枚，
  // 让 `--check` 校验的是"文件与清单是否一致"，而不是"checkout 有没有带 tag"。
  try {
    return JSON.parse(fs.readFileSync(OUT_FILE, 'utf8')).version;
  } catch {
    return 'v0.0.0';
  }
}

const version =
  process.env.SERVER_VERSION || git(['describe', '--tags', '--abbrev=0']) || fallbackVersion();
const commit = process.env.SERVER_COMMIT || git(['rev-parse', '--short', 'HEAD']) || 'unknown';

const { files } = JSON.parse(fs.readFileSync(SET_FILE, 'utf8'));
const hashes = {};
const missing = [];
for (const rel of [...files].sort()) {
  const abs = path.resolve(SERVER_ROOT, rel);
  try {
    hashes[rel] = crypto
      .createHash('sha256')
      .update(fs.readFileSync(abs, 'utf8').replace(/\r\n/g, '\n'), 'utf8')
      .digest('hex');
  } catch {
    missing.push(rel);
  }
}

if (missing.length) {
  console.error(`✗ 清单里有 ${missing.length} 个文件读不到，拒绝生成：`);
  for (const m of missing) console.error(`  - ${m}`);
  process.exit(2);
}

const next = {
  _why: '服务端版本清单（构建产物）。由 npm run server:manifest 生成；运行时由 lib/serverVersion.js 逐文件 sha256 自检，/health 报 match/drift/unknown。不要手改：改文件请重跑 stamp + manifest。',
  version,
  commit,
  generatedAt: new Date().toISOString(),
  algorithm: 'sha256',
  fileCount: Object.keys(hashes).length,
  files: hashes,
};

if (CHECK_ONLY) {
  let current = null;
  try {
    current = JSON.parse(fs.readFileSync(OUT_FILE, 'utf8'));
  } catch {
    console.error('✗ server/server-manifest.json 缺失或不是合法 JSON');
    process.exit(1);
  }
  const drift = [];
  const all = new Set([...Object.keys(current.files || {}), ...Object.keys(hashes)]);
  for (const rel of [...all].sort()) {
    if ((current.files || {})[rel] !== hashes[rel]) drift.push(rel);
  }
  if (drift.length) {
    console.error(`✗ 清单与当前文件不一致（${drift.length} 个）：请重跑 npm run server:manifest`);
    for (const d of drift) console.error(`  - ${d}`);
    process.exit(1);
  }
  if (current.version !== version) {
    console.error(`✗ 清单版本 ${current.version} ≠ 当前 tag ${version}`);
    process.exit(1);
  }
  console.log(`✓ 清单与 ${Object.keys(hashes).length} 个文件一致（${version}）`);
  process.exit(0);
}

fs.writeFileSync(OUT_FILE, `${JSON.stringify(next, null, 2)}\n`, 'utf8');
console.log(
  `✓ 已写 server/server-manifest.json：${next.version}+${next.commit}，${next.fileCount} 个文件`,
);
