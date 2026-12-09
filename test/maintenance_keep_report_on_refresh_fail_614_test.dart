import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.609 第六百一十四轮：
///
/// 维护页 `MaintenancePage` 刷新失败会把已加载的巡检报告整屏顶掉。
/// `load()` 一进来就 `loading = true`（连深度巡检这条路也一样），catch 只写
/// `err`，而 `build` 是 `err != null ? 错误页 : loading ? 骨架 : 报告` ——
/// 手里已有一份报告时点「重新深度巡检」或右上角刷新，网络一抖，旧读数
/// （作品/同步源、缺失、失效明细）连同滚动位置一起消失，只剩「加载失败」；
/// 而这份报告是几分钟的巡检换来的。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / `RecommendPage` / 作者总览的
/// 口径是「保留上次结果 + 顶部 warn 横幅」（`（显示的是上次结果）`）。
/// 本页对齐同一口径：有报告只挂 `warn`，不清 data、不置 err；空报告才走
/// 错误页。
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
  final page = _body(main, 'class _MaintenancePageState', 'class HomePage extends StatefulWidget');

  test('失败分支：有上次报告只挂 warn，不清 data', () {
    final loadBody =
        _body(page, 'Future<void> load({bool deep = false}) async {', 'Future<void> runCrawler');
    expect(loadBody.contains('if (data.isNotEmpty)'), isTrue,
        reason: '失败时必须先区分「手里还有没有上次报告」');
    expect(loadBody.contains('（显示的是上次结果）'), isTrue,
        reason: '与其它页同一句提示，用户才知道看到的是旧数据');
    // data 不得在失败分支被清空
    expect(loadBody.contains('data = {}'), isFalse,
        reason: '失败分支不得清空已有报告');
    expect(loadBody.contains('data.clear()'), isFalse,
        reason: '失败分支不得清空已有报告');
  });

  test('错误页与骨架只在没有报告时出现', () {
    expect(page.contains('err != null && data.isEmpty'), isTrue);
    expect(page.contains('loading && data.isEmpty'), isTrue);
  });

  test('已有报告时刷新不置 loading（深度巡检同样走这条）', () {
    final head = _body(page, 'Future<void> load({bool deep = false}) async {', 'try {');
    expect(head.contains('if (data.isEmpty) loading = true'), isTrue,
        reason: '有报告时刷新必须保持报告挂载，不闪骨架');
  });

  test('warn 横幅与其它页同一套样式，开头清掉旧提示', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
    final head = _body(page, 'Future<void> load({bool deep = false}) async {', 'try {');
    expect(head.contains('warn = null'), isTrue,
        reason: '上一次的旧提示不能一直挂着');
  });

  test('错误页补上重试（原先靠右上角菜单重新加载）', () {
    expect(page.contains("LoadErrorView.loadFailed(err!, onRetry: load)"), isTrue);
  });
}
