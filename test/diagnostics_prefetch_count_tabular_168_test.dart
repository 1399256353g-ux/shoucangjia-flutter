// 第一百六十八批（L14 补）：诊断页「首屏缩略图预热」卡片的两行读数也必须等宽数字。
//
// 缺口：这张卡片是本 App 里**刷新最频繁**的计数显示——预热器每拉完一批就
// `notifyListeners()`，标题行从 `2/2` 变成 `10/40` 再到 `40/40`，下面一行
// 「失败 0 · 跳过 0 · 进行中 12」同时变。两行都还是比例字形，`1` 比 `0` 窄，
// 位数一变整行宽度就跳，同一个卡片里两行读数左右不对齐；而它在播放页
// 进度行/taskbar/排行榜之外，是 L14 唯一漏掉的一组「每帧级」读数。
//
// 断言的是源码事实（不截图、不启页面）：两处 Text 必须经过
// `text_numerals.dart` 的唯一出口，且字号/行高原样保留。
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
  group('诊断页预热卡片：走等宽数字唯一出口', () {
    final src = codeOf('lib/crash_reports_page.dart');

    test(r'标题行 `${s.loaded}/${s.requested}` 由 withTabularNumerals 给出', () {
      final hit = src.indexOf(r'${s.loaded}/${s.requested}');
      expect(hit, greaterThan(0), reason: '预热标题行写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 220).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '预热标题行没走 withTabularNumerals（位数一变整行就跳）');
    });

    test('副标题行（失败/跳过/进行中/图片缓存）同样经过唯一出口', () {
      final hit = src.indexOf(r"'失败 ${s.failed} · 跳过 ${s.skipped}'");
      expect(hit, greaterThan(0), reason: '预热副标题写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 460).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '预热副标题没走 withTabularNumerals');
      // 原有排版数值必须原样：11px / 行高 1.35。
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('height: 1.35'), isTrue);
    });

    test('本文件不得手写 fontFeatures（只允许经过唯一出口）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '不得在页面里手写 fontFeatures，统一走 text_numerals.dart');
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11, height: 1.35, color: Color(0xFF334455)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.height, 1.35);
      expect(base.color, const Color(0xFF334455));
    });
  });
}
