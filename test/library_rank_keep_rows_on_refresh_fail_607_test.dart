import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.602 第六百零七轮：
///
/// 各库排行页 `LibraryRankPage` 刷新失败会把已加载榜单整屏顶掉。
/// `load()` 的 catch 只写 `err`，而 `build` 是
/// `loading ? 转圈 : err != null ? 错误页 : 列表` —— 已有 `rows` 时点顶部刷新
/// 或切周期，网络一抖列表连同滚动位置一起消失，只剩「加载失败」。
///
/// 同项目 `LibraryPage` 的口径是「保留上次结果 + 顶部 warn 横幅」
/// （`main.dart` 里 `warn = '...（显示的是上次结果）'`）。本页对齐同一口径：
/// 有 rows 只挂 `warn`，不清 rows、不置 err；空列表才走错误页。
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
  final page = _body(main, 'class _LibraryRankPageState',
      'class AuthorGridCard');

  test('失败分支：有上次结果只挂 warn，不清列表', () {
    final catchBlock = _body(page, '} catch (e) {', 'void _setPeriod');
    expect(catchBlock.contains('if (rows.isNotEmpty)'), isTrue,
        reason: '失败时必须先区分「手里还有没有榜单」');
    expect(catchBlock.contains('（显示的是上次结果）'), isTrue,
        reason: '与 LibraryPage 同一句提示，用户才知道看到的是旧数据');
    // rows 不得在失败分支被清空
    expect(catchBlock.contains('rows = []'), isFalse);
    expect(catchBlock.contains('rows.clear()'), isFalse);
  });

  test('错误页只在没有行时出现', () {
    expect(page.contains('err != null && rows.isEmpty'), isTrue);
    expect(page.contains('loading && rows.isEmpty'), isTrue);
  });

  test('warn 横幅与其它页同一套样式，成功刷新后清掉', () {
    expect(page.contains('String? warn;'), isTrue);
    expect(page.contains('statusTint(kStatusWarn)'), isTrue);
    expect(page.contains('kStatusWarn'), isTrue);
    // load 开头清 warn：上次的旧提示不能一直挂着
    final loadHead = _body(page, 'Future<void> load() async {', 'try {');
    expect(loadHead.contains('warn = null'), isTrue);
  });
}
