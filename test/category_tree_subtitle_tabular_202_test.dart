// 第二百零二批（L14 补）：分类树节点副标题「N 个分类 · M 位作者」走等宽数字唯一出口。
//
// 缺口：`lib/category_tree_page.dart` 的 `_nodeTile` 把 `node.subtitle`
// （`CategoryNode.subtitle` → `3 个分类 · 12 位作者`）直接塞进 10px 的
// 副标题文本，用的是比例字形。分类树每次展开/收起/筛选/重扫，这段读数就
// 重写一次：`9 个分类` → `10 个分类`、`999 位作者` → `1k 位作者`，位数一变
// 数字宽度就变，后面的「个分类 / 位作者」和中间 ` · ` 分隔符起点一起横挪，
// 同一行的两个计数还会左右抖动。
//
// `CategoryNode.subtitle` 里的两处数字早已收口到 `count_label.dart` 的
// `formatCount`；缺的只是渲染层的字体特性。本批只把样式包进
// `withTabularNumerals`（`text_numerals.dart` 唯一出口）：10px / grey 原样，
// 文案与读数入口（`node.subtitle`）一字未动。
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

String window(String src, int from, [int span = 320]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('分类树副标题：走等宽数字唯一出口', () {
    final src = codeOf('lib/category_tree_page.dart');

    test('副标题文本经过唯一出口，10px / grey 原样', () {
      final hit = src.indexOf('Text(node.subtitle,');
      expect(hit, greaterThan(0), reason: '分类树副标题渲染点不见了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '副标题没走 withTabularNumerals（位数一变整行就横挪）');
      expect(around.contains('fontSize: 10'), isTrue, reason: '字号必须原样');
      expect(around.contains('color: Colors.grey'), isTrue, reason: '颜色必须原样');
    });

    test('读数入口未改：仍是 node.subtitle', () {
      expect(src.contains('Text(node.subtitle,'), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 10, color: Colors.grey));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 10);
      expect(base.color, Colors.grey);
    });

    test('副标题数据源仍是 formatCount 拼出的文案（未在页面里重拼）', () {
      final catSrc = codeOf('lib/category_tree.dart');
      expect(catSrc.contains(r'个分类 · ${formatCount(a)} 位作者'), isTrue,
          reason: '副标题文案入口应在 category_tree.dart，页面层不得重拼');
    });
  });
}
