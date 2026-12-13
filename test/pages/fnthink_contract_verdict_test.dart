// B58：契约版本结论合并（`worseContractVerdict`）的逐分支用例。
//
// 这一格此前是 `_FnthinkSettingsPageState` 里的私有方法、在 test/ 下零用例；而它对
// **词表外**的结论返回 `current`（等于静默丢弃）—— 服务端将来加第四档、或回了契约里
// 没有的字符串时，页面那一行会整行消失，仓库里没有任何一处会红。用例钉的就是这一条
// （最后两组），其余分支顺手钉住，免得改词表时把 `match` / 同档语义一起改掉。

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_transmit/pages/fnthink_settings_page.dart';

void main() {
  group('worseContractVerdict', () {
    test('null（还没见过）+ 任一坏档 ⇒ 取那一档', () {
      expect(worseContractVerdict(null, 'mismatch'), 'mismatch');
      expect(worseContractVerdict(null, 'unreadable'), 'unreadable');
    });

    test('match 是零档：不覆盖已知坏消息，也不从 null 造出一条读数', () {
      expect(worseContractVerdict(null, 'match'), isNull);
      expect(worseContractVerdict('mismatch', 'match'), 'mismatch');
      expect(worseContractVerdict('unreadable', 'match'), 'unreadable');
    });

    test('坏档之间取更坏的：unreadable 优先于 mismatch', () {
      expect(worseContractVerdict('mismatch', 'unreadable'), 'unreadable');
      expect(worseContractVerdict('unreadable', 'mismatch'), 'unreadable');
    });

    test('同档返回 current（输入顺序不影响结果）', () {
      expect(worseContractVerdict('mismatch', 'mismatch'), 'mismatch');
      expect(worseContractVerdict('unreadable', 'unreadable'), 'unreadable');
    });

    test('词表外的结论按 unreadable 处理，不许静默丢弃（B58 的反证点）', () {
      for (final unknown in <String>['stale', 'unsupported', 'MATCH', '']) {
        expect(
          worseContractVerdict(null, unknown),
          'unreadable',
          reason: '从"还没见过"收到词表外的「$unknown」',
        );
        expect(
          worseContractVerdict('mismatch', unknown),
          'unreadable',
          reason: '已知 mismatch 时收到词表外的「$unknown」',
        );
      }
    });

    test('词表外不会把已知的 unreadable 降级', () {
      expect(worseContractVerdict('unreadable', 'stale'), 'unreadable');
    });
  });
}
