import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:fnthink_push/fnthink_push.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../l10n/app_localizations.dart';
import '../services/history_paging.dart';
import '../services/webhook_service.dart';
import '../services/battery_service.dart';
import '../services/temperature_service.dart';
import '../services/device_state_service.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/vendor_family.dart';
import '../services/filter_service.dart';
import '../services/fnthink_channel_service.dart';
import '../services/fnthink_contract_loader.dart';
import '../services/fnthink_account_service.dart';
import '../services/fnthink_account_phase3.dart';
import '../services/fnthink_credential_store.dart';
import '../services/fnthink_identity_service.dart';
import '../services/fnthink_inbox_display.dart';
import '../services/fnthink_alert_display.dart';
import '../services/fnthink_inbox_service.dart';
import '../services/fnthink_peer_service.dart';
import '../services/fnthink_presence_scheduler.dart';
import '../services/fnthink_delivery_link_store.dart';
import '../services/fnthink_receive_coordinator.dart';
import '../services/fnthink_persist_retry_queue.dart';
import '../services/fnthink_receipt_watchdog.dart';
import '../services/fnthink_receiver_service.dart';
import '../services/fnthink_l3_local_state.dart';
import '../services/fnthink_remote_command_handler.dart';
import '../services/fnthink_remote_execution.dart';
import '../services/fnthink_remote_executors.dart';
import '../services/fnthink_remote_out_record.dart';
import '../services/fnthink_remote_runner.dart';
import '../services/fnthink_remote_settings.dart';
import '../services/fnthink_remote_wiring.dart';
import '../models/notification_record.dart';
import '../models/fnthink_remote_execution_record.dart';
import '../services/fnthink_notification_report.dart';
import '../services/fnthink_call_log_report.dart';
import '../services/fnthink_location_report.dart';
import '../services/fnthink_contacts_report.dart';
import '../services/fnthink_photo_report.dart';
import '../services/fnthink_read_settings.dart';
import '../services/fnthink_report_display.dart';
import '../services/fnthink_sms_retention.dart';
import '../services/fnthink_shortcut_registry.dart';
import '../services/fnthink_sms_search_report.dart';
import '../services/platform_channel.dart';
import '../services/remote_credential_store.dart';
import '../services/remote_execution_notifier.dart';
import '../services/secure_storage_service.dart';
import '../services/active_channels.dart';
import '../services/fnthink_settings.dart';
import '../services/update_service.dart';
import '../services/update_server_regions.dart';
import '../services/device_info_service.dart';
import '../services/theme_service.dart';
import '../services/email_service.dart';
import '../services/locale_service.dart';
import '../services/app_channel_service.dart';
import '../services/channel_descriptor_service.dart';
import '../services/channel_display.dart';
import '../services/channel_health_store.dart';
import '../services/channel_probe_service.dart';
import '../services/installed_apps_service.dart';
import '../services/sms_service.dart';

final GetIt getIt = GetIt.instance;

