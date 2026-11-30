import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_grid.dart';
import 'package:shoucangjia/author_index.dart';

/// 0.9.415 · 旧队列：作者总览是**唯一**不挂首字母索引的作者网格。
///
/// 拼音首字母与右侧竖排索引早就做完了，但只接在基础库页作者网格上：
/// 作者总览（列全部作者的主页）按播放量降序排、没有索引条。于是同一个作者
/// 在基础库页能「按 A–Z 找」，回到总览反而只能往下翻。
///
/// 接索引条不是「再画一个控件」——它带来两条**必须同时成立**的约束：
///  1. 排序必须按名字（`compareAuthorNames`：先拼音首字母，再原串）。数字排序下
///     同一字母的作者散落全表，`authorGroupStarts` 记的是**第一次出现**的下标，
///     点 A 滚到的那一格后面紧接着就是别的字母。
///  2. 索引条出现时网格右侧必须让出那 28dp（`authorGridPagePadding`），否则
///     最后一列被条带压住、点击被抢。
void main() {
  final mainSrc = File('lib/main.dart').readAsStringSync();
  final gridSrc = File('lib/author_grid.dart').readAsStringSync();
  final indexSrc = File('lib/author_index.dart').readAsStringSync();
  // 0.9.434：Windows 证运行器 checkout 出 CRLF，源码文本断言一律先归一到 LF——
  // 与 other 契约测试（single_source_49 的 _code）同一口径，避免平台差异假失败。
  final basicSrc = File('lib/basic_lib_page.dart')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');

  String window(String src, String marker, [int n = 1800]) {
    final i = src.indexOf(marker);
    expect(i, greaterThanOrEqualTo(0), reason: '找不到 ' + marker);
    final end = i + n < src.length ? i + n : src.length;
    return src.substring(i, end);
  }

  test('byName 排序只按名字：字母顺序跟着索引顺序', () {
    final items = ['曾小明', 'Aaron', '海安幼儿园', '张三', '123号'];
    final out = sortAuthorEntries<String>(
      items,
      metric: (_) => 0,
      works: (_) => 0,
      name: (s) => s,
      byName: true,
    );
    expect(authorIndexLetters(out), ['A', 'H', 'Z', '#'],
        reason: 'A→H→Z→#，与 authorIndexOrder 一致');
    for (var i = 1; i < out.length; i++) {
      final prev = authorIndexRank(authorIndexLetter(out[i - 1]));
      final cur = authorIndexRank(authorIndexLetter(out[i]));
      expect(cur >= prev, isTrue, reason: '字母顺序不得回退');
    }
    final byPlays = sortAuthorEntries<String>(
      ['曾小明', 'Aaron'],
      metric: (s) => s == 'Aaron' ? 10 : 99,
      works: (_) => 0,
      name: (s) => s,
    );
    expect(byPlays.first, '曾小明');
  });

  test('作者总览按名字排序并挂上索引条', () {
    final apply = window(mainSrc, 'void _applyOrder({bool resetShown = true})');
    expect(apply.contains('byName: true'), isTrue,
        reason: '有索引条的页面只能按名字排');
    expect(mainSrc.contains("keyPrefix: 'author-page-index-'"), isTrue);
    expect(mainSrc.contains('authorIndexBarVisible(letters)'), isTrue);
    expect(mainSrc.contains('authorGridPagePadding('), isTrue,
        reason: '网格内边距必须按索引条是否可见分档');
    final jump = window(mainSrc, 'void _jumpToLetter(');
    expect(jump.contains('authorGridOffsetForIndex'), isTrue);
    // 0.9.416：跳转偏移里的右内边距必须与网格同一档，不能再写死 true——
    // 写死时无索引条的小作者集也按「有 28dp 条带」算，滚到的行偏右一档。
    expect(jump.contains('authorGridPadRight(hasIndexBar: hasIndexBar)'),
        isTrue,
        reason: '跳转偏移的右内边距必须来自同一分档参数');
    expect(mainSrc.contains('authorGridPadRight(hasIndexBar: true)'), isFalse,
        reason: '右内边距分档只能有一个口子');
    expect(
        mainSrc.contains(
            'l, starts, cons.maxWidth, hasIndexBar)'),
        isTrue,
        reason: '索引条回调把可见性传进跳转');
    final sig = mainSrc.substring(
        mainSrc.indexOf('void _jumpToLetter('),
        mainSrc.indexOf('void _jumpToLetter(') + 120);
    expect(sig.contains('bool hasIndexBar'), isTrue);
  });

  test('基础库页也把同一个 hasIndexBar 传进索引条跳转（不再写死 true）', () {
    // 0.9.433：基础库页的 `_authorIndexBar` 此前把跳转的可见性写死 true——
    // 与作者总览 0.9.416 已修的那一处同源。条带只在可见时挂载，行为本就对，
    // 但口径没共用；这里钉住「条带构造参数带 hasIndexBar、跳转读它、调用点传它」。
    final bar = window(basicSrc, 'Widget _authorIndexBar(');
    expect(bar.contains('bool hasIndexBar'), isTrue,
        reason: '条带构造必须接收可见性参数');
    expect(bar.contains('viewportWidth, hasIndexBar)'), isTrue,
        reason: '跳转要读到条带传入的可见性，不能写死 true');
    expect(basicSrc.contains('_jumpToAuthorLetter(l, starts, viewportWidth, true)'),
        isFalse, reason: '写死 true 的口子只能有一个');
    expect(basicSrc.contains('_authorIndexBar(\n'), isTrue);
    expect(basicSrc.contains('letters, starts, cons.maxWidth, hasIndexBar)'),
        isTrue, reason: '挂载点把同一 hasIndexBar 传给条带');
  });

  test('内边距分档与既有常量同源', () {
    expect(indexSrc.contains('EdgeInsets authorGridPagePadding('), isTrue);
    expect(indexSrc.contains('authorGridPadRight(hasIndexBar: hasIndexBar)'),
        isTrue);
    expect(indexSrc.contains('kAuthorGridPagePadding'), isTrue,
        reason: '骨架屏仍用无索引条那一档');
    expect(
        gridSrc.contains("import 'author_index.dart' show compareAuthorNames"),
        isTrue);
  });
}
