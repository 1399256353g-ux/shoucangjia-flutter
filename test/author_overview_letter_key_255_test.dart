// 第二百五十五批：作者总览的排序键 / 索引字母必须取「显示名」，不是行键。
//
// 现状（0.9.505 起）：`_AuthorGridPageState` 的行键改成了
// `scopedKey(unitId, uid | name:名字)`（单元库 + 身份），真实姓名只存在
// `_rowNames` 的**值**里，读取统一走 `_nameOf(e)`。
//
// 但同一批里两处仍拿行键当名字用：
//   1. `_applyOrder` 的 `sortAuthorEntries(name: (e) => e.key)`；
//   2. build 里给索引条算字母的 `for (final e in _ordered) e.key`。
//
// 行键形如 `lib-013␁name:张三` / `lib-013␁uc_abc`，首字符恒为单元库 id 的
// 首字母（几乎都是 `l`）——于是：
//   - 「按名字排序」实际按行键排序，所有行挤在同一个字母下，A–Z 顺序失效；
//   - `authorIndexLetters` 只算出 1 个字母，`authorIndexBarVisible` 要求
//     ≥2，索引条**永远不显示**，`_jumpToLetter` 也没有第二个字母可跳。
// 两处注释都写着「按名字排」，实现却在按键排——同一个名字在页面里有两个答案。
//
// 只断言源码事实与纯逻辑（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_index.dart';
import 'package:shoucangjia/node_key.dart';

/// 去掉注释行后的源码（字符串断言只看真实代码）。
String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final src = codeOf('lib/main.dart');

  String window(String marker, [int n = 1400]) {
    final i = src.indexOf(marker);
    expect(i, greaterThanOrEqualTo(0), reason: '找不到 ' + marker);
    final end = i + n < src.length ? i + n : src.length;
    return src.substring(i, end);
  }

  group('作者总览：排序与索引字母取显示名', () {
    test('行键带单元库前缀，首字符不是作者名首字符', () {
      // 行为依据：同一个作者在不同单元库各一行，键都以单元库 id 开头。
      final a = scopedKey('lib-013', 'name:张三');
      final b = scopedKey('lib-021', 'uc_abc');
      expect(a.startsWith('lib-013'), isTrue);
      expect(b.startsWith('lib-021'), isTrue);
      expect(authorIndexLetter(a), 'L', reason: '按行键算字母只会得到 L');
      expect(authorIndexLetter('张三'), 'Z', reason: '按显示名算才是真分组');
    });

    test('按行键算字母会让索引条整条消失（≥2 字母才显示）', () {
      final byKey = <String>[
        scopedKey('lib-013', 'name:张三'),
        scopedKey('lib-013', 'name:Aaron'),
        scopedKey('lib-021', 'name:海安'),
      ];
      final byName = <String>['张三', 'Aaron', '海安'];
      expect(authorIndexLetters(byKey), ['L']);
      expect(authorIndexBarVisible(authorIndexLetters(byKey)), isFalse,
          reason: '这就是「索引条不出现」的直接原因');
      expect(authorIndexLetters(byName), ['A', 'H', 'Z']);
      expect(authorIndexBarVisible(authorIndexLetters(byName)), isTrue);
    });

    test('_applyOrder 的排序键走 _nameOf，不再传行键', () {
      final apply = window('void _applyOrder({bool resetShown = true})');
      expect(apply.contains('name: (e) => _nameOf(e)'), isTrue,
          reason: '排序键必须与显示名同源');
      expect(apply.contains('name: (e) => e.key'), isFalse,
          reason: '行键带单元库前缀，不能当名字排');
      expect(apply.contains('byName: true'), isTrue,
          reason: '字母分组要求按名字连续排列');
    });

    test('索引条字母表由 _nameOf 生成', () {
      final names = window('final names = <String>[');
      expect(names.contains('for (final e in _ordered) _nameOf(e)'), isTrue);
      expect(names.contains('for (final e in _ordered) e.key'), isFalse);
      // 字母 / 起点 / 可见性仍读同一份 names，不要另起一份。
      expect(names.contains('authorIndexLetters(names)'), isTrue);
      expect(names.contains('authorGroupStarts(names)'), isTrue);
    });

    test('同一作者的两个行键映射到同一个索引字母', () {
      final rows = <MapEntry<String, String>>[
        MapEntry(scopedKey('lib-013', 'name:张三'), '张三'),
        MapEntry(scopedKey('lib-021', 'name:张三'), '张三'),
      ];
      final letters = authorIndexLetters(rows.map((e) => e.value));
      expect(letters, ['Z'], reason: '显示名相同 → 分组相同，不重复出条');
      final starts = authorGroupStarts(rows.map((e) => e.value).toList());
      expect(starts['Z'], 0);
    });
  });
}
