// 第一百五十八批（L14）契约：播放页的数字必须全是等宽字形。
//
// 为什么是契约而不是「看起来差不多」：
//  - 进度时间、总时长、集数/张数计数每秒都在变，比例字形下 1 比 0 窄，
//    整行宽度随数值跳动（iOS 上尤其明显）；
//  - 等宽数字只写在部分位置时，同一行的两处字宽不一致，右对齐的数字列会歪。
//
// 这里断言的是「规则只有一个出口」而不是逐个 TextStyle 的字面量：
// 底层 `FontFeature.tabularFigures()` 只允许出现在 lib/text_numerals.dart，
// 其余文件必须用 kTabularNumerals / withTabularNumerals。
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/player_controls.dart';
import 'package:shoucangjia/text_numerals.dart';

void main() {
  test('等宽数字只有一处实现，且出口本身是 tabularFigures', () {
    expect(kTabularNumerals, hasLength(1));
    expect(kTabularNumerals.single, FontFeature.tabularFigures());

    final offenders = <String>[];
    for (final e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      // 路径分隔符必须归一：Windows CI 上 `e.path` 是 `lib\text_numerals.dart`，
      // 与 `lib/text_numerals.dart` 比不中——于是出口文件自己被当成违规文件，
      // 同一个测试在 Android/iOS 绿、Windows 红。与 0.9.407 那次同一类问题。
      final path = e.path.replaceAll('\\', '/');
      if (path == 'lib/text_numerals.dart') continue;
      if (e.readAsStringSync().contains('FontFeature.tabularFigures')) {
        offenders.add(path);
      }
    }
    expect(offenders, isEmpty,
        reason: '这些文件绕过了 text_numerals.dart 的等宽数字出口: $offenders');
  });

  test('withTabularNumerals 只换字体特性，尺寸与颜色原样保留', () {
    const base = TextStyle(fontSize: 10, color: Color(0xB3FFFFFF), height: 1.2);
    final out = withTabularNumerals(base);
    expect(out.fontSize, 10);
    expect(out.color, const Color(0xB3FFFFFF));
    expect(out.height, 1.2);
    expect(out.fontFeatures, kTabularNumerals);
  });

  test('播放页时间/计数的两个样式都带等宽数字', () {
    expect(kProgressTimeStyle.fontFeatures, kTabularNumerals);
    expect(kSeekBubbleTextStyle.fontFeatures, kTabularNumerals);
    expect(kProgressTimeStyle.fontSize, 11);
    expect(kSeekBubbleTextStyle.fontSize, 12);
  });
}
