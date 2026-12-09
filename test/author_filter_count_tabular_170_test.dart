// 第一百七十批（L14 补）：作者筛选面板的两处计数读数必须走等宽数字唯一出口。
//
// 缺口：面板底部「命中 N 项 / 共 N 项」是拖选筛选词条时的实时读数，用户每点
// 一个词条它就重写一次；比例字形下 `9 项` → `10 项` 位数一变，左端起点就左移，
// 手指还停在词条上读数却在蹭。同一面板的分组标题右侧「已选 N」同配方、同屏并列，
// 一处跳一处不跳更显眼。
//
// 两处都在 `author_filter_ui.dart`，必须共用 `text_numerals.dart` 出口；
// 字号/颜色（13px 默认色、12px primary）原样保留。
//
// 只断言源码事实（不截图、不启页面）。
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
  group('作者筛选面板计数：走等宽数字唯一出口', () {
    final src = codeOf('lib/author_filter_ui.dart');

    test(r'「命中 N 项 / 共 N 项」由 withTabularNumerals 给出', () {
      // 2026-12-09（0.9.595）：「N」改由 formatCount 唯一出口给出，
      // 面板读数与作者总览页头的 `1.2万` 同一口径；定位串随之更新。
      final hit = src.indexOf('命中 \${formatCount(matched)} 项');
      expect(hit, greaterThan(0), reason: '命中计数写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 320).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '命中/共 N 项没走 withTabularNumerals（位数一变左端就跳）');
      // 原有排版数值必须原样：13px。
      expect(tail.contains('fontSize: 13'), isTrue);
    });

    test(r'分组标题右侧「已选 $selected」同样经过唯一出口', () {
      final hit = src.indexOf(r"'已选 $selected'");
      expect(hit, greaterThan(0), reason: '已选计数写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '已选 N 没走 withTabularNumerals');
      expect(tail.contains('fontSize: 12'), isTrue);
      expect(tail.contains('colorScheme.primary'), isTrue);
    });

    test('本文件不得手写 fontFeatures（只允许经过唯一出口）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '不得在页面里手写 fontFeatures，统一走 text_numerals.dart');
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 13, color: Color(0xFF556677)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 13);
      expect(base.color, const Color(0xFF556677));
    });
  });
}
