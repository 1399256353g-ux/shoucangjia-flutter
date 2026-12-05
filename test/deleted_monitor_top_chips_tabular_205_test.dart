// 第二百零五批（L14 补）：删除监测页「媒体库」筛选词条的读数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 删除监测页（`deleted-top-filter` 那一排）的两枚词条
// `全部媒体库 N` / `<库名> N` 仍是比例字形。同一屏上方的页头读数
// （第一百七十七批）早已走唯一出口，词条却漏了：换作用域、再同步、新发现
// 被删条目都会让这一排整行重写；`9→10`、`999→1k` 位数一变，词条宽度和
// 同排下一枚的起点一起横挪，点按边界在两帧之间左右跳。
//
// 只换字体特性：12px 原样；读数入口
// （`formatCount(scopeItems.length)` / `formatCount(o.value)`）一字未动，
// 词条顺序、key、选中态、回调都不动。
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
  group('删除监测页媒体库词条读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    // 只截删除监测页那一排：`deleted-top-filter` 起，到下一页的
    // 空列表分支之前。作者页也有一处 `全部媒体库 …`，整文件 indexOf 会命中它。
    final anchor = src.indexOf("deleted-top-filter");
    final from = anchor < 0 ? -1 : (anchor - 80).clamp(0, src.length);
    final to = src.indexOf('if (scopeItems.isEmpty)');
    final chips = (from < 0 || to <= from)
        ? ''
        : src.substring(from, (to).clamp(0, src.length));

    test('删除监测页媒体库筛选条区块能找到（锚点没被挪走）', () {
      expect(chips.isNotEmpty, isTrue,
          reason: 'deleted-top-filter 区块找不到了，测试需同步更新');
    });

    test('「全部媒体库 N」走 withTabularNumerals，12px 原样', () {
      final hit = chips.indexOf(r"'全部媒体库 ${formatCount(scopeItems.length)}'");
      expect(hit, greaterThan(0), reason: '词条文案变了，测试需同步更新');
      final around = window(chips, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '「全部媒体库 N」没走 withTabularNumerals（位数一变同排就挪）');
      expect(around.contains('fontSize: 12'), isTrue,
          reason: '12px 是已认可的现状，不得顺手改');
    });

    test('「<库名> N」走 withTabularNumerals，12px 原样', () {
      final hit = chips.indexOf(r"'${_topLabel(o.key)} ${formatCount(o.value)}'");
      expect(hit, greaterThan(0), reason: '分项词条文案变了，测试需同步更新');
      final around = window(chips, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '「<库名> N」没走 withTabularNumerals');
      expect(around.contains('fontSize: 12'), isTrue,
          reason: '12px 是已认可的现状，不得顺手改');
    });

    test('读数入口未改：两处仍是 formatCount', () {
      expect(chips.contains(r'formatCount(scopeItems.length)'), isTrue);
      expect(chips.contains(r'formatCount(o.value)'), isTrue);
      expect(chips.contains(r"'全部媒体库 ${scopeItems.length}'"), isFalse,
          reason: '不得绕开 formatCount 直出原始数字');
      expect(chips.contains(r"'${_topLabel(o.key)} ${o.value}'"), isFalse);
    });

    test('词条结构未动：key 与回调原样', () {
      expect(chips.contains("key: const ValueKey('deleted-top-filter')"), isTrue);
      expect(chips.contains(r"key: ValueKey('deleted-top-${o.key}')"), isTrue);
      expect(chips.contains(r"onSelected: (_) => _setTopFilter('')"), isTrue);
      expect(chips.contains(r"onSelected: (_) => _setTopFilter(o.key)"), isTrue);
    });

    test('这一排没有手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(chips.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(const TextStyle(fontSize: 12));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 12);
      expect(base.color, isNull);
    });
  });
}
