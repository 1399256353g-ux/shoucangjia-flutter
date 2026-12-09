import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.604 第六百零九轮：
///
/// 推荐页 `RecommendPage` 刷新失败会把已加载的作品卡片整屏顶掉。
/// `load()` 的 catch 只写 `err`，而 `build` 是
/// `loading ? 转圈 : err != null ? 错误页 : 列表` —— 手里已有推荐卡片时点
/// 右上角「换一批」或下拉刷新，网络一抖，卡片连同滚动位置一起消失，
/// 只剩「加载失败」；甚至丢失「暂无推荐」之外的上一批结果。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` 的口径是「保留上次结果 + 顶部
/// warn 横幅」（`（显示的是上次结果）`）。本页对齐同一口径：
/// 有 works 只挂 `warn`，不清 works、不置 err；空列表才走错误页。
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
      main, 'class _RecommendPageState', 'class _BasicJob');

  test('失败分支：有上次结果只挂 warn，不清列表', () {
    final loadBody = _body(page, 'Future<void> load({required bool refresh})',
        'int get _fetchCount');
    expect(loadBody.contains('if (works.isNotEmpty)'), isTrue,
        reason: '失败时必须先区分「手里还有没有推荐」');
    expect(loadBody.contains('（显示的是上次结果）'), isTrue,
        reason: '与 LibraryPage / LibraryRankPage 同一句提示，用户才知道看到的是旧数据');
    expect(loadBody.contains('works = []'), isFalse, reason: '失败不得清空列表');
    expect(loadBody.contains('works.clear()'), isFalse);
  });

  test('错误页只在没有卡片时出现', () {
    expect(page.contains('loading && works.isEmpty'), isTrue);
    expect(page.contains('err != null && works.isEmpty'), isTrue);
  });

  test('warn 横幅与其它页同一套样式，成功刷新后清掉', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
    // load 开头清 warn：上次的旧提示不能一直挂着
    final loadHead =
        _body(page, 'Future<void> load({required bool refresh})', 'try {');
    expect(loadHead.contains('warn = null'), isTrue);
  });
}
