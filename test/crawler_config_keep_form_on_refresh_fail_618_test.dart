import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.613 第六百一十八轮：
///
/// 基础库「爬虫配置」页（`CrawlerConfigPage`）在重读失败时会把整页表单顶掉。
/// `load()` 的 catch 只写 `err`，而 `build` 是
/// `err != null ? 错误页 : loading ? 骨架 : 表单` —— 保存成功后紧接着的那次
/// 重读（`save()` 末尾 `await load()`，也是本页唯一的运行时重读入口）只要
/// 网络一抖，开关、抓取频率、备注、脚本列表全部消失，只剩「加载失败」；
/// 而服务端其实已经写入成功，界面读数与真实状态相反。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / `DeletedMonitorPage` /
/// `MediaCrawlerSettingsPage` 的口径是「保留上次结果 + 顶部 warn 横幅」。
/// 本页对齐同一口径：读到过配置就只挂 `warn`，不清表单、不置 `err`；
/// 首屏失败仍走错误页。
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
  final page =
      _body(main, 'class _CrawlerConfigPageState', 'class MaintenancePage');

  test('失败分支：读到过配置只挂 warn，不清表单', () {
    final catchBlock = _body(page, '} catch (e) {', 'Future<void> save()');
    expect(catchBlock.contains('_hasLoaded'), isTrue,
        reason: '失败时必须先区分「手里有没有读到过配置」');
    expect(catchBlock.contains('（设置仍可编辑）'), isTrue,
        reason: '要写明看到的是旧值、表单仍可用，否则用户以为配置丢了');
    // 表单字段不得在失败分支被清空/复位
    expect(catchBlock.contains('enabled ='), isFalse);
    expect(catchBlock.contains('scripts = '), isFalse);
  });

  test('错误页只在从未读到过配置时出现', () {
    expect(page.contains('err != null && !_hasLoaded'), isTrue);
    expect(page.contains('loading && !_hasLoaded'), isTrue);
    // 重试入口必须真的重新拉一次
    expect(page.contains('LoadErrorView.loadFailed(err!, onRetry: load)'),
        isTrue);
  });

  test('warn 横幅与其它页同一套样式，成功刷新后清掉', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
    final loadHead = _body(page, 'Future<void> load() async {', 'try {');
    expect(loadHead.contains('warn = null'), isTrue,
        reason: '上次的旧提示不能一直挂着');
  });

  test('已有配置时重读不置 loading（不闪骨架、不丢已填内容）', () {
    final loadHead = _body(page, 'Future<void> load() async {', 'try {');
    expect(loadHead.contains('if (!_hasLoaded) loading = true'), isTrue);
    expect(page.contains('_hasLoaded = true'), isTrue);
  });
}