void setupLocator() {
  getIt.registerLazySingleton<WebhookService>(() => WebhookService());
  getIt.registerLazySingleton<BatteryService>(() => BatteryService());
  getIt.registerLazySingleton<NotificationService>(() => NotificationService());
  getIt.registerLazySingleton<TemperatureService>(() => TemperatureService());
  // T24：设备状态告警（亮度 + 网络），与电量/温度同族同形（规则住 engine_rules 表）
  getIt.registerLazySingleton<DeviceStateService>(() => DeviceStateService());
  getIt.registerLazySingleton<PermissionService>(() => PermissionService());
  getIt.registerLazySingleton<FilterService>(() => FilterService());
  // T95：检查更新那一发同时是"这台更新服务器能不能用"的测量结果，接进健康度单点
  // （family=`update`、id=档位名）。⚠ 漏接的表现与幻念那一格当年同形：更新照常、
  // 页面照常，只有徽标永远"没测过"——所以这一处接线有守卫用例盯着。
  getIt.registerLazySingleton<UpdateService>(
    () => UpdateService(
      onProbe: ({required probe}) => getIt<ChannelHealthStore>().record(
        kUpdateHealthFamily,
        probe.region.name,
        reachable: probe.reachable,
        latencyMs: probe.latencyMs,
        httpCode: probe.httpCode,
      ),
    ),
  );
  getIt.registerLazySingleton<DeviceInfoService>(() => DeviceInfoService());
  getIt.registerLazySingleton<ThemeService>(() => ThemeService());
  getIt.registerLazySingleton<EmailService>(() => EmailService());
  getIt.registerLazySingleton<LocaleService>(() => LocaleService());
  getIt.registerLazySingleton<SmsService>(() => SmsService());
  getIt.registerLazySingleton<AppChannelService>(() => AppChannelService());
  // 通道描述符缓存：设置页的表单字段 / 类型选择器 / 显隐都按它渲染（第 5 步）
  getIt.registerLazySingleton<ChannelDescriptorService>(
    () => ChannelDescriptorService(),
  );
  // 健康度缓存单点（第 6 步）：webhook / 应用通道 / 邮件三族共用一份读写与时效口径
  getIt.registerLazySingleton<ChannelHealthStore>(() => ChannelHealthStore());
  getIt.registerLazySingleton<InstalledAppsService>(
    () => InstalledAppsService(),
  );
  // 6e：三族「进页刷新通道状态」的非侵入探测调度（依赖上面的健康单点，注册顺序要紧）
  getIt.registerLazySingleton<ChannelProbeService>(() => ChannelProbeService());

  // ── 幻念推送 · 收货链路（#126 第四片）──
  // ⚠ 注册的是"能启停的对象"，**不是"已经在跑的循环"**：起不起由总开关决定，而开关默认是关的
  //    （这台设备从没同意过"通知内容经服务器中转"，T44 与 T56 的一次性同意没接上之前不该被翻开）。
  // 都是 lazy：注册本身不做 IO —— 契约要读随包资源、地址码要读 EncryptedSharedPreferences，
  // 那两件事发生在第一次 startIfEnabled 里，不在 setupLocator 里。
  getIt.registerLazySingleton<FnthinkContractLoader>(
    () => FnthinkContractLoader(),
  );
  // 可选账号体系（二期）：两站登录/绑定/状态上报。lazy 注册本身不碰安全存储，
  // 第一次进账号页才 init；不登录时它不会启动任何定时器。
  getIt.registerLazySingleton<FnthinkAccountService>(
    () => FnthinkAccountService(
      contracts: getIt<FnthinkContractLoader>(),
      credentialsBuilder: () async => FnthinkCredentialStore(
        contract: await getIt<FnthinkContractLoader>().load(),
      ),
      snapshotReader: () => getIt<DeviceInfoService>().getDeviceSnapshot(),
      requestExecutor: (request) async {
        final contract = await getIt<FnthinkContractLoader>().load();
        final settings = FnthinkSettings(contract: contract);
        if (!await settings.hasRelayConsent()) {
          throw const FnthinkAccountException('relay_consent_required');
        }
        if (request.targetAddressCode.isEmpty) {
          throw const FnthinkAccountException('invalid_address_code');
        }
        final coordinator = getIt<FnthinkReceiveCoordinator>();
        if (request.kind == 'message') {
          final text = (request.text ?? '').trim();
          if (text.isEmpty) {
            throw const FnthinkAccountException('invalid_request_payload');
          }
          final result = await coordinator.sendNotice(
            peer: request.targetAddressCode,
            title: '',
            text: text,
          );
          if (result.status != FnthinkSendStatus.accepted) {
            throw FnthinkAccountException(result.reason ?? result.status.name);
          }
          return <String, Object?>{
            if (result.messageId != null && result.messageId!.isNotEmpty)
              'messageId': result.messageId!,
          };
        }
        if (request.kind == 'l1') {
          final item = (request.item ?? '').trim();
          if (item.isEmpty) {
            throw const FnthinkAccountException('invalid_request_payload');
          }
          final openedAt = DateTime.now();
          final execId = newRemoteExecutionId(
            'out|${request.targetAddressCode}|L1|$item|'
            '${openedAt.millisecondsSinceEpoch}|${request.id}',
          );
          final outRow = remoteOutRow(
            execId: execId,
            peer: request.targetAddressCode,
            level: 'L1',
            item: item,
            argument: '',
            at: openedAt,
          );
          await saveRemoteExecutionRow(outRow);
          final wire = fnthinkSameAccountL1Wire(item, execId);
          final result = await coordinator.sendNotice(
            peer: request.targetAddressCode,
            title: '',
            text: wire,
          );
          if (result.status != FnthinkSendStatus.accepted) {
            final reason = result.reason ?? result.status.name;
            await saveRemoteExecutionRow(
              remoteOutRowAfterSend(outRow, accepted: false, reason: reason),
            );
            throw FnthinkAccountException(reason);
          }
          await saveRemoteExecutionRow(outRow);
          // 等对端回执把这一行推进终态；最多 30 秒，超时按失败回传（不阻断网页继续用）。
          for (var i = 0; i < 15; i++) {
            await Future<void>.delayed(const Duration(seconds: 2));
            final row = await DatabaseHelper().remoteExecutionRecord(execId);
            if (row == null) continue;
            if (row.state == RemoteExecutionStates.done) {
              return <String, Object?>{
                'state': row.state,
                'result': row.result,
                'item': item,
              };
            }
            if (row.state == RemoteExecutionStates.failed ||
                row.state == RemoteExecutionStates.cancelled) {
              throw FnthinkAccountException(
                row.reason.isNotEmpty ? row.reason : row.state,
              );
            }
          }
          throw const FnthinkAccountException('l1_result_timeout');
        }
        throw const FnthinkAccountException('invalid_request_type');
      },
    ),
  );
  // 第三期：通知首次成功落库后，按当前绑定设置决定是否排队归档到网页只读收信。
  getIt<NotificationService>().onRecordInserted = (record) {
    unawaited(getIt<FnthinkAccountService>().archiveNotification(record));
  };
  // 「被杀之后还有人去问一次货」的那半（T33 第二片 / §4-9）。注册在协调者**之前**：
  // 协调者 factory 里那行 `getIt<FnthinkPresenceScheduler>()` 在第一次取协调者时才展开，
  // 顺序写反不会崩，但读代码的人会按这里的样子抄——装配点守卫钉的是"这一行在不在"。
  getIt.registerLazySingleton<FnthinkPresenceScheduler>(
    () => FnthinkPresenceScheduler(contracts: getIt<FnthinkContractLoader>()),
  );
  // T194 A 档：发件回执看守。注册必须排在协调者之前（它的 sync/receiveRound 闭包在**被调用时**
  // 才取协调者，所以这里只登记、不解析）。判据三条都读本机事实：
  //  - 通知历史里幻念那一格仍 pending/queued ⇒ 有发件在等回执；
  //  - `fnthink_messages` 的 out 档仍未 ack（P2-7：手动发送不写上面那一行）；
  //  - 远程执行表里 `direction=out` 仍未终态 ⇒ 等对面那一段回执（骑既有收货循环，不开第二轮询）。
  getIt.registerLazySingleton<FnthinkReceiptWatchdog>(
    () => FnthinkReceiptWatchdog(
      hasWaiting: () async {
        try {
          final rows = await DatabaseHelper()
              .getNotificationsWithUnsettledDelivery(
                beforeMs: DateTime.now().millisecondsSinceEpoch + 1,
                limit: 500,
              );
          for (final row in rows) {
            if (fnthinkDeliveryStillAwaitingReceipt(
              NotificationRecord.fromMap(row).deliveryStatus,
            )) {
              return true;
            }
          }
          // P2-7：手动发送/回传/回执不在 `notifications` 里（那一格永远不会是
          // pending/queued），所以上面的循环看不见它们。少了这一发，看守会判
          // "没有在等的" ⇒ 从不取 `/receipts` ⇒ 发出档永远停在「排队中」。
          // 下限取契约保留期：超过它的消息在服务端已经过期，不会再有回执。
          final contract = getIt<FnthinkContractLoader>().cached;
          final retentionDays =
              contract?.intOf(const ['retention', 'maxRetentionDays']) ?? 7;
          final horizon =
              DateTime.now().millisecondsSinceEpoch - retentionDays * 86400000;
          if (await DatabaseHelper().hasFnthinkOutboxAwaitingAck(
            sentAfterMs: horizon,
          )) {
            return true;
          }
        } catch (e) {
          debugPrint('[fnthink] 发件看守读未决送达失败（按没有在等的处理）：$e');
        }
        return false;
      },
      sync: () async =>
          (await getIt<FnthinkReceiveCoordinator>().syncReceipts()).applied,
      remoteWaiting: () async {
        try {
          final rows = await DatabaseHelper().loadUnsettledRemoteExecutions();
          return rows.any((r) => r.direction == kFnthinkRemoteDirectionOut);
        } catch (e) {
          debugPrint('[fnthink] 发件看守读未决远程执行失败（按没有在等的处理）：$e');
          return false;
        }
      },
      receiveRound: () async {
        await getIt<FnthinkReceiveCoordinator>().receiveOnce();
      },
    ),
  );
  // 落库失败的本地待重试队列（P1-1）。它接的是**同一个** `insertFnthinkInbox` ——
  // 刻意不另开一条写入路：否则"落库"就有了两个作者，重试成功与正式落库的判据会漂。
  //
  // 为什么需要它：`persist` 抛异常时收货循环既不显示也不 ack（① 那条不变量），
  // 剩下的唯一指望是服务端重投（`delivery.js` 的 `no_ack`，3 次、`ackDeadlineSeconds=180`）。
  // 磁盘满、SQLCipher 密钥损坏、库文件损坏都不会在 3 分钟内自愈 ⇒ 那几条就成了幽灵消息
  // （发送端拿到成功、服务端有记录、本机收件表永远没有）。
  //
  // ⚠ 它与 `SecureStorageService` 无关：那一层会抛 `SecureStorageUnavailable`、会超时，
  //   不能当"必成功"的落点。这里走普通 prefs（与 `FnthinkDeliveryLinkStore`、
  //   幻念转发待发队列同族），且**只写 String/int**（原生写过 Float 会让 `getAll` 抛）。
  getIt.registerLazySingleton<FnthinkPersistRetryQueue>(
    () =>
        FnthinkPersistRetryQueue(persist: DatabaseHelper().insertFnthinkInbox),
  );
  getIt.registerLazySingleton<FnthinkReceiveCoordinator>(
    () => FnthinkReceiveCoordinator(
      contracts: getIt<FnthinkContractLoader>(),
      receiptWatchdog: getIt<FnthinkReceiptWatchdog>(),
      signer: FnthinkKeystoreSigner(FnthinkIdentityService()),
      persist: DatabaseHelper().insertFnthinkInbox,
      // 收件显示（通知栏）。这一行与上面那行是"能不能报 displayed"的两半：只接 persist，
      // 消息会安全落到表里但永远不进通知栏，而 ack 一律报 delivered —— 服务端据此留着正文重发，
      // 于是"能慢不能丢"做成了"能存不能见"。装配点的那条守卫在
      // `test/architecture/fnthink_receive_wiring_test.dart`。
      display: (message) async {
        // T55 ③ 角标那个数：在**发通知这一刻**去数，而不是把循环开始时的数一直带着 ——
        // 一轮里可能落了好几条，中途插进来的那条也算未读。数法只有
        // `countFnthinkInboxUnread` 一处，与首页入口卡同源（不另写 list().length：
        // 那条列表带 limit，收到第 51 条起它就会开始少报）。
        final unread = await DatabaseHelper().countFnthinkInboxUnread();
        // T124② 片2：图像回传的正文是 JSON，通知栏只放契约里那行事实文字；
        // 拆不开就原样显示（旧消息/旧契约），库里的原文不动。
        final contract = getIt<FnthinkContractLoader>().cached;
        final payload = contract == null
            ? null
            : parseFnthinkReportPayload(
                contract,
                title: message.title,
                body: message.body,
              );
        final displayBody = payload == null
            ? message.body
            : (payload.text.isNotEmpty ? payload.text : message.title);
        // 2026-12-19 补：发送端收到回传后做可读化（标题 + 设备/定位/JSON 正文）。
        // 只在展示层转换，数据库里的原始标题与正文不动，旧消息/坏载荷回退原文。
        final locale = getIt.isRegistered<LocaleService>()
            ? getIt<LocaleService>().currentLocale
            : const Locale('zh');
        final l10n = lookupAppLocalizations(locale);
        final displayTitle = fnthinkReportTitle(l10n, contract, message.title);
        final readableBody = fnthinkReportDisplayBody(
          l10n: l10n,
          contract: contract,
          title: message.title,
          body: displayBody,
        );
        return FnthinkInboxDisplay().show(
          message,
          unreadCount: unread,
          displayTitle: displayTitle,
          displayBody: readableBody.isNotEmpty ? readableBody : displayBody,
        );
      },
      // 回执那一列的作者。缺它 ⇒ `ack_result`/`acked_at` 永远空着，而 T48 的收件详情
      // 一旦显示这一列就是在猜（任务 #155 那条"只有漏接才现形"的形状）。
      recordAck: DatabaseHelper().recordFnthinkInboxAck,
      // 端到端回执的作者（T154）：服务端按 `messageId` 把「对端取走了/过期了」交回来，
      // 这一格顺着转发时写下的 `messageId → 记录 id` 映射改本机历史那一行。
      // 漏接时的表现不是崩：那一格永远停在「已推送到服务器·待目标设备上线」，
      // 而对端其实早取走了 —— 全场 Dart 测试仍然绿（循环用例把 hook 当参数传）。
      // 守卫在 `test/architecture/fnthink_receive_wiring_test.dart`。
      recordDelivery: applyFnthinkDeliveryReceipt,
      // 本机配对名单的作者。T42 第五片之前这张表**一个生产写入者都没有**（表与 upsert 在
      // 前置那片就落好了，但没人调用），缺这一行的后果是：同意之后服务端那边配通了，
      // 而这一台的名单是空的 —— 下一片那个"取消配对"的入口就没有东西可取消。
      // 这条漏接全场测试仍然绿，守卫在 `test/architecture/fnthink_receive_wiring_test.dart`。
      recordPeer: DatabaseHelper().upsertFnthinkPeer,
      // 配对后改权限的本机写入者（T174）。漏接时的表现：服务端已经按新清单执行，
      // 而这一台仍按旧清单（或反过来）—— 屏幕上那份清单与实际判据各说一段。
      // 守卫与上面几条同一处（`test/architecture/fnthink_receive_wiring_test.dart`）。
      updateGrant: FnthinkPeerService().updateGrant,
      // 名单那一行的删除者（T31 B 片第二片）。⚠ 走**服务层**而不是直连表：`remove` 今天有
      // 调用方（就是这一行），所以它不是空抽象；而绕过读咽喉去摸表，名单就有两本账。
      // 缺这一行的后果与上面那行同族：撤销在服务端生效了、对面从此推不进来，而这一台的名单
      // 还留着那一行 —— 用户看到的是"点了撤销没反应"，于是再点一次。守卫在同一个装配点测试里。
      removePeer: FnthinkPeerService().remove,
      // 配对请求那一份账的作者与读口（T116）。缺 author 的后果与 `recordPeer` 同族且更狠：
      // 「我发起过什么」「对面答过没有」在本机一个字节都不留，重启即空，
      // 而界面上一切照常 —— 全场 Dart 测试仍然绿（协调者用例都把 hook 当参数传）。
      // 守卫在 `test/architecture/fnthink_receive_wiring_test.dart`。
      storePairRequest: DatabaseHelper().saveFnthinkPairRequest,
      loadPairRequests: () => DatabaseHelper().loadFnthinkPairRequests(),
      // R354：配对历史管理（长按单删 / 多选批量删 / 全部清空）。三个口都走同一份
      // `fnthink_pair_requests` 表，写后由协调者重读 `_pairLedger`；缺任一口时对应操作
      // 退化成空操作而界面不会报错 —— 守卫在 `fnthink_receive_wiring_test.dart`。
      deletePairRequest: DatabaseHelper().deleteFnthinkPairRequest,
      deletePairRequests: DatabaseHelper().deleteFnthinkPairRequests,
      clearPairRequests: DatabaseHelper().clearFnthinkPairRequests,
      // 续排闹钟（T33 第二片）。漏接的表现不是崩，是**链条悄悄断**：收货照常、界面照常，
      // 只有"被 ROM 杀掉之后"那一天没人再去问一次货；而全场 Dart 测试仍然绿
      // （协调者的用例都把 hook 当参数传进来，不经过 DI）。守卫在
      // `test/architecture/fnthink_presence_guard_test.dart`，反证在 `outputs/_presence1b.report.txt`。
      presenceNotice: getIt<FnthinkPresenceScheduler>().notice,
      // 「我发过的」那一档的作者（T43）：发送被受理之后把这一条落进 `fnthink_messages`
      // （方向 out）。漏接时的表现不是崩，是那一档**永远是空的** —— 用户发过的每一条都查不到，
      // 而全场测试仍然绿。守卫在 `test/architecture/fnthink_device_send_guard_test.dart`。
      recordSent: DatabaseHelper().insertFnthinkInbox,
      // 远程执行历史的读咽喉（片3b-2）。页面**不许**自己开表（守卫
      // `test/architecture/fnthink_receive_wiring_test.dart`），所以这两个 hook 就是
      // 那一格唯一的取货口；漏接时的表现是历史页说"读不出来"，而不是崩。
      // ⚠ 这一档此前没有翻页、吃读口缺省的 200 条 ⇒ 第 201 条起直接看不见而界面不说少
      // （T148 差异⑦）。与转发档同一个口径：续到取尽，深度由 `kHistoryPageSize` 一处管。
      loadRemoteExecutions: (direction) => drainAllPages(
        (limit, offset) => DatabaseHelper().loadRemoteExecutionRecords(
          direction: direction,
          limit: limit,
          offset: offset,
        ),
      ),
      forgetRemoteExecution: DatabaseHelper().removeRemoteExecutionRecord,
      // 设备自登记（#177）：本机在服务端设备表里那一行是**其余每一发的共同前置** ——
      // 服务端按表里那把钥匙验签，而表里的行只能由 /register 建。缺这一行时全场 Dart 测试
      // 仍然绿，而真机上所有请求都换回同形的 403 `rejected_unsigned`（用户报的「建立端点：
      // 端点没建成（rejected-unsigned）」就是这条）。守卫在
      // `test/architecture/fnthink_receive_wiring_test.dart`。
      // 名字取设备信息服务里那份（原生启动时读过一次；读不到就是空串，服务端会截断到 60）。
      registerDevice: (spec) async {
        final service = buildFnthinkReceiveService(spec);
        try {
          return await service.register(
            name: getIt<DeviceInfoService>().deviceName,
          );
        } finally {
          service.dispose();
        }
      },
      // T60（approach B）：发送的服务器可达性记进通道健康度，family=`fnthink-server`、id=服务器 host
      // （T104 片①：以前它与"这条通道最近手动测过没有"共用 `fnthink` 那个族名，两种主语挤一处）。
      // 协调者只在"拿到过服务器响应/传输失败"时调这里（本机没发出去那几种不进来）。
      // 守卫在 `test/architecture/fnthink_receive_wiring_test.dart`：漏接时发送与页面照常，
      // 只有幻念那一行的健康度永远是"没测过"。
      recordHealth: ({required host, required reachable, required latencyMs}) =>
          getIt<ChannelHealthStore>().record(
            kFnthinkServerFamily,
            host,
            reachable: reachable,
            latencyMs: latencyMs,
          ),
      // ⚠⚠ 远程执行那一格（片3c-4）。此前 `onCommand` **一个值都没接过** ——
      //   收货循环从 8.183 起就挂着它，DI 里却没有，于是远程指令消息
      //   **照常按通知弹出来而没有任何东西动手**（用户看到的："对方说发了指令，我这边响了一声"）。
      //   全场 Dart 测试仍然绿，因为循环的用例把 hook 当参数传进来、不经过 DI。
      //
      //   守卫在 `test/architecture/fnthink_receive_wiring_test.dart`：
      //   摘掉这一行，红的不是任何一条"远程执行能不能执行"的用例，
      //   而是"这一格有没有接上"这一条 —— 漏接的那两处（判据写对了、装配没接）
      //   在别的用例里长得一模一样（都绿）。
      onCommand: (message) async {
        // ⚠ 契约还没读到 ⇒ 判不了远程执行，**按普通通知处理**（照常显示）。
        //   不这么判的话下面那一行 `cached!` 会崩，而崩溃发生在收货循环里
        //   —— 一次崩溃把整轮收货带走，而那一轮里还有别的普通通知。
        if (getIt<FnthinkContractLoader>().cached == null) return false;
        return getIt<RemoteCommandWiring>().onCommand(message);
      },
      // P1-1：落库失败扣进本地待重试队列（磁盘满/密钥损坏这类故障，服务端重投窗口兜不住）。
      // 漏接时的表现与过去一样：那几条只剩服务端那 3 次机会，之后就是幽灵消息 ——
      // 而全场 Dart 测试仍然绿（循环用例把 hook 当参数传），守卫在装配点测试里。
      onPersistFailed: (message) =>
          getIt<FnthinkPersistRetryQueue>().enqueue(message),
      // P1-1：每轮开跑之前把队列里那几条再试一遍。补成功的那条下次被服务端重投时
      // 会走 `known` 分支（照常再 ack 一次），所以这里不需要碰 ack。
      beforeRound: () async {
        await getIt<FnthinkPersistRetryQueue>().drain();
      },
      // B70：「这一条弹过没有」的读写咽喉。只在服务端重发（insert 回 false）时读；
      // 显示成功 / 作为指令处理后写。漏接时循环按「已呈现」处理 —— 不重复响，但
      // P1-1 队列补回来的那条不会再补弹。守卫在 fnthink_receive_wiring_test。
      displayedAtOf: DatabaseHelper().fnthinkInboxDisplayedAt,
      markDisplayed: ({required messageId, required at}) => DatabaseHelper()
          .markFnthinkInboxDisplayed(messageId: messageId, at: at),
    ),
  );
  // 收件（别人推给本机的消息）的读写咽喉：历史页的收件档、下一片的首页未读卡都从这里取同一个数。
  // 不注册时那些入口会各自 new 一份或直连表 —— 全场测试仍然绿，只有未读数和列表行数开始对不上。
  getIt.registerLazySingleton<FnthinkInboxService>(() => FnthinkInboxService());
  // 本机配对名单的唯一读写咽喉（T42「配对名单」那一格 + T31 的撤销）。
  // ⚠ 删行只在协调者撤销成功之后被调用，页面从不直接碰它 —— 先删行会让"授权还在而来源消失"。
  // ⚠ T49 追加：契约装载器也注入进来 —— `grantFor` 要拿档位词表才能判"够不够得着"，
  //   少注入时不是静默放行，而是那一发抛 `FnthinkContractUnavailable`。
  getIt.registerLazySingleton<FnthinkPeerService>(
    () => FnthinkPeerService(contracts: getIt<FnthinkContractLoader>()),
  );
  // 幻念通道的唯一写咽喉（T94 片3）。T104 片② 之前它**不在 DI 里**：四处调用点各自 new 一个
  // （`main_page` 的字段、通道列表页、通道详情页、配对名单页）——那时每个实例只服务自己那一次读写，
  // new 出第二份没有任何可见后果。现在它多了一份**内存列表**（`cachedChannels`，首页与通道状态页那张
  // 「当前推送通道」清单读的就是它），于是"谁装载的谁看得见"成了缺陷：装载发生在 `main_page`
  // 那一份上，而清单读另一份就永远是空表 —— 表现是配好的幻念通道在首页根本不出现，且一行错误都没有。
  getIt.registerLazySingleton<FnthinkChannelService>(
    () => FnthinkChannelService(),
  );

  // ── 远程执行（片3c-4：把判定层、执行器、执行链接到收货那一格）──
  // ⚠ 注册顺序无所谓（全 lazy），但**这五处都要在**。少任何一处的表现都是
  //   「那条指令不执行」或「那一格没接」，而**全场 Dart 测试仍然绿** ——
  //   远程执行的每一组用例都把依赖当参数传进来，压根不经过 DI。
  //   所以这一段的值不在用例里，在 `test/architecture/fnthink_receive_wiring_test.dart`。
  //
  // ⚠ 下面几处都用 `cached!`：它们只在**契约已读之后**才构造
  //   （入口是 `onCommand` 那一格，那里先判过 `cached != null`）。
  //   没发生过远程执行时一个都不会构造 ⇒ 契约也不会被读。

  // 总开关与延时窗口那一份。
  getIt.registerLazySingleton<FnthinkRemoteSettings>(
    () =>
        FnthinkRemoteSettings(contract: getIt<FnthinkContractLoader>().cached!),
  );
  // ⚠⚠ 这一处是**补注册**，不是新增功能：`DeviceL3Executor.collectInboxEnabled` 早就写着
  //   `getIt<FnthinkSettings>()`，而全仓没有任何 `register*<FnthinkSettings>`。
  //   症状与 `SecureStorageService` 那条同一族：所有注册都是 lazy ⇒ 谁先碰谁崩，
  //   而 widget 测试压根不构造这条链（守卫只 `isRegistered<T>()`，那不构造对象），
  //   所以**全量 App 测试 1977 条全绿也照样藏着**。它在模拟器跑集成冒烟时当场红出来。
  //   `FnthinkSettings` 需要 `contract`（无参 new 不了），所以正解是注册而不是改调用点。
  getIt.registerLazySingleton<FnthinkSettings>(
    () => FnthinkSettings(contract: getIt<FnthinkContractLoader>().cached!),
  );
  // 凭据（只存哈希；高级密钥与二步验证码的种子都在这一份里）。
  // ⚠⚠ `storage:` 必须**直接 new**，不能写 `getIt<SecureStorageService>()`：
  //   `SecureStorageService` 是 `factory SecureStorageService() => _instance` 的**进程单例**，
  //   全仓八处用法（database_helper / webhook_service / 两份 credential_store …）都是直接 new，
  //   **它从来没有在 DI 里注册过**。写成 getIt<> 的后果不是"少一个可选依赖"：
  //   `RemoteCredentialStore` 是 lazy singleton，谁先碰它谁崩 —— 而片3c-6 把
  //   `RemoteCommandWiring` 挂到**首页首帧后无条件 drain**，于是这一行会让
  //   **每次冷启动都崩在 getIt 上**，症状是"首页白屏，控制台一行 GetIt not registered"。
  //   （这条是在模拟器跑集成冒烟时当场红出来的；此前没人碰这条链，所以它一直藏着。）
  getIt.registerLazySingleton<RemoteCredentialStore>(
    () => RemoteCredentialStore(
      contract: getIt<FnthinkContractLoader>().cached!,
      storage: SecureStorageService(),
    ),
  );
  // 判定层（开关 → 渠道 → 凭据 → **本机名单里那一行** → 词表）。
  getIt.registerLazySingleton<RemoteCommandRecognizer>(
    () => RemoteCommandRecognizer(
      contract: getIt<FnthinkContractLoader>().cached!,
      settings: getIt<FnthinkRemoteSettings>(),
      credentials: getIt<RemoteCredentialStore>(),
      // ⚠⚠ T128 片2：这一行是「按设备设权限」在本机生效的**唯一**一处接线。
      //   摘掉它不会有任何可见症状（指令照常执行），而它守的是"配对到 L1 的那台能不能
      //   发 L2/L3"—— 远程指令在线上一条是 L1 通知，服务端的能力判据对它根本不响。
      //   守卫在 `test/architecture/fnthink_receive_wiring_test.dart`。
      grantForSender: (peer) => getIt<FnthinkPeerService>().grantFor(peer),
      // T134 尾巴：L3 两枚 toggle 的「本机能力在位」读口（唯一作者 FnthinkL3LocalState）。
      l3InPlace: (key) => getIt<FnthinkL3LocalState>().inPlace(key),
    ),
  );
  // 三个执行器（L1 只读基础状态查询、L2 应用动作、L3 系统设置）。
  getIt.registerLazySingleton<DeviceL1Executor>(
    () => DeviceL1Executor(
      readSnapshot: () => getIt<DeviceInfoService>().getDeviceSnapshot(),
    ),
  );
  getIt.registerLazySingleton<DeviceL2Executor>(
    () => DeviceL2Executor(
      setListenerEnabled: ({required bool enabled}) async => enabled
          ? await getIt<NotificationService>().startService()
          : await getIt<NotificationService>().stopService(),
      setChannelEnabled: (target) =>
          updateChannelEnabled(target.family, target.id, target.enabled),
      pushDeviceStateNow: _pushDeviceStateOnce,
      reportNotificationsNow: _fnthinkReportNotificationsOnce,
      ringAlertNow: () => FnthinkAlertDisplay().ring(),
      searchSmsNow: _fnthinkSearchSmsOnce,
      searchCallsNow: _fnthinkSearchCallsOnce,
      getLocationNow: _fnthinkGetLocationOnce,
      snapPhotoNow: _fnthinkSnapPhotoOnce,
      searchContactsNow: _fnthinkSearchContactsOnce,
      launchAppNow: _fnthinkLaunchShortcutOnce,
    ),
  );
  // T134 尾巴：L3 两枚 toggle 的「本机能力在位」唯一读口。
  //  - monitoring ⇒ 监听服务在位（T74 既有那族读数，不新造）；
  //  - collect_inbox ⇒ 服务地址已配 + 中转同意在位（同意被撤 ⇒ 对面翻不动）。
  getIt.registerLazySingleton<FnthinkL3LocalState>(
    () => FnthinkL3LocalState(
      monitoringInPlace: () async =>
          getIt<NotificationService>().serviceRunning,
      collectInboxInPlace: () async {
        final settings = getIt<FnthinkSettings>();
        try {
          if ((await settings.host).isEmpty) return false;
        } catch (_) {
          return false;
        }
        return settings.hasRelayConsent();
      },
    ),
  );
  getIt.registerLazySingleton<DeviceL3Executor>(
    () => DeviceL3Executor(
      grantNotificationListener:
          getIt<PermissionService>().requestNotificationListenerPermission,
      grantExactAlarm: getIt<PermissionService>().requestExactAlarmPermission,
      grantBatteryOptimization:
          getIt<PermissionService>().requestBatteryOptimization,
      // ⚠ 厂商自启动**没有统一入口**：本机五个方法各送一家（小米/魅族/华为/oppo/vivo），
      //   而「这一台是哪个厂商」是**读设备信息**那件事。选哪一家放在这里，
      //   执行器只收那一条被选中的（`DeviceL3Executor` 的类注释里同一段理由）。
      grantVendorAutoStart: () => _requestVendorAutoStart(getIt),
      serviceRunning: () async => getIt<NotificationService>().serviceRunning,
      setListenerEnabled: ({required bool enabled}) async => enabled
          ? await getIt<NotificationService>().startService()
          : await getIt<NotificationService>().stopService(),
      collectInboxEnabled: () async => getIt<FnthinkSettings>().receiveEnabled,
      setCollectInboxEnabled: (enabled) async {
        await getIt<FnthinkSettings>().setReceiveEnabled(enabled);
        // 与页面开关同一条口径：收件与通知监听共用前台服务，改完要让原生重算前台身份。
        await getIt<FnthinkPresenceScheduler>().refreshForeground();
        return true;
      },
      // T189 notification:reply —— MethodChannel 到原生 NotificationMonitorService.replyToNotification
      executeReplyNotification: ({required sbnKey, required text}) async {
        try {
          final raw = await AppChannels.notification
              .invokeMethod<Map<Object?, Object?>>('fnthinkReplyNotification', {
                'sbnKey': sbnKey,
                'text': text,
              });
          return raw?['ok'] == true;
        } catch (e) {
          return false;
        }
      },
      // T189 sbnKey 传递链 —— 列出本机当前带 RemoteInput reply action 的通知。
      // 接收端 UI 拿到后，把其中某条的 sbnKey 放进下一次 notification:reply 指令的 argument。
      listReplyableNotifications: () async {
        try {
          final raw = await AppChannels.notification
              .invokeMethod<Map<Object?, Object?>>(
                'fnthinkListReplyableNotifications',
              );
          if (raw?['ok'] != true) return <ReplyableNotificationInfo>[];
          final list = raw?['notifications'];
          if (list is! List) return <ReplyableNotificationInfo>[];
          return list
              .whereType<Map>()
              .map((e) {
                try {
                  return ReplyableNotificationInfo(
                    sbnKey: e['key'] as String? ?? '',
                    packageName: e['pkg'] as String? ?? '',
                    title: e['title'] as String? ?? '',
                    subText: e['subText'] as String?,
                    postTimeMs: (e['postTimeMs'] as num?)?.toInt() ?? 0,
                  );
                } catch (_) {
                  return null;
                }
              })
              .whereType<ReplyableNotificationInfo>()
              .toList();
        } catch (e) {
          return <ReplyableNotificationInfo>[];
        }
      },
    ),
  );
  // 执行链（窗口 → 动手 → 两段回执 → 撤销咽喉）。
  // ⚠ 窗口秒数**每次现取**设置那一格，不在构造时缓存 ——
  //   用户在设置页改了一次，不该要重启进程才生效。
  getIt.registerLazySingleton<RemoteExecutionNotifier>(
    () => const RemoteExecutionNotifier(),
  );
  getIt.registerLazySingleton<RemoteCommandRunner>(
    () => RemoteCommandRunner(
      contract: getIt<FnthinkContractLoader>().cached!,
      // ⚠ `delaySeconds` 是 `Future<int?>`（null = 用户从没选过 ⇒ 落回契约默认），
      //   而执行链要的是一个确定的秒数。契约那一格在这里现取（不缓存）。
      windowSeconds: () async =>
          await getIt<FnthinkRemoteSettings>().delaySeconds ??
          getIt<FnthinkContractLoader>()
              .cached!
              .remoteExecutionDelayDefaultSeconds,
      l1: getIt<DeviceL1Executor>(),
      l2: getIt<DeviceL2Executor>(),
      l3: getIt<DeviceL3Executor>(),
      // T134 尾巴：L3 两枚 toggle 的「本机能力在位」读口（唯一作者 FnthinkL3LocalState）。
      l3InPlace: (key) => getIt<FnthinkL3LocalState>().inPlace(key),
      saveRecord: (record) =>
          // ⚠ 直接 new 而不走 getIt：DatabaseHelper 是单例且全仓其余六处（上面 92–125 行）
          //   都是直接 new 的 —— 它**没有**在 DI 注册。写成 getIt<> 的后果是
          //   `RemoteCommandRunner` / `RemoteCommandWiring` 的 saveRecord 一调就崩，
          //   而留痕是执行链的每一格都要走的 ⇒ 每一次远程执行都失败。
          DatabaseHelper().saveRemoteExecutionRecord(record),
      sendReceipt: (peer, receipt) => _sendRemoteReceipt(getIt, peer, receipt),
      // 回传（T124 片B）：产出那段正文，走**同一条消息路**发给发起的那一台。
      // ⚠ 标题取契约声明的那一枚（L2 / L1 reports[*].title）—— 契约没声明就不发：
      //   没有标题就发出去，收件端把一次回传读成一条普通通知。
      sendReport: (peer, action, payload) async {
        final contract = getIt<FnthinkContractLoader>().cached!;
        final title =
            contract.l2ReportTitle(action) ?? contract.l1ReportTitle(action);
        if (title == null) return false;
        final result = await getIt<FnthinkReceiveCoordinator>().sendNotice(
          peer: peer,
          title: title,
          text: payload,
        );
        return result.status == FnthinkSendStatus.accepted;
      },
      statusBar: getIt<RemoteExecutionNotifier>(),
      now: DateTime.now,
    ),
    // T147 片2：`dispose` 那一发接到**容器拆卸**上。
    //
    // ⚠ 为什么是这里而不是 `AppLifecycleState.paused`（切后台）：
    //   `dispose` 撤的是**还在延时窗口里的 Timer**，而撤 Timer 这件事只在
    //   "装配真的在拆卸"时才是真话 —— 进程一走，那个窗口本来就不存在了。
    //   挂到 `paused` 上的表现是：用户切一下别的 App，一条 10 秒后要执行的指令
    //   被静默取消，而界面上那一行**永远停在「待执行」**（`sweepInterrupted`
    //   只在启动链跑，回前台不跑）—— 那正是 T147 立行要治的病，换个入口复发。
    //   ⚠ 同族两枚（`NotificationService.dispose` / `FnthinkReceiverService.dispose`）
    //   也都还只有测试在调；**本片只动这一枚**，不顺手扩 —— 那是另一条尾账。
    //
    // ⚠ 不选生命周期回调的第二个理由：**get_it 自己的容器生命周期就是那一件**，
    //   再在 `main_page` 里手写一遍"什么时候算拆卸"就是第二个作者。
    //   `GetIt.reset()`（测试）与进程销毁（真机）都走这一格。
    dispose: (runner) => runner.dispose(),
  );
  // 收货循环那一格与判定层之间那一段。
  getIt.registerLazySingleton<RemoteCommandWiring>(
    () => RemoteCommandWiring(
      contract: getIt<FnthinkContractLoader>().cached!,
      recognizer: getIt<RemoteCommandRecognizer>(),
      runner: getIt<RemoteCommandRunner>(),
      // ⚠ 与 runner 上面那个**同一个** lazy singleton：两者都只发方法调用，
      //   各拿一个实例不会有行为差异，但让读者以为它们是两件事就不好了。
      notifier: getIt<RemoteExecutionNotifier>(),
      // ⚠ 直接 new 而不走 getIt：DatabaseHelper 是单例且全仓其余六处（上面 92–125 行）
      //   都是直接 new 的 —— 它**没有**在 DI 注册。写成 getIt<> 的后果是
      //   `RemoteCommandRunner` / `RemoteCommandWiring` 的 saveRecord 一调就崩，
      //   而留痕是执行链的每一格都要走的 ⇒ 每一次远程执行都失败。
      saveRecord: (record) =>
          DatabaseHelper().saveRemoteExecutionRecord(record),
      // 认领回执的读口（T143 片2）。⚠ 与上面同一张表、同一个 DatabaseHelper：
      //   另起一份读法会让"这一行现在什么状态"有两个来源。
      loadRecord: (execId) => DatabaseHelper().remoteExecutionRecord(execId),
    ),
  );
}

