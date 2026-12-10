/// 0.9.614 第六百一十九轮：
///
/// 「分类」页（`CategoryTreePage`，基础库库根下的分类树）刷新失败会把已经
/// 读到的分类树整屏顶掉。`_load()` 的 catch 只写 `err`，而 `_body` 是
/// `loading ? 骨架 : node == null ? 错误文字 : 列表` —— 刷新按钮与 `_rename()`
/// 末尾那次重读（重命名后对齐磁盘）只要网络一抖，已展开的分类层级、筛选框
/// 里的词全没了，只剩一行「加载失败」；磁盘上的目录其实并没变。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / 文件结构页 / 作者挂载页 /
/// 爬虫配置页的口径是「保留上次结果 + 顶部 warn 横幅」。本页对齐同一口径：
/// 已有读数只挂 `warn`，不清树、不置 `err`；首屏失败仍走错误页，并补上此前
/// 缺失的重试入口。
///
/// 本页的请求走全局 `http.get`，没有可注入的 client，widget 测试无法造出
/// 「先成功再失败」的两段响应；因此这里直接对源码事实做断言（与
/// `crawler_config_keep_form_on_refresh_fail_618_test.dart` 同一做法）。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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
  final page = _codeNoComments('lib/category_tree_page.dart');
  final state = _body(page, 'class _CategoryTreePageState', 'void _toast(');

  test('重读开始时：已有读数不置 loading，只清 err/warn', () {
    final head = _body(state, 'Future<void> _load() async {', 'try {');
    expect(head.contains('loading = !_hasLoaded'), isTrue,
        reason: '已读到过树时刷新若再置 loading，整棵树会先退回骨架');
    expect(head.contains('err = null;'), isTrue);
    expect(head.contains('warn = null;'), isTrue,
        reason: '重试成功后必须把上一次的警告条清掉');
  });

  test('失败分支：读到过树只挂 warn，不清树、不置 err', () {
    final catchBlock = _body(state, '} catch (e) {', 'Widget _warnBanner()');
    expect(catchBlock.contains('if (_hasLoaded)'), isTrue,
        reason: '失败时必须先区分「手里有没有读到过树」');
    expect(catchBlock.contains('（显示的是上次结果）'), isTrue,
        reason: '要写明看到的是旧值，否则用户以为分类丢了');
    expect(catchBlock.contains('failureLine('), isTrue,
        reason: '失败文案走 error_text 的唯一出口，不手拼「刷新失败」');
    expect(catchBlock.contains('tree = null'), isFalse,
        reason: '失败不得清空已读到的树');
    // 只有从未读到过树时才写 err
    final elseBranch = catchBlock.substring(catchBlock.indexOf('} else {'));
    expect(elseBranch.contains('err = errorText(e);'), isTrue);
  });

  test('成功分支标记已读到过树', () {
    expect(state.contains('_hasLoaded = true;'), isTrue);
    expect(state.contains('bool _hasLoaded = false;'), isTrue);
  });

  test('warn 横幅与其它页同一套样式', () {
    expect(state.contains('String? warn;'), isTrue);
    expect(state.contains('statusTint(kStatusWarn)'), isTrue);
    expect(state.contains('kStatusWarn'), isTrue);
    expect(page.contains("import 'status_color.dart';"), isTrue);
  });

  test('warn 横幅挂在列表上方，首屏 error 页可重试', () {
    expect(page.contains('if (warn != null) _warnBanner(),'), isTrue);
    expect(page.contains('LoadErrorView.loadFailed(err!, onRetry: _load)'),
        isTrue,
        reason: '首屏失败页此前只有一行文字，没有任何重试入口');
    expect(page.contains("import 'load_error_view.dart';"), isTrue);
    // 树为空且没有错误时仍要说清「这里本来就没东西」，不是失败
    expect(page.contains("Text('库根下没有分类或作者'"), isTrue);
  });
}
