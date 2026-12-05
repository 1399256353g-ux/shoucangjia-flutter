// 第一百九十四批（L14 补）：词条外观四档摘要行走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 设置页「库词条配色」里，四档词条外观（媒体库 /
// 单元库 / 基础库 / 作者）各有一行副标题：
// `边宽 1.5 · 边框透明度 45% · 底纹浓度 12% · 图案 斜线`
// 改任一层的外观设置，这四行一起重写。比例字形下 `1.0→1.5`、`9→10%`、
// `99→100%` 位数一变，后面「边框透明度 / 底纹浓度 / 图案」几个中文起点
// 就横挪。同页滑杆读数（L14 第八出口）、分节标题（第二十三出口）、
// 分组折叠摘要（第三十一出口）都已走唯一出口，这一行是漏抄。
//
// 只改样式：11px 原样，三个读数入口与四种图案名一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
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

String window(String src, int from, [int span = 700]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('词条外观摘要「边宽 … 边框透明度 … 底纹浓度 …」：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final hit = src.indexOf("'边宽 \${st.borderWidth.toStringAsFixed(1)} · '");

    test('摘要行仍在且经过唯一出口', () {
      expect(hit, greaterThan(0),
          reason: '词条外观摘要结构变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '摘要没走 withTabularNumerals（位数一变整行就横挪）');
    });

    test('三个读数入口与图案段原样保留', () {
      expect(src.contains("'边宽 \${st.borderWidth.toStringAsFixed(1)} · '"),
          isTrue, reason: '边宽入口丢了或改了精度');
      expect(src.contains("'边框透明度 \${(st.borderAlpha * 100).round()}% · '"),
          isTrue, reason: '边框透明度入口丢了');
      expect(src.contains("'底纹浓度 \${(st.fillAlpha * 100).round()}% · '"),
          isTrue, reason: '底纹浓度入口丢了');
      expect(
          src.contains(
              "'图案 \${kEntryPatternNames[pat] ?? pat.name}'"),
          isTrue, reason: '图案段丢了');
    });

    test('11px 原样传入（不改字号）', () {
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue, reason: '该行应保持 11px');
      final out = withTabularNumerals(const TextStyle(fontSize: 11));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
    });

    test('四档共用同一渲染（入口只有一处）', () {
      // 四种 LibEntryKind 都走 _entryStyleTile，摘要行不得在别处再抄一份。
      expect('边宽 '.allMatches(src).length, 1,
          reason: '「边宽 」摘要只应有一处渲染（四档共用）');
    });

    test('该行不得手写 FontFeature.tabularFigures()', () {
      final around = window(src, hit);
      expect(around.contains('FontFeature.tabularFigures()'), isFalse,
          reason: '必须走唯一出口，不得自己 new 字体特性');
    });
  });
}
