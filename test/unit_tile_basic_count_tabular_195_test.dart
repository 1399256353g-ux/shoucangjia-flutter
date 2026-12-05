// 第一百九十五批（L14 补）：设置页单元库词条副标题走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 设置页每个单元库词条的副标题是
// `N 个基础库 · <分发说明>[ · 后缀 X]`——这个单元库下接入或移除一个基础库
// 就重写一次。比例字形下 `9→10` 位数一变，紧跟的「个基础库」以及后面的
// 分发说明（`向下继承` / `末级 · 可分发给下级` / `非末级 · 不分发…`）
// 起点一起横挪，同一列词条的读数与说明左右对不齐。
// 同页媒体库词条（第三十一出口）、分节标题（第二十三出口）、页头聚合
// 读数（第二十九出口）都已走唯一出口，这一行是同一条规则的漏抄。
//
// 只改样式：11px 原样传入，文案与两个读数入口（basicCount / 后缀）一字未动。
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

String window(String src, int from, [int span = 600]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('设置页单元库词条副标题「N 个基础库 · 分发说明」：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    // 用「读数 + 中文单位」拼出的结构定位，避免与其他 `个基础库` 文案混淆。
    final hit = src.indexOf("'\${u.basicCount} 个基础库 · \$distributeNote'");

    test('副标题结构仍在且经过唯一出口', () {
      expect(hit, greaterThan(0), reason: '单元库词条副标题结构变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '副标题没走 withTabularNumerals（位数一变整行就横挪）');
    });

    test('两个读数入口原样保留（基础库数 / 后缀）', () {
      expect(hit, greaterThan(0));
      final around = window(src, hit);
      expect(around.contains('\${u.basicCount} 个基础库'), isTrue,
          reason: '基础库计数入口丢了');
      expect(around.contains("'\${emoji.isEmpty ? '' : ' · 后缀 \$emoji'}'"), isTrue,
          reason: '后缀入口丢了');
    });

    test('分发说明变量仍随本行一起渲染', () {
      expect(hit, greaterThan(0));
      expect(window(src, hit).contains('\$distributeNote'), isTrue,
          reason: '分发说明丢了');
    });

    test('11px 是已认可现状，不得顺手改', () {
      expect(hit, greaterThan(0));
      final around = window(src, hit);
      final styleAt = around.indexOf('withTabularNumerals(');
      expect(styleAt, greaterThanOrEqualTo(0));
      final styleText = around.substring(styleAt, (styleAt + 160).clamp(0, around.length));
      expect(styleText.contains('fontSize: 11'), isTrue,
          reason: '字号被改动');
    });

    test('本行不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(hit, greaterThan(0));
      final around = window(src, hit, 400);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(const TextStyle(fontSize: 11));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
    });
  });
}
