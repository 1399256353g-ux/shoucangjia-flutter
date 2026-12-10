import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.618 第六百二十三轮：
///
/// 设置 →「库词条配色」（`LibraryBadgeColorsPage`）重读失败会把整页顶掉。
/// `_loadLibs()` 一进来 `err = null`（不清 loading），catch 只写 `err`，
/// 而 `build` 是 `loading ? 转圈 : err != null ? 错误页 : 列表` ——
/// 本页右上角刷新、以及「网络连接」页返回后的重读，只要网络一抖，
/// 刚载入的媒体库/单元库/基础库清单、各节展开状态、滚动位置一起消失，
/// 只剩「加载失败」；服务端配色其实一个字都没改。
///
/// 同项目 `LibraryPage` / `DeletedMonitorPage` / `MediaCrawlerSettingsPage` /
/// 同步源选择页的口径是「保留上次结果 + 顶部 warn 横幅」。本页对齐同一口径：
/// 读到过清单就只挂 `warn`，不清 `tops`/`units`/`basics`、不置 `err`；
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
  final page = _body(
      main, 'class _LibraryBadgeColorsPageState', 'class LibraryPage');

  test('失败分支：读到过清单只挂 warn，不清库清单', () {
    final catchBlock = _body(page, '} catch (e) {', 'loading = false;');
    expect(catchBlock.contains('_hasLoaded'), isTrue,
        reason: '失败时必须先区分「手里有没有读到过清单」');
    expect(catchBlock.contains('（显示的是上次结果）'), isTrue,
        reason: '要写明看到的是旧值，否则用户以为配色被清空了');
    expect(catchBlock.contains('warn ='), isTrue);
    // 库清单不得在失败分支被清空或复位
    expect(catchBlock.contains('tops ='), isFalse);
    expect(catchBlock.contains('units ='), isFalse);
    expect(catchBlock.contains('basics ='), isFalse);
  });

  test('错误页只在从未读到过清单时出现', () {
    expect(page.contains('loading && !_hasLoaded'), isTrue);
    expect(page.contains('err != null && !_hasLoaded'), isTrue);
    // 重试入口必须真的重新拉一次
    expect(page.contains('LoadErrorView.loadFailed(err!, onRetry: _loadLibs)'),
        isTrue);
  });

  test('warn 横幅与其它页同一套样式，成功刷新后清掉', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
    expect(page.contains('_warnBanner()'), isTrue);
    final loadHead = _body(page, 'Future<void> _loadLibs() async {', 'try {');
    expect(loadHead.contains('warn = null'), isTrue,
        reason: '上次的旧提示不能一直挂着');
    expect(loadHead.contains('err = null'), isTrue);
  });

  test('已有清单时重读不置 loading（不闪转圈、不丢滚动位置）', () {
    final loadHead = _body(page, 'Future<void> _loadLibs() async {', 'try {');
    expect(loadHead.contains('loading = !_hasLoaded'), isTrue);
    expect(page.contains('_hasLoaded = true'), isTrue);
  });

  test('首屏失败仍是错误页（未读到清单时 err 生效）', () {
    final catchBlock = _body(page, '} catch (e) {', 'loading = false;');
    expect(catchBlock.contains('err = errorText(e);'), isTrue);
  });
}
