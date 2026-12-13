#!/usr/bin/env node
/**
 * 给「服务端版本清单」里的每个文件写/更新头注释（T-SV 片1）。
 *
 * 为什么要有这个脚本：头注释里的五样东西（文件、文件版本、版本号、作者、修改人、日期）
 * 如果靠人抄，第一份就会漂 —— 漂的表现不是报错，而是「清单说 v1.6.9、文件里写着 v1.6.8」，
 * 那种不一致没有任何一处会自动发现。所以三件事都收在这里：
 *   ① 插入/覆盖头块（幂等：重复跑不产生 diff）；
 *   ② `fileVersion` 由**去掉头块之后的正文哈希**决定，正文变了才 +1；
 *   ③ 作者/修改人/日期取 git 的真实记录，而不是脚本运行时刻。
 *
 * 用法：
 *   node tools/stamp_server_headers.mjs            # 写盘
 *   node tools/stamp_server_headers.mjs --check    # 只检查（CI/verify 用），有差异就 exit 1
 *
 * ⚠ 只处理 `tools/server_file_set.json` 里的名单；名单外的文件一个字节都不碰。
 * ⚠ JSON 没有注释语法，改写为顶层 `_file` 对象（合法 JSON，npm/契约解析都忽略未知键）。
 */

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';

const SERVER_ROOT = path.resolve(import.meta.dirname, '..');
const REPO_ROOT = path.resolve(SERVER_ROOT, '..');
const SET_FILE = path.join(SERVER_ROOT, 'tools', 'server_file_set.json');
const META_FILE = path.join(SERVER_ROOT, 'tools', 'server_file_meta.json');

const CHECK_ONLY = process.argv.includes('--check');
const BEGIN = '/* @fnthink-file';
const JSON_KEY = '"_file"';

function git(args, cwd) {
  try {
    return execFileSync('git', args, { cwd, encoding: 'utf8' }).trim();
  } catch {
    return '';
  }
}

function repoPathOf(rel) {
  return rel.startsWith('../') ? rel.slice(3) : `server/${rel}`;
}

/** 头块里写的路径：契约在 server/protocol/ 下，直接写成 `server/protocol/…`。 */
function displayPathOf(rel) {
  return rel.startsWith('../') ? rel.slice(3) : `server/${rel}`;
}

function shortAuthor(name) {
  const n = String(name || '').trim();
  if (!n) return '—';
  if (n.includes('[bot]')) return 'CI（GitHub Actions）';
  return n;
}

const GIT_USER = git(['config', 'user.name'], REPO_ROOT) || 'fnthinklevi';
const GIT_EMAIL = git(['config', 'user.email'], REPO_ROOT) || '';

function gitInfo(rel) {
  const p = repoPathOf(rel);
  const first = git(['log', '--diff-filter=A', '--follow', '--format=%an', '--', p], REPO_ROOT)
    .split('\n')
    .filter(Boolean)
    .pop();
  const last = git(['log', '-1', '--format=%an%x1f%ad', '--date=short', '--', p], REPO_ROOT);
  const [modifier, date] = last ? last.split('\x1f') : ['', ''];
  return {
    author: shortAuthor(first || modifier || GIT_USER),
    modifier: shortAuthor(modifier || GIT_USER),
    date: date || new Date().toISOString().slice(0, 10),
  };
}

function readVersion() {
  const fromEnv = process.env.SERVER_VERSION;
  if (fromEnv) return fromEnv;
  const tag = git(['describe', '--tags', '--abbrev=0'], REPO_ROOT);
  if (tag) return tag;
  // 浅克隆（CI 默认 fetch-depth:1）没有 tag：退回清单里那一枚，
  // 否则头块会被判成 `v0.0.0`，与清单里真实的版本号对不上 —— 那是 checkout 的差异，
  // 不是代码的差异，拿它当红只会训练人去关闸门。
  try {
    return JSON.parse(fs.readFileSync(path.join(SERVER_ROOT, 'server-manifest.json'), 'utf8'))
      .version;
  } catch {
    return 'v0.0.0';
  }
}

