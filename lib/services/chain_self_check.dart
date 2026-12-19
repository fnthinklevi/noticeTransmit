/// T220 片2c：一键全链路自检。
///
/// 回答的是维护者那句「确保转发链路通畅」里最难回答的一半：**四条族各自现在通不通**。
/// 单通道有「测试这条通道」，幻念有「测 latency」，但没有一处能一次把四族都问一遍。
///
/// 三条硬边界（写在这里，因为这是所有调用点共享的那一份口径）：
///  ① **只打最小载荷**：webhook / 自建应用 / 邮件走各自的既有测试原语（一条测试消息），
///     幻念走非侵入探针（`/probe`，一条都不投）—— 不占幻念额度；
///  ② **不写送达历史、不直接改主备锁存**：这几个原语本来就不经投递链，这里只做编排；
///     但「结论为通」与手动测试同口径写一条新鲜可达的健康记录（[recordChainCheckSuccess]），
///     否则原生连续失败计数虽已清零，路由仍会被旧的 Dart 健康记录判成不可用；
///  ③ **逐条串行、所有已启用通道都测**：同一族配了多条（例如 Webhook 族里同时有企微与
///     幻念）时每条各测一次，不再每族只挑一条；串行发起，避免并发让「结论一致」的验收
///     取决于谁先回来（用户连点两次时，第二次的结果取决于第一次的发完没发完）。
library;

import 'dart:async';

import 'package:get_it/get_it.dart';

import '../models/webhook_channel.dart';
import 'active_channels.dart';
import 'app_channel_service.dart';
import 'channel_config_codec.dart';
import 'channel_failure_reset.dart';
import 'channel_health_store.dart';
import 'email_service.dart';
import 'fnthink_channel_probe.dart';
import 'fnthink_endpoint_dryrun.dart';
import 'platform_channel.dart';
import 'webhook_service.dart';

/// 一次自检里某一族的结论。
enum ChainCheckState {
  /// 打出去并回来了成功。
  ok,

  /// 打出去了、对面说不行或超时。
  failed,

  /// 这一族没有已启用的通道 —— 不是失败，是"没得测"。
  noChannel,
}

/// 一族的自检结论。`channelName` 为 null 只在 [ChainCheckState.noChannel] 出现。
class ChainCheckEntry {
  const ChainCheckEntry({
    required this.family,
    required this.state,
    this.channelName,
    this.message = '',
  });

  final String family;
  final ChainCheckState state;
  final String? channelName;

  /// 对面/原生给的原话（成功时通常是"OK"，失败时是错的理由）。不译：那是事实不是文案。
  final String message;
}

/// 某一发的发送口。生产是 [defaultChainCheckSend]；用例注入替身以免真发消息。
typedef ChainCheckSend = Future<({bool ok, String message})> Function(
  ActiveChannel channel,
);

/// 每族那发的预算。**比单通道「测试这条通道」的 90 秒略宽**：这里等的是同一发，
/// 但用户是在等"四族一起"的结论，多给几秒好过把一条其实还在发的通道判成失败。
const Duration kChainCheckBudget = Duration(seconds: 95);

/// 挑出这一轮要测的全部已启用通道：**同族多条也全测**（不再每族只挑一条 ——
/// 那条规则会让 Webhook 族里第二条幻念通道永远进不了自检）。
///
/// 顺序跟着 [channelFamilies] 走（与状态页分组、主备弹层同一份清单），族内保持传入顺序。
List<ActiveChannel> chainCheckTargets(List<ActiveChannel> channels) {
  final out = <ActiveChannel>[];
  for (final family in channelFamilies) {
    out.addAll(channels.where((c) => c.family == family));
  }
  return out;
}

