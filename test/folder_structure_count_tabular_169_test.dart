// 第一百六十九批（L14 补）：文件结构页的两个计数读数必须走等宽数字唯一出口。
//
// 缺口：本页顶部的「已选 N 个节点」是勾选节点时的即时反馈，右端对齐在会被
// 截断的库名之后——比例字形下 `9 个` → `10 个` 位数一变，右端起点就左移；
// 紧挨着的「基础库 N 个」与它同屏并列、同规格，一处跳一处不跳更显眼。
// 两处都在 `folder_structure_page.dart`，必须共用 `text_numerals.dart` 出口。
//
// 只断言源码事实（不截图、不启页面），原先字号/颜色必须原样保留。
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

void main() {
  group('文件结构页计数：走等宽数字唯一出口', () {
    final src = codeOf('lib/folder_structure_page.dart');

    test(r'「已选 ${nodes.length} 个节点」由 withTabularNumerals 给出', () {
      final hit = src.indexOf(r"'已选 ${nodes.length} 个节点'");
      expect(hit, greaterThan(0), reason: '节点计数写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '节点计数没走 withTabularNumerals（位数一变右端就跳）');
      // 原有排版数值必须原样：11px / grey。
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('color: Colors.grey'), isTrue);
    });

    test(r'「基础库 ${basicRels.length} 个」同样经过唯一出口', () {
      final hit = src.indexOf(r"'基础库 ${basicRels.length} 个'");
      expect(hit, greaterThan(0), reason: '基础库计数写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '基础库计数没走 withTabularNumerals');
      expect(tail.contains('fontSize: 11'), isTrue);
    });

    test('本文件不得手写 fontFeatures（只允许经过唯一出口）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '不得在页面里手写 fontFeatures，统一走 text_numerals.dart');
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Color(0xFF334455)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.color, const Color(0xFF334455));
    });
  });
}
