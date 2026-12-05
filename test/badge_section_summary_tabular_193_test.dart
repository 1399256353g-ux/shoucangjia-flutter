// 第一百九十三批（L14 补）：设置页媒体库分组折叠摘要走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 设置页每个媒体库分组的副标题是
// `已自定义 N 项[ · 后缀 M][ · 外观 K 档]`——组内改一处设置就重写一次。
// 比例字形下 `9→10` 项、`9→10` 档位数一变，后面「项 / 后缀 / 外观」
// 几个中文起点就横挪；`后缀 M`、`外观 K 档` 两段出现/消失时还会再挪一次。
// 同页分节标题（第二十三出口）、页头聚合读数（第二十九出口）已走唯一出口，
// 这一行是同一条规则的漏抄。
//
// 只改样式：11px / `Colors.grey` 原样传入，文案与三个读数入口一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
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

String window(String src, int from, [int span = 500]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('分组折叠摘要「已自定义 N 项」：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final hit = src.indexOf('Text(summary,');

    test('摘要文案仍在且经过唯一出口', () {
      expect(hit, greaterThan(0), reason: '分组摘要 Text(summary) 结构变了，测试需同步更新');
      expect(src.contains("'已自定义 \${customized.length} 项'"), isTrue,
          reason: '分组摘要文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '摘要没走 withTabularNumerals（位数一变整行就横挪）');
    });

    test('三个读数入口原样保留（自定义项 / 后缀 / 外观档）', () {
      expect(src.contains("'已自定义 \${customized.length} 项'"), isTrue,
          reason: '自定义项入口丢了');
      expect(src.contains("'\${emojiCount > 0 ? ' · 后缀 \$emojiCount' : ''}'"), isTrue,
          reason: '后缀入口丢了');
      expect(src.contains("'\${styleCount > 0 ? ' · 外观 \$styleCount 档' : ''}'"), isTrue,
          reason: '外观入口丢了');
    });

    test('11px / 灰色原样传入（不改字号颜色）', () {
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue, reason: '该行应保持 11px');
      expect(around.contains('Colors.grey'), isTrue, reason: '该行应保持灰色');
      final out = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Colors.grey));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
      expect(out.color, Colors.grey);
    });

    test('文案一字未动', () {
      expect(src.contains('未自定义 · 点开设置'), isTrue,
          reason: '空摘要文案被改动了');
      expect(src.contains("'已自定义 \${customized.length} 项'"), isTrue);
    });

    test('本行不得再手写 fontFeatures（只走唯一出口）', () {
      final around = window(src, hit);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '该行出现了手写 fontFeatures（应经 text_numerals 出口）');
    });
  });
}