/// 跑一轮自检：每个已启用通道各产出一条结论；**完全没配置的族**仍给一行
/// [ChainCheckState.noChannel]，让"四族"这件事在结果里始终有交代，而不是少几行让人以为漏测。
///
/// 串行而不是并发：见文件头第 ③ 条。单条失败不拦后面的通道/族 —— 一次自检的价值就在
/// 「每条通道各有一份结论」。
Future<List<ChainCheckEntry>> runChainSelfCheck({
  required List<ActiveChannel> channels,
  required ChainCheckSend send,
  Future<void> Function(ActiveChannel channel, int latencyMs)? onSuccess,
}) async {
  final byFamily = <String, List<ActiveChannel>>{};
  for (final c in chainCheckTargets(channels)) {
    byFamily.putIfAbsent(c.family, () => []).add(c);
  }
  final out = <ChainCheckEntry>[];
  for (final family in channelFamilies) {
    final targets = byFamily[family] ?? const <ActiveChannel>[];
    if (targets.isEmpty) {
      out.add(
        ChainCheckEntry(family: family, state: ChainCheckState.noChannel),
      );
      continue;
    }
    for (final target in targets) {
      final channelName = target.configName.isNotEmpty
          ? target.configName
          : target.displayName;
      try {
        final watch = Stopwatch()..start();
        final result = await send(target).timeout(kChainCheckBudget);
        if (result.ok && onSuccess != null) {
          // 健康记录写失败不能把已经通过的自检改判失败（与手动测试同口径）。
          try {
            await onSuccess(target, watch.elapsedMilliseconds);
          } catch (_) {}
        }
        out.add(
          ChainCheckEntry(
            family: family,
            state: result.ok ? ChainCheckState.ok : ChainCheckState.failed,
            channelName: channelName,
            message: result.message,
          ),
        );
      } on TimeoutException {
        out.add(
          ChainCheckEntry(
            family: family,
            state: ChainCheckState.failed,
            channelName: channelName,
            // 与「测试这条通道」同一句话：超时不等于"对面说不行"，但这一格必须给出结论。
            message: 'timeout',
          ),
        );
      } catch (e) {
        out.add(
          ChainCheckEntry(
            family: family,
            state: ChainCheckState.failed,
            channelName: channelName,
            message: e.toString(),
          ),
        );
      }
    }
  }
  return out;
}

const _chainHealthFamilies = {'webhook', 'app', 'email'};

/// 全链路自检结论为通后，把成功写进 Dart 健康单点（R374 验证补漏）。
///
/// 原生测试原语按 `family:id` 清掉了 `ChannelAvailability` 的连续失败计数，但路由的
/// `available` 还读 Dart 健康记录：没有记录（NEVER_PROBED）、旧失败记录（FRESH_FAILURE）
/// 或过期记录（STALE_SUCCESS）都会让刚清完计数的主通道继续被判不可用，下一次推送仍绕开它。
/// 手动测试页本来就写这份记录；全链路自检原先只清零不写记录 —— 这里补齐，与手动测试同口径。
///
/// 幻念族不在此重写：`_checkFnthink` 的探针已经通过 `probeFnthinkChannels` 写过健康单点，
/// 再写一次会把 `okSuccesses` 重复累加。空 id 不写；健康单点未装配/写失败吞掉，不改自检结论。
Future<void> recordChainCheckSuccess(
  ActiveChannel channel,
  int latencyMs, {
  ChannelHealthStore? health,
}) async {
  if (channel.id.isEmpty || !_chainHealthFamilies.contains(channel.family)) {
    return;
  }
  try {
    await (health ?? GetIt.instance<ChannelHealthStore>()).record(
      channel.family,
      channel.id,
      reachable: true,
      latencyMs: latencyMs,
    );
  } catch (_) {
    // 健康记录是派生缓存：写失败不该把已经成功的自检改判成失败。
  }
}

/// 生产那一发：按族走既有原语，**不新造第二套发送路径**。
///
/// ⚠ 这几枚原语（`testWebhook` / `testAppChannel` / `testEmail` / 幻念探针）各自已经
/// 是那一族的"测一次"唯一入口；这里再写一份 HTTP/SMTP 客户端就是第四条链，而四条链
/// 的判定迟早对不上。
Future<({bool ok, String message})> defaultChainCheckSend(
  ActiveChannel channel,
) async {
  switch (channel.family) {
    case 'webhook':
      return _checkWebhook(channel);
    case 'app':
      return _checkAppChannel(channel);
    case 'email':
      return _checkEmail(channel);
    case 'fnthink':
      return _checkFnthink(channel);
    default:
      return (ok: false, message: 'unknown-family:${channel.family}');
  }
}