/// 把一段回执发给某个对端（远程执行的两段回执与「被拒」那一档都经这里）。
///
/// ⚠ **走协调者而不是自己造收货服务**：造一份 `FnthinkLoopSpec` 要契约、baseUri、
///   签名器、地址码、nonce 全套，而那些的唯一组装处是协调者 `_resolveSpec` ——
///   这里再拼一份就等于给同一个协议找第二个作者（背景引擎那条纪律的同一条）。
/// ⚠ 回 false = 没送出去。**调用方不许拿它改执行状态**：本机做完了就是做完了，
///   对面没收到是另一件事（`RemoteCommandRunner.sendReceipt` 那一格同一句话）。
Future<bool> _sendRemoteReceipt(
  GetIt getIt,
  String peer,
  RemoteReceipt receipt,
) async {
  try {
    final result = await getIt<FnthinkReceiveCoordinator>().sendNotice(
      peer: peer,
      title: 'fnthink',
      text: encodeRemoteReceiptWire(receipt),
    );
    return result.status == FnthinkSendStatus.accepted;
  } catch (e) {
    return false;
  }
}

/// 「立刻推一次设备状态」那一发（`device_state:push`）。
///
/// ⚠ **发去哪几台不由这里判**（T132 片2）：这一发以前读一次快照、再把名单里**每一台**都发一遍，
///   于是「默认只发主、主全不可用才切备、NONE 那一档永不参与」这三条对它就都不成立 —— 判据只有
///   原生 `dispatchToChannels`/`ChannelRouting.route` 那一份（T12 的结论），Dart 再算一遍就会漂出
///   第二套路由，所以走 [NotificationService.pushSynthesizedRecord] 那一个入口，与设备快照页
///   「推送设备信息」那一格同一条链。
///
/// 回 `true` 的口径是**已交给推送链**，不是"已经送达"：送达结果要等原生回传，此刻任何
/// "成功/失败"的说法都是猜（那条纪律写在 `device_snapshot_page.dart` 的 `_push` 旁边）。
/// 回 `false` = 快照根本没读到；**不抛** —— 一条推不出去的动作不该让整次执行崩在半路
/// （那一格会记成 `threw:` 而不是没成的理由，两者查起来是两回事）。
Future<bool> _pushDeviceStateOnce() async {
  try {
    final device = getIt<DeviceInfoService>();
    final snapshot = await device.getDeviceSnapshot();
    if (snapshot == null) {
      debugPrint('[fnthink] 设备状态推送跳过：设备快照读不到');
      return false;
    }
    var deviceName = device.deviceName;
    if (deviceName.isEmpty) {
      try {
        deviceName =
            (await SharedPreferences.getInstance()).getString('device_name') ??
            '';
      } catch (_) {}
    }
    await getIt<NotificationService>().pushSynthesizedRecord(
      title: 'device-state',
      content: jsonEncode(snapshot.toJson()),
      deviceName: deviceName,
    );
    return true;
  } catch (e) {
    debugPrint('[fnthink] 设备状态推送失败：$e');
    return false;
  }
}

