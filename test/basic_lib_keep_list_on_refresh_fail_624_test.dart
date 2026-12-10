/// 第 624 批契约：基础库页刷新失败不得把已读到的作品/作者整屏顶掉。
///
/// 本页有两个运行期重读入口：
///  1. 别的页重建本库索引后 `LibDataRevision.bump` → `_loadWorks(reset: true)`；
///  2. 从别的页返回 / 挂载分组变化 → `_loadAuthors()`。
///
/// 此前 `_loadWorks(reset: true)` 在发请求**之前**就把 `works/total/_lastBatch`
/// 清空，`_loadAuthors` 失败只写 `err`，而两个视图是「空列表 → 一行错误文字」
/// 且没有重试按钮。网络一抖整页只剩「读取失败」，服务端数据其实没变，
/// 用户只能退出页面再进来。
///
/// 口径与 `LibraryPage` / `CategoryTreePage` / `UnitCrawlerPage` / 同步源页一致：
/// 首屏失败走错误页 + 重试；手里已有读数时只挂 warn「（显示的是上次结果）」。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _src() => File('lib/basic_lib_page.dart').readAsStringSync();

/// 去掉注释行，避免文档里提到旧写法时误判。
String _code() => _src()
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('重置式加载：不再先清列表', () {
    test('reset 分支不再提前清空 works/total/_lastBatch', () {
      final s = _code();
      final resetBlock = _slice(s, 'if (reset) {', '} else {');
      expect(resetBlock.contains('works = [];'), isFalse,
          reason: '请求之前清空列表，失败时整页就被顶成空白/错误');
      expect(resetBlock.contains('total = 0;'), isFalse);
      expect(resetBlock.contains('_lastBatch = 0;'), isFalse);
    });

    test('已有读数时重读不置 loading', () {
      expect(_code().contains('loadingWorks = !_hasLoadedWorks;'), isTrue);
      expect(_code().contains('if (!_hasLoadedAuthors) loadingAuthors = true;'),
          isTrue);
    });

    test('成功后整批替换并记下已读到', () {
      final s = _code();
      expect(s.contains('_hasLoadedWorks = true;'), isTrue);
      expect(s.contains('_hasLoadedAuthors = true;'), isTrue);
    });
  });

  group('失败分支：首屏错误页 / 有读数只挂 warn', () {
    test('作品失败分支按 _hasLoadedWorks 分流', () {
      final s = _src();
      final block = _slice(s, 'Future<void> _loadWorks({bool reset = false}) async {',
          '  /// 作者卡最底一行');
      expect(block.contains('_hasLoadedWorks'), isTrue);
      expect(block.contains('_warnWorks'), isTrue);
      expect(block.contains('显示的是上次结果'), isTrue);
    });

    test('作者失败分支按 _hasLoadedAuthors 分流', () {
      final s = _src();
      final block = _slice(s, 'Future<void> _loadAuthors() async {',
          '  /// 搜索词或作者源列表变化');
      expect(block.contains('_hasLoadedAuthors'), isTrue);
      expect(block.contains('_warnAuthors'), isTrue);
      expect(block.contains('显示的是上次结果'), isTrue);
    });

    test('成功分支清 err，重读开始清本维 warn', () {
      final s = _code();
      expect(s.contains('_warnWorks = null;'), isTrue);
      expect(s.contains('_warnAuthors = null;'), isTrue);
      expect(s.contains('err = null;'), isTrue);
    });
  });

  group('视图：错误页可重试、warn 横幅同源', () {
    test('首屏失败走 LoadErrorView 且带重试', () {
      final s = _code();
      expect(s.contains('LoadErrorView.loadFailed(err!, onRetry: _loadAuthors)'),
          isTrue);
      expect(
          s.contains(
              'LoadErrorView.loadFailed(err!, onRetry: () => _loadWorks(reset: true))'),
          isTrue);
    });

    test('warn 横幅走 statusTint(kStatusWarn) + 11px 橙字', () {
      final s = _src();
      final banner =
          _slice(s, 'Widget _warnBanner(String msg)', '  Widget _manageBar()');
      expect(banner.contains('statusTint(kStatusWarn)'), isTrue);
      expect(banner.contains('kStatusWarn'), isTrue);
      expect(banner.contains('fontSize: 11'), isTrue);
    });

    test('两个视图各自只读自己那一维的 warn', () {
      final s = _code();
      expect(s.contains('if (_warnWorks != null) _warnBanner(_warnWorks!)'),
          isTrue);
      expect(s.contains('if (_warnAuthors != null) _warnBanner(_warnAuthors!)'),
          isTrue);
    });
  });
}

/// 取 [start] 之后到 [end] 之前的一段源码。
String _slice(String s, String start, String end) {
  final i = s.indexOf(start);
  expect(i, greaterThanOrEqualTo(0), reason: '找不到起止标记：$start');
  final j = s.indexOf(end, i);
  expect(j, greaterThan(i), reason: '找不到结束标记：$end');
  return s.substring(i, j);
}