Future<({bool ok, String message})> _checkWebhook(ActiveChannel channel) async {
  final service = GetIt.instance<WebhookService>();
  final row = service.channels.firstWhere(
    (c) => ChannelConfigCodec.nullableText(c['id']) == channel.id,
    orElse: () => <String, dynamic>{},
  );
  if (row.isEmpty) {
    return (ok: false, message: 'channel-missing');
  }
  final secret = ChannelConfigCodec.nullableText(row['secret']);
  final result = await AppChannels.notification.invokeMethod('testWebhook', {
    'url': row['url']?.toString() ?? '',
    if (secret != null && secret.isNotEmpty) 'secret': secret,
    'channelType':
        row['channelType']?.toString() ?? row['type']?.toString() ?? 'auto',
    // 与真发同一裁决：测试那一发也必须按通道上存着的那个方法打。
    'httpMethod':
        row['http_method']?.toString() ??
        row['httpMethod']?.toString() ??
        'POST',
    // 与真发同一形状：库里存着的头一起带上，否则"按头路由"的网关自检永远假失败。
    'headers': WebhookChannel.webhookHeadersFrom(row['headers']),
    // R374：全链路自检成功时原生按 `webhook:<id>` 清连续失败计数。
    if (channel.id.isNotEmpty) 'channelId': channel.id,
  });
  return _outcomeOf(result);
}

Future<({bool ok, String message})> _checkAppChannel(
  ActiveChannel channel,
) async {
  final service = GetIt.instance<AppChannelService>();
  final row = service.channels.firstWhere(
    (c) => ChannelConfigCodec.nullableText(c['id']) == channel.id,
    orElse: () => <String, dynamic>{},
  );
  if (row.isEmpty) {
    return (ok: false, message: 'channel-missing');
  }
  final result = await AppChannels.notification.invokeMethod('testAppChannel', {
    ...ChannelConfigCodec.appProbePayload(row),
    if (channel.id.isNotEmpty) 'channelId': channel.id,
  });
  return _outcomeOf(result);
}

Future<({bool ok, String message})> _checkEmail(ActiveChannel channel) async {
  final service = GetIt.instance<EmailService>();
  final cached = service.cachedChannels;
  final model = cached.where((c) => c.id == channel.id).firstOrNull;
  if (model == null) {
    return (ok: false, message: 'channel-missing');
  }
  final result = await service.testEmail(model);
  final ok = result?['success'] as bool? ?? false;
  // 测试邮件的三个终态（3.4 判据①）：原生回话给 message；原生没回话（超时 / 抛异常）
  // 走 exception；原生没给 Map 则两者都没有 —— 与别的族同一档口径（'no-answer'）。
  // 只读 message 的话，「原生没回话」那一档在自检链上会显示成空原因。
  final reason =
      result?['message']?.toString() ??
      result?['exception']?.toString() ??
      (ok ? '' : 'no-answer');
  return (ok: ok, message: reason);
}

/// 幻念那一格只认**这一轮写下的**结论：探针没问成时健康单点里可能还留着上一次的值，
/// 把那个旧"通"读回来就是一眼假绿。窗口给 1 分钟（探针自身 3 秒预算 × 3 发）。
const Duration _kFnthinkFreshWindow = Duration(minutes: 1);

/// 幻念：只打非侵入探针，**不占额度、不投递**；结论从健康单点读回（探针自己会写）。
Future<({bool ok, String message})> _checkFnthink(ActiveChannel channel) async {
  await probeFnthinkChannels(
    force: true,
    call: fnthinkProbeFromLocator(),
    endpointCall: postFnthinkEndpointDryRun,
    endpointContext: fnthinkEndpointContextFromLocator,
  );
  ChannelHealth? health;
  try {
    health = GetIt.instance<ChannelHealthStore>().of('fnthink', channel.id);
  } catch (_) {
    health = null;
  }
  final fresh =
      health != null &&
      DateTime.now().millisecondsSinceEpoch - health.probedAt <=
          _kFnthinkFreshWindow.inMilliseconds;
  if (health == null || !fresh) {
    // 探针这一轮没写这条（未启用/未装配/两档都没有）：如实说"没问到"，不编绿灯。
    return (ok: false, message: 'no-probe-result');
  }
  if (health.reachable && channel.id.isNotEmpty) {
    // R374：自检结论为通时必须清原生连续失败计数（幻念探针已在内部清过一次；
    // 这里再按本格结论兜一次，覆盖结论来自窗口内新鲜读数的情形，按 id 幂等）。
    // 不 await：辅助清零不该把自检这一行卡在缺失/慢回的原生通道上。
    unawaited(resetNativeChannelFailures('fnthink', channel.id));
  }
  return (ok: health.reachable, message: health.latencyMs.toString());
}

({bool ok, String message}) _outcomeOf(Object? raw) {
  if (raw is! Map) return (ok: false, message: 'no-answer');
  final ok = raw['success'] as bool? ?? false;
  return (ok: ok, message: raw['message']?.toString() ?? '');
}
