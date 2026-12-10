/// 0.9.615 第六百二十轮：
///
/// 「同步日志」面板（`SyncLogPanel`，钉在单元库「爬虫配置」页里）刷新失败会把
/// 已经铺开的轮次列表整块换成「同步日志读取失败」。`load()` 一进来就
/// `loading = true`、出错只写 `err`，而 `build` 是
/// `loading ? 转圈 : err != null ? 失败行 : 列表` —— 右上角刷新键、设置保留
/// 天数后的重读、失败项重试后的重读（`_retry` 里 `await load()`）任一路径网络
/// 一抖，已展开的轮次、逐条明细、是否展开了全部日志全都消失，只剩一行错误。
///
/// 同项目 `LibraryPage` / 文件结构页 / 分类树页 / 作者挂载页的口径是
/// 「保留上次结果 + 顶部 warn 横幅」。本面板对齐同一口径：读到过日志后失败
/// 只挂 `warn`，不清 `log`、不置 `err`；首次读取失败仍是错误行 + 重试。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shoucangjia/sync_log_panel.dart';

Map<String, dynamic> _logs({String id = 'r-1'}) => {
      'ok': true,
      'keptDays': 7,
      'total': 1,
      'runs': [
        {
          'id': id,
          'at': 1795427100000,
          'ended': 1795427102400,
          'lib': 'douyin',
          'mode': 'quick',
          'ok': 3,
          'fail': 0,
          'deleted': 0,
          'ms': 2400,
          'running': false,
          'items': <dynamic>[],
        },
      ],
    };

Widget _host(http.Client client) => MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          SyncLogPanel(
            base: 'http://nas:8090',
            headers: const {'Authorization': 'Basic ***'},
            libId: 'douyin',
            client: client,
          ),
        ]),
      ),
    );

http.Response _ok(Map<String, dynamic> body) => http.Response(jsonEncode(body), 200,
    headers: const {'content-type': 'application/json; charset=utf-8'});

void main() {
  testWidgets('刷新失败：已铺开的轮次保留，只挂 warn 横幅；再成功则清掉', (t) async {
    var mode = 'ok'; // ok → fail → ok
    final client = MockClient((req) async {
      if (req.url.path != '/api/sync/logs') {
        return http.Response('not found', 404);
      }
      switch (mode) {
        case 'fail':
          return http.Response('boom', 500);
        default:
          return _ok(_logs());
      }
    });

    await t.pumpWidget(_host(client));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync-run-r-1')), findsOneWidget,
        reason: '首屏应当正常铺出轮次卡');
    expect(find.byKey(const ValueKey('sync-log-warn')), findsNothing);

    // 第一次刷新失败
    mode = 'fail';
    await t.tap(find.byKey(const ValueKey('sync-log-refresh')));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('sync-run-r-1')), findsOneWidget,
        reason: '刷新失败不得把已读到的轮次清掉');
    expect(find.byKey(const ValueKey('sync-log-warn')), findsOneWidget,
        reason: '失败要有顶部提示，否则用户以为日志被清了');
    expect(
        find.textContaining('（显示的是上次结果）'), findsOneWidget,
        reason: '要写明看到的是旧值');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('sync-log-warn')),
            matching: find.textContaining('同步日志读取失败')),
        findsOneWidget,
        reason: '错误原因要写在 warn 横幅里，而不是整块错误行');
    expect(find.text('重试'), findsNothing,
        reason: '已有读数时不该出现错误行的重试按钮');

    // 恢复后再刷新：warn 必须清掉
    mode = 'ok';
    await t.tap(find.byKey(const ValueKey('sync-log-refresh')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync-log-warn')), findsNothing,
        reason: '重试成功后上一次的警告条要消失');
    expect(find.byKey(const ValueKey('sync-run-r-1')), findsOneWidget);
  });

  testWidgets('首次读取失败：错误行 + 重试入口，没有 warn 横幅', (t) async {
    var fail = true;
    final client = MockClient((req) async {
      if (fail) return http.Response('boom', 500);
      return _ok(_logs(id: 'r-7'));
    });

    await t.pumpWidget(_host(client));
    await t.pumpAndSettle();

    expect(find.textContaining('同步日志读取失败：'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget,
        reason: '首次失败必须给重试入口');
    expect(find.byKey(const ValueKey('sync-log-warn')), findsNothing,
        reason: '手里没有旧数据时，warn 横幅没有意义');

    fail = false;
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('sync-run-r-7')), findsOneWidget);
    expect(find.textContaining('同步日志读取失败：'), findsNothing);
  });
}
