// 第二百二十四批（L14 补）：基础库管理维度收敛为「标签页即维度」。
//
// 第 223 批只修了管理条两个按钮的路径（点「作者」跳作者页、点「作品」跳回
// 作品页）。但管理条挂在两个标签页**之上**，用户仍可直接点/左右滑 Tab 换页：
// `manageAuthors` 当时是独立字段，只有那两个按钮会写它——直接切 Tab 后页面
// 已经换了，管理条却还按旧维度算「已选 / 共 N 个 / 全选 / 删除」，作用在
// 另一维的选中集合上。同一问题出现了第二条路径。
//
// 本批删掉这份重复状态：`manageAuthors` 改为只读 getter，唯一来源是
// `_tabs.index`；两个维度按钮退化为「切页 + 清掉另一维选中集合」。
// 不加第二个兜底、不改点击行为、不改删除链、非管理态零像素变化。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 900]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('基础库管理维度：只有标签页一个来源', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('manageAuthors 是派生 getter，不再单独存状态', () {
      expect(src.contains('bool get manageAuthors => _tabs.index == 1;'), isTrue,
          reason: '维度必须直接由标签页推出，避免两条路径各写一份');
      expect(src.contains('bool manageAuthors ='), isFalse,
          reason: '旧的独立字段必须删掉，不得与 getter 并存');
    });

    test('两个维度按钮只切页并清掉另一维集合', () {
      final works = src.indexOf("ValueKey('basic-manage-dim-works')");
      final authors = src.indexOf("ValueKey('basic-manage-dim-authors')");
      expect(works, greaterThan(0));
      expect(authors, greaterThan(0));
      final worksBody = window(src, works, 500);
      expect(worksBody.contains('_tabs.index = 0'), isTrue,
          reason: '作品按钮必须切回作品页');
      expect(worksBody.contains('selectedAuthors.clear()'), isTrue,
          reason: '切维度不带走上一维的勾选');
      expect(worksBody.contains('manageAuthors ='), isFalse,
          reason: '按钮不得再写维度状态');
      final authorsBody = window(src, authors, 500);
      expect(authorsBody.contains('_tabs.index = 1'), isTrue,
          reason: '作者按钮必须切到作者页');
      expect(authorsBody.contains('selectedIds.clear()'), isTrue);
      expect(authorsBody.contains('manageAuthors ='), isFalse);
    });

    test('直接点/滑 Tab 时管理条会重建并清掉离开维度的勾选', () {
      final tab = src.indexOf('void _onTabChanged() {');
      expect(tab, greaterThan(0));
      final body = window(src, tab, 700);
      expect(body.contains('if (!managing) return;'), isTrue,
          reason: '非管理态不加多余重建');
      expect(body.contains('setState('), isTrue,
          reason: '维度由标签页决定，标签页一变管理条必须重建');
      expect(body.contains('selectedIds.clear()'), isTrue);
      expect(body.contains('selectedAuthors.clear()'), isTrue);
    });

    test('删除链仍按维度取各自集合', () {
      final del = src.indexOf('Future<void> _deleteSelected() async {');
      expect(del, greaterThan(0));
      final body = window(src, del, 2600);
      expect(body.contains('final names = selectedAuthors.toList();'), isTrue);
      expect(body.contains('for (final id in selectedIds)'), isTrue);
    });
  });
}
