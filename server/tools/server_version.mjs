#!/usr/bin/env node
/**
 * 服务端版本号解析（stamp_server_headers.mjs / gen_server_manifest.mjs 共用）。
 *
 * 为什么不再以「最近 git tag」为默认值：标准发版流程直到最后一步（base.md §10.2 步骤 13.1）
 * 才打新 tag，而服务端头块/清单要在步骤 1.1（发版前）就盖章。此时 `git describe --tags`
 * 仍指向上一个版本，头块与清单会提前写旧版本；等新 tag 打出来，CI 的 server:verify 又会红。
 *
 * 口径（优先级从高到低）：
 *   1. `SERVER_VERSION` 环境变量（CI / 手工覆盖）；
 *   2. `--version vX.Y.Z` 参数（直接调工具脚本时）；
 *   3. 仓库根 `pubspec.yaml` 的 `version:`（去掉 `+N`，补 `v`）—— 发版版本单一真值；
 *   4. `server/server-manifest.json` 里已有的 `version`（旧仓库/浅克隆兜底）；
 *   5. `v0.0.0`（仅全部缺失时）。
 *
 * 这样无论 stamp / manifest / verify 在打 tag 前、CI 分支上还是 tag 之后运行，三处取值一致。
 */

import fs from 'node:fs';
import path from 'node:path';

const TOOLS_DIR = import.meta.dirname;
const SERVER_ROOT = path.resolve(TOOLS_DIR, '..');
const REPO_ROOT = path.resolve(SERVER_ROOT, '..');
const DEFAULT_PUBSPEC = path.join(REPO_ROOT, 'pubspec.yaml');
const DEFAULT_MANIFEST = path.join(SERVER_ROOT, 'server-manifest.json');

/** 统一成 `v` 前缀；接受 `1.6.13` / `v1.6.13`。 */
export function normalizeVersion(raw) {
  const text = String(raw || '').trim();
  if (!text) return '';
  return /^\d/.test(text) ? `v${text}` : text;
}

function cliVersion(argv) {
  for (let i = 0; i < argv.length; i += 1) {
    const arg = String(argv[i] || '');
    if (arg === '--version') return argv[i + 1] || '';
    if (arg.startsWith('--version=')) return arg.slice('--version='.length);
  }
  return '';
}

function pubspecVersion(pubspecPath) {
  try {
    const text = fs.readFileSync(pubspecPath, 'utf8');
    const match = text.match(/^version:\s*([^\s#]+)/m);
    if (!match) return '';
    // Flutter 的 `version: 1.6.13+222` —— `+N` 是构件号，不是版本号。
    return normalizeVersion(match[1].split('+')[0]);
  } catch {
    return '';
  }
}

function manifestVersion(manifestPath) {
  try {
    const parsed = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
    return normalizeVersion(parsed && parsed.version);
  } catch {
    return '';
  }
}

/** 解析当前应写入头块 / 清单的服务端版本号。参数可注入，便于测试。 */
export function resolveServerVersion({
  argv = process.argv.slice(2),
  env = process.env,
  pubspecPath = DEFAULT_PUBSPEC,
  manifestPath = DEFAULT_MANIFEST,
} = {}) {
  const fromEnv = normalizeVersion(env.SERVER_VERSION);
  if (fromEnv) return fromEnv;

  const fromCli = normalizeVersion(cliVersion(argv));
  if (fromCli) return fromCli;

  const fromPubspec = pubspecVersion(pubspecPath);
  if (fromPubspec) return fromPubspec;

  const fromManifest = manifestVersion(manifestPath);
  if (fromManifest) return fromManifest;

  return 'v0.0.0';
}
