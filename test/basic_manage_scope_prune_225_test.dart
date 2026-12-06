// 第二百二十五批（L14 补）：基础库管理条「全选」判据必须按可见集合逐个判断。
//
// 缺口：`_manageBar` 里 `allSel = n > 0 && n >= totalNow` —— `n` 是**全局**
// 已选数（可能含被筛选藏起来的条目），`totalNow` 是当前可见条数。类型筛选
// 或作者搜索一窄，3 选中的条目只剩 1 个可见，`3 >= 1` 直接成立，按钮写着
// 「取消全选」，点下去 `selectedAuthors.clear()` / `selectedIds.clear()`
// 把屏幕外的勾选也一起清掉；反过来「已选 5 / 共 2 个」这种自相矛盾的读数
// 也是同一根因。
//
// 本批不改删除链、不改点击行为、非管理态零像素变化：
//  1. 选中集合随可见范围收缩（只减不增，`_pruneSelectionToVisible`）；
//  2. `allSel` 改为「可见集合里每一个都已在选中集合」；
//  3. 全选/取消全选两个维度走同一段 `selNow.addAll(visibleIds)` / `clear()`。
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
  group('基础库管理条：全选判据按可见集合', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('allSel 不再拿全局已选数与可见总数比大小', () {
      expect(src.contains('final allSel = n > 0 && n >= totalNow;'), isFalse,
          reason: '旧判据会把屏幕外勾选算成「已全选」');
      final bar = src.indexOf('Widget _manageBar() {');
      expect(bar, greaterThan(0));
      final body = window(src, bar, 1500);
      expect(
          body.contains('visibleIds.isNotEmpty && visibleIds.every(selNow.contains)'),
          isTrue,
          reason: '必须逐个判断可见条目是否都已选中');
      expect(body.contains('final totalNow = visibleIds.length;'), isTrue,
          reason: '「共 N 个」与判据必须同一个可见集合');
    });

    test('两个维度共用同一段全选/取消全选', () {
      final anchor =
          src.indexOf("key: const ValueKey('basic-manage-select-all')");
      expect(anchor, greaterThan(0));
      final body = window(src, anchor, 700);
      expect(body.contains('selNow.clear();'), isTrue);
      expect(body.contains('selNow.addAll(visibleIds);'), isTrue,
          reason: '全选只加可见条目，不得遍历全局 authors / works');
      expect(body.contains('selectedAuthors.addAll(authors)'), isFalse);
    });

    test('选中集合随可见范围收缩，且只减不增', () {
      final prune = src.indexOf('void _pruneSelectionToVisible() {');
      expect(prune, greaterThan(0), reason: '收缩入口必须存在');
      final body = window(src, prune, 700);
      expect(body.contains('selectedIds.retainWhere(ids.contains);'), isTrue);
      expect(body.contains('selectedAuthors.retainWhere(names.contains);'),
          isTrue);
      expect(body.contains('addAll('), isFalse,
          reason: '收缩只允许删除，不允许顺带替用户选中');
    });

    test('类型筛选与作者搜索都会触发收缩', () {
      final type = src.indexOf('void _toggleType(String type) {');
      expect(type, greaterThan(0));
      expect(window(src, type, 500).contains('_pruneSelectionToVisible();'),
          isTrue);
      final clear = src.indexOf('void _clearTypeFilter() {');
      expect(clear, greaterThan(0));
      expect(
          window(src, clear, 400).contains('_pruneSelectionToVisible();'),
          isTrue);
      final query = src.indexOf('void _setAuthorQuery(String v) {');
      expect(query, greaterThan(0));
      expect(
          window(src, query, 500).contains('_pruneSelectionToVisible();'),
          isTrue);
    });

    test('删除链按维度取各自集合（未改动）', () {
      final del = src.indexOf('Future<void> _deleteSelected() async {');
      expect(del, greaterThan(0));
      final body = window(src, del, 2600);
      expect(body.contains('final names = selectedAuthors.toList();'), isTrue);
      expect(body.contains('for (final id in selectedIds)'), isTrue);
    });
  });
}
