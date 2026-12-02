// 第一百七十六批（L14 补）：作者总览的「已显示/总数」读数也必须等宽。
//
// 缺口：作者总览页头部那行 `60/300 位作者 · 播放/访问/水滴来自服务端`
// 里的 `$_shownLen/${_ordered.length}` —— 滚动分页时 `60/300` → `120/300`
// 一路变大，数字后面紧跟一句固定说明。比例字形下 1 比 0 窄，位数一变整句
// 起点就横挪，看起来像这一行在抖。同页排序切换时总数不变，抖动只来自这处。
//
// 修法与 166 / 174 / 175 同源：走 text_numerals 唯一出口，只换字体特性，
// 11px / grey 原样保留（不许顺手改字号或配色）。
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
  group('作者总览「已显示/总数」读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    /// 锚点用**原始字符串**：里面含 `$_shownLen` / `${_ordered.length}`，
    /// 普通字符串会让测试自己编译不过（与 175 同一个坑）。
    const anchor = r"'$_shownLen/${_ordered.length} 位作者 · 播放/访问/水滴来自服务端',";

    test('这处读数由 withTabularNumerals 给出', () {
      final hit = src.indexOf(anchor);
      expect(hit, greaterThan(0), reason: '读数写法变了：$anchor');
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '这处读数没走 withTabularNumerals（分页时会左右抖）');
    });

    test('字号/颜色保持 11px + grey', () {
      final hit = src.indexOf(anchor);
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 220).clamp(0, src.length));
      expect(
          tail.contains('const TextStyle(\n                                  fontSize: 11, color: Colors.grey)'),
          isTrue,
          reason: '11px / grey 属既有外观，不许为等宽数字改动字号或配色');
    });

    test('不得留回未加等宽数字的裸写法', () {
      expect(src.contains('style: const TextStyle(\n'
              '                                  fontSize: 11, color: Colors.grey))),'),
          isFalse,
          reason: '这行读数必须经唯一出口');
    });

    test('出口不改字号/颜色', () {
      final styled =
          withTabularNumerals(const TextStyle(fontSize: 11, color: Colors.grey));
      expect(styled.fontFeatures, same(kTabularNumerals));
      expect(styled.fontSize, 11);
      expect(styled.color, Colors.grey);
    });

    test('不得在 main.dart 里手写 FontFeature.tabularFigures()', () {
      expect(src.contains('FontFeature.tabularFigures()'), isFalse,
          reason: '等宽数字只允许经过 text_numerals.dart 的唯一出口');
    });
  });
}
