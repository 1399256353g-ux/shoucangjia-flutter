// 第二百二十一批（L14 补）：基础库页「全选」只选**当前可见**的作者。
//
// 缺口：`_manageBar` 里作品维度按 `filtered`（类型筛选后的可见作品）全选，
// 作者维度却直接遍历 `authors`（本库全量作者）。作者搜索框过滤之后点「全选」，
// 被过滤掉、屏幕上看不见的作者也一起进 `selectedAuthors`，接着点「删除」就会
// 删到没打算删的人；「共 N 个」也一直显示全量，与屏幕上的张数对不上。
//
// 本批只改计数与全选的数据源：一律取作者网格同一个 getter `_shownAuthors`
// （它同时喂卡片与字母索引条），不加第二份过滤逻辑、不改删除链、
// 不改作品维度的行为，非管理态零像素变化。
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
  group('基础库管理条：作者全选按可见名单', () {
    final src = codeOf('lib/basic_lib_page.dart');
    // 第 225 批起「共 N 个 / 全选」按可见集合算，判据可能跨行，比较前先压平空白。
    final flat = src.replaceAll(RegExp(r'\s+'), ' ');
    // 管理条的唯一位置：两种维度切换按钮都在这里。
    final anchor =
        src.indexOf("key: const ValueKey('basic-manage-select-all')");
    // 作者网格（`_shownAuthors` 的唯一调用点在 `_authorsView` 与预热）。

    test('管理条存在，且作者维度计数取自可见名单', () {
      expect(anchor, greaterThan(0), reason: '管理条不见了，测试需同步更新');
      final around = window(src, anchor, 1200);
      expect(
          around.contains('selNow.addAll(visibleIds)'), isTrue,
          reason: '全选必须只加当前可见的作者');
    });

    test('可见名单只来自 _shownAuthors（与卡片同一个 getter）', () {
      final top = src.indexOf('Widget _manageBar()');
      expect(top, greaterThan(0));
      final body = window(src, top, 1400);
      expect(body.contains('for (final a in _shownAuthors) _authorNameOf(a)'),
          isTrue,
          reason: '不得再遍历全量 authors，否则搜索过滤后仍会选中看不见的人');
      expect(
          flat.contains(
              'manageAuthors ? visibleAuthorNames.toSet() : <String>{'),
          isTrue,
          reason: '「共 N 个」要与可见张数一致（第 225 批改为可见集合口径）');
      // 不再有「全量 authors 直接全选」的旧写法。
      expect(
          body.contains('for (final a in authors) _authorNameOf(a)'), isFalse,
          reason: '旧的全量作者遍历必须移除，不得两份并存');
    });

    test('删除链与作品维度未改', () {
      final del = src.indexOf('Future<void> _deleteSelected() async {');
      expect(del, greaterThan(0));
      final body = window(src, del, 1200);
      expect(body.contains('final names = selectedAuthors.toList();'), isTrue);
      final bar = src.indexOf('Widget _manageBar() {');
      expect(bar, greaterThan(0));
      // 作品维度仍按 `filtered`（类型筛选后的可见列表）算全选集合。
      expect(window(src, bar, 3000).contains('for (final w in filtered)'),
          isTrue,
          reason: '作品维度本来就按 filtered 全选，改作者维度不得动它');
    });
  });
}
