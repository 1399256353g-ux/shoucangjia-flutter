import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/app_theme.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/unit_library.dart';
import 'package:shoucangjia/lib_tree_filter.dart';

void main() {
  const custom = 0xff9b2764;
  const local = ['u', 'v'];
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LibraryBadge.load();
    UnitBadgeRegistry.order
      ..clear()
      ..addAll(local.reversed);
    LibraryBadge.parentOfUnit['u'] = 'media:1';
  });

  test('来源树顺序优先，色盘自定义值和两层来源独立持久化', () async {
    expect(UnitBadgeRegistry.orderOr(local), local);
    await LibraryBadge.setSource('u', BadgeColorSource.autoAssign);
    await LibraryBadge.setSource('u', BadgeColorSource.fixedCustom, basic: true);
    await LibraryBadge.setBasicColor('u', custom);
    await LibraryBadge.load();
    expect(LibraryBadge.sourceForBasic('u'), BadgeColorSource.fixedCustom);
    expect(LibraryBadge.basicColorFor('u', 'v'), custom);
    expect(LibraryBadge.colorForUnit('u', order: local), LibraryBadge.palette.first);
    final page = File('lib/main.dart').readAsStringSync();
    expect(page, contains('final basic = kind == LibEntryKind.basic;'));
    expect(page, contains('basic ? LibraryBadge.sourceForBasic(id)'));
    expect(page, isNot(contains('topLevelOnly')));
  });

  testWidgets('上级改色后旧卡片和筛选同步，基础库自定义优先', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      const LibBadgeChip(label: '1', unitId: 'b', parentId: 'u',
          order: local, kind: LibEntryKind.basic, color: LibraryBadge.gray),
      LibraryFilterChip(
        colorFor: () => LibraryBadge.basicColorFor('b', 'u', order: local),
        selected: true, label: const Text('2'), showCheckmark: false,
        onSelected: (_) {},
      ),
    ]))));
    void verify(int argb) {
      final chip = tester.widget<FilterChip>(find.byType(FilterChip));
      expect(chip.selectedColor, Color(argb));
      final box = tester.widget<Container>(find.descendant(
          of: find.byType(LibBadgeChip), matching: find.byType(Container)).first);
      expect((box.decoration! as BoxDecoration).color, Color(argb));
    }
    await LibraryBadge.setTopColor('media:1', custom);
    await tester.pump();
    verify(custom);
    await LibraryBadge.setBasicColor('b', 0xff7839b5);
    await tester.pump();
    verify(0xff7839b5);
  });

  testWidgets('筛选词条选中描边跟随主题主色而非词条前景色', (tester) async {
    Widget host(ThemeData theme) => MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: LibraryFilterChip(
              colorFor: () => 0xff334155,
              selected: true,
              label: const Text('2'),
              showCheckmark: false,
              onSelected: (_) {},
            ),
          ),
        );
    final light = buildThemeData(themeSpec('daylight'));
    await tester.pumpWidget(host(light));
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).side!.color,
        light.colorScheme.primary);
    final dark = buildThemeData(themeSpec('deepblue'));
    await tester.pumpWidget(host(dark));
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).side!.color,
        dark.colorScheme.primary);
  });
}
