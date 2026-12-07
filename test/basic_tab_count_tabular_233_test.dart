// 第二百三十三批（L14 补）：基础库页两个标签页的读数
// （`作品 N` / `作者 N`）也走等宽数字唯一出口。
//
// 缺口：`lib/basic_lib_page.dart` 的 `TabBar.tabs` 是
//   `Tab(text: '作品 …')` / `Tab(text: '作者 …')`
// 作品页读数在「已载入 60」→「300」之间变、作者页读数在 99 → 100 时变，
// 比例字形下字符格宽度不同，两个居中标签连同下方的选中指示条一起横挪。
// 同一页的作者卡作品数（第二百零一出口）、类型分布（第二百一十九出口）、
// 库卡片统计行（第三十七出口）都已走 `withTabularNumerals`，tab 是漏抄。
//
// 为什么不能只给 `Tab(text: …)` 加 style：`Tab` 自己建 `Text`，样式来自
// `_TabStyle` 的 `DefaultTextStyle`（含选中/未选中颜色插值）。外层再包一个
// `TextStyle` 会把颜色动画顶掉。所以改用 `Tab(child: …)`，在标签自己的
// context 读 `DefaultTextStyle.of(c).style`，只补 `fontFeatures`。
//
// 只断言源码事实与纯函数行为（不截图、不启页面、不碰媒体）。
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

String window(String src, int from, [int span = 520]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('基础库页 tab 读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('作品 tab 仍是 Tab(child: …)，读数入口未变', () {
      final hit = src.indexOf("ValueKey('basic-tab-works')");
      expect(hit, greaterThan(0), reason: '作品 tab 的 key 变了，测试需同步更新');
      final around = window(src, hit, 600);
      expect(around.contains('worksCountTabLabel('), isTrue,
          reason: '作品 tab 的读数入口被换掉了');
      expect(around.contains('child:'), isTrue,
          reason: '作品 tab 应使用 child: 以便在标签 context 里取继承样式');
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '作品 tab 的读数没走 withTabularNumerals，位数一变整条标签横挪');
    });

    test('作者 tab 同样走唯一出口', () {
      final hit = src.indexOf("ValueKey('basic-tab-authors')");
      expect(hit, greaterThan(0), reason: '作者 tab 的 key 变了');
      final around = window(src, hit, 600);
      expect(around.contains('formatCount(authors.length)'), isTrue,
          reason: '作者 tab 的读数入口被换掉了');
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '作者 tab 的读数没走唯一出口');
    });

    test('两个 tab 不再用 text:（那会自带 Text，拿不到同一份继承样式）', () {
      final block = window(src, src.indexOf('bottom: TabBar('), 1400);
      expect(block.contains('text:'), isFalse,
          reason: 'Tab(text:) 会自己建 Text，无法统一补字体特性');
    });

    test('样式取自 DefaultTextStyle（保留选中/未选中颜色插值）', () {
      final hit = src.indexOf("ValueKey('basic-tab-works')");
      final around = window(src, hit, 600);
      expect(around.contains('DefaultTextStyle.of(c).style'), isTrue,
          reason: '这里必须继承 TabBar 给的样式，不能另建一套颜色');
      expect(around.contains('fontSize:'), isFalse,
          reason: 'tab 字号由 TabBar 主题决定，不能顺手写死');
      expect(around.contains('Colors.'), isFalse,
          reason: 'tab 颜色由选中态插值决定，不能顺手写死');
    });

    test('出口函数只换字体特性，其余属性原样', () {
      final out = withTabularNumerals(
          const TextStyle(fontSize: 14, color: Colors.white, height: 1.3));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 14);
      expect(out.color, Colors.white);
      expect(out.height, 1.3);
    });

    test('本文件不得再手写 FontFeature.tabularFigures', () {
      expect(src.contains('FontFeature.tabularFigures'), isFalse);
    });
  });
}
