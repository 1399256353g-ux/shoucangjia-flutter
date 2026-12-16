/// 0.9.611 第六百一十六轮：
///
/// 单元库「爬虫配置」页在刷新失败时会把整页已经读到的配置顶掉。
/// `load()` 的 catch 只写 `err`，而 `build` 是
/// `err != null ? 错误页 : loading ? 骨架 : 列表` —— `run()` 启动爬虫后
/// 600ms 触发的那次重载（唯一的运行时重载入口）一抖，脚本列表、同步间隔、
/// 同步源、运行记录全部消失，只剩「加载失败」+ 重试，用户刚点完运行就
/// 看不到任何状态。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / 作者挂载页的口径是
/// 「保留上次结果 + 顶部 warn 横幅」。本页对齐同一口径：已有读数只挂
/// `warn`，不清配置、不置 `err`；首屏失败仍走错误页。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shoucangjia/unit_crawler_page.dart';
import 'package:shoucangjia/unit_library.dart';

UnitLibrary _unit() => UnitLibrary(
      node: const LibNode(id: 'big-01', rel: '(1) A', name: '(1) A'),
      basics: const [],
      children: const [],
    );

Map<String, dynamic> _state() => {
      'ok': true,
      'path': '/root/(1) A',
      'crawler': {
        'enabled': false,
        'schedule': '04:10',
        'intervalMin': 0,
        'note': '',
        'script': 'sync.sh',
      },
      'scripts': [
        {'name': 'sync.sh', 'size': 12}
      ],
      'hasScript': true,
      'running': null,
    };

Widget _host(http.Client client) => MaterialApp(
      home: UnitCrawlerPage(
        unit: _unit(),
        base: 'http://nas:8090',
        headers: const {'Authorization': 'Basic ***'},
        client: client,
      ),
    );

void main() {
  testWidgets('启动爬虫后的重载失败保留已读到的配置，只在顶部挂警告条', (t) async {
    var configGets = 0;
    var runs = 0;
    final client = MockClient((req) async {
      if (req.url.path == '/api/settings') {
        return http.Response(jsonEncode({'collections': <dynamic>[]}), 200);
      }
      if (req.url.path == '/api/sync/logs') {
        return http.Response(
            jsonEncode({'ok': true, 'keptDays': 7, 'runs': <dynamic>[]}), 200);
      }
      if (req.url.path == '/api/unit/run-crawler') {
        runs++;
        return http.Response(
            jsonEncode({'ok': true, 'script': 'sync.sh', 'pid': 4242}), 200);
      }
      expect(req.url.path, '/api/unit/crawler');
      configGets++;
      if (configGets == 1) {
        return http.Response(jsonEncode(_state()), 200);
      }
      // 首屏之后一律失败：模拟「刚点完运行，重读配置时网络抖了」。
      return http.Response('boom', 500);
    });

    await t.pumpWidget(_host(client));
    await t.pumpAndSettle();

    // 首屏成功：脚本列表已渲染，还没有警告条。
    expect(find.textContaining('已配置脚本：sync.sh'), findsOneWidget);
    expect(find.text('（显示的是上次结果）'), findsNothing);

    // 点「运行」→ POST 成功，600ms 后自动重载 → GET 500。
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('unit-crawler-run')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const ValueKey('unit-crawler-run')));
    await t.pumpAndSettle();

    expect(runs, 1, reason: '运行按钮必须真的发出启动请求');
    expect(configGets, 2, reason: '启动后必须重读一次配置');
    // 点运行会把列表滚到底部去找按钮，量之前先滚回顶部，否则断言只看到尾部。
    // 页面列表现在有自己的 controller/PageStorageKey（不再走 primary）。
    // 这里断言的是**状态没被清掉**，不是「文字恰好可见」：列表按需挂载，
    // 滚到底部后顶部条目本就不在树里，用 skipOffstage:false 直接查保留状态。
    await t.pumpAndSettle();
    // 列表按需挂载：先确定性地回到顶部，再断言顶部状态仍在。
    final sc = t.state<ScrollableState>(find.byType(Scrollable).first);
    sc.position.jumpTo(0);
    await t.pumpAndSettle();
    // 旧结果仍在：脚本列表没有被整屏错误页替换。
    expect(find.textContaining('已配置脚本：sync.sh'), findsOneWidget,
        reason: '重载失败不得清掉已加载的脚本列表');
    expect(find.text('重试'), findsNothing,
        reason: '手里有上次结果时不应出现整页错误页的重试按钮');
    // 顶部一条 warn 横幅，措辞与其它页一致。
    expect(find.text('（显示的是上次结果）'), findsNothing,
        reason: '横幅是整句，不是单独这段后缀');
    expect(find.textContaining('（显示的是上次结果）'), findsOneWidget);
  });

  testWidgets('首屏失败仍走错误页（有重试按钮，无 warn 横幅）', (t) async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/settings') {
        return http.Response(jsonEncode({'collections': <dynamic>[]}), 200);
      }
      if (req.url.path == '/api/sync/logs') {
        return http.Response(
            jsonEncode({'ok': true, 'keptDays': 7, 'runs': <dynamic>[]}), 200);
      }
      return http.Response('boom', 500);
    });
    await t.pumpWidget(_host(client));
    await t.pumpAndSettle();

    expect(find.text('重试'), findsOneWidget);
    expect(find.textContaining('（显示的是上次结果）'), findsNothing,
        reason: '从没读到过读数时没有「上次结果」可显示');
  });
}
