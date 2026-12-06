// 第二百二十七批（L14 补）：折叠/展开键末尾的条数也走等宽数字唯一出口。
//
// 缺口：`lib/author_badge_row.dart` 的 `_BadgeToggleChip` 正文是「小图标 + 数字」
// （折叠 `▾2`、展开 `▴2`）。这一格有两条硬约束：
//  - owner 2026-11-29：「展开键和词条统一成一样的宽度形状大小」；
//  - owner 2026-12-07：「词条只有展开没有隐藏按钮」→ 两个方向共用同一格几何。
// 数字却仍是比例字形：勾掉/同步回一个基础库，条数 `2 → 10`，1 与 0 字宽不同，
// 这一格的宽度跟着变，整排词条（以及卡片高度）跟着重排——正好把上面两条
// 约束顶掉。同一条规则在其余 100 余处读数上早已收口（`text_numerals.dart`），
// 这一处是作者词条组件里最后一处漏抄。
//
// 只换字体特性：9px / 1.2 行高 / 75% 前景色原样；读数入口 `count`、
// 语义标签（「展开/收起 N 个基础库词条」）与两个 key 一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 420]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('作者词条「折叠/展开键」条数：走等宽数字唯一出口', () {
    final src = codeOf('lib/author_badge_row.dart');

    test('这一格的数字样式经过唯一出口', () {
      final hit = src.indexOf(r"Text('$count',");
      expect(hit, greaterThan(0), reason: '折叠键数字文案变了，测试需同步更新');
      expect(window(src, hit).contains('withTabularNumerals('), isTrue,
          reason: '条数会跨档变长，没走 withTabularNumerals 这格宽度就会跳');
    });

    test('9px / 1.2 行高 / 75% 前景色原样保留', () {
      final hit = src.indexOf(r"Text('$count',");
      final w = window(src, hit);
      expect(w.contains('fontSize: 9'), isTrue, reason: '字号是已认可现状');
      expect(w.contains('height: 1.2'), isTrue, reason: '行高是已认可现状');
      expect(w.contains('alpha: 0.75'), isTrue, reason: '前景透明度是已认可现状');
    });

    test('旧的比例字形写法已被替换', () {
      expect(src.contains(r"""Text('$count',
                  style: TextStyle("""), isFalse,
          reason: '裸 TextStyle 会回到比例字形');
    });

    test('这一处不得手写 fontFeatures:', () {
      final hit = src.indexOf(r"Text('$count',");
      expect(window(src, hit).contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('读数入口与两个方向的 key 未改', () {
      expect(src.contains(r"Text('$count',"), isTrue,
          reason: '数字仍取自同一个 count');
      expect(src.contains("ValueKey(expanded ? 'badge-collapse' : 'badge-expand')"),
          isTrue,
          reason: '折叠/展开仍是同一格上的两个状态');
      expect(src.contains(r"label: expanded ? '收起 $count 个基础库词条'"),
          isTrue,
          reason: '无障碍标签文案属于既有契约');
    });
  });
}
