'use strict';

// 服务端「运行时文件」范围发现：版本清单（tools/server_file_set.json）是手写名单，
// 这里按目录递归扫描实际运行时文件，给 manifest 生成器与测试守卫提供同一份判据。
//
// 纳入范围：server.js、lib/**/*.js（递归所有子目录，含 lib/account/、lib/fnthink/、lib/routes/）、
// package.json、package-lock.json、protocol/fnthink-v1.json。
// 不纳入：test/、tools/、data/、node_modules/、*.md、Dockerfile 等开发/文档/数据文件，
// 以及 public/** 静态站资源与 public/apks/ 产物（静态资源不带头块，不走版本哈希自检）。

const fs = require('fs');
const path = require('path');

function walkJsFiles(dir, relPrefix, out) {
  if (!fs.existsSync(dir)) return;
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const rel = `${relPrefix}/${entry.name}`;
    if (entry.isDirectory()) {
      walkJsFiles(path.join(dir, entry.name), rel, out);
    } else if (entry.isFile() && entry.name.endsWith('.js')) {
      out.push(rel);
    }
  }
}

function discoverRuntimeFiles(serverRoot) {
  const files = ['server.js'];
  walkJsFiles(path.join(serverRoot, 'lib'), 'lib', files);
  files.push('package.json', 'package-lock.json', 'protocol/fnthink-v1.json');
  return files.sort();
}

function runtimeFileSetDrift(serverRoot, listedFiles) {
  const discovered = discoverRuntimeFiles(serverRoot);
  const listed = [...new Set(listedFiles)].sort();
  const discoveredSet = new Set(discovered);
  const listedSet = new Set(listed);
  return {
    discovered,
    missing: discovered.filter((rel) => !listedSet.has(rel)),
    unexpected: listed.filter((rel) => !discoveredSet.has(rel)),
  };
}

module.exports = { discoverRuntimeFiles, runtimeFileSetDrift };