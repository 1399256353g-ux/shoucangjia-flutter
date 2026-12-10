/// 0.9.612 第六百一十七轮：
///
/// 「文件结构」页（`FolderStructurePage`，节点文件夹设置）刷新失败会把
/// 已经读到的目录树整屏顶掉。`_load()` 的 catch 只写 `err`，而 `body` 是
/// `loading ? 骨架 : err != null ? 错误页 : 列表` —— 点右上角刷新、或切服务器
/// 后重读时网络一抖，已展开的分组、几层目录、正在勾的节点全部消失，只剩
/// 「加载失败」+ 重试。
///
/// 同项目 `LibraryPage` / `LibraryRankPage` / 作者挂载页 / 爬虫配置页的口径是
/// 「保留上次结果 + 顶部 warn 横幅」。本页对齐同一口径：已有读数只挂
/// `warn`，不清目录树、不置 `err`；首屏失败仍走错误页。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/folder_structure_page.dart';

Map<String, dynamic> _folders() => {
      'ok': true,
      'root': '/vol1/M1',
      'top': {'name': 'M1', 'rel': ''},
      'folders': [
        {
          'rel': 'M1/A',
          'name': 'A',
          'depth': 1,
          'authors': 0,
          'dirs': [
            {'rel': 'M1/A/B', 'name': 'B', 'depth': 2, 'authors': 0},
          ],
        },
      ],
    };

Widget _host(http.Client client) => MaterialApp(
      home: FolderStructurePage(
        sources: [
          FolderSource(
            id: 's1',
            label: 'NAS',
            base: 'http://nas:8090',
            headersOf: () => const {'Authorization': 'Basic ***'},
          ),
        ],
        client: client,
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('刷新失败保留已读到的目录树，只在顶部挂警告条', (t) async {
    var folderGets = 0;
    final client = MockClient((req) async {
      if (req.url.path == '/api/libraries.json') {
        return http.Response(jsonEncode({'basicLibraries': <dynamic>[]}), 200);
      }
      if (req.url.path == '/api/nodes') {
        return http.Response(jsonEncode({'ok': true, 'nodes': <String>[]}), 200);
      }
      expect(req.url.path, '/api/folders');
      folderGets++;
      if (folderGets == 1) {
        return http.Response(jsonEncode(_folders()), 200);
      }
      // 首屏之后一律失败：模拟「点刷新时网络抖了」。
      return http.Response('boom', 500);
    });

    await t.pumpWidget(_host(client));
    await t.pumpAndSettle();
    expect(find.text('A'), findsWidgets, reason: '首屏应读到媒体库分组');
    expect(find.text('顶级单元库：M1'), findsOneWidget);

    await t.tap(find.byIcon(Icons.refresh));
    await t.pumpAndSettle();

    // 已有读数：失败只挂 warn，目录树仍在，不出现整页错误页。
    expect(find.textContaining('（显示的是上次结果）'), findsOneWidget);
    expect(find.text('A'), findsWidgets, reason: '刷新失败不得清掉目录树');
    expect(find.textContaining('加载失败'), findsNothing,
        reason: '已有读数时不该退回整页错误页');
    expect(find.widgetWithText(FilledButton, '重试'), findsNothing);
  });

  testWidgets('首屏失败仍走错误页且可重试', (t) async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/libraries.json') {
        return http.Response(jsonEncode({'basicLibraries': <dynamic>[]}), 200);
      }
      return http.Response('boom', 500);
    });

    await t.pumpWidget(_host(client));
    await t.pumpAndSettle();

    expect(find.textContaining('加载失败'), findsOneWidget);
    expect(find.textContaining('（显示的是上次结果）'), findsNothing);
  });
}
