// 第一百六十三批（L14 补）：任务栏「选集」入口的 `1/12` 也必须用等宽数字。
//
// 缺口：同一个读数在播放页有两个显示点——
//   - 选集面板标题右侧 `1 / 12`：已走 `withTabularNumerals`；
//   - 任务栏选集按钮 `1/12`（`TaskbarEpisodeButton`）：仍是比例字形。
//
// `1/12` → `10/12` → `100/120` 每位数宽不同，比例字形下这行文字自己会
// 左右变宽；它和上面的图标共用固定 44dp 的触达区（`kTaskbarTouchTarget`），
// 数字位数一变，整列就歪一次。与播放页时间、音量百分比、排行榜分数格子
// 同一条规则（L14）。
//
// 断言的是源码事实：`text_numerals.dart` 是唯一出口，这处必须经过它，
// 并且字号/行高/颜色一个字都不改（几何属于已认可现状）。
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
  group('任务栏选集计数：走等宽数字唯一出口', () {
    final src = codeOf('lib/player_controls.dart');

    /// `TaskbarEpisodeButton.build` 的体积（从类声明到下一个顶层类之前）。
    String episodeButtonSource() {
      final start = src.indexOf('class TaskbarEpisodeButton');
      expect(start, greaterThan(0), reason: '任务栏选集按钮类找不到，测试需同步更新');
      final rest = src.substring(start);
      final end = rest.indexOf('\nclass ', 10);
      return end < 0 ? rest : rest.substring(0, end);
    }

    test(r'`$cur/$total` 那处 Text 的样式由 withTabularNumerals 给出', () {
      final btn = episodeButtonSource();
      final hit = btn.indexOf(r"'$cur/$total'");
      expect(hit, greaterThan(0), reason: '任务栏选集计数写法变了，测试需同步更新');

      // 取该 Text 之后的一小段（样式在同一条语句里）。
      final tail = btn.substring(hit, (hit + 220).clamp(0, btn.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '任务栏 `1/12` 没走 withTabularNumerals（位数一变整列会歪）');
      expect(tail.contains('fontFeatures:'), isFalse,
          reason: '不得在本文件里手写 fontFeatures，只允许经过唯一出口');
    });

    test('出口不改字号/行高/颜色，本处几何原样保留', () {
      final btn = episodeButtonSource();
      expect(btn.contains('fontSize: 9'), isTrue,
          reason: '字号属于已认可外观，本轮不得改动');
      expect(btn.contains('height: 1.0'), isTrue,
          reason: '行高属于已认可外观，本轮不得改动');
      expect(btn.contains('color: Colors.white54'), isTrue,
          reason: '颜色属于已认可外观，本轮不得改动');

      const base = TextStyle(fontSize: 9, height: 1.0, color: Colors.white54);
      final changed = withTabularNumerals(base);
      expect(changed.fontFeatures, same(kTabularNumerals));
      expect(changed.fontSize, base.fontSize);
      expect(changed.height, base.height);
      expect(changed.color, base.color);
    });

    test('等宽数字仍只有一处实现', () {
      expect(kTabularNumerals, hasLength(1));
      expect(kTabularNumerals.single, FontFeature.tabularFigures());
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
