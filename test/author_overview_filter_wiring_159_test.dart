// 第一百五十九批（0.9.422）契约：作者总览的筛选入口「挂上去」≠「生效」。
//
// 为什么值得一条契约：界面看起来完全正常——筛选按钮在、能打开面板、能选条件。
// 坏的是回调：页面要挂两个 authorFilter 监听器（重排列表 / 重建可见性），
// 而 `ValueListenableBuilder` 和 widget 自己的 `filter:` 参数都只用一个回调槽。
// 谁后挂谁赢，先挂的那份静默失效，测试里逐条断言源码的接线形态。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String p) => File(p).readAsStringSync().replaceAll('\r\n', '\n');

/// 从 `start` 起按括号配对截出该调用/声明体（这些片段里没有括号字符串）。
String _slice(String src, String start,
    [String open = '(', String close = ')']) {
  final i = src.indexOf(start);
  if (i < 0) throw StateError('找不到 $start');
  var d = 0;
  for (var j = i; j < src.length; j++) {
    final c = src[j];
    if (c == open) d++;
    if (c == close) {
      d--;
      if (d == 0) return src.substring(i, j + 1);
    }
  }
  throw StateError('括号不配对：$start');
}

void main() {
  final main = _code('lib/main.dart');

  /// 作者总览页源码：从 `class _AuthorGridPageState` 到下一个顶层 class。
  /// 切片失败就是页面改名/搬家了——让测试直接炸，而不是静默放过。
  String page() {
    final start = main.indexOf('class _AuthorGridPageState');
    if (start < 0) throw StateError('作者总览页改名了？');
    final end = main.indexOf('\n// G12：图片加载失败占位', start);
    if (end < 0) throw StateError('作者总览页尾部锚点没了？');
    return main.substring(start, end);
  }

  test('筛选栏不得再读 authorFilter.value（那是第二个回调槽）', () {
    final p = page();
    final bar = _slice(p, 'AuthorFilterBar(');
    expect(bar.length, greaterThan(10));
    expect(bar.contains('authorFilter.value'), isFalse,
        reason: '总览的筛选栏必须接 ValueListenableBuilder 的 f；'
            '直接读 value 会把页面自己的 removeListener 顶掉');
    expect(bar.contains('filter: f,'), isTrue);
    expect(bar.contains('summary: f.isActive'), isTrue);
    expect(p.contains('ValueListenableBuilder<AuthorFilterState>('), isTrue);
  });

  test('两个监听器都显式挂上、也都在 dispose 里摘掉', () {
    final p = page();
    for (final fn in ['_onSharedFilter', '_rebuildForFilter']) {
      expect(p.contains('authorFilter.addListener($fn)'), isTrue,
          reason: '缺少 $fn 的挂载点（或没在 initState 里挂）');
      expect(p.contains('authorFilter.removeListener($fn)'), isTrue,
          reason: '$fn 没被摘掉就是泄漏');
    }
    expect('authorFilter.addListener('.allMatches(p).length, 2);
    expect('authorFilter.removeListener('.allMatches(p).length, 2);
  });

  test('重建走 setState，且不重排（重排只由 _onSharedFilter 一次完成）', () {
    final fn = _slice(page(), 'void _rebuildForFilter()', '{', '}');
    expect(fn.contains('setState('), isTrue);
    expect(fn.contains('_applyOrder'), isFalse,
        reason: '两次重排会在筛选瞬间把分页扩两次');
  });
}
