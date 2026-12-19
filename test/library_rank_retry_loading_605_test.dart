// 第二百五十批契约：各库排行页「重试」必须回到加载态。
//
// 缺口：`LibraryRankPage.load()` 开头只清 `err`，从不把 `loading` 置回 true；
// 而失败分支（catch）把 `loading` 置了 false。于是错误页点「重试」时，
// 第一帧是 `loading == false && err == null && shown.isEmpty` →
// 落到空态「暂无可参与排行的库」，等请求回来才跳成列表：一次点击看到两屏。
//
// 现在：`load()` 清 `err` 的同时，只有**没有行数据**时（首次进入 / 错误页重试）
// 才把 `loading` 置 true；顶部刷新按钮在已有数据时不置，列表保持挂载，
// 不闪骨架、不丢滚动位置。失败分支保持不变。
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

String pageBody(String src) {
  final start = src.indexOf('class _LibraryRankPageState');
  final end = src.indexOf('class AuthorGridCard', start);
  if (start <= 0 || end <= start) return '';
  return src.substring(start, end);
}

void main() {
  final src = codeOf('lib/main.dart');
  final body = pageBody(src);

  test('页面片段能定位', () {
    expect(body.length, greaterThan(1000), reason: 'LibraryRankPage 片段定位失败');
  });

  test('load() 清错误的同时按需回到加载态', () {
    final loadStart = body.indexOf('Future<void> load() async {');
    expect(loadStart, greaterThan(0));
    final head = body.substring(loadStart, loadStart + 500);
    expect(head.contains('err = null'), isTrue, reason: 'load 开头应清错误');
    expect(head.contains('if (rows.isEmpty) loading = true'), isTrue,
        reason: '错误页重试（此时无行数据）必须回到加载态，否则先闪一帧空态');
  });

  test('已有数据时（顶部刷新）不置 loading：不闪骨架、不丢滚动位置', () {
    final loadStart = body.indexOf('Future<void> load() async {');
    final head = body.substring(loadStart, loadStart + 500);
    expect(head.contains('loading = true;'), isTrue);
    // 唯一的 loading 置位必须被 rows.isEmpty 收口，不存在无条件置位。
    final bare = RegExp(r'(?<!if \(rows\.isEmpty\) )loading = true;');
    expect(bare.hasMatch(head), isFalse,
        reason: 'load 开头出现无条件 loading = true，刷新会整页重建');
  });

  test('失败分支仍把 loading 置回 false（错误页能显示）', () {
    final catchStart = body.indexOf('} catch (e) {', body.indexOf('Future<void> load() async {'));
    expect(catchStart, greaterThan(0));
    final tail = body.substring(catchStart, catchStart + 300);
    expect(tail.contains('err = errorText(e)'), isTrue);
    expect(tail.contains('loading = false'), isTrue);
  });

  test('成功分支沿用同一处 setState 收尾（rows/skipped/loading）', () {
    final loadStart = body.indexOf('Future<void> load() async {');
    final loadEnd = body.indexOf('List<LibraryRankRow> get _filteredRows', loadStart);
    expect(loadEnd, greaterThan(loadStart));
    final load = body.substring(loadStart, loadEnd);
    expect(load.contains('rows = ranked'), isTrue);
    expect(load.contains('skipped = offline'), isTrue);
    expect(load.contains('loading = false'), isTrue);
  });
}