/// 「回传最近 N 条通知原文」那段正文的产出（`notifications:report`，T124 片B）。
///
/// ⚠ 它是**读口**（开真库），组装那段在 `fnthink_notification_report.dart`（纯函数）——
/// 形状与读口分开，理由写在那份文件头上。
/// 回 null = 读不出来（库打不开、查询抛了）。**"一条都没有"不回 null**：
/// 那由产出自带一句明说（空表不是失败，见那份文件第二条口径）。
Future<String?> _fnthinkReportNotificationsOnce(int count) async {
  try {
    final rows = await DatabaseHelper().getNotifications(limit: count);
    return formatFnthinkNotificationReport(
      rows.map(NotificationRecord.fromMap).toList(),
    );
  } catch (e) {
    return null;
  }
}

/// 「在本机短信里按关键词搜」那一发（T124 片B 的 `sms:search`，① 起多了第二个来源）。
///
/// ⚠ **开关关着 = 这一发不给做**（不是"搜了没命中"）：短信监听那一族默认关，而它读的是短信
/// 正文 —— 关着时**连库都不碰**，回一句 `sms-search-disabled`，让对面知道该去哪一台开。
/// ⚠ **这一片没有新增存储**：留存这件事今天就在发生（`SmsDispatcher.kt` 把监听到的短信正文
/// 写成 `type='sms'` 那一发，跟着历史队列进 `notifications` 表；原先这两处注释写的
/// 「SMS 一进一出、正文不落库」是**不实**的，现读推翻后按代码改）。新的是"对面能不能读到那一格"
/// 那一枚开关（`fnthink.read.sms_retention`，默认关）。
/// ⚠ 关掉那枚 ⇒ 走的还是片B 那一条路，形状逐字不变（连留存都不查，也不给来源标记）。
Future<({String? payload, String? reason})> _fnthinkSearchSmsOnce(
  String keyword,
) async {
  try {
    if (!getIt<SmsService>().smsMonitorEnabled) {
      return (payload: null, reason: 'sms-search-disabled');
    }
    final includeRetention = await fnthinkReadSmsRetentionEnabled();
    final raw = await AppChannels.notification.invokeMethod<List<Object?>>(
      'searchFnthinkSms',
      {'keyword': keyword},
    );
    // 直查那一路：null = 没给 READ_SMS / 被系统拒（**与"空表"不同**，空表的含义是"搜了、没有"）。
    var direct = const <Map<String, Object?>>[];
    String? lead;
    if (raw == null) {
      if (!includeRetention) {
        return (payload: null, reason: 'sms-search-refused');
      }
      lead =
          '直查系统短信库那一路没成（这台没给 READ_SMS 或被系统拒）；'
          '下面只列这台已监听留存的那一份。';
    } else {
      direct = raw
          .whereType<Map<Object?, Object?>>()
          .map((m) => Map<String, Object?>.from(m))
          .toList(growable: false);
    }
    if (!includeRetention) {
      return (
        payload: formatFnthinkSmsSearchReport(keyword, direct),
        reason: null,
      );
    }
    final retained = (await DatabaseHelper().searchSmsRetention(keyword))
        .map((r) => retainedRowFromNotification(Map<String, Object?>.from(r)))
        .toList(growable: false);
    return (
      payload: formatFnthinkSmsSearchReport(
        keyword,
        mergeFnthinkSmsHits(direct: direct, retained: retained),
        lead: lead,
      ),
      reason: null,
    );
  } catch (e) {
    return (payload: null, reason: 'sms-search-failed');
  }
}

