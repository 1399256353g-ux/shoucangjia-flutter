import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/author_grade.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/main.dart' show LibMeta, UnitBadges, LibraryBadgeColorsPage;
import 'package:shoucangjia/lib_tree_filter.dart';
import 'package:shoucangjia/unit_library.dart';
import 'package:shoucangjia/unit_library_view.dart';

UnitLibrary tree(String server, {bool home = false}) {
  UnitLibrary node(String id, List<UnitLibrary> children) => UnitLibrary(
    node: LibNode(
      id: home && id.startsWith('u') ? 'node:$id' : id,
      name: id,
      rel: id.startsWith('u') ? id : '',
      serverId: server,
    ),
    basics: children.isEmpty
        ? [BasicLib(id: 'b', name: 'b', rel: 'u/v/b', bigId: '',
            authors: 1, works: 1, serverId: server)]
        : const [],
    children: children,
  );
  return node('secret', [
    node(mediaRootId(server), [
      node('u', [node('u/v', [])]),
    ]),
  ]);
}

void main() {
  const red = 0xffc42848;
  const violet = 0xff7439a5;
  const blue = 0xff124987;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LibraryBadge.migrateSingleRoot('');
    await LibraryBadge.load();
    UnitBadgeRegistry.setFrom(tree('1', home: true));
    UnitBadgeRegistry.setFrom(tree('2'), partial: true);
  });

  testWidgets('旧根迁移后重启，两连接纯色封面与实际词条同色', (t) async {
    await LibraryBadge.setSource('secret', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('secret', violet);
    await LibraryBadge.migrateSingleRoot('1');
    await LibraryBadge.setSource('media:2', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('media:2', blue);
    for (var pass = 0; pass < 2; pass++) {
      LibraryBadge.topCustom.clear();
      LibraryBadge.applySourceJson(null);
      await LibraryBadge.load();
      UnitBadgeRegistry.setFrom(tree('2'), partial: true);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Row(children: [
        for (final sid in ['1', '2'])
          SizedBox(width: 240, height: 300, child: UnitLibraryCard(
            unit: tree(sid, home: true).children.single, topCard: true,
          )),
      ]))));
      for (final entry in {'1': violet, '2': blue}.entries) {
        final root = 'media:${entry.key}';
        final card = find.byKey(ValueKey('unit-card-$root'));
        final fill = t.widget<Container>(find.descendant(
          of: card, matching: find.byKey(const ValueKey('unit-cover-tint')),
        ));
        final chip = t.widget<Container>(find.descendant(
          of: find.byKey(ValueKey('unit-top-entry-$root')),
          matching: find.byType(Container),
        ).first);
        expect(fill.color, Color(entry.value));
        expect((chip.decoration! as BoxDecoration).color, fill.color);
      }
      await t.pumpWidget(const SizedBox());
    }
    await LibraryBadge.setSource('media:1', BadgeColorSource.autoAssign);
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit('media:1'), LibraryBadge.autoColorOf('media:1'));
    expect(LibraryBadge.colorForUnit('media:2'), blue);
  });

  testWidgets('中间卡、作者筛选与设置重载使用同一连接的配色', (t) async {
    final root = tree('1');
    final mid = root.children.single.children.single;
    final meta = LibMeta(
      basics: mid.children.single.basics, stats: const {}, sourceServerId: '1',
      unitTree: root, units: flattenUnits(root), basicToUnit: unitOfBasics(root),
    );
    await LibraryBadge.setTopColor('media:1', red);
    await LibraryBadge.setColor(mid.badgeId, violet);
    await LibraryBadge.setBasicColor(LibraryBadge.scopedId('2', 'b'), blue);
    await LibraryBadge.load();
    expect(LibMeta.filterColor('b', meta), violet);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
      width: 220, height: 280, child: UnitLibraryCard(unit: mid),
    ))));
    final chips = t.widgetList<LibBadgeChip>(find.byType(LibBadgeChip));
    expect(chips.map((c) => c.color), [red, violet]);
    await LibraryBadge.setBasicColor(LibraryBadge.scopedId('1', 'b'), blue);
    expect(LibMeta.filterColor('b', meta), blue);
    LibMeta.cache['synthetic'] = meta;
    final generation = LibMeta.structure.value;
    LibMeta.structureSaved();
    expect(LibMeta.cache, isEmpty);
    expect(LibMeta.structure.value, generation + 1);
  });

  test('直属媒体库的基础库不丢失颜色所在的连接', () async {
    await LibraryBadge.setBasicColor(LibraryBadge.scopedId('1', 'b'), violet);
    await LibraryBadge.setBasicColor(LibraryBadge.scopedId('2', 'b'), blue);
    await LibraryBadge.load();
    expect(LibraryBadge.basicColorFor('b', mediaRootId('1')), violet);
    expect(LibraryBadge.basicColorFor('b', mediaRootId('2')), blue);
  });

  test('连接内已保存的色值缺来源时优先于旧裸键自动来源', () async {
    await LibraryBadge.setSource('node:u', BadgeColorSource.autoAssign);
    await LibraryBadge.setSource('b', BadgeColorSource.autoAssign, basic: true);
    final unit = LibraryBadge.scopedId('1', 'u');
    await LibraryBadge.setColor(unit, red);
    await LibraryBadge.setBasicColor(LibraryBadge.scopedId('1', 'b'), violet);
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit(unit), red);
    expect(LibraryBadge.basicColorFor('b', unit), violet);
    expect(LibraryBadge.sourceFor(LibraryBadge.scopedId('2', 'u')),
        BadgeColorSource.autoAssign);
  });

  testWidgets('单连接从设置页保存后重入，卡片、作者和筛选继承根色', (t) async {
    final root = UnitLibrary(
      node: const LibNode(id: 'secret', name: '0', rel: ''),
      basics: const [],
      children: tree('1').children.single.children,
    );
    final leaf = root.children.single.children.single;
    final meta = LibMeta(
      basics: leaf.basics, stats: const {}, sourceServerId: '1',
      unitTree: root, units: flattenUnits(root), basicToUnit: unitOfBasics(root),
    );
    UnitBadgeRegistry.setFrom(root);
    LibraryBadge.custom['node:secret'] = blue;
    await LibraryBadge.save();
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit('secret'), blue);
    Future<void> open() async {
      await t.pumpWidget(MaterialApp(home: LibraryBadgeColorsPage(
        loadSources: () async => [meta],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('badge-section-toggle-secret')));
      await t.pumpAndSettle();
    }

    await open();
    final row = find.byKey(const ValueKey('badge-edit-secret'));
    await t.tap(row);
    await t.pumpAndSettle();
    final swatch = find.byKey(const ValueKey('badge-palette-4'));
    await t.ensureVisible(swatch);
    await t.tap(swatch);
    await t.pump();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    LibraryBadge.topCustom.clear();
    await LibraryBadge.load();
    final chosen = LibraryBadge.palette[4];
    expect(LibraryBadge.topCustom['secret'], chosen);
    expect(LibraryBadge.custom.containsKey('node:secret'), isFalse);
    await open();
    expect(t.widget<LibBadgeChip>(find.descendant(
      of: row, matching: find.byType(LibBadgeChip),
    )).color, chosen);

    await t.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
      UnitBadges(meta: meta, mediaPath: '', basicId: 'b', grade: ''),
      SizedBox(height: 260, child: BasicLibCard(
        basic: leaf.basics.single, unitKey: 'node:u/v', unitLabel: leaf.name,
        onTap: () {},
      )),
      LibTreeView(roots: [libTreeFromUnit(leaf)], onChanged: (_, __) {}),
    ]))));
    await t.pumpAndSettle();
    final chips = find.byType(LibBadgeChip);
    expect(chips.evaluate().length, greaterThanOrEqualTo(5));
    for (var i = 0; i < chips.evaluate().length; i++) {
      final box = t.widget<Container>(find.descendant(
        of: chips.at(i), matching: find.byType(Container),
      ).first);
      expect((box.decoration! as BoxDecoration).color, Color(chosen));
    }
    final tile = t.widget<ExpansionTile>(find.byType(ExpansionTile));
    expect((tile.title as Text).style!.color, Color(chosen));
  });

  test('旧表别名、缺失色值与显式恢复继承在重载后仍按连接隔离', () async {
    await LibraryBadge.setTopColor('media:1', red);
    await LibraryBadge.setTopColor('media:2', blue);
    await LibraryBadge.setColor('node:u', violet);
    final first = LibraryBadge.scopedId('1', 'u/v');
    final second = LibraryBadge.scopedId('2', 'node:u/v');
    await LibraryBadge.setSource(first, BadgeColorSource.fixedCustom);
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit(first), violet);
    await LibraryBadge.setSource(
        LibraryBadge.scopedId('1', 'u'), BadgeColorSource.inheritTop);
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit(first), red);
    expect(LibraryBadge.colorForUnit(second), violet);
    expect(LibraryBadge.basicColorFor('b', first), red);
  });

  testWidgets('设置后从首页树和作者元数据绘制真实颜色，局部刷新不串色', (t) async {
    final root = tree('1');
    final mid = root.children.single.children.single;
    final leaf = mid.children.single;
    final meta = LibMeta(
      basics: leaf.basics, stats: const {}, sourceServerId: '1',
      unitTree: root, units: flattenUnits(root), basicToUnit: unitOfBasics(root),
    );
    final original = AuthorGrade.colors;
    addTearDown(() => AuthorGrade.colors = original);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      UnitBadges(meta: meta, mediaPath: '', basicId: 'b', grade: 'C'),
      SizedBox(width: 220, height: 280, child: BasicLibCard(
        basic: leaf.basics.single, unitKey: 'node:u/v', unitLabel: leaf.name,
        onTap: () {},
      )),
    ]))));

    void check(LibEntryKind kind, int count, int color) {
      final chips = find.byWidgetPredicate((w) => w is LibBadgeChip && w.kind == kind);
      expect(chips, findsNWidgets(count));
      for (var i = 0; i < count; i++) {
        final box = t.widget<Container>(find.descendant(
          of: chips.at(i), matching: find.byType(Container),
        ).first);
        expect((box.decoration! as BoxDecoration).color, Color(color));
      }
    }

    AuthorGrade.colors = List.of(original)..[1] = blue;
    await LibraryBadge.setTopColor('media:1', red);
    await LibraryBadge.setSource(mid.badgeId, BadgeColorSource.fixedCustom);
    await LibraryBadge.setColor(mid.badgeId, violet);
    await LibraryBadge.load();
    UnitBadgeRegistry.setFrom(tree('2', home: true), partial: true);
    await t.pump();
    check(LibEntryKind.top, 2, red);
    check(LibEntryKind.unit, 2, violet);
    check(LibEntryKind.basic, 1, violet);
    check(LibEntryKind.author, 1, blue);

    final basic = LibraryBadge.scopedId('1', 'b');
    await LibraryBadge.setSource(basic, BadgeColorSource.fixedCustom, basic: true);
    await LibraryBadge.setBasicColor(basic, red);
    await LibraryBadge.setTopColor('media:2', blue);
    await LibraryBadge.load();
    await t.pump();
    check(LibEntryKind.basic, 1, red);
    expect(LibraryBadge.basicColorFor('b', LibraryBadge.scopedId('2', 'u/v')), blue);
  });
}
