import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/author_filter.dart';
import 'package:shoucangjia/author_filter_bar.dart';
import 'package:shoucangjia/lib_tree_filter.dart';

void main() {
  testWidgets('六个目录仍只显示筛选，清空回调可用', (tester) async {
    var cleared = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AuthorFilterBar(
      filter: AuthorFilterState(basics: {'1', '2', '3', '4', '5', '6'}),
      onOpen: () {},
      onClear: () => cleared = true,
    ))));
    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('筛选 6'), findsNothing);
    await tester.tap(find.byTooltip('清空筛选'));
    expect(cleared, isTrue);
  });

  testWidgets('取消叶子撤销祖先，清空后不保留树内副本', (tester) async {
    var units = {'0'};
    var basics = {'1', '2'};
    Widget tree() => MaterialApp(home: Scaffold(body: LibTreeView(
      roots: const [
        LibTreeEntry(id: '0', name: '根', children: [
          LibTreeEntry(id: '1', name: '甲', isBasic: true),
          LibTreeEntry(id: '2', name: '乙', isBasic: true),
        ]),
      ],
      initialUnits: units,
      initialBasics: basics,
      onChanged: (u, b) {
        units = u;
        basics = b;
      },
    )));
    await tester.pumpWidget(tree());
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile).first);
    expect(units, isEmpty);
    expect(basics, {'2'});
    basics.clear();
    await tester.pumpWidget(tree());
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, false);
  });

  test('并发保存各页筛选互不覆盖', () async {
    SharedPreferences.setMockInitialValues({});
    await Future.wait([
      savePageFilter('rank', AuthorFilterState(units: {'1'})),
      savePageFilter('authors', AuthorFilterState(basics: {'2'})),
    ]);
    expect((await loadPageFilter('rank')).units, {'1'});
    expect((await loadPageFilter('authors')).basics, {'2'});
  });
}
