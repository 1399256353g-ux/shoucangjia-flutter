// 第一百七十四批（L14 补）：词条外观弹层「全色盘」三条滑杆的读数也必须等宽。
//
// 缺口：`_sliderRow`（边框粗细/深浅/底纹浓度，层级页与单库页各三条）在第
// 166 批已经走 `withTabularNumerals`，但同一个弹层下面还有 `_hsvSlider`
// 三条（色相 0–360 整数、饱和度与明度两位小数），读数在右侧 40dp 定宽格
// 里右对齐，拖动时每帧重写。比例字形下 `99` → `100`、`0.95` → `1.00`
// 位数一变，右对齐的起点就横向挪——同一屏上下两组滑杆，一组稳、一组抖，
// 而抖的那组恰恰是拖到精确值时才要看的。
//
// 修法与 166 同源：text_numerals 唯一出口，只换字体特性。10px / grey /
// SizedBox(40) / TextAlign.right 全部原样——40dp 定宽是**占位**，不许改。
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
  group('全色盘滑杆读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('`_hsvSlider` 的读数由 withTabularNumerals 给出', () {
      final fn = src.indexOf('Widget _hsvSlider(');
      expect(fn, greaterThan(0), reason: '`_hsvSlider` 被重命名/移走了，测试需同步');

      final body = src.substring(fn, (fn + 1600).clamp(0, src.length));
      expect(body.contains('withTabularNumerals('), isTrue,
          reason: '色相/饱和度/明度读数没走 withTabularNumerals（拖动时会左右抖）');
      expect(body.contains('style: const TextStyle(fontSize: 10, color: Colors.grey)'),
          isFalse,
          reason: '不得保留未加等宽数字的读数写法');
    });

    test('定宽格与右对齐不许被改掉（占位面积是既有约定）', () {
      final fn = src.indexOf('Widget _hsvSlider(');
      final body = src.substring(fn, (fn + 1600).clamp(0, src.length));
      expect(body.contains('width: 40'), isTrue,
          reason: '读数格 40dp 定宽是既有布局，不许为等宽数字改动');
      expect(body.contains('textAlign: TextAlign.right'), isTrue);
    });

    test('出口不改字号/颜色：仍 10px 灰', () {
      final styled =
          withTabularNumerals(const TextStyle(fontSize: 10, color: Colors.grey));
      expect(styled.fontFeatures, same(kTabularNumerals));
      expect(styled.fontSize, 10);
      expect(styled.color, Colors.grey);
    });

    test('不得在 main.dart 里手写 FontFeature.tabularFigures()', () {
      expect(src.contains('FontFeature.tabularFigures()'), isFalse,
          reason: '等宽数字只允许经过 text_numerals.dart 的唯一出口');
    });
  });
}