/** 去掉已有的头块，返回 { body, header }。JS 与 JSON 两种形状分开认。 */
function splitHeader(rel, text) {
  if (rel.endsWith('.json')) {
    const m = text.match(/^\{\r?\n {2}"_file": \{[\s\S]*?\r?\n {2}\},(\r?\n)/);
    if (!m) return { body: text, hasHeader: false };
    const body = `{${m[1]}${text.slice(m[0].length)}`;
    return { body, hasHeader: true };
  }
  const m = text.match(/^\/\* @fnthink-file[\s\S]*?\*\/\r?\n(\r?\n)?/);
  if (!m) return { body: text, hasHeader: false };
  return { body: text.slice(m[0].length), hasHeader: true };
}

function jsHeader(rel, meta) {
  return [
    BEGIN,
    ` * @file        ${displayPathOf(rel)}`,
    ` * @fileVersion ${meta.fileVersion}`,
    ` * @version     ${meta.version}`,
    ` * @author      ${meta.author}`,
    ` * @modifier    ${meta.modifier}`,
    ` * @date        ${meta.date}`,
    ' *',
    ' * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由',
    ' * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。',
    ' * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。',
    ' */',
    '',
    '',
  ].join('\n');
}

function jsonMeta(rel, meta) {
  const obj = {
    file: displayPathOf(rel),
    fileVersion: meta.fileVersion,
    version: meta.version,
    author: meta.author,
    modifier: meta.modifier,
    date: meta.date,
    note: '属于服务端版本清单（server/tools/server_file_set.json）；由 npm run server:stamp 维护',
  };
  const lines = Object.entries(obj).map(
    ([k, v]) => `    ${JSON.stringify(k)}: ${JSON.stringify(v)}`,
  );
  return `  ${JSON_KEY}: {\n${lines.join(',\n')}\n  },\n`;
}

function insertHeader(rel, body, meta) {
  if (rel.endsWith('.json')) {
    // 顶层必须是对象：`{` 后立刻放 `_file`
    const idx = body.indexOf('{');
    const rest = body.slice(idx + 1).replace(/^\r?\n/, '');
    return `${body.slice(0, idx + 1)}\n${jsonMeta(rel, meta)}${rest}`;
  }
  return `${jsHeader(rel, meta)}${body}`;
}

function hashOf(text) {
  return crypto.createHash('sha256').update(text, 'utf8').digest('hex');
}

const setJson = JSON.parse(fs.readFileSync(SET_FILE, 'utf8'));
const files = setJson.files;
const version = readVersion();

let meta = {};
if (fs.existsSync(META_FILE)) {
  meta = JSON.parse(fs.readFileSync(META_FILE, 'utf8'));
}

const nextMeta = {};
const changes = [];

for (const rel of files) {
  const abs = path.resolve(SERVER_ROOT, rel);
  if (!fs.existsSync(abs)) {
    console.error(`✗ 清单里的文件不存在：${rel}`);
    process.exit(2);
  }
  const raw = fs.readFileSync(abs, 'utf8');
  const eol = raw.includes('\r\n') ? '\r\n' : '\n';
  const normalized = raw.replace(/\r\n/g, '\n');
  const { body } = splitHeader(rel, normalized);
  const digest = hashOf(body);
  const prev = meta[rel];
  const bodyChanged = !prev || prev.hash !== digest;
  const fileVersion = !prev ? 1 : bodyChanged ? prev.fileVersion + 1 : prev.fileVersion;
  // ⚠ 头块自己会改变文件，所以「修改人/日期」不能取**当前** HEAD 的那次提交：
  //   写完头块再提交，HEAD 就变成这次提交，下一次 --check 又要改 —— 自指的无限抖动。
  //   口径固定成：正文没变 ⇒ 沿用上一次记录；正文变了 ⇒ 记「改它的人 + 今天」；
  //   作者只在第一次（或文件新出现）时从 git 的首次提交取一次，之后不动。
  const info = bodyChanged
    ? {
        author: prev ? prev.author : gitInfo(rel).author,
        modifier: GIT_USER,
        date: new Date().toISOString().slice(0, 10),
      }
    : { author: prev.author, modifier: prev.modifier, date: prev.date };

  const nextText = insertHeader(rel, body, {
    fileVersion,
    version,
    author: info.author,
    modifier: info.modifier,
    date: info.date,
  });

  const finalText = eol === '\r\n' ? nextText.replace(/\n/g, '\r\n') : nextText;
  if (finalText !== raw) {
    changes.push(rel);
    if (!CHECK_ONLY) fs.writeFileSync(abs, finalText, 'utf8');
  }

  nextMeta[rel] = {
    fileVersion,
    hash: digest,
    version,
    author: info.author,
    modifier: info.modifier,
    date: info.date,
  };
}

// ⚠ 头块文本没变 ≠ 记录没变：如果上一次写文件成功、写 meta 失败（或 meta 被回滚、手改），
// 这次会算出与 meta 不同的 nextMeta，却因为 changes 为空而不落盘 —— fileVersion 从此卡住，
// 而 --check 只看头块文本，照样报绿。所以 changes 为空时还要把 meta 比一遍。
//
// ⚠ 报错要**指名是哪一格**落后（R97）：只说「meta 过期」而不说是哪个文件，运维只能全量
// 重盖章去猜；而这条路径恰好只会在「头块都对、meta 不对」时触发，恰恰是最需要点名的那一格。
const metaText = `${JSON.stringify(nextMeta, null, 2)}\n`;
const metaStale = !fs.existsSync(META_FILE) || fs.readFileSync(META_FILE, 'utf8') !== metaText;
// 点名要覆盖两个方向：名单里的格对不上，以及 meta 里留着名单外的格（后者会被 nextMeta 丢弃，
// 但它是真实发生过的一种「meta 落后」—— 文件删了、记录没删）。
const staleMetaKeys = [
  ...files.filter(
    (rel) => !meta[rel] || JSON.stringify(meta[rel]) !== JSON.stringify(nextMeta[rel]),
  ),
  ...Object.keys(meta).filter((rel) => !nextMeta[rel]),
];

if (changes.length === 0 && staleMetaKeys.length === 0 && !metaStale) {
  console.log(`✓ ${files.length} 个文件的头块已是最新（${version}）`);
} else if (CHECK_ONLY) {
  if (changes.length > 0) {
    console.error(`✗ ${changes.length} 个文件的头块缺失或过期（${version}）：`);
    for (const c of changes) console.error(`  - ${c}`);
  }
  if (staleMetaKeys.length > 0) {
    console.error(
      `✗ tools/server_file_meta.json 与正文不符（${staleMetaKeys.length} 格，${version}）：`,
    );
    for (const c of staleMetaKeys) console.error(`  - ${c}`);
  } else if (metaStale) {
    // 内容等价、只是键序/缩进不同：没有哪一格「落后」，不许编一个名字出来。
    console.error(
      `✗ tools/server_file_meta.json 的序列化形态不一致（${version}）：内容等价，重写即一致`,
    );
  }
  process.exit(1);
} else {
  fs.writeFileSync(META_FILE, metaText, 'utf8');
  // 措辞分开：头块没动时别说「已写 0 个文件的头块」—— 那句话读起来像什么都没做，
  // 而实际补的是 meta（fileVersion 卡死的正是这一格）。
  if (changes.length > 0) {
    console.log(
      `✓ 已写 ${changes.length} 个文件的头块（${version}），状态：tools/server_file_meta.json`,
    );
    for (const c of changes) console.log(`  ~ ${c}`);
  } else {
    console.log(
      `✓ 头块无变化；已补写 tools/server_file_meta.json（${staleMetaKeys.length} 格落后，${version}）`,
    );
    for (const c of staleMetaKeys) console.log(`  ~ ${c}`);
  }
}

if (GIT_EMAIL && !GIT_USER) {
  console.error('⚠ 没读到 git user.name，作者字段用了占位值');
}
