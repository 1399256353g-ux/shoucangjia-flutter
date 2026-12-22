import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/author_grade.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/main.dart' show LibMeta, UnitBadges;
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
    await LibraryBadge.load();
    UnitBadgeRegistry.setFrom(tree('1', home: true));
    UnitBadgeRegistry.setFrom(tree('2'), partial: true);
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
