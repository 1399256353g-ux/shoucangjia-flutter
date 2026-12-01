// 第一百六十四批（L14 补）：排行榜「名次」也必须用等宽数字。
//
// 缺口：两个榜的名次都塞在**固定宽度**的格子里居中（各库榜 34dp、
// 作者榜 30dp），但数字本身仍是比例字形。名次从 `1` 涨到 `10`、`100`
// 时位数一变，居中后的起始位置就左右挪一点；同一列里 `1` / `10` / `100`
// 三行并排看是参差的。分数格子（第一百六十一批）修的是同一列的比较读数，
// 名次在它左边，口径必须一致。
//
// 断言的是源码事实：两处名次都必须经过 `text_numerals.dart` 唯一出口，
// 且字号/字重/颜色（16 / bold / rankColor）与固定格子宽度一个字都不改。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

/// 从 [from] 处的匹配开始，取其后 [span] 个字符（样式与文本在同一条语句里）。
String window(String src, int from, [int span = 260]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('排行榜名次：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test(r'各库榜名次（`${r.rank}`）由 withTabularNumerals 给出', () {
      final hit = src.indexOf(r"'${r.rank}'");
      expect(hit, greaterThan(0), reason: '各库榜名次写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '各库榜名次没走 withTabularNumerals（位数一变整列会歪）');
      expect(tail.contains('fontFeatures:'), isFalse,
          reason: '不得在 main.dart 里手写 fontFeatures，只允许经过唯一出口');
    });

    test(r'作者榜名次（`$rank`）由 withTabularNumerals 给出', () {
      final hit = src.indexOf(r"Text('$rank'");
      expect(hit, greaterThan(0), reason: '作者榜名次写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '作者榜名次没走 withTabularNumerals（位数一变整列会歪）');
      expect(tail.contains('fontFeatures:'), isFalse,
          reason: '不得在 main.dart 里手写 fontFeatures，只允许经过唯一出口');
    });

    test('出口不改字号/字重/颜色，两处几何原样保留', () {
      // 已认可外观：16 / bold / 随名次给出的 rankColor。
      expect(src.contains('fontSize: 16'), isTrue);
      expect(src.contains('fontWeight: FontWeight.bold'), isTrue);
      // 固定格子宽度属于既有几何，本轮不得改动。
      expect(src.contains('width: 34'), isTrue);
      expect(src.contains('width: 30'), isTrue);

      final base = withTabularNumerals(const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Color(0xFFFFFFFF)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 16);
      expect(base.fontWeight, FontWeight.bold);
      expect(base.color, const Color(0xFFFFFFFF));
    });

    test('等宽数字仍只有一处实现', () {
      expect(kTabularNumerals, hasLength(1));
      expect(kTabularNumerals.single, FontFeature.tabularFigures());
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
