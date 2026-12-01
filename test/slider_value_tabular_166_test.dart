// 第一百六十六批（L14 补）：词条外观弹层的滑杆读数也必须用等宽数字。
//
// 缺口：前面八个出口收的是「页面上会变的读数」（进度、时长、音量百分比、
// 任务栏集数、排行榜分数与名次、选集弹层集数、平台 UID）。词条外观设置里
// 还有一条完全同类、且**比它们更频繁重写**的读数：`_sliderRow` 右侧那行
// `1.5dp` / `45%`，拖动时每帧都变。
//
// 这一处的性质与播放条不同——它不是「偶尔跳一下」，而是手指按着拖动时
// 整行文字块每帧都在换宽度：比例字形下 `9%`(两字符) → `10%`(三字符)，
// 字体度量一变，`Text` 的自然宽度就变，Row 里紧挨滑杆的这一块会左右蹭。
// 同一个 Row 里左侧标签不动、右侧读数抖，看起来像滑杆自身在抖。
//
// 修法沿用唯一出口：`_sliderRow` 的 `Text(shown, style: kHintTextStyle)`
// 改为 `withTabularNumerals(kHintTextStyle)`。字号/颜色全在 kHintTextStyle
// 里，出口只换字体特性，12px / grey 一字未改。两处调用方（层级页 3 条、
// 单库页 3 条）共用这一个出口，以后加滑杆也自动带上。
//
// 断言的是源码事实（不截图、不启页面）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';
import 'package:shoucangjia/text_styles.dart';

/// 去掉注释行后的源码：注释里出现的 `fontFeatures:` 不算实现。
String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 400]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('滑杆读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('`_sliderRow` 的读数由 withTabularNumerals 给出', () {
      final fn = src.indexOf('Widget _sliderRow(');
      expect(fn, greaterThan(0), reason: '`_sliderRow` 被重命名/移走了，测试需同步');

      final body = window(src, fn, 600);
      expect(body.contains('withTabularNumerals(kHintTextStyle)'), isTrue,
          reason: '滑杆读数没走 withTabularNumerals（拖动时读数会左右抖）');
      expect(body.contains('Text(shown, style: kHintTextStyle)'), isFalse,
          reason: '不得保留未加等宽数字的读数写法');
    });

    test('出口不改字号/颜色：仍用 kHintTextStyle 的 12px 灰', () {
      expect(kHintTextStyle.fontSize, 12);
      expect(kHintTextStyle.color, Colors.grey);

      final styled = withTabularNumerals(kHintTextStyle);
      expect(styled.fontFeatures, same(kTabularNumerals));
      expect(styled.fontSize, 12);
      expect(styled.color, Colors.grey);
    });

    test('不得在 main.dart 里手写 FontFeature.tabularFigures()', () {
      // 16045 那处 `fontFeatures: kTabularNumerals` 用的是共享常量，不算手写；
      // 这条守的是「不得自己 new 一份特性表」——多份抄写正是 L14 的成因。
      expect(src.contains('FontFeature.tabularFigures()'), isFalse,
          reason: '等宽数字只允许经过 text_numerals.dart 的唯一出口');
    });

    test('等宽数字仍只有一处实现', () {
      expect(kTabularNumerals, hasLength(1));
      expect(kTabularNumerals.single, FontFeature.tabularFigures());
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
