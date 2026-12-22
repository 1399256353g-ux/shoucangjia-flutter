import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/lib_tree_filter.dart';

void main() {
  test('同根的分批结果保留各分支，重复叶去重，同名不同父级分开', () {
    LibTreeEntry root(String parent, String leaf) => LibTreeEntry(
      id: '0',
      name: '0',
      children: [
        LibTreeEntry(id: parent, name: '1', children: [
          LibTreeEntry(id: leaf, name: '2', isBasic: true),
        ]),
      ],
    );
    final result = mergeLibTreeSiblings([
      root('1', '3'), root('2', '4'), root('1', '5'), root('1', '3'),
    ]);
    final branches = result.single.children;
    expect(branches.map((e) => e.id), ['1', '2']);
    expect(branches.first.children.map((e) => e.id), ['3', '5']);
    expect(branches.last.children.single.id, '4');
  });
}
