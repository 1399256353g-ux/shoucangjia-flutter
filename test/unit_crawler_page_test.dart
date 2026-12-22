import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shoucangjia/unit_crawler_page.dart';
import 'package:shoucangjia/unit_library.dart';

UnitLibrary unit() => UnitLibrary(
      node: const LibNode(id: 'big-01', rel: '(1) A', name: '(1) A'),
      basics: const [],
      children: const [],
    );

Map<String, dynamic> state({List<Map<String, dynamic>> scripts = const []}) => {
      'ok': true,
      'path': '/root/(1) A',
      'crawler': {
        'enabled': false,
        'schedule': '04:10',
        'intervalMin': 0,
        'note': '',
        'script': 'sync.sh',
      },
      'scripts': scripts,
      'hasScript': scripts.any((s) => s['name'] == 'sync.sh'),
      'running': null,
    };

Widget host(http.Client client) => MaterialApp(
      home: UnitCrawlerPage(
        unit: unit(),
        base: 'http://192.168.2.4:8091',
        headers: const {'Authorization': 'Basic x'},
        client: client,
      ),
    );

void main() {
  testWidgets('重复脚本只显示一项，重置失败保留表单，成功清空备注并保持滚动', (t) async {
    var posts = 0;
    var logs = 0;
    final client = MockClient((req) async {
      if (req.url.path == '/api/sync/logs') {
        logs++;
        return http.Response(jsonEncode({'ok': true, 'runs': []}), 200);
      }
      if (req.method == 'POST') {
        posts++;
        final body = jsonDecode(req.body) as Map;
        expect(body['note'], '');
        expect(body['enabled'], isFalse);
        return http.Response(jsonEncode({'ok': posts > 1}), posts == 1 ? 500 : 200);
      }
      final data = state(scripts: [
        {'name': 'sync.sh', 'size': 1},
        {'name': 'sync.sh', 'size': 2},
      ]);
      (data['crawler'] as Map)['note'] = '1';
      return http.Response(jsonEncode(data), 200);
    });
    await t.pumpWidget(host(client));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final reset = find.byKey(const ValueKey('unit-crawler-reset-defaults'));
    await t.ensureVisible(reset);
    await t.pumpAndSettle();
    await t.tap(reset);
    await t.pumpAndSettle();
    expect(find.text('已恢复默认同步设置'), findsNothing);
    expect(t.widget<EditableText>(find.byType(EditableText)).controller.text, '1');
    ScaffoldMessenger.of(t.element(reset)).removeCurrentSnackBar();
    await t.pumpAndSettle();
    await t.tap(reset);
    await t.pumpAndSettle();
    expect(posts, 2);
    expect(logs, 1);
    expect(t.widget<EditableText>(find.byType(EditableText)).controller.text, isEmpty);
    final scroll = t.widget<SingleChildScrollView>(
        find.byKey(const PageStorageKey('unit-crawler-scroll')));
    expect(scroll.controller!.offset, greaterThan(0));
  });

  testWidgets('无脚本时同步设置置灰并说明不支持（不再出现内部代号）', (t) async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/settings') {
        return http.Response(jsonEncode({'collections': <dynamic>[]}), 200);
      }
      if (req.url.path == '/api/sync/logs') {
        return http.Response(
            jsonEncode({'ok': true, 'keptDays': 7, 'runs': <dynamic>[]}), 200);
      }
      expect(req.url.path, '/api/unit/crawler');
      expect(req.url.queryParameters['unit'], 'big-01');
      expect(req.url.queryParameters['rel'], '(1) A');
      return http.Response(jsonEncode(state()), 200);
    });
    await t.pumpWidget(host(client));
    await t.pumpAndSettle();

    // owner 2026-11-27：「无爬虫脚本提示后面的 J17 字样是什么意思，不会是以前
    // 的项目代号吧，不要使用出现这种不名所以让用户迷惑的文字描述」。
    // 内部代号已从界面文案里清除，改成用户能懂的一句话。
    expect(find.textContaining('J17'), findsNothing,
        reason: '界面不得出现内部代号');
    expect(find.textContaining('不支持同步设置'), findsOneWidget);
    expect(find.byKey(const ValueKey('unit-crawler-script')), findsNothing);
    final sw = t.widget<SwitchListTile>(
        find.byKey(const ValueKey('unit-crawler-enabled')));
    expect(sw.onChanged, isNull);
    // owner 2026-11-25：页面在日志面板里加了「设置保留天数」一行，固定滚动
    // -400 不再够用（运行按钮被推到折叠线以下）。改为滚动到可见，
    // 不依赖具体像素——这类断言本来就不该绑定布局高度。
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('unit-crawler-run')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    final run = t.widget<FilledButton>(
        find.byKey(const ValueKey('unit-crawler-run')));
    expect(run.onPressed, isNull);
  });

  testWidgets('有脚本时可保存并选择脚本', (t) async {
    var posts = 0;
    final client = MockClient((req) async {
      if (req.url.path == '/api/settings') {
        return http.Response(jsonEncode({'collections': <dynamic>[]}), 200);
      }
      if (req.url.path == '/api/sync/logs') {
        return http.Response(
            jsonEncode({'ok': true, 'keptDays': 7, 'runs': <dynamic>[]}), 200);
      }
      expect(req.url.path, '/api/unit/crawler');
      if (req.method == 'POST') {
        posts++;
        return http.Response(jsonEncode(state(scripts: [
          {'name': 'sync.sh', 'size': 12}
        ])), 200);
      }
      return http.Response(
          jsonEncode(state(scripts: [
            {'name': 'sync.sh', 'size': 12}
          ])),
          200);
    });
    await t.pumpWidget(host(client));
    await t.pumpAndSettle();

    expect(find.textContaining('已配置脚本：sync.sh'), findsOneWidget);
    final sw = t.widget<SwitchListTile>(
        find.byKey(const ValueKey('unit-crawler-enabled')));
    expect(sw.onChanged, isNotNull);
    await t.tap(find.byKey(const ValueKey('unit-crawler-enabled')));
    await t.pumpAndSettle();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(posts, 1);
    expect(find.text('单元库爬虫配置已保存'), findsOneWidget);
  });
}