/// 「在本机通话记录里按关键词搜」那一发（T124 片C 的 `calls:search`）。
///
/// ⚠ **两格都要过，次序固定：先本机开关，再系统权限**。
///  ① 本机那枚开关（`fnthink.read.calls`，默认关）关着 ⇒ `calls-search-disabled`，
///     **连库都不碰** —— 与 `sms:search` 同一条纪律；
///  ② 系统权限那一格在原生判（没给 READ_CALL_LOG 就回 null）⇒ `calls-search-refused`。
/// 两格分开的理由：它们对用户的下一步不一样（来这台打开开关 / 去系统里给权限）。
/// ⚠ **不落任何新库**：直查系统通话记录，命中就回、不存副本（与短信那一条同源）。
Future<({String? payload, String? reason})> _fnthinkSearchCallsOnce(
  String keyword,
) async {
  try {
    if (!await fnthinkReadCallsEnabled()) {
      return (payload: null, reason: 'calls-search-disabled');
    }
    final raw = await AppChannels.notification.invokeMethod<List<Object?>>(
      'searchFnthinkCallLog',
      {'keyword': keyword},
    );
    if (raw == null) {
      // 没给 READ_CALL_LOG / 被系统拒：原生回 null —— **与"空表"不同**（空表的含义是"搜了、没有"）。
      return (payload: null, reason: 'calls-search-refused');
    }
    final rows = raw
        .whereType<Map<Object?, Object?>>()
        .map((m) => Map<String, Object?>.from(m))
        .toList(growable: false);
    return (payload: formatFnthinkCallLogReport(keyword, rows), reason: null);
  } catch (e) {
    return (payload: null, reason: 'calls-search-failed');
  }
}

