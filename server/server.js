/* @fnthink-file
 * @file        server/server.js
 * @fileVersion 2
 * @version     v1.6.12
 * @author      fnthinklevi
 * @modifier    fnthinklevi
 * @date        2026-12-13
 *
 * 本文件属于服务端版本清单（server/tools/server_file_set.json）。头块由
 * `npm run server:stamp` 维护：正文改动会 +1 fileVersion，作者/修改人/日期取 git 记录。
 * 不要手改这几行；改完请重跑 `npm run server:manifest` 并一起提交。
 */

/**
 * 服务入口：组装 Express 应用并启动，负责进程生命周期（定时持久化 / 优雅关闭）
 *
 * 路由与业务逻辑已拆分至 lib/（store / otp / middleware / routes / app）。
 */

require('dotenv').config({ quiet: true });
const app = require('./lib/app');
const store = require('./lib/store');
const { enforceSingleInstance } = require('./lib/singleInstance');

const PORT = process.env.PORT || 3456;

// 单实例硬闸：数据层是进程内 Map + data/*.json，多副本会让消息/票/SSE 订阅分散，
// 表现是"消息到了设备不醒"（见 lib/singleInstance.js 头注释）。必须在起定时器与
// listen 之前判：否则 cluster worker 会先跑起一套后台任务再退出，留下半截状态。
const instanceLock = enforceSingleInstance({ dataDir: store.DATA_DIR });
if (instanceLock) process.once('exit', instanceLock.release);

// 定期清理 + 持久化：保存到文件防止重启丢失
setInterval(() => {
  store.cleanupRateLimitStore();
  store.saveRateLimitStore();
}, store.RATE_LIMIT_WINDOW_MS);

// 定期清理过期会话 + 持久化，避免内存无上限增长
setInterval(store.cleanupSessions, 60 * 60 * 1000);

// 优雅关闭：进程退出前持久化内存状态
function onShutdown(signal) {
  console.log(`\n[${signal}] 正在保存状态...`);
  store.saveRateLimitStore();
  store.saveSessions();
  store.saveFailedAttempts(store.failedAttempts);
  console.log(`[${signal}] 状态已保存，安全退出`);
  process.exit(0);
}
process.on('SIGTERM', () => onShutdown('SIGTERM'));
process.on('SIGINT', () => onShutdown('SIGINT'));
process.on('SIGHUP', () => onShutdown('SIGHUP'));

// 捕获未处理的 Promise rejection，防止进程崩溃
process.on('unhandledRejection', (reason, promise) => {
  console.error('Unhandled Rejection at:', promise, 'reason:', reason);
});

