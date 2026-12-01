// 第一百六十五批（L14 补）：选集弹层右上角「第几/共几集」也必须用等宽数字。
//
// 缺口：任务栏的 `1/12`（第五个出口）已经走唯一出口，但点开选集弹层后，
// 标题行右侧那处 `_chapter + 1 / chs.length` 还是比例字形。这一行在
// `Spacer()` 之后右对齐，每切一集就重写一次；比例字形下 `9/12` → `10/12`
// 位数一变，整行的起点与终点都跟着挪，同一个读数在弹层里和任务栏里
// 字形不同、宽度也不同——同一条规则的两份抄写，其中一份漏了。
//
// 断言的是源码事实（不截图、不启页面）：该 Text 必须经过
// `text_numerals.dart` 的唯一出口，且 12px / onSurfaceVariant 原样保留。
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

String window(String src, int from, [int span = 300]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('选集弹层集数读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test(r'`${_chapter + 1} / ${chs.length}` 由 withTabularNumerals 给出', () {
      final hit = src.indexOf(r"'${_chapter + 1} / ${chs.length}'");
      expect(hit, greaterThan(0), reason: '选集弹层读数写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '选集弹层集数没走 withTabularNumerals（位数一变右对齐会跳）');
      expect(tail.contains('fontFeatures:'), isFalse,
          reason: '不得在 main.dart 里手写 fontFeatures，只允许经过唯一出口');
    });

    test('出口不改字号/颜色，12px 与 onSurfaceVariant 原样保留', () {
      expect(src.contains('fontSize: 12'), isTrue);
      expect(src.contains('color: cs.onSurfaceVariant'), isTrue);

      final base = withTabularNumerals(
          const TextStyle(fontSize: 12, color: Color(0xFF123456)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 12);
      expect(base.color, const Color(0xFF123456));
    });

    test('等宽数字仍只有一处实现', () {
      expect(kTabularNumerals, hasLength(1));
      expect(kTabularNumerals.single, FontFeature.tabularFigures());
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
