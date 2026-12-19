/* @fnthink-file
 * @file        server/lib/fnthink/table.js
 * @fileVersion 4
 * @version     v1.6.13
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

// fnthink 各表的落盘底座（T27 建立，T34-B 抽出一处共用）。
//
// 这里放的是**与具体表无关**的三件事：0600 权限 + 原子写 + 明文凭证闸门。
// 抽出来的理由和当初写它的理由一样：闸门复制一份就会漂移一份，
// 而"消息表也自己扫一遍"的下场是——某张表哪天忘了扫，没人会报错。
// devicestore / messagestore 都从这里过，谁都不许再写第二份。

'use strict';

const path = require('path');

const { DATA_DIR, readJsonFile, writeJsonFile, STORE_CORRUPT_CODE } = require('../store');
const { assertSupported, loadContract } = require('./contract');
const { alphabetFromContract, lengthFromContract, normalize } = require('./credentials');

const FILE_MODE = 0o600;
const TABLE_VERSION = 1;
/// B60：表头版本不认识时给一个可判种类，调用方不必比对错误文案。
const TABLE_VERSION_CODE = 'FNTHINK_TABLE_VERSION';

/// 会被当成"存了明文凭证"的字段名；以 `Digest` 结尾的除外（那正是允许落盘的形式）。
const SECRETISH = /pairingcode|secret|token|privatekey|passphrase|pin/i;
const DIGEST_ONLY = /digest$/i;
const HEX64 = /^[0-9a-f]{64}$/;

/** 深扫结构，拒绝任何"像凭证却不是摘要"的字段。 */
function assertNoPlaintextSecrets(contract, node, trail) {
  const where = trail || '$';
  if (Array.isArray(node)) {
    node.forEach((item, i) => assertNoPlaintextSecrets(contract, item, `${where}[${i}]`));
    return;
  }
  if (node && typeof node === 'object') {
    for (const [key, value] of Object.entries(node)) {
      const at = `${where}.${key}`;
      if (SECRETISH.test(key) && !DIGEST_ONLY.test(key)) {
        throw new Error(`${at} 看起来是明文凭证，一律不落盘（要存就存摘要，键名以 Digest 结尾）`);
      }
      if (DIGEST_ONLY.test(key) && typeof value === 'string' && !HEX64.test(value)) {
        throw new Error(`${at} 以 Digest 结尾却不是 64 位十六进制摘要：${value}`);
      }
      // 键名可以起错，值不会说谎：任何字段里塞进一把"形状正确的口令"都拦下来，
      // 于是 `name: '口令是 XXXXXXXXXXXXXXXXXXXX'` 这种"就存这一次"也过不去。
      if (typeof value === 'string' && looksLikeCredential(contract, value)) {
        throw new Error(`${at} 的值是一把形状完整的口令（${value.length} 位），拒绝落盘`);
      }
      assertNoPlaintextSecrets(contract, value, at);
    }
  }
}

/// 只认**秘密**那两档长度（配对口令、端点长期口令）。地址码是公开标识，不参与判定。
function looksLikeCredential(contract, text) {
  const normalized = normalize(alphabetFromContract(contract), text);
  if (normalized === null) return false;
  const lengths = ['pairingCode', 'endpointSecret'].map((which) => {
    try {
      return lengthFromContract(contract, which);
    } catch (e) {
      return -1;
    }
  });
  return lengths.includes(normalized.length);
}

/// 表头版本坏了不许当空表：空表会在下一次 saveTable 被落盘，等于把
/// "未知版本"确认成"清空"（B60）。读不到文件仍回空表 —— 那是首次启动，不是损坏。
function tableVersionError(filePath, found) {
  const err = new Error(
    `${filePath} 的 version=${JSON.stringify(found)}，本进程只认 ${TABLE_VERSION}：` +
      '拒绝按空表继续（继续会在下一次落盘把新版本数据覆盖掉）',
  );
  err.code = TABLE_VERSION_CODE;
  return err;
}

function loadTable(filePath, key) {
  // B59：坏文件必须抛，不能回空表 —— 否则下一次 save 就把"损坏"落成"清空"。
  const raw = readJsonFile(filePath, null, { onCorrupt: 'throw' });
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return {};
  if (raw.version !== TABLE_VERSION) throw tableVersionError(filePath, raw.version);
  if (!raw[key] || typeof raw[key] !== 'object') return {};
  return raw[key];
}

/// 表读不了的两类可恢复语义：版本不认识 / 文件坏了。调用方要降级或分流时
/// 只认这枚判据，不许自己比对错误文案（B60-O2 / O3）。
function isTableReadError(e) {
  return !!e && (e.code === TABLE_VERSION_CODE || e.code === STORE_CORRUPT_CODE);
}

/// 写咽喉自己读的这份契约：与调用方传进来的无关，就是为了让"任何一次落盘"都过同一道闸。
let writeContract = null;
function contractForWrite() {
  if (!writeContract) writeContract = assertSupported(loadContract());
  return writeContract;
}

function saveTable(filePath, key, table) {
  assertNoPlaintextSecrets(contractForWrite(), table, key);
  // 写不进去必须抛：静默返回会让调用方以为"设备已登记 / 口令已消耗"，
  // 而对端什么都不知道 —— 宁可 500，也不要一次假装成功的配对。
  if (!writeJsonFile(filePath, { version: TABLE_VERSION, [key]: table }, { mode: FILE_MODE })) {
    throw new Error(`写入 ${filePath} 失败（没落盘就不算成功）`);
  }
  return table;
}

module.exports = {
  DATA_DIR,
  FILE_MODE,
  TABLE_VERSION,
  TABLE_VERSION_CODE,
  assertNoPlaintextSecrets,
  contractForWrite,
  isTableReadError,
  loadTable,
  looksLikeCredential,
  saveTable,
};
