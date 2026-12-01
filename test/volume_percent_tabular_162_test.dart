// 第一百六十二批（L14 补）：播放页音量百分比也必须用等宽数字。
//
// 缺口：同一个读数在播放页有**两个**显示点，只有一个走了等宽出口：
//   - 桌面任务栏常驻音量模块（`_taskbarVolumeModule`）：已用
//     `withTabularNumerals`；
//   - 全屏拖动浮层（`volumePercentShown` 带 `%`）：仍是比例字形。
//
// 静音 ↔ 有声来回切时数字从 `0%` 跳到 `100%`，比例字形下每位数宽不同，
// 数字在 30dp 的固定格子里左右跳，与旁边固定宽度的滑杆对不齐。
// 与播放页时间、封面时长角标、排行榜分数格子同一条规则（L14）。
//
// 断言的是源码事实：`text_numerals.dart` 是唯一出口，两个读数都必须经过它，
// 并且不得在本文件里再手写 `FontFeature.tabularFigures()`。
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('音量百分比：两个显示点共用等宽数字出口', () {
    final main = codeOf('lib/main.dart');

    test('百分比读数出现两次，且两处都在 withTabularNumerals 里', () {
      final hits = RegExp(r'volumePercentShown\(').allMatches(main).length;
      expect(hits, greaterThanOrEqualTo(2),
          reason: '音量百分比读数少于两处：要么显示点被删了，要么写法变了');

      // 逐处检查：该调用的 Text 样式必须由 withTabularNumerals 给出。
      var checked = 0;
      for (final m in RegExp(r'volumePercentShown\(').allMatches(main)) {
        final tail = main.substring(m.start, (m.start + 320).clamp(0, main.length));
        if (tail.contains('withTabularNumerals(')) checked++;
      }
      expect(checked, hits,
          reason: '有音量百分比读数没走 withTabularNumerals（比例字形会让数字横跳）');
    });

    test('不再手写 FontFeature.tabularFigures()（唯一出口才行）', () {
      expect(main.contains('FontFeature.tabularFigures()'), isFalse);
      expect(main.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口本身仍然只定义一份 tabular figures', () {
      expect(kTabularNumerals.length, 1);
      const base = TextStyle(fontSize: 11, color: Color(0xFFFFFFFF));
      final changed = withTabularNumerals(base);
      expect(changed.fontFeatures, same(kTabularNumerals));
      // 其余属性原样保留：字号/颜色不得被这个出口改掉。
      expect(changed.fontSize, base.fontSize);
      expect(changed.color, base.color);
    });
  });
}
