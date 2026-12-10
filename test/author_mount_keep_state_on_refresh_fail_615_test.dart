import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.610 第六百一十五轮：
///
/// 单元库「作者挂载」页 `UnitAuthorMountPage` 刷新失败会把已加载的分组表
/// 整屏顶掉。`load()` 的 catch 只写 `err`，而 `body` 是
/// `loading ? 骨架 : err != null ? 错误页 : 列表` —— 已经看到「跨基础库合并
/// N」「同名自动合并 M」时点右上角刷新、或 `_send`（建目录/拆出/解散）成功后
/// 触发的那次重载，网络一抖，分组表连同滚动位置一起消失。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / 删除监测页的口径是
/// 「保留上次结果 + 顶部 warn 横幅」（`warn = '…（显示的是上次结果）'`）。
/// 本页对齐同一口径：已有读数只挂 `warn`，不清 `state`、不置 `err`；
/// 首屏失败仍走错误页。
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
  final src = _codeNoComments('lib/unit_author_mount_page.dart');
  final page = _body(src, 'class _UnitAuthorMountPageState',
      'Widget _sectionTitle');

  test('失败分支：有上次读数只挂 warn，不清分组表', () {
    final catchBlock = _body(page, '} catch (e) {', 'Future<void> _send');
    expect(catchBlock.contains('if (_hasLoaded)'), isTrue,
        reason: '失败时必须先区分「手里还有没有分组表」');
    expect(catchBlock.contains('（显示的是上次结果）'), isTrue,
        reason: '与 LibraryPage 同一句提示，用户才知道看到的是旧数据');
    expect(catchBlock.contains('state = const UnitAuthorGroupsState()'),
        isFalse, reason: '失败不得把分组表抹成空');
    expect(catchBlock.contains('err = errorText(e)'), isTrue,
        reason: '首屏失败仍要有错误页');
  });

  test('开屏不先清掉上一次的读数，且重新加载清旧提示', () {
    final head = _body(page, 'Future<void> load() async {', 'try {');
    expect(head.contains('warn = null'), isTrue, reason: '旧提示不能一直挂着');
    expect(head.contains('loading = !_hasLoaded'), isTrue,
        reason: '已有读数时刷新不退回骨架（骨架会清掉勾选与滚动位置）');
  });

  test('warn 横幅与其它页同一套样式', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(src.contains('statusTint(kStatusWarn)'), isTrue);
    expect(src.contains('warning_amber_rounded'), isTrue);
    // 横幅在列表顶部，且只在有提示时出现
    final body = _body(page, 'return ListView(', 'for (final b in _scopeBasics)');
    expect(body.contains('if (warn != null) _warnBanner()'), isTrue);
  });

  test('错误页仍可重试，且只在首屏失败时进入', () {
    final body = _body(page, 'Widget _body() {', 'Widget _warnBanner');
    expect(body.contains('LoadErrorView(message: err!, onRetry: load)'), isTrue);
    expect(body.contains('if (loading) return const LoadingView();'), isTrue);
  });
}
