// 第一百七十一批（L14 补）：批量操作条的两处计数读数必须走等宽数字唯一出口。
//
// 缺口：多选状态下这条操作条上的「已选 N」与「共 N 个」每点一次卡片就重写
// 一次，右边紧跟着「全选 / 取消全选」按钮。比例字形下 `9` → `10` 位数一变，
// 左端文字的右端、右端文字的起点一起横向挪动，手指还停在原位的按钮上，
// 读数却在蹭。同一个屏幕里两个计数量同配方，必须一起处理。
//
// 两处都在 `lib/main.dart` 的批量操作条里，必须共用 `text_numerals.dart`
// 出口；字号/颜色（12px 默认色、11px grey）原样保留。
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

String window(String src, int from, [int span = 220]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('批量操作条计数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('「已选 N」由 withTabularNumerals 给出', () {
      final hit = src.indexOf(r"'已选 ${formatCount(selectedWorks.length)}'");
      expect(hit, greaterThan(0), reason: '已选计数写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '已选 N 没走 withTabularNumerals（位数一变整行就挪）');
      expect(tail.contains('fontSize: 12'), isTrue,
          reason: '12px 是已认可的现状，不得顺手改');
    });

    test('「共 N 个」同样经过唯一出口', () {
      final hit = src.indexOf(r"'共 ${formatCount(_visibleIds.length)} 个'");
      expect(hit, greaterThan(0), reason: '共 N 个写法变了，测试需同步更新');
      // 计数文本新增 maxLines/overflow 后，样式在 220 字窗口外；窗口放宽到 320。
      final tail = window(src, hit, 320);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '共 N 个没走 withTabularNumerals');
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('color: Colors.grey'), isTrue);
    });

    test('批量条这两处不得再直接给对方 const TextStyle 走比例字形', () {
      final hit = src.indexOf(r"'已选 ${formatCount(selectedWorks.length)}'");
      final tail = window(src, hit, 400);
      expect(
          tail.contains(r"Text('已选 ${formatCount(selectedWorks.length)}',"
              '\n                            style: const TextStyle('),
          isFalse,
          reason: '「已选 N」不应退回裸 const TextStyle');
      expect(src.contains(r"'已选 ${selectedWorks.length}'"), isFalse,
          reason: '计数必须走 formatCount，不能拼原始数字');
      expect(src.contains(r"'共 ${_visibleIds.length} 个'"), isFalse,
          reason: '计数必须走 formatCount，不能拼原始数字');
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
