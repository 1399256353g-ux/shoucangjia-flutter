import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/home_top_bar.dart';

/// owner 2026-11-29：「底部任务栏重排」——开着的排前面、画实心，关着的排后、
/// 画空心；同一动作在顶部栏与「⋯」菜单里必须是同一个图标。
///
/// 外观数值（44dp 触达、52dp 格宽、24dp 图标）一概不动，本组测试只断言
/// **顺序**与**图标来源**，防止有人把「实心/空心」又写成两套 icon 参数。
TopBarAction a(String id, IconData icon,
        {bool active = false, String? tooltip}) =>
    TopBarAction(
      id: id,
      tooltip: tooltip ?? id,
      icon: icon,
      active: active,
      onPressed: () {},
    );

Widget host(List<TopBarAction> actions, {double? width}) => MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          actions: [HomeTopBar(actions: actions, availableWidth: width)],
        ),
        body: const SizedBox.expand(),
      ),
    );

void main() {
  group('orderByActive（稳定排序）', () {
    test('开着的排前面、关着的排后面，组内保持调用方顺序', () {
      final input = [
        a('folders', Icons.account_tree_outlined),
        a('authors', Icons.people_alt_outlined, active: true),
        a('rank', Icons.leaderboard_outlined),
        a('search', Icons.search_outlined, active: true),
      ];
      final out = orderByActive(input).map((e) => e.id).toList();
      expect(out, ['authors', 'search', 'folders', 'rank']);
    });

    test('settings 不参与排序，仍在最后', () {
      final input = [
        a('settings', Icons.settings_outlined, active: true),
        a('rank', Icons.leaderboard_outlined),
      ];
      expect(orderByActive(input).map((e) => e.id).toList(), ['rank', 'settings']);
    });

    test('同一状态集合排两次结果一致（rebuild 不换位置）', () {
      final input = [
        a('b', Icons.search_outlined, active: true),
        a('a', Icons.folder_outlined, active: true),
      ];
      final once = orderByActive(input).map((e) => e.id).toList();
      final twice = orderByActive(orderByActive(input)).map((e) => e.id).toList();
      expect(once, twice);
    });
  });

  group('displayIcon（唯一映射）', () {
    test('开着用实心、关着用空心', () {
      expect(a('x', Icons.search_outlined).displayIcon, Icons.search_outlined);
      expect(a('x', Icons.search_outlined, active: true).displayIcon,
          Icons.search);
    });

    test('表里没有的图标原样返回，不改画别的', () {
      const weird = Icons.ac_unit;
      expect(a('x', weird, active: true).displayIcon, weird);
    });
  });

  group('HomeTopBar 渲染', () {
    testWidgets('打开的那项排在顶部栏最左', (tester) async {
      await tester.pumpWidget(host([
        a('settings', Icons.settings_outlined),
        a('folders', Icons.account_tree_outlined),
        a('authors', Icons.people_alt_outlined, active: true),
      ], width: 400));
      await tester.pumpAndSettle();
      final authors = tester.getTopLeft(find.byKey(const ValueKey('topbar-authors')));
      final folders = tester.getTopLeft(find.byKey(const ValueKey('topbar-folders')));
      expect(authors.dx, lessThan(folders.dx));
    });

    testWidgets('菜单项图标与顶部栏同源（实心/空心一致）', (tester) async {
      // 窄到只剩一项可见，其余全部进「⋯」，菜单里能看到 active 项。
      await tester.pumpWidget(host([
        a('settings', Icons.settings_outlined),
        a('search', Icons.search_outlined, active: true),
        a('search2', Icons.search_outlined, active: true),
        a('folders', Icons.account_tree_outlined),
        a('rank', Icons.leaderboard_outlined),
      ], width: 56));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('topbar-more')));
      await tester.pumpAndSettle();
      final menuIcons = tester
          .widgetList<Icon>(find.descendant(
              of: find.byType(PopupMenuItem<TopBarAction>),
              matching: find.byType(Icon)))
          .map((w) => w.icon)
          .toList();
      // 溢出进菜单的那个在用项，图标必须是**实心**（与顶部栏同源）。
      expect(menuIcons, contains(Icons.search));
    });

    testWidgets('无 active 项时顺序完全等于调用方给的顺序（不改默认外观）', (
        tester) async {
      await tester.pumpWidget(host([
        a('settings', Icons.settings_outlined),
        a('folders', Icons.account_tree_outlined),
        a('rank', Icons.leaderboard_outlined),
      ], width: 400));
      await tester.pumpAndSettle();
      final folders =
          tester.getTopLeft(find.byKey(const ValueKey('topbar-folders'))).dx;
      final rank =
          tester.getTopLeft(find.byKey(const ValueKey('topbar-rank'))).dx;
      expect(folders, lessThan(rank));
    });

    testWidgets('触达区仍是 44dp（重排不得改变几何）', (tester) async {
      await tester.pumpWidget(host([
        a('settings', Icons.settings_outlined),
        a('search', Icons.search_outlined, active: true),
      ], width: 400));
      await tester.pumpAndSettle();
      // IconButton 的触达区 = constraints 44dp，但 Material 的最小点按尺寸
      // (_kMinInteractiveDimension = 48) 会再把它撑到 48dp。这是 Flutter 已
      // 认可的现状（0.9.350 起就没有 44dp 之说），重排不得让它变小。
      final size = tester.getSize(find.byKey(const ValueKey('topbar-search')));
      expect(size.width, greaterThanOrEqualTo(kTopBarTouchSize));
      expect(size.height, greaterThanOrEqualTo(kTopBarTouchSize));
    });
  });
}
