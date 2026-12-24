import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/main.dart'
    show cfg, LibMeta, LibraryBadgeColorsPage, UnitBadges;
import 'package:shoucangjia/meta_source.dart';
import 'package:shoucangjia/multi_server.dart';
import 'package:shoucangjia/unit_library.dart';
import 'package:shoucangjia/unit_library_view.dart';

const orange = 0xFFF59E0B;
const first = ServerConn(
    id: '1', base: 'http://one.invalid', label: '', user: '', pass: '');
const second = ServerConn(
    id: '2', base: 'http://two.invalid', label: '', user: '', pass: '');

LibMeta synthetic(String server, {bool home = false}) {
  final basic = BasicLib(
    id: 'b', name: 'B', rel: 'u/b', bigId: '',
    authors: 1, works: 1, serverId: server,
  );
  final tree = buildUnitTree(
    topName: 'M',
    nodes: [
      LibNode(id: home ? 'node:u' : 'u', rel: 'u', name: 'U', serverId: server),
    ],
    basics: [basic],
  )!;
  return LibMeta(
    basics: [basic], stats: const {}, sourceServerId: server,
    unitTree: tree, units: flattenUnits(tree), basicToUnit: unitOfBasics(tree),
  );
}

void expectPaint(WidgetTester t, String id, int count) {
  final chips = find.byWidgetPredicate((w) =>
      w is LibBadgeChip && w.kind == LibEntryKind.top && w.unitId == id);
  expect(chips, findsNWidgets(count));
  for (var i = 0; i < count; i++) {
    final box = t.widget<Container>(find.descendant(
      of: chips.at(i), matching: find.byType(Container),
    ).first);
    expect((box.decoration! as BoxDecoration).color, const Color(orange));
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await cfg.configureServers([]);
    await LibraryBadge.load();
    LibMeta.invalidate();
  });

  testWidgets('设置保存橙色，清空内存重载后两种树的封面和四处媒体库词条一致', (t) async {
    // 升级时旧根留有自动来源，另有已移除连接的色值。
    await LibraryBadge.setSource('secret', BadgeColorSource.autoAssign);
    await LibraryBadge.setTopColor('media:9', LibraryBadge.palette.first);
    await cfg.configureServers([first]);
    final settings = synthetic('1');
    expect(settings.tops.single.badgeId, 'media:1');
    UnitBadgeRegistry.setFrom(settings.unitTree!, partial: true);
    await t.pumpWidget(MaterialApp(home: LibraryBadgeColorsPage(
      loadSources: () async => [settings],
    )));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('badge-section-toggle-media:1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('badge-edit-media:1')));
    await t.pumpAndSettle();
    final swatch = find.byKey(const ValueKey('badge-palette-2'));
    await t.ensureVisible(swatch);
    await t.tap(swatch);
    await t.pump();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expectPaint(t, 'media:1', 1);
    await t.pumpWidget(const SizedBox());

    await cfg.configureServers([]);
    LibraryBadge.topCustom.clear();
    LibraryBadge.applySourceJson(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await LibraryBadge.load();
    await cfg.configureServers([first]);
    expect(LibraryBadge.topCustom['media:1'], orange);
    expect(LibraryBadge.custom.containsKey('media:1'), isFalse);
    expect(LibraryBadge.sourceFor('secret'), BadgeColorSource.fixedCustom);
    expect(LibraryBadge.topColorFor('secret'), orange);
    expect(LibraryBadge.hasOwnColor('secret'), isTrue);
    expect(LibraryBadge.topCustom['media:9'], LibraryBadge.palette.first);

    for (final server in ['1', '']) {
      final meta = synthetic(server, home: true);
      final tree = meta.unitTree!;
      final id = server.isEmpty ? 'secret' : 'media:1';
      final unit = meta.units.single;
      expect(meta.tops.single.badgeId, id);
      expect(meta.mediaIdFor(unit.id), id);
      expect(meta.topIdFor(unit.id), id);
      UnitBadgeRegistry.setFrom(tree);
      expect(UnitBadgeRegistry.mediaForUnit(unit.badgeId), id);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: UnitLibraryHomeView(
        tree: tree, stars: const {}, onOpenUnit: (_) {},
        onToggleUnitStar: (_) {}, onTapBasic: (_) {}, onOpenStars: () {},
      ))));
      expectPaint(t, id, 1);
      expect(t.widget<Container>(find.byKey(const ValueKey('unit-cover-tint'))).color,
          const Color(orange));
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
        UnitBadges(meta: meta, mediaPath: '', basicId: 'b'),
        Row(children: [
          SizedBox(width: 230, height: 280, child: UnitLibraryCard(unit: unit)),
          SizedBox(width: 230, height: 280, child: BasicLibCard(
            basic: unit.basics.single, unitKey: unit.id,
            unitLabel: unit.name, onTap: () {},
          )),
        ]),
      ]))));
      expectPaint(t, id, 3);
      expect(LibraryBadge.basicColorFor('b', unit.badgeId), orange);
      await t.pumpWidget(const SizedBox());
    }
  });

  test('多连接同路径，局部刷新与旧树不能改变媒体库归属', () async {
    await cfg.configureServers([first]);
    await LibraryBadge.setSource('media:1', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('media:1', orange);
    await cfg.configureServers([first, second]);
    expect(LibraryBadge.hasOwnColor('secret'), isFalse);
    await LibraryBadge.setTopColor('media:2', LibraryBadge.palette.first);
    await LibraryBadge.load();
    final a = synthetic('1', home: true);
    final b = synthetic('2');
    UnitBadgeRegistry.setFrom(a.unitTree!);
    UnitBadgeRegistry.setFrom(b.unitTree!, partial: true);
    UnitBadgeRegistry.setFrom(synthetic('').unitTree!, partial: true);
    for (final m in [a, b]) {
      final unit = m.units.single.badgeId;
      final root = m.tops.single.id;
      expect(UnitBadgeRegistry.mediaForUnit(unit), root);
      expect(LibraryBadge.parentOfUnit[unit], root);
      expect(LibraryBadge.colorForUnit(unit),
          m == a ? orange : LibraryBadge.palette.first);
    }
  });

  test('无绑定按请求地址识别连接，切换后同名库不复用旧缓存', () async {
    final original = cfg.base;
    addTearDown(() {
      cfg.base = original;
      LibMeta.invalidate();
    });
    await cfg.configureServers([first, second]);
    cfg.base = first.base;
    var requests = 0;
    await http.runWithClient(() async {
      final a = await LibMeta.load('r');
      expect(a.tops.single.badgeId, 'media:1');
      expect(a.units.single.badgeId, LibraryBadge.scopedId('1', 'u'));
      final scoped = await LibMeta.load('r',
          source: MetaSource(base: first.base, serverId: first.id));
      expect(scoped, same(a));
      cfg.base = second.base;
      final b = await LibMeta.load('r');
      expect(b.tops.single.badgeId, 'media:2');
      expect(b.units.single.badgeId, LibraryBadge.scopedId('2', 'u'));
      expect(requests, 8);
    }, () => MockClient((request) async {
      requests++;
      final path = request.url.path;
      if (path.endsWith('/nodes')) return http.Response('{}', 404);
      return http.Response(jsonEncode(path.endsWith('/libraries.json')
          ? {
              'root': '/root',
              'nodes': [{'id': 'u', 'rel': 'u', 'name': 'U'}],
              'basicLibraries': [{'id': 'b', 'path': '/root/u/b', 'name': 'B'}],
            }
          : {}), 200);
    }));
  });
}