/// 「收到指令后立刻定位并回传」那一发（T124 片C-2 的 `location:get`）。
///
/// ⚠ 与另两条同一纪律：**先本机开关、后系统权限**，两格的失败理由分开：
///  ① 开关（`fnthink.read.location`，默认关）关着 ⇒ `location-disabled`（连系统都不碰）；
///  ② 原生那格（没给 FINE/COARSE）⇒ `location-refused`；
///  ③ 有权限但**实时定位与最近已知定位都拿不到** ⇒ `location-unavailable`（不是失败，
///     也不是空话 —— 对面要能分辨"这台现在没有可读的定位"与"读这一步没做成"）。
/// 原生 `LocationFix` 会先并发请求一次当前定位（带超时），拿不到才回退最近已知并标
/// `live=false`；这里是结构化 JSON 正文（经纬度、高度、精度、地址等）。
Future<({String? payload, String? reason})> _fnthinkGetLocationOnce() async {
  try {
    if (!await fnthinkReadLocationEnabled()) {
      return (payload: null, reason: 'location-disabled');
    }
    final raw = await AppChannels.notification
        .invokeMethod<Map<Object?, Object?>>('getFnthinkLocation');
    if (raw == null) {
      // 没给权限 / 查询被拒：原生回 null —— 与"有权限但没有最近定位"（空表）不同。
      return (payload: null, reason: 'location-refused');
    }
    if (raw.isEmpty) {
      return (payload: null, reason: 'location-unavailable');
    }
    final fix = Map<String, Object?>.from(raw);
    final text = formatFnthinkLocationReport(fix);
    if (text.isEmpty) {
      // 有权限、也回了一条，但那一条里连坐标都取不出来 ⇒ 归到"读不出来"，
      // 不拿一个空串冒充"读到了"。
      return (payload: null, reason: 'location-failed');
    }
    return (payload: text, reason: null);
  } catch (e) {
    return (payload: null, reason: 'location-failed');
  }
}

