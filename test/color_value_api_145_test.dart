import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/color_codec.dart';

/// 第一百四十五批（0.9.402）契约：颜色与 ARGB 的换算只有 `color_codec` 一处。
///
/// 背景：`Color.value` 已 deprecated，替代是 `.toARGB32()`。此前 6 个调用点
/// 各自写一句 `.toARGB32()` / `Color(n)`，没人有办法知道「int ⇄ Color」的
/// 唯一口径在哪里；改一处忘一处就是两种颜色。本批把入口收成
/// [colorFromArgb] / [argbOfColor] / [colorFromJson] / [colorToHex]，
/// 并用源码扫描钉住「别处不许再出现 .toARGB32()」。
void main() {
  /// 只扫 `lib/` 下 .dart 源码文本（不读媒体、不读 NAS）。
  String codeOf(String path) => File(path).readAsStringSync();

  group('1. 编解码行为', () {
    test('ARGB → Color → ARGB 往返（含 alpha）', () {
      for (final n in <int>[0, 0xFF000000, 0xFF1B3F5F, 0x80446688]) {
        expect(argbOfColor(colorFromArgb(n)), n);
      }
    });

    test('十六进制 → Color：三位简写展开、六位补 ff、八位保留 alpha', () {
      expect(argbOfColor(colorFromJson('#abc')!), 0xFFAABBCC);
      expect(argbOfColor(colorFromJson('1b3f5f')!), 0xFF1B3F5F);
      expect(argbOfColor(colorFromJson('#801b3f5f')!), 0x801B3F5F);
    });

    test('JSON 数值 → Color：负数与越界是 null，不做位截断', () {
      expect(colorFromJson(-1), isNull);
      expect(colorFromJson(0x1FFFFFFFF), isNull);
      expect(colorFromJson(true), isNull);
      expect(colorFromJson(null), isNull);
      expect(argbOfColor(colorFromJson(0xFF00FF00)!), 0xFF00FF00);
    });

    test('Color → 存储字符串与 ARGB → 存储字符串是同一份', () {
      const c = Color(0xFF1B3F5F);
      expect(colorToHex(c), argbToHex(0xFF1B3F5F));
      expect(colorToHex(c), 'ff1b3f5f');
      // 存储字符串再读回来必须是同一个颜色对象。
      expect(argbOfColor(colorFromJson(colorToHex(c))!), argbOfColor(c));
    });

    test('Color 打开颜色选择器的 alpha 归一（不透明是常态）', () {
      // 主题色经常从 HSV 来，这里有 alpha=1 才能与不透明色相等；
      // 折算口不擅自改 alpha，只把按位截断的活儿收在一处。
      const half = Color(0x80FF0000);
      expect(argbOfColor(half), 0x80FF0000);
      expect(argbOfColor(half), isNot(0xFFFF0000));
    });
  });

  group('2. 源码：唯一换算口', () {
    final lib = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    test('lib/ 下 .toARGB32() 只出现在 color_codec.dart', () {
      final offenders = lib
          .where((f) => !f.path.endsWith('color_codec.dart'))
          .where((f) => codeOf(f.path).contains('.toARGB32()'))
          .map((f) => f.path)
          .toList();
      expect(offenders, isEmpty, reason: 'int ⇄ Color 又被绕开一处：$offenders');
    });

    test('color_codec.dart 恰好有一处 .toARGB32()（argbOfColor 本体）', () {
      final src = codeOf('lib/color_codec.dart');
      // 注释里两次提到 `.toARGB32()`，只数真实调用（后面不是反引号）。
      final hits = RegExp(r'\.toARGB32\(\)(?![`])').allMatches(src).length;
      expect(hits, 1, reason: '折算口应当唯一，实际 $hits 处');
      expect(src.contains('int argbOfColor(Color color)'), isTrue,
          reason: '唯一换算口没有对外名字');
    });

    test('词条/角标/主题三处都改用 color_codec，不再裸写 Color(int)', () {
      // 词条与角标各自的写盘路径必须经由 colorToHex(colorFromArgb(...))：
      // 一旦改回 argbToHex(e.value)，int 又流回到绘制层以外。
      final badge = codeOf('lib/library_badge.dart');
      final corner = codeOf('lib/library_corner_badge.dart');
      expect(badge.contains('colorToHex(colorFromArgb(e.value))'), isTrue);
      expect(corner.contains('colorToHex(colorFromArgb(e.value))'), isTrue);
      // 主题页的 HSV 结果与当前色都走同一个口。
      final mainSrc = codeOf('lib/main.dart');
      expect(mainSrc.contains('argbOfColor(hsv.toColor())'), isTrue);
      expect(mainSrc.contains('argbOfColor(colorFromArgb(current))'), isTrue);
    });

    test('lib/ 下不再有裸 Color(变量)（数值→颜色只走 colorFromArgb）', () {
      // const Color(0xFF...) 是字面量常量，不算「int 流进绘制层」；
      // 这里钉的是 `Color(argb)` / `Color(base)` / `Color(current)` 这类
      // 把存储层数值就地当颜色用的写法——它们的替代就是 colorFromArgb。
      final offenders = lib
          .where((f) => !f.path.endsWith('color_codec.dart'))
          .where((f) {
            final c = codeOf(f.path);
            return RegExp(r'Color\((argb|base|current|n)\)').hasMatch(c);
          })
          .map((f) => f.path)
          .toList();
      expect(offenders, isEmpty, reason: '数值→颜色绕开了 colorFromArgb：$offenders');
    });

    test('基础库卡片的词条颜色走 colorFromArgb + argbOfColor', () {
      final src = codeOf('lib/unit_library_view.dart');
      expect(src.contains('colorFromArgb(LibraryBadge.basicColorFor'), isTrue);
      expect(src.contains('color: argbOfColor(color)'), isTrue);
    });
  });
}
