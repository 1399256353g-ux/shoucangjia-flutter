import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/author_badge_row.dart';
import 'package:shoucangjia/library_badge.dart';

/// owner 2026-12-07：「词条只有展开没有隐藏按钮」。
///
/// 折叠键此前是单向的：点开之后基础库词条全部铺出来，再没有任何入口收回，
/// 只能等换作品时 `didUpdateWidget` 把它重置。这组用例锁住「展开后原位出现
/// 收起键、点一下回到常态」，并保证：
///  - 收起键与展开键同一位置/同一几何（不新增一格、不改卡片高度）
///  - 收起后展开键回来，且数字仍是「被藏起来的条数」
///  - 只有基础库词条时（本来就不折叠）两个键都不出现
void main() {
  Widget host(Widget child) => MaterialApp(
        home: Scaffold(body: Center(child: child)),
      );

  BadgeChipSpec chip(String label, LibEntryKind kind) =>
      BadgeChipSpec(label: label, color: 0xFF336699, kind: kind);

  List<BadgeChipSpec> threeKinds() => [
        chip('媒体库A', LibEntryKind.top),
        chip('单元库B', LibEntryKind.unit),
        chip('基础库C', LibEntryKind.basic),
        chip('基础库D', LibEntryKind.basic),
      ];

  testWidgets('展开后出现收起键，点一下回到常态折叠', (t) async {
    await t.pumpWidget(host(CollapsibleBadgeWrap(chips: threeKinds())));

    expect(find.byKey(const ValueKey('badge-collapse')), findsNothing);
    await t.tap(find.byKey(const ValueKey('badge-expand')));
    await t.pumpAndSettle();

    expect(find.text('基础库C'), findsOneWidget);
    expect(find.text('基础库D'), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-expand')), findsNothing);

    final collapse = find.byKey(const ValueKey('badge-collapse'));
    expect(collapse, findsOneWidget);
    expect(find.descendant(of: collapse, matching: find.text('2')),
        findsOneWidget);

    await t.tap(collapse);
    await t.pumpAndSettle();

    expect(find.text('基础库C'), findsNothing);
    expect(find.text('基础库D'), findsNothing);
    expect(find.byKey(const ValueKey('badge-collapse')), findsNothing);
    final expand = find.byKey(const ValueKey('badge-expand'));
    expect(expand, findsOneWidget);
    expect(find.descendant(of: expand, matching: find.text('2')),
        findsOneWidget);
  });

  testWidgets('展开/收起键占据同一格：收起键不是额外一格', (t) async {
    await t.pumpWidget(host(CollapsibleBadgeWrap(chips: threeKinds())));
    final foldRect =
        t.getRect(find.byKey(const ValueKey('badge-expand')));
    await t.tap(find.byKey(const ValueKey('badge-expand')));
    await t.pumpAndSettle();
    final expandRect =
        t.getRect(find.byKey(const ValueKey('badge-collapse')));

    expect(expandRect.top, closeTo(foldRect.top, 0.5),
        reason: '收起键与展开键同一行');
    expect(expandRect.height, closeTo(foldRect.height, 0.5),
        reason: '切换不改变这一格高度');
    expect(expandRect.width, closeTo(foldRect.width, 0.5),
        reason: '同一套几何，宽度也不跳');
  });

  testWidgets('重复展开/收起来回仍稳定（不累积、不串状态）', (t) async {
    await t.pumpWidget(host(CollapsibleBadgeWrap(chips: threeKinds())));
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byKey(const ValueKey('badge-expand')));
      await t.pumpAndSettle();
      expect(find.text('基础库C'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('badge-collapse')));
      await t.pumpAndSettle();
      expect(find.text('基础库C'), findsNothing);
    }
    expect(find.byKey(const ValueKey('badge-expand')), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-collapse')), findsNothing);
  });

  testWidgets('只有基础库词条：不折叠，因此两个键都不出', (t) async {
    await t.pumpWidget(host(CollapsibleBadgeWrap(chips: [
      chip('基础库C', LibEntryKind.basic),
    ])));
    expect(find.text('基础库C'), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-expand')), findsNothing);
    expect(find.byKey(const ValueKey('badge-collapse')), findsNothing);
  });

  testWidgets('没有基础库词条：不出现任何切换键', (t) async {
    await t.pumpWidget(host(CollapsibleBadgeWrap(chips: [
      chip('媒体库A', LibEntryKind.top),
      chip('单元库B', LibEntryKind.unit),
    ])));
    expect(find.byKey(const ValueKey('badge-expand')), findsNothing);
    expect(find.byKey(const ValueKey('badge-collapse')), findsNothing);
  });

  testWidgets('收起键语义：label 说「收起」，不是「展开」', (t) async {
    await t.pumpWidget(host(CollapsibleBadgeWrap(chips: threeKinds())));
    expect(
        t
            .widget<Semantics>(find
                .ancestor(
                    of: find.byKey(const ValueKey('badge-expand')),
                    matching: find.byType(Semantics))
                .first)
            .properties
            .label,
        '展开 2 个基础库词条');

    await t.tap(find.byKey(const ValueKey('badge-expand')));
    await t.pumpAndSettle();
    expect(
        t
            .widget<Semantics>(find
                .ancestor(
                    of: find.byKey(const ValueKey('badge-collapse')),
                    matching: find.byType(Semantics))
                .first)
            .properties
            .label,
        '收起 2 个基础库词条');
  });
}
