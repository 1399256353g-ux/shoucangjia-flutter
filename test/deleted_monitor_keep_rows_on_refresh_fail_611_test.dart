import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.606 第六百一十一轮：
///
/// 删除监测页 `DeletedMonitorPage` 刷新失败会把已加载的记录整屏顶掉。
/// `load()` 失败分支只写 `err`，而 `build` 是
/// `loading ? 转圈 : err != null ? 错误页 : 列表` —— 手里已有记录时点右上角
/// 刷新（或「立即检测」完成后那次自动刷新），网络一抖，整屏记录连同已展开的
/// 同步批次一起消失。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / `RecommendPage` /
/// `AuthorGridPage` 的口径是「保留上次结果 + 顶部 warn 横幅」
/// （`（显示的是上次结果）`）。本页对齐同一口径：有记录只挂 warn，不清
/// report、不置 err；记录为空才走错误页；有记录时刷新也不置 loading。
///
/// 只断言源码事实（不截图、不启页面）。
String _codeNoComments(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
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
      main, 'class _DeletedMonitorPageState', 'class _StripIndexTile');

  test('失败分支：有上次结果只挂 warn，不清记录', () {
    final loadBody = _body(page, 'Future<void> load() async {', 'Widget _cover(');
    expect(loadBody.contains('if (report.items.isNotEmpty)'), isTrue,
        reason: '失败时必须先区分「手里还有没有记录」');
    expect(loadBody.contains('（显示的是上次结果）'), isTrue,
        reason: '与其它页同一句提示，用户才知道看到的是旧数据');
    expect(loadBody.contains('report = DeletedReport.empty'), isFalse,
        reason: '失败不得清空记录');
  });

  test('错误页只在记录为空时出现', () {
    expect(page.contains('err != null'), isTrue);
    expect(page.contains('LoadErrorView.loadFailed(err!, onRetry: load)'), isTrue);
    // 错误页保持原状；warn 横幅与列表同层，不覆盖列表。
    expect(page.contains('if (warn != null)'), isTrue);
  });

  test('有记录时刷新不置 loading（不闪转圈、不丢展开状态）', () {
    final loadHead = _body(
        page, 'Future<void> load() async {', 'final attempts = <Uri>[];');
    expect(loadHead.contains('if (report.items.isEmpty) loading = true;'), isTrue);
    expect(loadHead.contains('warn = null'), isTrue,
        reason: '上次的旧提示不能一直挂着');
  });

  test('warn 横幅与其它页同一套样式', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
  });
}
