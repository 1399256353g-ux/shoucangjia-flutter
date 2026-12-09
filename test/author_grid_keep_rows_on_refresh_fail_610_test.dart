import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.605 第六百一十轮：
///
/// 作者总览 `AuthorGridPage` 刷新失败会把已加载的作者卡片整屏顶掉。
/// `load()` 的 catch 只写 `err`，而 `build` 是
/// `loading ? 骨架 : err != null ? 错误页 : 网格` —— 手里已有作者卡片时点
/// 右上角刷新，网络一抖，卡片连同滚动位置一起消失，只剩「加载失败」。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / `RecommendPage` 的口径是
/// 「保留上次结果 + 顶部 warn 横幅」（`（显示的是上次结果）`）。本页对齐
/// 同一口径：有 authors 只挂 `warn`，不清 authors、不置 err；空网格才走错误页；
/// 有卡片时刷新也不置 loading，避免闪骨架。
String _codeNoComments(String path) => File(path)
    .readAsStringSync().replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String _body(String src, String start, String end) {
  final a = src.indexOf(start);
  final b = a < 0 ? -1 : src.indexOf(end, a);
  if (a <= 0 || b <= a) throw StateError('片段定位失败：$start → $end');
  return src.substring(a, b);
}

void main() {
  final main = _codeNoComments('lib/main.dart');
  final page = _body(
      main, 'class _AuthorGridPageState', 'class _MediaRetryBox');

  test('失败分支：有上次结果只挂 warn，不清网格', () {
    final loadBody = _body(page, 'Future<void> load({bool quiet = false}) async {',
        'String _dataSignature(');
    expect(loadBody.contains('if (authors.isNotEmpty)'), isTrue,
        reason: '失败时必须先区分「手里还有没有作者卡片」');
    expect(loadBody.contains('（显示的是上次结果）'), isTrue,
        reason: '与其它页同一句提示，用户才知道看到的是旧数据');
    expect(loadBody.contains('authors = []'), isFalse, reason: '失败不得清空列表');
    expect(loadBody.contains('authors.clear()'), isFalse);
  });

  test('错误页与骨架只在网格为空时出现', () {
    expect(page.contains('loading && authors.isEmpty'), isTrue);
    expect(page.contains('err != null && authors.isEmpty'), isTrue);
  });

  test('有卡片时刷新不置 loading（不闪骨架）', () {
    final loadHead =
        _body(page, 'Future<void> load({bool quiet = false}) async {', 'final auMap');
    expect(loadHead.contains('if (authors.isEmpty) loading = true;'), isTrue);
  });

  test('warn 横幅与其它页同一套样式，成功刷新后清掉', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
    final loadHead =
        _body(page, 'Future<void> load({bool quiet = false}) async {', 'final auMap');
    expect(loadHead.contains('warn = null'), isTrue,
        reason: '上次的旧提示不能一直挂着');
  });
}
