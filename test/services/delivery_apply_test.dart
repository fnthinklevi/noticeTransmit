import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/models/delivery_status.dart';
import 'package:notice_transmit/services/notification_service.dart';

/// `NotificationService.applyDelivery` 纯函数契约。
///
/// 该函数原先是内存命中分支与 DB 兜底分支各抄一份的同构逻辑，仅靠注释维系同步；
/// 抽出一个入口后，这里锁定四种回传形态的语义，防止再次分叉。
///
/// 键由 `kotlinType` 经 `channelDeliveryKey` 推导，**不是调用方传入的参数**：
/// 参数化就会让"回传类型"与"写入键"各自漂移（历史缺陷：首页写
/// `'自建应用:企微'` 而键是显示名，两套字符串永不相等）。
void main() {
  Map<String, dynamic> pending() => {
    'chan:dingtalk': {'status': 'pending', 'message': ''},
    'chan:email': {'status': 'pending', 'message': ''},
  };

  group('applyDelivery – 普通通道', () {
    test('只更新自己那条键，保留其他通道状态', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'WECHAT_WORK',
        existing: pending(),
        normalized: 'success',
        message: 'ok',
      );

      expect(out.keys, containsAll(['chan:dingtalk', 'chan:email']));
      expect(out['chan:wechat_work'], {'status': 'success', 'message': 'ok'});
      // 未被本次回传触及的通道保持原状（不得被误覆盖成 success）
      expect((out['chan:dingtalk'] as Map)['status'], 'pending');
      expect((out['chan:email'] as Map)['status'], 'pending');
    });

    test('existing 为空时仍建出该键的终态', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: <String, dynamic>{},
        normalized: 'failed',
        message: '550 拒收',
      );
      expect(out, {
        'chan:email': {'status': 'failed', 'message': '550 拒收'},
      });
    });

    test('T220：httpCode 写进送达格；后续状态不清掉失败证据', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: pending(),
        normalized: 'failed',
        message: '502 Bad Gateway',
        httpCode: 502,
      );
      expect(out['chan:dingtalk'], {
        'status': 'failed',
        'message': '502 Bad Gateway',
        'httpCode': 502,
      });

      // 后续一条不带 httpCode 的成功（例如重放后成功）不许把 502 擦掉。
      final later = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: out,
        normalized: 'success',
        message: 'ok',
      );
      expect((later['chan:dingtalk'] as Map)['httpCode'], 502);
      expect((later['chan:dingtalk'] as Map)['status'], 'success');
    });

    test('httpCode 为 0 时不写这个键（存量 JSON 不无谓变大）', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: <String, dynamic>{},
        normalized: 'failed',
        message: '网络不通',
      );
      expect(out['chan:email'], {'status': 'failed', 'message': '网络不通'});
    });

    test('T220：attempts / elapsedMs 与 httpCode 同一次写进送达格', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: pending(),
        normalized: 'failed',
        message: '服务器错误 HTTP 502',
        httpCode: 502,
        attempts: 3,
        elapsedMs: 8420,
      );
      expect(out['chan:dingtalk'], {
        'status': 'failed',
        'message': '服务器错误 HTTP 502',
        'httpCode': 502,
        'attempts': 3,
        'elapsedMs': 8420,
      });
    });

    test('T220：0 表示"这条链没报"，不写键、也不擦掉上一次的真读数', () {
      // 旧版原生／短信邮件那几条链不带这两个数 ⇒ 传 0。第一条断言防"存量行被填 0"，
      // 第二条防"后到的一条不带取证的结果把失败那一刻的 3 次／8.4 秒抹掉"。
      final fresh = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: <String, dynamic>{},
        normalized: 'failed',
        message: '网络不通',
      );
      expect(fresh['chan:email'], {
        'status': 'failed',
        'message': '网络不通',
      }, reason: '0 不是"试了 0 次"，是"不知道"；写成 0 等于给历史表编一个读数');

      final evidence = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: pending(),
        normalized: 'failed',
        message: '超时',
        attempts: 3,
        elapsedMs: 8420,
      );
      final later = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: evidence,
        normalized: 'success',
        message: 'ok',
      );
      expect((later['chan:dingtalk'] as Map)['attempts'], 3);
      expect((later['chan:dingtalk'] as Map)['elapsedMs'], 8420);
    });

    test('T220：聚合/拦截伪通道不把"它试了几次"记到成员通道名下', () {
      // MERGE 那一发是聚合投递：次数与耗时属于那次聚合，不属于每个成员通道。
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: pending(),
        normalized: 'failed',
        message: '网络连接失败',
        attempts: 3,
        elapsedMs: 5000,
      );
      expect(out['chan:dingtalk'], {
        'status': 'failed',
        'message': '网络连接失败',
      }, reason: '成员通道没做那次尝试；把 3 次写进它名下就是编事实');
      expect(out['chan:email'], {'status': 'failed', 'message': '网络连接失败'});
    });

    test('同一通道的不同拼写落在同一个键（不会分裂出第二项）', () {
      // 原生回传枚举名、DB 存的是 snake_case、v11 前记录里是本地化显示名
      for (final raw in [
        'DINGTALK',
        'dingtalk',
        'webhook:钉钉',
        'chan:dingtalk',
      ]) {
        final out = NotificationService.applyDelivery(
          kotlinType: raw,
          existing: pending(),
          normalized: 'success',
          message: 'ok',
        );
        expect(out.length, 2, reason: '$raw 不应新增第二个钉钉键');
        expect(out['chan:dingtalk'], {'status': 'success', 'message': 'ok'});
      }
    });
  });

  group('applyDelivery – 拦截伪通道', () {
    test('FILTER 把全部真实通道统一置为 intercepted（不沿用回传的 normalized）', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'FILTER',
        existing: pending(),
        normalized: 'failed',
        message: '命中黑名单关键词',
      );
      expect(out['chan:dingtalk'], {
        'status': 'intercepted',
        'message': '命中黑名单关键词',
      });
      expect(out['chan:email'], {
        'status': 'intercepted',
        'message': '命中黑名单关键词',
      });
      // 不新开 chan:blocked 项：真实通道必须转终态，否则历史永远「发送中」
      expect(out.containsKey('chan:blocked'), isFalse);
    });

    test('SMS 与 FILTER 同语义（两者规范键同为 blocked）', () {
      for (final raw in ['SMS', 'FILTER']) {
        final out = NotificationService.applyDelivery(
          kotlinType: raw,
          existing: pending(),
          normalized: 'failed',
          message: '短信被拦截',
        );
        expect(
          out.values.every((v) => (v as Map)['status'] == 'intercepted'),
          isTrue,
          reason: raw,
        );
      }
    });

    test('无真实通道时以 chan:blocked 建占位', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'FILTER',
        existing: <String, dynamic>{},
        normalized: 'failed',
        message: '应用过滤',
      );
      expect(out, {
        'chan:blocked': {'status': 'intercepted', 'message': '应用过滤'},
      });
    });
  });

  group('applyDelivery – 聚合伪通道（MERGE）', () {
    test('成功：全部通道转 success（文案由上层映射为「已合并推送」）', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: pending(),
        normalized: 'success',
        message: '已合并推送',
      );
      expect(out['chan:dingtalk'], {'status': 'success', 'message': '已合并推送'});
      expect(out['chan:email'], {'status': 'success', 'message': '已合并推送'});
    });

    test('⚠ 失败必须保留失败态：写死 success 即重演「假成功丢内容」缺陷', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: pending(),
        normalized: 'failed',
        message: '网络连接失败',
      );
      expect(out['chan:dingtalk'], {'status': 'failed', 'message': '网络连接失败'});
      expect(out['chan:email'], {'status': 'failed', 'message': '网络连接失败'});
    });

    test('existing 为空时以回传状态建占位，不静默丢弃', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: <String, dynamic>{},
        normalized: 'failed',
        message: '无可用通道',
      );
      expect(out['chan:merge'], {'status': 'failed', 'message': '无可用通道'});
    });

    test('R377（1.11）：成员按真实通道逐格回写，主通道失败不被未路由备用覆盖', () {
      // 主通道自建应用「通知」失败；备用 webhook 飞书 / 幻念未参与路由（BACKUP_DISABLED）。
      // 原生聚合完成后逐通道回传，不再拿 webhook 的 err.noWebhook 通过 MERGE 铺满所有格。
      var deliveries = <String, dynamic>{
        'chan:feishu_app': {'status': 'pending', 'message': ''},
        'chan:feishu': {'status': 'pending', 'message': ''},
        'chan:fnthink': {'status': 'pending', 'message': ''},
      };
      deliveries = NotificationService.applyDelivery(
        kotlinType: 'feishu_app',
        existing: deliveries,
        normalized: 'failed',
        message: 'HTTP 500: token 获取失败',
      );
      deliveries = NotificationService.applyDelivery(
        kotlinType: 'FEISHU',
        existing: deliveries,
        normalized: backupDisabledStatus,
        message: '',
      );
      deliveries = NotificationService.applyDelivery(
        kotlinType: 'fnthink',
        existing: deliveries,
        normalized: backupDisabledStatus,
        message: '',
      );
      expect(deliveries['chan:feishu_app'], {
        'status': 'failed',
        'message': 'HTTP 500: token 获取失败',
      });
      expect(deliveries['chan:feishu'], {
        'status': backupDisabledStatus,
        'message': '',
      });
      expect(deliveries['chan:fnthink'], {
        'status': backupDisabledStatus,
        'message': '',
      });
      expect(
        deliveries.values.any(
          (cell) => (cell as Map)['message'] == '未配置 Webhook 通道',
        ),
        isFalse,
      );
      expect(deliveries.containsKey('chan:merge'), isFalse);
    });

    test('R377（1.11）：逐通道成功时只把该格写成已合并推送', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'feishu_app',
        existing: pending(),
        normalized: 'success',
        message: '已合并推送',
      );
      expect(out['chan:feishu_app'], {'status': 'success', 'message': '已合并推送'});
      expect(out['chan:dingtalk'], {'status': 'pending', 'message': ''});
      expect(out['chan:email'], {'status': 'pending', 'message': ''});
    });
  });

  // T12 补充：主备路由降级时，历史记录要看得出"这条是备用通道发的"。
  // 标记写在**单个通道条目**上（不是记录级布尔），因为送达结果是逐通道回来的。
  group('applyDelivery – 备用标记（T12 降级投递）', () {
    test('降级轮次的结果只给该通道打标记', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: pending(),
        normalized: 'success',
        message: 'ok',
        viaBackup: true,
      );
      expect(out['chan:email'], {
        'status': 'success',
        'message': 'ok',
        'viaBackup': true,
      });
      // 未被本轮触及的通道不得被顺带标上备用
      expect(out['chan:dingtalk'], {'status': 'pending', 'message': ''});
    });

    test('未降级的轮次不写这个键（不给多数记录存一个 false）', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: pending(),
        normalized: 'success',
        message: 'ok',
      );
      expect(
        out['chan:email'],
        isNot(contains('viaBackup')),
        reason: '缺键即"没走备用"；写 false 会让历史 JSON 每行多一个字段',
      );
    });

    test('标记粘滞：后到的成功结果不得抹掉「当时走过备用」', () {
      // 真实时序：备用通道首发失败 → 重放队列稍后补一次成功，
      // 重放结果不带轮次上下文（viaBackup=false）。若允许覆盖，
      // 用户回看历史就看不出这条消息当初是降级发的。
      final first = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: pending(),
        normalized: 'failed',
        message: '超时',
        viaBackup: true,
      );
      final again = NotificationService.applyDelivery(
        kotlinType: 'EMAIL',
        existing: first,
        normalized: 'success',
        message: '重放成功',
      );
      expect(again['chan:email'], {
        'status': 'success',
        'message': '重放成功',
        'viaBackup': true,
      });
    });

    test('聚合伪通道展开时，逐通道保留各自已有的标记', () {
      final existing = <String, dynamic>{
        'chan:dingtalk': {'status': 'pending', 'message': ''},
        'chan:email': {'status': 'pending', 'message': '', 'viaBackup': true},
      };
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: existing,
        normalized: 'success',
        message: '已合并推送',
      );
      expect(out['chan:dingtalk'], {'status': 'success', 'message': '已合并推送'});
      expect(out['chan:email'], {
        'status': 'success',
        'message': '已合并推送',
        'viaBackup': true,
      });
    });

    test('聚合轮次本身走了备用时，成员的全部通道一起标上', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: pending(),
        normalized: 'success',
        message: '已合并推送',
        viaBackup: true,
      );
      expect(out['chan:dingtalk']['viaBackup'], true);
      expect(out['chan:email']['viaBackup'], true);
    });
  });

  group('interceptPendingDelivery – 应用过滤存量修复', () {
    test('只把 pending 改 intercepted，已有终态原样保留', () {
      final out = interceptPendingDelivery({
        'chan:a': {'status': 'pending', 'message': ''},
        'chan:b': {'status': 'success', 'message': 'ok'},
      }, reason: '应用过滤');
      expect(out, {
        'chan:a': {'status': 'intercepted', 'message': '应用过滤'},
        'chan:b': {'status': 'success', 'message': 'ok'},
      });
    });

    test('没有 pending 时返回 null（调用方不写库）', () {
      expect(
        interceptPendingDelivery({
          'chan:a': {'status': 'success'},
          'chan:b': {'status': 'queued', 'message': '已受理'},
        }, reason: '应用过滤'),
        isNull,
      );
    });
  });

  /// B6：原生重试队列把条目**丢掉**（purge / applyCap）时的条件回传。
  ///
  /// 丢掉 ≠ 该记录该变失败：手动补推成功的记录其队列条目可能还在队列里（补推不清队列），
  /// 无条件覆盖会把一条已经送达的格子改回失败 —— 那比停在 `queued` 等 30 分钟清扫更坏。
  group('applyDelivery – onlyIfUnsettled（B6 队列丢弃条件回传）', () {
    test('仍未终态（pending / queued）⇒ 落 failed', () {
      for (final status in ['pending', 'queued']) {
        final out = NotificationService.applyDelivery(
          kotlinType: 'DINGTALK',
          existing: {
            'chan:dingtalk': {'status': status, 'message': ''},
          },
          normalized: 'failed',
          message: '自动补发失败：重试队列已满',
          onlyIfUnsettled: true,
        );
        expect(out['chan:dingtalk'], {
          'status': 'failed',
          'message': '自动补发失败：重试队列已满',
        }, reason: status);
      }
    });

    test('已终态 ⇒ 原样返回传入的实例（调用方据此不写库、不落送达日志）', () {
      for (final status in [
        'success',
        'delivered',
        'displayed',
        'failed',
        'intercepted',
        'paused',
      ]) {
        final existing = <String, dynamic>{
          'chan:dingtalk': {'status': status, 'message': '原话'},
        };
        final out = NotificationService.applyDelivery(
          kotlinType: 'DINGTALK',
          existing: existing,
          normalized: 'failed',
          message: '自动补发失败：重试队列已满',
          onlyIfUnsettled: true,
        );
        expect(
          identical(out, existing),
          isTrue,
          reason: '$status 已终态，条件回传一个字都不许改；必须原样返回同一实例',
        );
      }
    });

    test('202 已受理的 queued 算终态，不许被队列丢弃改写成失败', () {
      final existing = <String, dynamic>{
        'chan:dingtalk': {'status': 'queued', 'message': '', 'httpCode': 202},
      };
      final out = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: existing,
        normalized: 'failed',
        message: '自动补发失败：重试次数已用尽',
        onlyIfUnsettled: true,
      );
      expect(
        identical(out, existing),
        isTrue,
        reason: '服务端已经收下这一条；改写成失败会把它写进「没发出去的」并放它重推',
      );
    });

    test('没有这一格 ⇒ 仍要写（这一发本来就是来给它定终态的）', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: <String, dynamic>{},
        normalized: 'failed',
        message: '自动补发失败：重试队列已满',
        onlyIfUnsettled: true,
      );
      expect(out['chan:dingtalk'], {
        'status': 'failed',
        'message': '自动补发失败：重试队列已满',
      });
    });

    test('脏数据（那一格不是 Map）⇒ 仍要写，不许因此永远停在发送中', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: <String, dynamic>{'chan:dingtalk': '坏掉的存量'},
        normalized: 'failed',
        message: '自动补发失败：重试队列已满',
        onlyIfUnsettled: true,
      );
      expect((out['chan:dingtalk'] as Map)['status'], 'failed');
    });

    test('⚠ 不带 onlyIfUnsettled 时仍然无条件覆盖（重放成功必须能把 failed 翻成 success）', () {
      final existing = <String, dynamic>{
        'chan:dingtalk': {'status': 'failed', 'message': '超时'},
      };
      final out = NotificationService.applyDelivery(
        kotlinType: 'DINGTALK',
        existing: existing,
        normalized: 'success',
        message: '重放成功',
      );
      expect(identical(out, existing), isFalse);
      expect(out['chan:dingtalk'], {'status': 'success', 'message': '重放成功'});
    });

    test('伪通道展开时逐格判：已终态的那一格原样保留', () {
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: {
          'chan:dingtalk': {'status': 'success', 'message': '已送达'},
          'chan:email': {'status': 'pending', 'message': ''},
        },
        normalized: 'failed',
        message: '丢了',
        onlyIfUnsettled: true,
      );
      expect(out['chan:dingtalk'], {'status': 'success', 'message': '已送达'});
      expect(out['chan:email'], {'status': 'failed', 'message': '丢了'});
    });

    test('伪通道展开时全部已终态 ⇒ 原样返回传入的实例', () {
      final existing = <String, dynamic>{
        'chan:dingtalk': {'status': 'success', 'message': '已送达'},
        'chan:email': {'status': 'failed', 'message': '550 拒收'},
      };
      final out = NotificationService.applyDelivery(
        kotlinType: 'MERGE',
        existing: existing,
        normalized: 'failed',
        message: '丢了',
        onlyIfUnsettled: true,
      );
      expect(identical(out, existing), isTrue);
    });

    test('deliveryCellStillUnsettled 是这一发唯一的判据', () {
      expect(NotificationService.deliveryCellStillUnsettled(null), isTrue);
      expect(NotificationService.deliveryCellStillUnsettled('脏数据'), isTrue);
      expect(
        NotificationService.deliveryCellStillUnsettled({'status': 'pending'}),
        isTrue,
      );
      expect(
        NotificationService.deliveryCellStillUnsettled({'status': 'queued'}),
        isTrue,
      );
      expect(
        NotificationService.deliveryCellStillUnsettled({
          'status': 'queued',
          'httpCode': 202,
        }),
        isFalse,
        reason: '202 已受理是终态',
      );
      expect(
        NotificationService.deliveryCellStillUnsettled({'status': 'success'}),
        isFalse,
      );
      expect(
        NotificationService.deliveryCellStillUnsettled({'status': 'failed'}),
        isFalse,
      );
    });
  });

  group('applyDelivery – 对端回执粘滞（chan:fnthink）', () {
    test('202 受理后拿到 delivered，后到的 queued / success / failed 不许降级', () {
      const accepted = <String, dynamic>{
        'chan:fnthink': {'status': 'queued', 'message': '已受理', 'httpCode': 202},
      };
      final delivered = NotificationService.applyDelivery(
        kotlinType: 'fnthink',
        existing: accepted,
        normalized: peerDeliveredStatus,
        message: 'receipt: delivered',
      );
      expect(delivered['chan:fnthink'], {
        'status': peerDeliveredStatus,
        'message': 'receipt: delivered',
        'httpCode': 202,
      });

      for (final late in ['queued', 'success', 'failed']) {
        final out = NotificationService.applyDelivery(
          kotlinType: 'fnthink',
          existing: delivered,
          normalized: late,
          message: '后到的 $late',
        );
        expect(
          identical(out, delivered),
          isTrue,
          reason: '对端已送达后，后到的 $late 不许把它改回在途或失败',
        );
      }
    });

    test('displayed 是更强的终态：delivered 可升级，反向不许降级', () {
      const delivered = <String, dynamic>{
        'chan:fnthink': {'status': peerDeliveredStatus, 'message': 'delivered'},
      };
      final displayed = NotificationService.applyDelivery(
        kotlinType: 'fnthink',
        existing: delivered,
        normalized: peerDisplayedStatus,
        message: 'displayed',
      );
      expect(displayed['chan:fnthink'], {
        'status': peerDisplayedStatus,
        'message': 'displayed',
      });

      for (final late in [peerDeliveredStatus, 'queued', 'success', 'failed']) {
        final out = NotificationService.applyDelivery(
          kotlinType: 'fnthink',
          existing: displayed,
          normalized: late,
          message: '后到的 $late',
        );
        expect(
          identical(out, displayed),
          isTrue,
          reason: '对方已展示后，后到的 $late 不许降级',
        );
      }
    });
  });
}