app.listen(PORT, () => {
  console.log('==============================');
  console.log('  更新服务已启动');
  console.log(`  端口: ${PORT}`);
  console.log(`  时间: ${new Date().toLocaleString()}`);
  console.log('==============================');
  console.log('');
  console.log('协议面（fnthink-v1，公网可达）:');
  // 清单来自 app.js 挂路由时那份（路由本身数出来的），这里不再抄一遍路径。
  // 空清单不是"没开"的委婉说法，而是**契约不可用、这段已降级 503** —— 必须当场说破，
  // 否则运维会在日志里读到一句"没有端点"，然后去查防火墙。
  const fnthinkEndpoints = app.get('fnthinkEndpoints') || [];
  if (fnthinkEndpoints.length === 0) {
    console.log('  （协议面没有起来：契约不可用，见上面的 [fnthink] 错误行）');
  }
  // 每个端点受**哪一档**管，必须逐条打出来。以前这里只印一句"限流 N/分钟/每 IP"，
  // 而三档各管不同端点之后，那句话对 /poll 和 /register 都是错的 —— 运维照着错的日志
  // 去调 env，只会把不该卡的卡死、该卡的没卡住。
  let limitView = null;
  try {
    limitView = require('./lib/fnthink/ratelimit');
  } catch (e) {
    console.log(`  （读不到限流档位：${e.message}；下面只报面的总量闸门）`);
  }
  for (const line of fnthinkEndpoints) {
    const which = limitView
      ? limitView.describeKind(limitView.endpointKindOf(line))
      : '未知（限流模块没起来）';
    console.log(`  ${line}  - ${which}`);
  }
  console.log(`  面的总量闸门（层 1，防单 IP 扇出）：${store.RATE_LIMIT_FNTHINK_MAX}/分钟/每 IP`);
  // 告警口径也要打（A4）：这一段的四个数同样只从契约读，而它决定"运维什么时候才会看到一条 near"。
  // 更要紧的是把"不落盘"打在启动第一屏 —— 空列表的含义是"这个进程起来以后没发生过"，
  // 不是"没有异常"；这句话只在文档里写着，早晚有人拿它当结论去判断"服务端没问题"。
  try {
    const { sharedTracker } = require('./lib/fnthink/anomaly');
    const a = sharedTracker().alerts;
    console.log(
      `  突增告警：near 线 = 额度的 ${a.nearQuotaRatio * 100}%，同一主体同一结论 ` +
        `${a.cooldownMs / 1000}s 内合并，内存环上限 ${a.maxActiveAlerts} 条`,
    );
    console.log(
      '    ⚠ 告警不落盘（契约 alerts.persistToDisk=false）：列表为空只代表"本进程起来以后没触发"，' +
        '不代表"没有异常"。读取：GET /api/admin/fnthink/alerts（需登录）',
    );
  } catch (e) {
    console.log(`  ⚠ 突增告警没有起来：${e.message}`);
  }
  // 体积闸挂没挂上必须看得见：没挂上时公网面静默吃管理面那把 1 MB，而"公网面有上限"这件事
  // 只在日志里存在过，没人会去验证它。
  const bodyMax = app.get('fnthinkBodyMaxBytes');
  console.log(
    bodyMax
      ? `  请求体上限（公网面，取自契约 limits.requestBodyMaxBytes）：${bodyMax} 字节`
      : '  ⚠ 请求体上限没挂上：公网面暂时吃管理面的 1 MB，原因见上面的 [fnthink] 错误行',
  );
  console.log(
    `  trust proxy = ${process.env.TRUST_PROXY || '0（未设）'} — 反代部署必须按真实跳数设置，`,
  );
  console.log(
    '    否则所有设备都算作同一个 IP，上面那份额度会被整片设备共同消耗（旧教训：限流变成整站自 DoS）',
  );
  console.log('API 接口:');
  console.log('  GET  /api/version/check           - 检查版本更新');
  console.log(
    '  GET  /api/version/region          - 地理回读（只报边缘看到的国家码，不替你选服务器）',
  );
  console.log('  POST /api/admin/login             - 管理员登录');
  console.log('  GET  /api/admin/totp/setup        - 获取二步验证设置');
  console.log('  POST /api/admin/totp/enable       - 启用二步验证');
  console.log('  POST /api/admin/totp/disable      - 禁用二步验证');
  console.log('  GET  /api/admin/totp/status       - 获取二步验证状态');
  console.log('  POST /api/admin/totp/regenerate-recovery - 重新生成恢复码');
  console.log('  GET  /api/admin/version           - 获取版本配置');
  console.log('  POST /api/admin/version           - 更新版本配置');
  console.log('  GET  /health                      - 健康检查');
  console.log('');
  console.log('静态资源:');
  console.log('  /                - 网站主页 (public/index.html)');
  console.log('  /admin.html      - 管理后台页面');
  console.log('  /apks/          - APK 文件目录');
  console.log('  (兼容) /public/... - 旧地址仍可用');
  console.log('');
  // 启动时输出 2FA 配置诊断,便于排查验证失败问题
  // B59 回执①：诊断不是启动前提。totp.json 坏了必须 fail-closed（2FA 端点继续 500），
  // 但不许把整台服务（含 /api/version 更新通道）一起拖死；任何诊断异常只记日志。
  try {
    const diag = store.getTotpConfig();
    const secretDesc = diag._decryptError
      ? '解密失败(ENCRYPTION_KEY 缺失或不匹配)'
      : diag.secret
        ? `有(${diag.secret.length}字符)`
        : '空';
    console.log(
      `  二步验证诊断: enabled=${diag.enabled} secret=${secretDesc} 恢复码=${Array.isArray(diag.recoveryCodes) ? diag.recoveryCodes.length : 0} 个 ENCRYPTION_KEY=${process.env.ENCRYPTION_KEY ? '已配置' : '未配置'}`,
    );
  } catch (e) {
    console.error(
      `  ⚠ 二步验证诊断没跑起来（服务继续启动；2FA 保持 fail-closed，修好 totp.json 后重启）：${e.code || 'UNKNOWN'} ${e.message}`,
    );
  }
  console.log(
    `  DISABLE_IP_BLOCKING=${store.DISABLE_IP_BLOCKING ? '开启(IP封锁已临时关闭)' : '关闭(IP封锁生效)'}`,
  );
});
