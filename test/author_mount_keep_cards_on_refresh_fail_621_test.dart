/// 0.9.616 第六百二十一轮：
///
/// 「作者挂载」面板（`showAuthorMountSheet`，作者卡上的合并/拆分入口）刷新失败
/// 会把已经铺开的合并卡整块换成一行「读取失败」+ 重试。`load()` 一进来就
/// `loading = true`、出错只写 `err`，而 `_body` 是
/// `loading ? 骨架 : err != null ? 错误行 : 列表`——保存成员后的重读
/// （`_send` 末尾 `await load()`，本面板唯一的运行时重读入口）网络一抖，
/// 每个单元库的合并卡、勾选状态、头像卡全部消失，而服务端的分组其实没变。
///
/// 同项目其它页（文件结构页 / 分类树页 / 爬虫配置页 / 同步日志面板）的口径是
/// 「保留上次结果 + 顶部 warn 横幅」。本面板对齐同一口径：读到过挂载结果后
/// 失败只挂 `warn`，不清 `mounts`/`cards`、不置 `err`；首次失败仍是错误行 +
/// 重试。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shoucangjia/author_mount_sheet.dart';

void main() {
  const base = 'http://nas.test:8090';
  const name = '合成作者';

  http.Response ok(Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

  final mountsBody = {
    'name': name,
    'items': [
      {'lib': 'libA', 'libName': 'A库', 'authorDir': 'A', 'unitRel': 'u1'},
      {'lib': 'libB', 'libName': 'B库', 'authorDir': 'B', 'unitRel': 'u1'},
    ],
    'groups': const [],
  };

  Widget host(http.Client client) => MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showAuthorMountSheet(
                  context: c,
                  base: base,
                  authorName: name,
                  headers: const {'Authorization': 'Basic ***'},
                  unitRel: 'u1',
                  client: client,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

  testWidgets('保存后的重读失败：已铺开的合并卡保留，只挂 warn；再成功则清掉',
      (t) async {
    var failMounts = false;
    final client = MockClient((req) async {
      final p = req.url.path;
      if (p == '/api/author/mounts') {
        if (failMounts) return http.Response('boom', 500);
        return ok(mountsBody);
      }
      if (p == '/api/unit-author-groups.json' && req.method == 'POST') {
        return ok({'ok': true});
      }
      if (p == '/api/unit/authors.json') {
        return ok({
          'items': const [],
          'groups': const [],
          'cards': const [],
        });
      }
      if (p == '/api/authors.json') {
        return ok({'authors': const {}});
      }
      if (p == '/api/folders') {
        return ok({
          'root': '',
          'top': {'name': 'A库', 'rel': ''},
          'folders': const [],
        });
      }
      return http.Response('not found', 404);
    });

    await t.pumpWidget(host(client));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();

    // 首屏：两个单元的合并卡都铺出来了（勾选框按库逐个渲染）。
    expect(find.byKey(const ValueKey('ams-member-u1-libA')), findsOneWidget);
    expect(find.byKey(const ValueKey('ams-member-u1-libB')), findsOneWidget);
    expect(find.byKey(const ValueKey('ams-warn')), findsNothing);

    // 勾一个成员 → 保存（`_send` 成功后 `await load()`），这次重读失败。
    failMounts = true;
    await t.tap(find.byKey(const ValueKey('ams-member-u1-libB')));
    await t.pump();
    final save = find.byKey(const ValueKey('ams-save-u1'));
    expect(save, findsOneWidget);
    await t.tap(save);
    await t.pumpAndSettle();

    // 合并卡还在、勾选没被清掉；warn 出现并写明「显示的是上次结果」；
    // 不退回整块错误行。
    expect(find.byKey(const ValueKey('ams-member-u1-libA')), findsOneWidget);
    expect(find.byKey(const ValueKey('ams-member-u1-libB')), findsOneWidget);
    expect(find.byKey(const ValueKey('ams-warn')), findsOneWidget);
    expect(find.textContaining('显示的是上次结果'), findsOneWidget);
    expect(find.text('重试'), findsNothing);

    // 恢复后再改一次成员并保存：warn 消失。
    failMounts = false;
    await t.tap(find.byKey(const ValueKey('ams-member-u1-libA')));
    await t.pump();
    final save2 = find.byKey(const ValueKey('ams-save-u1'));
    expect(save2, findsOneWidget);
    await t.tap(save2);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ams-warn')), findsNothing);
  });

  testWidgets('首次读取就失败：仍是错误行 + 重试，不出现 warn', (t) async {
    final client = MockClient((req) async {
      return http.Response('boom', 500);
    });

    await t.pumpWidget(host(client));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('ams-warn')), findsNothing);
    expect(find.text('重试'), findsOneWidget);
  });
}
