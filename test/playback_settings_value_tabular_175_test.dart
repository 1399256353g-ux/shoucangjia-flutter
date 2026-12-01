// 第一百七十五批（L14 补）：播放设置页三行滑杆的读数也必须等宽。
//
// 缺口：`PlaybackSettingsPage` 里三条滑杆（图文自动切换间隔 / 全屏隐藏控制栏
// 时间 / 滑动预加载条数）右侧各有一个 amber 读数——`3s`、`3s`、`前后各 2 条`。
// 读数随滑杆拖动每帧重写，且都紧贴在加粗标签的右端。比例字形下 `9s` → `10s`、
// `前后各 9 条` → `前后各 10 条` 位数一变，右端起点与左侧标签的间隙就横挪，
// 手指正在拖的那一行看起来在抖。
//
// 修法与 166 / 174 同源：走 text_numerals 唯一出口，只换字体特性，
// amber 颜色与默认字号原样保留（不许顺手改配色或字号）。
//
// 断言的是源码事实（不截图、不启页面）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';

/// 去掉注释行后的源码：注释里出现的写法不算实现。
String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('播放设置页滑杆读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    String pageBody() {
      final start = src.indexOf('class _PlaybackSettingsPageState');
      expect(start, greaterThan(0),
          reason: '播放设置页被重命名/移走了，测试需同步');
      final end = src.indexOf('class KeyBindingsPage', start);
      expect(end, greaterThan(start), reason: '找不到播放设置页的结束边界');
      return src.substring(start, end);
    }

    test('三处读数都由 withTabularNumerals 给出', () {
      final body = pageBody();
      for (final anchor in <String>[
        r"Text('${AppSettings.imageIntervalSec}s',",
        r"Text('${AppSettings.hideUiSec}s',",
        r"'前后各 ${AppSettings.preloadPerSide} 条',",
      ]) {
        final hit = body.indexOf(anchor);
        expect(hit, greaterThan(0), reason: '读数写法变了：$anchor');
        final tail = body.substring(hit, (hit + 180).clamp(0, body.length));
        expect(tail.contains('withTabularNumerals('), isTrue,
            reason: '这处读数没走 withTabularNumerals（拖动时会左右抖）：$anchor');
        expect(tail.contains('const TextStyle(color: Colors.amber)'), isTrue,
            reason: 'amber 配色属既有外观，不许为等宽数字改动：$anchor');
      }
    });

    test('不得留回未加等宽数字的裸 TextStyle', () {
      final body = pageBody();
      expect(body.contains('style: const TextStyle(color: Colors.amber))'),
          isFalse,
          reason: '三处读数必须全部经唯一出口，不能只改一处');
    });

    test('出口不改字号/颜色：仍默认字号 + amber', () {
      final styled = withTabularNumerals(const TextStyle(color: Colors.amber));
      expect(styled.fontFeatures, same(kTabularNumerals));
      expect(styled.fontSize, isNull, reason: '字号必须保持默认（未显式指定）');
      expect(styled.color, Colors.amber);
    });

    test('不得在 main.dart 里手写 FontFeature.tabularFigures()', () {
      expect(src.contains('FontFeature.tabularFigures()'), isFalse,
          reason: '等宽数字只允许经过 text_numerals.dart 的唯一出口');
    });
  });
}
