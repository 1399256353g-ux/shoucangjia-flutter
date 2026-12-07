// 第二百四十九批（owner 2026-12-07 需求 2-8）：合并作者搜索只出现一张卡。
//
// 缺口在 `_AuthorGridPageState.load()` 的孤儿回填段：
//   if (rowNames.containsValue(e.key)) continue;
// 卡片行的键是 `scopedKey(unitId, uid | name:名字)`，名字只存在 `rowNames`
// 的**值**里；而 `/api/authors.json` 的键还可能是同一作者的另一种写法
// （`张三` / `@张三`，以及全角 `＠张三`）。字面量比较对这两种写法都判不同 →
// 已由 uid 合成一张卡的作者，在孤儿回填时又加一行 → 搜索出两张卡。
//
// 修法：判定收进 `authorRowAlreadyListed`（唯一出口），uid 命中或归一名字
// 命中都算已列过；名字归一走 `authorMatchKey`（剥 `@` + 全角折叠 + 小写）。
//
// 只断言纯逻辑与源码事实（不启页面、不截图）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_index.dart';
import 'package:shoucangjia/main.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('孤儿回填去重：uid 优先，名字归一兜底', () {
    test('同一 uid、索引键带 @ 前缀：判为已列过（不再多一行）', () {
      expect(
        authorRowAlreadyListed(
          key: '@张三',
          uid: 'dy:123',
          usedUids: {'dy:123'},
          usedNames: {authorMatchKey('张三')},
        ),
        isTrue,
        reason: '同一 uid 在两种写法下都应是同一张卡',
      );
    });

    test('uid 一致但名字完全不同（平台改名）：仍判为已列过', () {
      expect(
        authorRowAlreadyListed(
          key: '新名字',
          uid: 'dy:123',
          usedUids: {'dy:123'},
          usedNames: {authorMatchKey('旧名字')},
        ),
        isTrue,
        reason: 'uid 是身份键，改名不产生第二张卡',
      );
    });

    test('uid 缺失时按归一名字合并（@ / 全角 ＠ 两种写法）', () {
      final used = {authorMatchKey('张三')};
      for (final k in <String>['张三', '@张三', '＠张三', ' 张三 ']) {
        expect(
          authorRowAlreadyListed(
            key: k,
            uid: '',
            usedUids: const <String>{},
            usedNames: used,
          ),
          isTrue,
          reason: '「$k」与「张三」是同一个作者',
        );
      }
    });

    test('uid 不同且名字不同：各自成卡，不误并', () {
      expect(
        authorRowAlreadyListed(
          key: '李四',
          uid: 'dy:456',
          usedUids: {'dy:123'},
          usedNames: {authorMatchKey('张三')},
        ),
        isFalse,
      );
    });

    test('空名字不会被当成命中', () {
      expect(
        authorRowAlreadyListed(
          key: '',
          uid: '',
          usedUids: const <String>{},
          usedNames: {''},
        ),
        isFalse,
        reason: '空键不应与任何已有行合并',
      );
    });

    test('卡片上的全部成员名都要进名字集（合并组多名字）', () {
      final src = codeOf('lib/main.dart');
      final hit = src.indexOf('void markUsed(');
      expect(hit, greaterThan(0), reason: 'markUsed 入口改名了，测试需同步更新');
      final block = src.substring(hit, (hit + 600).clamp(0, src.length));
      expect(block.contains('for (final extra in names)'), isTrue,
          reason: '合并卡的成员名（c.names）没有进 usedNames');
      expect(block.contains('authorMatchKey('), isTrue,
          reason: '名字必须走 authorMatchKey 归一，不写字面量');
      expect(block.contains('usedUids.add(u)'), isTrue);
    });
  });

  group('源码事实：旧的字面量去重已删除，判定只剩一处', () {
    final src = codeOf('lib/main.dart');

    test('不再有 rowNames.containsValue 去重', () {
      expect(src.contains('rowNames.containsValue'), isFalse,
          reason: '按名字字面量去重会把 @ 前缀写法判成两个人');
    });

    test('孤儿回填段调用唯一判定（判定本身不带正文注释也可定位）', () {
      final hit = src.indexOf('final usedUids = <String>{};');
      expect(hit, greaterThan(0), reason: '孤儿回填入口变了，测试需同步更新');
      final block = src.substring(hit, (hit + 2000).clamp(0, src.length));
      expect(block.contains('authorRowAlreadyListed('), isTrue);
    });

    test('authorMatchKey 从 author_index 的 show 列表导入（不是本地复写）', () {
      final hit = src.indexOf("import 'author_index.dart'");
      expect(hit, greaterThan(0));
      final block = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(block.contains('authorMatchKey'), isTrue);
    });
  });
}
