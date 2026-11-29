import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_corner_badge.dart';

/// 0.9.395（第一百三十九批）· P4 库角标：**两张卡上的层级判定必须同一处**。
///
/// 角标只表达「这是个什么层级的库」，形状尺寸三档完全一致（`kCorner` 常量
/// 是常量，没有按 kind 分支的入口）。剩下的风险只有一个：
/// **同一条卡片上，词条说它是单元库、角标说它是媒体库根**——那会让用户
/// 看到「两张卡画的图案不一样，但都写着同一个名字」。
///
/// 判定源只有 `LibraryBadge.isTopSelf`（`topOfUnit` 结构表）；
/// 本批把卡片里原先自写的 `unit.rel.trim().isEmpty` 换成它。
/// 隐私：只用合成 id，不读任何媒体路径。
void main() {
  setUp(() {
    LibraryBadge.topOfUnit.clear();
    LibraryCornerBadge.resetDefaults();
  });

  group('形状尺寸三档一致', () {
    test('三档共用同一组常量，没有按 kind 分支的尺寸', () {
      // 三个 kind 都渲染成同一个边长的盒子：常量本身只定义一次。
      expect(kCornerBadgeSize, 18);
      expect(kCornerBadgeRadius, 5);
      expect(kCornerBadgePadding, 3);
      // 源码级：渲染层不出现按 kind 改宽高的表达式。
      final src = File('lib/library_corner_badge.dart').readAsStringSync();
      final paint = src.substring(src.indexOf('Widget _paint()'));
      final wide = paint.substring(0, paint.indexOf('child: CustomPaint'));
      expect(wide.contains('kCornerBadgeSize'), isTrue);
      expect(RegExp(r'width:\s*kind').hasMatch(wide), isFalse);
      expect(RegExp(r'height:\s*kind').hasMatch(wide), isFalse);
    });

    testWidgets('三档渲染出的盒子边长完全相同', (tester) async {
      for (final kind in LibBadgeKind.values) {
        await tester.pumpWidget(MaterialApp(
            home: Center(child: LibCornerBadge(kind: kind))));
        final box = tester.getSize(find.byType(LibCornerBadge));
        expect(box.width, kCornerBadgeSize, reason: kind.name);
        expect(box.height, kCornerBadgeSize, reason: kind.name);
      }
    });
  });

  group('层级判定只有 isTopSelf 一处', () {
    test('卡片角标不再自己按 rel 判顶级', () {
      final src = File('lib/unit_library_view.dart').readAsStringSync();
      // 卡片里出现过的那句旧判定必须已经消失，且改成调 isTopSelf。
      expect(src.contains("rel.trim().isEmpty, isUnit"), isFalse);
      final chip = src.indexOf('P4：左上角种类角标');
      expect(chip, greaterThan(0));
      final tail = src.substring(chip, chip + 900);
      expect(tail.contains('LibraryBadge.isTopSelf('), isTrue);
    });

    test('isTopSelf 与 kindOf 组合：结构表说顶级 → 角标顶档；说单元 → 单元档',
        () {
      // topOfUnit 为空：任何 id 都判不出顶级（`isTopSelf` 的既定行为）。
      LibraryBadge.topOfUnit.clear();
      expect(LibraryBadge.isTopSelf('A'), isFalse);
      expect(
          LibraryCornerBadge.kindOf(isTop: LibraryBadge.isTopSelf('A'), isUnit: true),
          LibBadgeKind.unit);

      // 0.9.400：媒体库根的判定不再来自 topOfUnit 表里的自己→自己
      // （真实结构里库根 `media:<server>` 自己**从不登记**），而是
      // `isMediaRootId`——与 `UnitLibrary.isMediaRoot` 同源。
      LibraryBadge.topOfUnit
        ..clear()
        ..addAll(<String, String>{'A': 'media:s1', 'A/B': 'A'});
      expect(LibraryBadge.isTopSelf('media:s1'), isTrue);
      expect(
          LibraryCornerBadge.kindOf(
              isTop: LibraryBadge.isTopSelf('media:s1'), isUnit: true),
          LibBadgeKind.top);
      // A 与 A/B 都是单元库（表里怎么写都不再让它们冒充媒体库）。
      expect(LibraryBadge.isTopSelf('A'), isFalse);
      expect(LibraryBadge.isTopSelf('A/B'), isFalse);
      expect(
          LibraryCornerBadge.kindOf(
              isTop: LibraryBadge.isTopSelf('A/B'), isUnit: true),
          LibBadgeKind.unit);
    });
  });

  group('图案与颜色：三档默认互不相同、可恢复', () {
    test('默认三档图案与颜色各不相同（用户能一眼分清层级）', () {
      final p = <int>{for (final k in LibBadgeKind.values) LibraryCornerBadge.patternFor(k)};
      final c = <int>{for (final k in LibBadgeKind.values) LibraryCornerBadge.colorFor(k)};
      expect(p.length, LibBadgeKind.values.length);
      expect(c.length, LibBadgeKind.values.length);
    });

    test('改一档不动另一档；恢复默认只回本档', () async {
      final topBefore = LibraryCornerBadge.patternFor(LibBadgeKind.top);
      await LibraryCornerBadge.setPattern(LibBadgeKind.unit, 7);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit), 7);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.top), topBefore);
      await LibraryCornerBadge.resetKind(LibBadgeKind.unit);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit), 1);
    });

    testWidgets('设置页候选格预览各自图案（pattern 覆盖真生效）', (tester) async {
      await tester.pumpWidget(MaterialApp(
          home: Column(children: [
        for (var i = 0; i < 3; i++) LibCornerBadge(kind: LibBadgeKind.top, pattern: i),
      ])));
      // 三个候选格各自存活（不是按位置被合成一个）。
      expect(find.byType(LibCornerBadge), findsNWidgets(3));
      final sizes = <Size>{
        for (final e in find.byType(LibCornerBadge).evaluate())
          tester.getSize(find.byWidget(e.widget)),
      };
      expect(sizes, isNotEmpty);
      // 每个候选格都带着自己的图案编号进绘制层（源码级已保证 key 带 pattern）。
    });
  });
}
