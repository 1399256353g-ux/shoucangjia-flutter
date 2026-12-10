import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.617 第六百二十二轮：
///
/// 设置 →「同步源选择」（`CollectionAdminPage`）在重读失败时会把整份清单
/// 顶掉。`load()` 一进来就 `loading = true`、catch 只写 `err`，而 `build` 是
/// `loading ? 转圈 : err != null ? 错误页 : 列表` —— 「立即同步全部同步源」
/// 结束后的回调（`syncAllCollectionsFlow(onFinished: load)`，本页唯一的运行时
/// 重读入口）只要网络一抖，刚同步完的同步源清单、默认星标、排序全部消失，
/// 只剩「加载失败」；服务端设置其实没变。
///
/// 同项目 `LibraryPage` / `SyncLogPanel` / 作者挂载页的口径是
/// 「保留上次结果 + 顶部 warn 横幅」。本页对齐同一口径：读到过清单就只挂
/// `warn`，不清 `cols`、不置 `err`；首屏失败仍走错误页。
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
      main, 'class _CollectionAdminPageState', 'class LibraryPage');

  test('失败分支：读到过清单只挂 warn，不清 cols', () {
    final catchBlock = _body(page, '} catch (e) {', 'if (mounted) setState(() => loading = false);');
    expect(catchBlock.contains('_hasLoaded'), isTrue,
        reason: '失败时必须先区分「手里有没有读到过清单」');
    expect(catchBlock.contains('（显示的是上次结果）'), isTrue,
        reason: '要写明看到的是旧值，否则用户以为清单被清空了');
    expect(catchBlock.contains('warn ='), isTrue);
    // 清单与默认星标不得在失败分支被清空/复位
    expect(catchBlock.contains('cols ='), isFalse);
    expect(catchBlock.contains('defaultIdx ='), isFalse);
  });

  test('错误页只在从未读到过清单时出现', () {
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

  test('已有清单时重读不置 loading（不闪转圈、不丢滚动位置）', () {
    final loadHead = _body(page, 'Future<void> load() async {', 'try {');
    expect(loadHead.contains('loading = !_hasLoaded'), isTrue);
    expect(page.contains('_hasLoaded = true'), isTrue);
  });
}
