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

  test('筛选栏与列表同读本页 _filter（不得再读全局 authorFilter）', () {
    final p = page();
    final bar = _slice(p, 'AuthorFilterBar(');
    expect(bar.length, greaterThan(10));
    // owner 2026-12-13：「筛选两字后面常驻一个 6」——栏读全局 notifier、
    // 列表读 _filter 时，列表没筛按钮却显示别处的条件数，且清空清不掉。
    expect(bar.contains('authorFilter.value'), isFalse);
    expect(bar.contains('valueListenable: authorFilter'), isFalse);
    expect(bar.contains('filter: _filter,'), isTrue);
    expect(bar.contains('summary: _filter.isActive'), isTrue);
    expect(p.contains('ValueListenableBuilder<AuthorFilterState>('), isFalse);
  });

  // owner 2026-12-10：筛选状态改为**每页独立**（不再共用全局 authorFilter），
  // 因此不再挂全局监听；本页持有自己的 `_filter`。
  test('筛选状态按页独立，不再挂全局监听', () {
    final p = _code('lib/main.dart');
    expect(p.contains('AuthorFilterState _filter'), isTrue);
    expect(p.contains('authorFilter.addListener('), isFalse,
        reason: '共用全局筛选会让一处改动全页联动');
    expect(p.contains('authorFilter.removeListener('), isFalse);
  });

  // owner 2026-12-10：全局监听已移除，筛选状态按页独立；应用筛选后由
  // 本页 setState 重建即可，重排仍只由 `_applyOrder` 一处完成。
  test('应用筛选后走 setState，重排仍只有 _applyOrder', () {
    final p = _code('lib/main.dart');
    expect(p.contains('setState(() => _filter = res)'), isTrue);
    expect(p.contains('void _applyOrder('), isTrue);
  });
}
