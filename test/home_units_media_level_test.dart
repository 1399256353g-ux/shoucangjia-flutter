import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';
import 'package:shoucangjia/unit_library_view.dart';

/// 验证：首页铺的是**媒体库**，不是单元库。
///
/// owner 2026-12-03：改了 100 多版「完全没变化」——因为设备上一直装着
/// 0.9.375，而且首页根本没走 `tops`，直接取 `tree.children`（＝单元库）。
UnitLibrary _tree({required bool withMediaRoot}) {
  BasicLib b(String id, String rel) => BasicLib(
      id: id, name: id, rel: rel, bigId: '', authors: 0, works: 0);
  LibNode n(String id, String rel, String name) =>
      LibNode(id: id, rel: rel, name: name);

  final unit1 = UnitLibrary(
    node: n('T1', 'T1', '(1) 异性恋'),
    basics: [b('lib-1', 'T1/x')],
    children: const [],
  );
  final unit2 = UnitLibrary(
    node: n('T2', 'T2', '(2) AV'),
    basics: [b('lib-2', 'T2/y')],
    children: const [],
  );

  if (withMediaRoot) {
    // 多连接形态：root → media:xxx（媒体库）→ 单元库
    return UnitLibrary(
      node: n('secret', '', 'ROOT'),
      basics: const [],
      children: [
        UnitLibrary(
          node: n('media:s1', '', '媒体库A'),
          basics: const [],
          children: [unit1, unit2],
        ),
      ],
    );
  }
  // 单连接形态：root 自己就是媒体库 → 单元库
  return UnitLibrary(
    node: n('secret', '', 'Secret 库根'),
    basics: const [],
    children: [unit1, unit2],
  );
}

void main() {
  group('首页卡片层级', () {
    testWidgets('单连接：只铺 1 张媒体库卡（不是 2 张单元库卡）', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UnitLibraryHomeView(
            tree: _tree(withMediaRoot: false),
            stars: const <String>{},
            onOpenUnit: (_) {},
            onToggleUnitStar: (_) {},
            onTapBasic: (_) {},
            onOpenStars: () {},
            headersOf: ([lib]) => const <String, String>{},
          ),
        ),
      ));
      await t.pump();

      // 媒体库名出现（树根名）
      expect(find.text('Secret 库根'), findsWidgets,
          reason: '单连接时树根就是媒体库，应显示它的名字');
      // 单元库名**不应**作为顶层卡片出现
      expect(find.text('(1) 异性恋'), findsNothing,
          reason: '单元库不该铺在首页顶层');
      expect(find.text('(2) AV'), findsNothing,
          reason: '单元库不该铺在首页顶层');
    });

    testWidgets('多连接：铺 media: 那层（1 张媒体库卡）', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UnitLibraryHomeView(
            tree: _tree(withMediaRoot: true),
            stars: const <String>{},
            onOpenUnit: (_) {},
            onToggleUnitStar: (_) {},
            onTapBasic: (_) {},
            onOpenStars: () {},
            headersOf: ([lib]) => const <String, String>{},
          ),
        ),
      ));
      await t.pump();

      expect(find.text('媒体库A'), findsWidgets,
          reason: '多连接时 media: 那层才是媒体库');
      expect(find.text('(1) 异性恋'), findsNothing);
    });
  });
}
