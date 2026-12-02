// 第一百八十二批（L14 补）：单元库首页两处计数读数必须走等宽数字唯一出口。
//
// 缺口：`lib/unit_library_view.dart`
//   - 区块标题行右端 `N 个媒体库`：排在 `Spacer()` 之后、贴行尾，注册/移除一个库
//     就重写一次；比例字形下 `9 个` → `10 个` 位数一变，整段读数的起点横挪。
//   - 星标入口 `N 个`：同一屏、同一规格（11px / grey），每点一次星标就重写，
//     后面紧跟的箭头被一起带着左右蹭。
//
// 只换字体特性：11px 与 `Colors.grey` 一字未改；两处几何（Spacer / 箭头位置）
// 不动。只断言源码事实（不截图、不启页面）。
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
  group('单元库首页计数：走等宽数字唯一出口', () {
    final src = codeOf('lib/unit_library_view.dart');

    test('区块标题右端的「N 个媒体库」经过 withTabularNumerals', () {
      final hit = src.indexOf('个\${levelName(LibEntryKind.top)}');
      expect(hit, greaterThan(0), reason: '计数写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '媒体库个数的样式没走 withTabularNumerals（位数一变就横挪）');
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('Colors.grey'), isTrue);
    });

    test('星标入口的「N 个」经过 withTabularNumerals', () {
      final hit = src.indexOf("'未标记' : '\$count 个'");
      expect(hit, greaterThan(0), reason: '星标计数写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 220).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '星标计数的样式没走 withTabularNumerals');
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('Colors.grey'), isTrue);
    });

    test('两处都是计数入口，未被顺手删掉', () {
      expect(src.contains('个\${levelName(LibEntryKind.top)}'), isTrue);
      expect(src.contains("'未标记'"), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Color(0xFF778899)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.color, const Color(0xFF778899));
    });
  });
}