/// 「让这台现在拍一张」那一发（T124 片C-3 的 `camera:snap`）。
///
/// ⚠ 与另三条同一纪律：**先本机开关、后系统权限**，各格理由分开：
///  ① 开关（`fnthink.read.camera`，默认关）关着 ⇒ `camera-snap-disabled`；
///  ② 原生那格没权限 ⇒ `camera-snap-refused`（原生回 null）；
///  ③ 这台**没有可见界面** ⇒ `camera-snap-no-foreground`（Android 9+ 后台不许开相机、
///     11+ 前台服务开相机还要专门类型与 while-in-use 许可 —— 那是另一条权限面，不顺手开）；
///  ④ 拍/存失败 ⇒ `camera-snap-failed`。
/// ⚠ 画面这一发回传（T124②）：契约声明 image 形态时，payload 是
///   `{text, imageBase64}`（超限则 `{text, imageOmitted: too-large}`）的 JSON；
///   收件端渲染与隐私披露是下一片，本片只把字节交出去。
Future<({String? payload, String? reason})> _fnthinkSnapPhotoOnce() async {
  try {
    if (!await fnthinkReadCameraEnabled()) {
      return (payload: null, reason: 'camera-snap-disabled');
    }
    final raw = await AppChannels.notification
        .invokeMethod<Map<Object?, Object?>>('snapFnthinkPhoto');
    if (raw == null) {
      return (payload: null, reason: 'camera-snap-refused');
    }
    final snap = Map<String, Object?>.from(raw);
    if (snap['snap'] != true) {
      final why = '${snap['why'] ?? ''}';
      if (why == 'no-foreground') {
        return (payload: null, reason: 'camera-snap-no-foreground');
      }
      return (payload: null, reason: 'camera-snap-failed');
    }
    final contract = getIt<FnthinkContractLoader>().cached;
    if (contract == null) {
      return (payload: null, reason: 'camera-snap-failed');
    }
    final payload = formatFnthinkPhotoPayload(snap, contract, 'camera:snap');
    if (payload.isEmpty) {
      return (payload: null, reason: 'camera-snap-failed');
    }
    return (payload: payload, reason: null);
  } catch (e) {
    return (payload: null, reason: 'camera-snap-failed');
  }
}

