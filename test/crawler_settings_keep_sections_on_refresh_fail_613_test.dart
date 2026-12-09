import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.608 第六百一十三轮：
///
/// 「设置 → 爬虫设置」`MediaCrawlerSettingsPage` 刷新失败会把已加载的条目
/// 整屏顶掉。`load()` 的 catch 只写 `err`，而 `build` 是
/// `loading ? 骨架 : err != null ? 错误页 : 列表` —— 手里已有媒体库分节时
/// 点右上角刷新、或从「爬虫配置」返回触发的那次重载，网络一抖，分节连同
/// 展开状态、滚动位置一起消失，只剩「加载失败」。
///
/// 同项目 `LibraryPage` / `RankPage` / `DeletedMonitorPage` 的口径是
/// 「保留上次结果 + 顶部 warn 横幅」（`（显示的是上次结果）`）。本页对齐
/// 同一口径：有分节只挂 `warn`，不清 `_sections`、不置 err；空列表才走
/// 错误页；有分节时刷新也不置 loading，避免闪骨架。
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
  final page = _body(main, 'class _MediaCrawlerSettingsPageState',
      'class CrawlerConfigPage');

  test('失败分支：有上次条目只挂 warn，不清分节', () {
    final loadBody = _body(page, 'Future<void> load() async {',
        'Future<_CrawlerServerPart> _loadServerPart');
    expect(loadBody.contains('if (_sections.isNotEmpty)'), isTrue,
        reason: '失败时必须先区分「手里还有没有条目」');
    expect(loadBody.contains('（显示的是上次结果）'), isTrue,
        reason: '与其它页同一句提示，用户才知道看到的是旧数据');
    expect(loadBody.contains('_sections = const []'), isFalse,
        reason: '失败不得清空分节');
  });

  test('取数先写局部表，失败时页面上的配置不会闪成空', () {
    final loadBody = _body(page, 'Future<void> load() async {',
        'Future<_CrawlerServerPart> _loadServerPart');
    expect(loadBody.contains('crawlers.clear();'), isFalse,
        reason: '开屏就 clear 会把上次的配置先抹掉');
    expect(loadBody.contains('final nextCrawlers'), isTrue);
    expect(loadBody.contains('nextCrawlers.addAll(p.crawlers)'), isTrue);
  });

  test('错误页与骨架只在分节为空时出现', () {
    expect(page.contains('body: loading && _sections.isEmpty'), isTrue);
    expect(page.contains('err != null && _sections.isEmpty'), isTrue);
  });

  test('有分节时刷新不置 loading（不闪骨架）', () {
    final loadHead = _body(page, 'Future<void> load() async {',
        'final nextCrawlers');
    expect(loadHead.contains('if (_sections.isEmpty) loading = true;'), isTrue);
  });

  test('warn 横幅与其它页同一套样式，成功刷新后清掉', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    final loadHead = _body(page, 'Future<void> load() async {',
        'final nextCrawlers');
    expect(loadHead.contains('warn = null'), isTrue,
        reason: '上次的旧提示不能一直挂着');
  });
}
