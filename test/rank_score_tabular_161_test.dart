// 第一百六十一批（L14 补）：排行榜分数格子也必须用等宽数字。
//
// 为什么单独补这一处：
//  - `kRankScoreWidth` 只保证**格子**宽度固定，格子里的数字仍按比例字形排；
//    同一列里 `999` 与 `1234567` 的每位数宽不同，右对齐后各位数逐行参差
//    （owner 2026-11-27「各处固定下数字和数值类型的位置」）。
//  - 这是排行榜「数值类型 + 数值」唯一出口，补在这里一次覆盖两个榜
//    （作者榜 `AuthorRankTile` 与各库榜 `LibraryRankPage` 都调用
//    `RankScoreCell`），不在两个页面各写一遍。
//
// 断言的是源码事实而不是渲染结果：`RankScoreCell` 的数值 Text 必须经过
// `text_numerals.dart` 的出口（`withTabularNumerals` / `kTabularNumerals`），
// 与 `tabular_numerals_158_test.dart` 的「只有一处实现」契约同向。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('排行榜分数格子：等宽数字 + 类型在数字前', () {
    final metric = codeOf('lib/rank_metric.dart');

    test('数值格子经过等宽数字出口，而不是各写一份 fontFeatures', () {
      expect(metric.contains("import 'text_numerals.dart';"), isTrue,
          reason: '必须复用唯一出口，不得在本文件里再拼 FontFeature');
      expect(metric.contains('withTabularNumerals('), isTrue);

      // 数值那一处样式必须被 withTabularNumerals 包住。
      final idx = metric.indexOf("Text(text ?? '\$value'");
      expect(idx, greaterThan(0), reason: '数值 Text 不见了：格子已换写法');
      final body = metric.substring(idx, idx + 400);
      expect(body.contains('withTabularNumerals('), isTrue,
          reason: '数值 Text 的 style 没有走等宽数字出口');

      // 本文件不得绕过出口直接写底层特性。
      expect(metric.contains('FontFeature.tabularFigures'), isFalse);
    });

    test('格子宽度固定这一条没有被动过', () {
      expect(metric.contains('const double kRankScoreWidth'), isTrue);
      expect(metric.contains('SizedBox(\n      width: kRankScoreWidth'), isTrue);
    });

    test('类型文字仍排在数字之前（同一列上下两行，顺序不随指标变）', () {
      final label = metric.indexOf('Text(label,');
      final value = metric.indexOf("Text(text ?? '\$value'");
      expect(label, greaterThan(0));
      expect(value, greaterThan(label),
          reason: '数值行必须排在类型行之后，否则「数值类型在数字前面」被破坏');
    });
  });
}
