import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_filter.dart';
import 'package:shoucangjia/author_filter_ui.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/main.dart';
import 'package:shoucangjia/unit_library.dart';

// P3：筛选、功能页引入「顶级节点」分类（＝每个连接的媒体库根）。
// 判定全部读结构（树/映射），不看任何目录名文本。

UnitLibrary _tree() {
  BasicLib b(String id, String rel) => BasicLib(
      id: id, name: id, rel: rel, bigId: '', authors: 0, works: 0);
  LibNode n(String rel) => LibNode(id: rel, rel: rel, name: rel);

  final leaf = UnitLibrary(
    node: n('T1/MID/LEAF'),
    basics: [b('b-leaf', 'T1/MID/LEAF/x')],
    children: const [],
  );
  final mid = UnitLibrary(
    node: n('T1/MID'),
    basics: [b('b-mid', 'T1/MID/y')],
    children: [leaf],
  );
  final top1 = UnitLibrary(node: n('T1'), basics: const [], children: [mid]);
  final top2 = UnitLibrary(
    node: n('T2'),
    basics: [b('b-two', 'T2/z')],
    children: const [],
  );
  return UnitLibrary(
    node: const LibNode(id: 'secret', rel: '', name: 'SECRET'),
    basics: const [],
    children: [top1, top2],
  );
}

void main() {
  setUp(() {
    LibraryBadge.topOfUnit.clear();
    UnitBadgeRegistry.topOf.clear();
    UnitBadgeRegistry.order.clear();
  });

  test('LibMeta.tops 返回媒体库：单连接时是树根自己', () {
    // owner 2026-12-03：「树根的直接子节点就是单元库好像也没错啊」。
    //
    // 层级是 root（＝媒体库）→ children（＝单元库）。`_tree()` 构造的是
    // **单连接**形态（根 id `secret`，没有 `media:` 层），所以媒体库就是
    // 树根自己；`T1` / `T2` 是它下面的单元库，不是媒体库。
    //
    // 此前这里断言 `['T1','T2']`——直接把单元库当媒体库，配色页/文件结构/
    // 筛选面板全在「罗列一堆下级目录」，层级从根上就错了。
    final tree = _tree();
    final meta = LibMeta(
      basics: const [],
      stats: const {},
      unitTree: tree,
      units: flattenUnits(tree),
      basicToUnit: unitOfBasics(tree),
    );
    expect(meta.tops.map((u) => u.id).toList(), ['secret']);
    // 它的 children 才是那批单元库。
    expect(meta.tops.single.children.map((u) => u.id).toList(), ['T1', 'T2']);
  });

  test('基础库 → 单元库 → 顶级节点链路不给错答案', () {
    final tree = _tree();
    final meta = LibMeta(
      basics: const [],
      stats: const {},
      unitTree: tree,
      units: flattenUnits(tree),
      basicToUnit: unitOfBasics(tree),
    );
    UnitBadgeRegistry.setFrom(tree);
    // owner 2026-12-03：「树根的直接子节点就是单元库」。这是**单连接**树，
    // 媒体库＝树根（id `secret`），T1/T2 是它的下级单元库。所以「顶级节点」
    // 一维只应是 `secret`——此前这里断言 T1/T2，等于把单元库当成了媒体库。
    // owner 2026-12-04：「筛选面板勾了媒体库一条都不变」——单连接时
    // `topIdFor` 不给媒体库归属，就是那个 bug 的另一半。
    expect(meta.topIdForBasic('b-leaf'), 'secret');
    expect(meta.topIdForBasic('b-mid'), 'secret');
    expect(meta.topIdForBasic('b-two'), 'secret');
    expect(meta.topIdForBasic('不存在的基础库'), '');
    expect(meta.topIdFor('T1/MID/LEAF'), 'secret');
    expect(meta.topIdFor(''), '');
    // 不在树里的 id 不猜归属（继续走注册表兜底，仍无命中就空串）。
    expect(meta.topIdFor('T9/unknown'), '');
  });

  // owner 2026-12-08：「每个媒体库筛选下面还有个媒体库总筛选选项是多余的，
  // 点上没有任何作用」——展开区里与标题同名的词条已整枚移除。
  // 现在媒体库只是分组标题（点了只展开/收起），不再是一个筛选项。
  testWidgets('筛选面板把媒体库排在最前，标题只负责展开/收起', (t) async {
    AuthorFilterState? out;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                out = await showAuthorFilterSheet(
                  context: c,
                  initial: AuthorFilterState(),
                  basics: const [],
                  bigs: const [],
                  units: const [
                    AuthorLibNode(id: 'T1/MID', name: 'MID'),
                  ],
                  tops: const [
                    AuthorLibNode(id: 'T1', name: 'T1'),
                    AuthorLibNode(id: 'T2', name: 'T2'),
                  ],
                  // 单元库 → 媒体库归属：面板按它把 MID 归到 T1 展开区。
                  unitTopOf: const {'T1/MID': 'T1'},
                  grades: const ['S', 'A'],
                  count: (_) => 0,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    // owner 2026-12-10：库维度改成目录树入口，不再有平铺的分组词条。
    expect(find.text('媒体库 / 单元库 / 基础库'), findsOneWidget);
    await t.tap(find.text('媒体库 / 单元库 / 基础库'));
    await t.pumpAndSettle();
    // 树里能看到单元库 T2；T1 同时是媒体库根名与单元库名。
    expect(find.text('T2'), findsOneWidget);
    expect(find.text('T1'), findsWidgets);
    // 展开 T1，露出它的下级单元库 MID。
    await t.tap(find.text('T1').last);
    await t.pumpAndSettle();
    expect(find.text('MID'), findsOneWidget);
    // 勾选最后一个复选框（MID 这一层），再应用两级面板。
    await t.tap(find.byType(Checkbox).last);
    await t.pumpAndSettle();
    // 两层面板都叫「应用」：先点目录树那层（后压上来的，取 last），
    // 关掉后再点作者筛选面板的（此时唯一）。
    await t.tap(find.text('应用').last);
    await t.pumpAndSettle();
    await t.tap(find.text('应用'));
    await t.pumpAndSettle();
    expect(out, isNotNull);
    // 目录树选择生效：MID 进入了单元库集合。
    expect(out!.units, isNotEmpty);
  });
}
