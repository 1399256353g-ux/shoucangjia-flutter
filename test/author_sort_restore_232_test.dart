// 第二百三十二批：作者总览排序选择**恢复不了**（存值、按键校验）。
//
// 缺口：排序条 `ChoiceChip` 的 `onSelected` 里 `_saveSort(s.value)` 存的是
// 选项**值**（「播放量」「作品数」…），而 `_loadSort` 读回后用
// `_sorts.containsKey(v)` 校验——`_sorts` 的键是 `plays` / `works` 那些。
// 值永远不可能命中键，函数直接 return，`sort` 停在默认的 `plays`：
// 用户切到「作品数」、退出再进，页面又回到「播放量」。
//
// 只断言源码事实（不启页面、不碰媒体、不截图）：
//  - 存与读都围绕同一张 `<key, label>` 表，换算只能有一处；
//  - `_loadSort` 不得再拿选项值直接 `containsKey`；
//  - 保存的仍是选项值（不是把键也改了，导致旧记录失效 / 文案与键混用）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final src = codeOf('lib/main.dart');

  group('作者总览：排序恢复', () {
    test('值→键换算只有一处，且从同一张 _sorts 表里取', () {
      final hits = '_sortKeyForValue('.allMatches(src).length;
      // 定义 1 次 + 调用至少 1 次。
      expect(hits, greaterThanOrEqualTo(2));
      final hit = src.indexOf('static String? _sortKeyForValue(');
      expect(hit, greaterThan(0), reason: '换算必须收成一个函数');
      final body = src.substring(hit, hit + 260);
      expect(body.contains('_sorts.entries'), isTrue,
          reason: '换算依据必须是同一张 <key, value> 表');
      expect(body.contains('e.value == value'), isTrue);
    });

    test('_loadSort 不再拿选项值直接 containsKey', () {
      final hit = src.indexOf('Future<void> _loadSort()');
      expect(hit, greaterThan(0));
      final body = src.substring(hit, hit + 420);
      expect(body.contains('_sorts.containsKey('), isFalse,
          reason: '存的是值、键是 plays/works…，按键校验永远失败');
      expect(body.contains('_sortKeyForValue('), isTrue,
          reason: '必须先把值换成键再与 sort 比较');
      expect(body.contains('sort = key'), isTrue);
    });

    test('保存的仍是选项值，与读回同一口径', () {
      final hit = src.indexOf('_saveSort(s.value)');
      expect(hit, greaterThan(0),
          reason: '存键会让已有偏好失效，也会与读回的值比法不一致');
      final def = src.indexOf('Future<void> _saveSort(');
      expect(def, greaterThan(0));
      expect(src.substring(def, def + 120).contains('_sortPrefsKey'), isTrue);
    });

    test('校验参数用的是排序键空间的默认值', () {
      final hit = src.indexOf("String sort = 'plays';");
      expect(hit, greaterThan(0), reason: '默认排序键必须与 _sorts 的键一致');
    });
  });
}
