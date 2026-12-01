// 第一百七十二批（L14 补）：诊断页缩图缓存的两行读数必须走等宽数字唯一出口。
//
// 缺口：`lib/crash_reports_page.dart` 的缓存行标题写
// `缩图缓存 33.0 MB / 1.50 GB（1234 张）`，副标题写 `命中率 90.0% · 占用上限的 7%`
// 与 `命中 N · 未命中 N · 生成 N · 失败 N · 预热队列 N`。
// 这行每次刷新都重写，且是比例字形：`9%` → `10%`、`999 张` → `1000 张`、
// `1.50 GB` → `10.00 GB` 位数一变，紧跟着的「占用上限」「命中率」文字起点就横向挪，
// 整行在刷新时左右蹭。标题与副标题同配方，必须一起处理。
//
// 两处都在 `lib/crash_reports_page.dart`，必须共用 `text_numerals.dart` 出口；
// 字号/行高原样保留（标题用默认样式，副标题 11px / height 1.35）。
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

String window(String src, int from, [int span = 260]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('缩图缓存读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/crash_reports_page.dart');

    test('标题行（含「N 张」字节/计数）由 withTabularNumerals 给出', () {
      final hit = src.indexOf('title: Text(title,');
      expect(hit, greaterThan(0), reason: '标题写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '缓存标题没走 withTabularNumerals（位数一变整行就挪）');
    });

    test('副标题（命中率/占用百分比/计数）同样经过唯一出口', () {
      final hit = src.indexOf('subtitle: Text(subtitle,');
      expect(hit, greaterThan(0), reason: '副标题写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '缓存副标题没走 withTabularNumerals');
      expect(tail.contains('fontSize: 11'), isTrue,
          reason: '11px 是已认可的现状，不得顺手改');
      expect(tail.contains('height: 1.35'), isTrue);
    });

    test('本文件不得手写 fontFeatures:', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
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
