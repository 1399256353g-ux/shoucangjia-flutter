// 第二百五十六批（L14 补）：设置 → 已隐藏的作品，底栏主按钮读数走等宽数字唯一出口。
//
// 缺口：`HiddenWorksPage` 底栏的「恢复选中（N）」每勾选/取消一条就重写，
// `9 → 10` 位数一变按钮内的字宽就变，同一行左边的「全部恢复」跟着横挪；
// 同一页每个行标题（作品 id）早已走 `withTabularNumerals`，这里是同页漏抄的一处。
//
// 只换字体特性：文案模板、`formatCount` 读数入口、按钮类型/尺寸/配色一字未动。
// 断言源码事实（不截图、不启页面、不碰媒体）。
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

String window(String src, int from, [int span = 500]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('已隐藏作品的「恢复选中（N）」：等宽数字', () {
    final mainSrc = codeOf('lib/main.dart');

    test('底栏主按钮读数经过唯一出口', () {
      final hit = mainSrc.indexOf("'恢复选中（\${formatCount(");
      expect(hit, greaterThan(0),
          reason: '「恢复选中（N）」读数不见了：底栏已换写法');
      final around = window(mainSrc, hit, 400);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '读数没走 withTabularNumerals（9→10 位数一变整行就蹭）');
    });

    test('读数模板与 formatCount 入口未改', () {
      expect(mainSrc.contains("'恢复选中（\${formatCount(_selected.length)}）'"),
          isTrue,
          reason: '文案模板被改动（本批只改字体特性）');
    });

    test('读数的样式不得另写底层 fontFeatures', () {
      final hit = mainSrc.indexOf("'恢复选中（\${formatCount(");
      final around = window(mainSrc, hit, 400);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '又出现了手写 fontFeatures（应只经 withTabularNumerals）');
    });

    test('出口函数不改字号/颜色（本批不动默认外观）', () {
      final helper = codeOf('lib/text_numerals.dart');
      expect(helper.contains('copyWith(fontFeatures: kTabularNumerals)'), isTrue);
      expect(helper.contains('fontSize'), isFalse,
          reason: '出口不该改字号：各调用点的字号必须原样');
      expect(helper.contains('color'), isFalse,
          reason: '出口不该改颜色：各调用点的颜色必须原样');
    });
  });
}