/// 「在本机通讯录里按关键词搜」那一发（T124 片C-4 的 `contacts:search`）。
///
/// 与 `sms:search`／`calls:search` 同一纪律：**先本机开关、后系统权限**；
/// 开关关着连库都不碰（`contacts-search-disabled`）；原生那格没权限回 null
/// （`contacts-search-refused`）；**不落任何新库**：直查系统通讯录、命中就回。
Future<({String? payload, String? reason})> _fnthinkSearchContactsOnce(
  String keyword,
) async {
  try {
    if (!await fnthinkReadContactsEnabled()) {
      return (payload: null, reason: 'contacts-search-disabled');
    }
    final raw = await AppChannels.notification.invokeMethod<List<Object?>>(
      'searchFnthinkContacts',
      {'keyword': keyword},
    );
    if (raw == null) {
      return (payload: null, reason: 'contacts-search-refused');
    }
    final rows = raw
        .whereType<Map<Object?, Object?>>()
        .map((m) => Map<String, Object?>.from(m))
        .toList(growable: false);
    return (
      payload: formatFnthinkContactsSearchReport(keyword, rows),
      reason: null,
    );
  } catch (e) {
    return (payload: null, reason: 'contacts-search-failed');
  }
}

/// 「打开本机登记过的一条入口」那一发（T124 片B 的 `app:launch`）。
///
/// ⚠ **按名字精确匹配，对不上就是不做**（`app-launch-unknown-name`）：猜一条最像的
/// 等于替用户开了一个他没点的东西，而那台设备上的用户看到的是一扇自己开了的门。
/// ⚠ 本机的清单**不出门**：只有"请你打开 <名字>"这一句过线，名字到目标的映射留在本机。
Future<({bool ok, String? reason})> _fnthinkLaunchShortcutOnce(
  String entryName,
) async {
  try {
    final rows = await loadFnthinkShortcuts();
    final hit = findFnthinkShortcut(rows, entryName);
    if (hit == null) return (ok: false, reason: 'app-launch-unknown-name');
    final launched = await AppChannels.notification.invokeMethod<bool>(
      'launchFnthinkTarget',
      {'target': hit.target},
    );
    if (launched == true) return (ok: true, reason: null);
    return (ok: false, reason: 'app-launch-refused');
  } catch (e) {
    return (ok: false, reason: 'app-launch-failed');
  }
}

/// 厂商自启动那一条入口（`autostart`）—— 分流表不住在这里（T140 (b) ②）。
///
/// 这一发以前在本文件里自己按厂商名 `if` 一遍，而词表只有五个裸名 ——
/// 红米／荣耀／真我／一加／iQOO 都落进"都对不上"那一支，**什么都不做**，
/// 而同一台机器的权限页认得它们、能跳。两份厂商表的下场就是"某一台只在一处被引导"，
/// 而这一族的读数本来就没有公开 API，用户唯一的线索是"点了有没有页面出来"。
/// 现在词表、可跳名单、派发三件事都只有 `lib/services/vendor_family.dart` 一个作者。
Future<void> _requestVendorAutoStart(GetIt getIt) async {
  await fnthinkRequestVendorAutoStart(
    manufacturer: getIt<DeviceInfoService>().manufacturer,
    permissions: getIt<PermissionService>(),
  );
}

/// 后台引擎里"那一轮到底干什么"的**唯一实现**（T33 第二片 / §4-9 片1b；#178 真机现形后定的形状）。
///
/// 为什么是"自带装配的顶层函数"，而不是"在这里给 `runFnthinkPresenceRound` 赋值"：
/// 后台 isolate 里从没跑过 `runApp` ⇒ 也永远不会有人调 `setupLocator()` ⇒
/// 上一版那种"赋值写在 setupLocator 里"的形状，变量从头到尾都是占位实现。
/// 真机日志（2026-09-30）里每 20 秒一行「后台那一轮失败：没有装配」就是这里来的 ——
/// 而全场 Dart 测试仍然绿（没有任何用例跑过"空 getIt + 直接进这一轮"这条路）。
/// 现在 `fnthink_presence_scheduler.dart` 里那份默认值直接指向本函数：谁起的那颗引擎都自带装配。
///
/// ⚠ 与前台必须是同一条收货路（同一套判据、同一个内核）：在这儿拼第二个 poll 循环，
///   就等于给同一个协议找第二个作者。守卫钉在 `test/architecture/fnthink_presence_guard_test.dart`。
Future<void> fnthinkBackgroundRound() async {
  // T185 第二步：这一颗引擎只跑一轮 —— 不放 SSE 门铃（流刚连上就会被收走），
  // 但要把主 isolate 落盘的「门铃健康」读回来：它只影响闹钟兜底间隔与要不要持锁。
  fnthinkAllowStream = false;
  // T199 ③：这颗引擎**没有界面**，不许替用户做任何破坏性开库动作
  // （备份改名 / 丢密钥重建 / 建空库 / 清理旧明文库迁移 / 丢通道镜像）。
  // 打不开就跳过这一轮：消息留在服务端，下一轮（或前台打开时）再取。
  // ⚠ 静态字段按 isolate 各一份 ⇒ 它不会传染前台；设在这里（装配之前）才有意义。
  DatabaseHelper.allowDestructiveOpen = false;
  try {
    final prefs = await SharedPreferences.getInstance();
    fnthinkStreamHealthy = prefs.getBool(kFnthinkStreamHealthyKey) ?? false;
  } catch (e) {
    // 读不到就按"门铃没开"处理：那是保守的一档（60 秒兜底），不是猜一个更省电的值。
    debugPrint('[fnthink] 后台那一轮读门铃状态失败：$e');
  }
  // 前台进程里整棵树已经装好了（`registerLazySingleton` 二次注册会抛，别重复装）；
  // 后台 isolate 里 getIt 是空的 —— 那一次由这里补上，且必须在收货之前。
  if (!getIt.isRegistered<FnthinkReceiveCoordinator>()) setupLocator();
  try {
    await getIt<FnthinkReceiveCoordinator>().receiveOnce();
  } finally {
    // T253：这一轮的计划内终点 —— 把连接还回去。插件 detach 不关库（3.4.1），
    // 而连接已是本 isolate 独占的一份（singleInstance:false）：不关就只剩静态表里越积越多，
    // 死在中途的那几条还会攥着 WAL 写锁，让前台下一次写等到超时。
    await DatabaseHelper().close();
  }
}
