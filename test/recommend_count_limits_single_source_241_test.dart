// L14 第二百四十一出口：「推荐数量」的默认值与上限只留一份真源。
//
// 缺口：`_RecommendCountTile` 的对话框 helperText 写 `0–500，0 或留空 = 默认 40`，
// 列表副标题写 `默认 40 个` / `0–500`，而真正生效的是
// `kRecommendDefaultCount` / `kRecommendMaxCount` 两个常量。三处数字各写一遍：
// 哪天调了上限（例如 500 → 800），界面上仍照着旧数字教用户，用户填 700 会被
// `clamp(0, kRecommendMaxCount)` 静默夹回去，看到的结果与提示不符。
//
// 修法只换数字来源：三处文案改为读常量（措辞、字号、布局不动），并在
// 对话框里去掉 `const`（对常量插值后才能编译）。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 420]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  final src = codeOf('lib/main.dart');

  group('推荐数量提示：默认值与上限只读常量', () {
    test('两个常量仍是唯一真源', () {
      expect(RegExp(r'const int kRecommendDefaultCount = \d+;').hasMatch(src),
          isTrue);
      expect(RegExp(r'const int kRecommendMaxCount = \d+;').hasMatch(src),
          isTrue);
    });

    test('对话框 helperText 对两个常量插值', () {
      final hit = src.indexOf("labelText: '每次推荐作品数'");
      expect(hit, greaterThan(0), reason: '对话框标签被改动了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains(r'$kRecommendMaxCount'), isTrue,
          reason: '上限必须读常量，不能写死数字');
      expect(around.contains(r'$kRecommendDefaultCount'), isTrue,
          reason: '默认值必须读常量，不能写死数字');
      expect(around.contains('0–500'), isFalse,
          reason: '旧写法把 500 写死在提示里，必须已被替换');
      expect(around.contains('默认 40'), isFalse,
          reason: '旧写法把 40 写死在提示里，必须已被替换');
    });

    test('插值后 InputDecoration 不能再是 const', () {
      final hit = src.indexOf("labelText: '每次推荐作品数'");
      final head = src.substring((hit - 120).clamp(0, src.length), hit);
      expect(head.contains('decoration: InputDecoration('), isTrue,
          reason: '对常量插值的表达式不能放在 const 构造里');
      expect(head.contains('decoration: const InputDecoration('), isFalse);
    });

    test('列表副标题两种状态也读同一对常量', () {
      // owner 2026-12-13：这里就是「推荐上限」——文案改为到上限后下拉刷新。
      final hit = src.indexOf(r"'默认 $kRecommendDefaultCount 个 · 到上限后下拉刷新'");
      expect(hit, greaterThan(0), reason: '副标题文案变了，测试需同步更新');
      final around = window(src, hit, 220);
      expect(around.contains(r'$kRecommendMaxCount'), isTrue,
          reason: '上限那一支也要读常量');
      expect(around.contains('0–500'), isFalse);
    });

    test('计数格式化的口径未改：仍走 recommendRequestCount / parseRecommendCount', () {
      expect(RegExp(r'int parseRecommendCount\(dynamic raw\)').hasMatch(src),
          isTrue);
      expect(RegExp(r'int recommendRequestCount\(int raw\)').hasMatch(src),
          isTrue);
    });
  });
}
