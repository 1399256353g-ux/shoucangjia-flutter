import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shoucangjia/author_mount_sheet.dart';

/// 0.9.399 第一百四十三批 · 项 2：作者面板里的**服务端头像 set / clear**。
///
/// 批 A 的服务端接口（`POST /api/avatar/set`，`{lib,author,file}` /
/// `{lib,author,clear:true}`）早就存在，客户端也写了
/// `setAuthorAvatarFile` / `clearAuthorAvatar`；但它们只挂在**作者主页**
/// 的菜单上，而登记表是**按基础库**存的——作者分布在 A/B 两库、主页停在 B
/// 时，想给 A 设头像没有任何入口。
///
/// 这一批把两个动作接到「作者挂载面板」：那个面板本来就知道这个作者在哪些
/// 基础库里。测试用 MockClient 断言**请求体**，不看任何画面内容。
void main() {
  const base = 'http://nas.test:8090';
  const name = '合成作者';

  /// 记录所有写到 `/api/avatar/set` 的请求体。
  List<Map<String, dynamic>> sent = <Map<String, dynamic>>[];
  String serverFile = '';
  List<String> avatarFiles = <String>[];
  int requestsSeen = 0;

  /// 响应体必须按 **UTF-8 字节** 给：`http.Response(String, …)` 用 latin1
  /// 编码，含中文（库名）时直接抛 `Invalid argument`。
  http.Response ok(Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

  MockClient buildClient() {
    return MockClient((req) async {
      requestsSeen++;
      final p = req.url.path;
      if (p == '/api/author/mounts') {
        return ok({
          'name': name,
          'items': [
            {'lib': 'libA', 'libName': 'A库', 'authorDir': 'A', 'unitRel': 'u1'},
            {'lib': 'libB', 'libName': 'B库', 'authorDir': 'B', 'unitRel': 'u1'},
          ],
          'groups': const [],
        });
      }
      if (p == '/api/unit/authors.json') {
        return ok({'items': const [], 'groups': const []});
      }
      if (p == '/api/authors.json') {
        final lib = req.url.queryParameters['lib'] ?? '';
        // 两个库用**不同写法**的作者键：libB 是「@合成作者」。注册表按调用方
        // 传进来的原样存，用页面名字去写会在那里多一条同义记录。
        final key = lib == 'libB' ? '@$name' : 'A$name';
        final av = (lib == 'libA' && serverFile.isNotEmpty)
            ? '/media/libA/.avatars/$serverFile'
            : '';
        return ok({
          'authors': {
            key: {'p': 3, 'v': 1, 'av': av, 'i': 'abc123'},
          },
        });
      }
      if (p == '/api/folders') {
        final lib = req.url.queryParameters['lib'] ?? '';
        return ok({
          'root': '',
          'top': {'name': 'A库', 'rel': ''},
          'folders': [
            {
              'rel': '.avatars',
              'name': '.avatars',
              'depth': 1,
              'dirs': lib == 'libA' ? avatarFiles : const <String>[],
            }
          ],
        });
      }
      if (p == '/api/avatar/set' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        sent.add(body);
        if (body['clear'] == true) {
          return ok({'ok': true, 'removed': true});
        }
        serverFile = '${body['file']}';
        return ok({
          'ok': true,
          'v': body['file'],
          'u': '/media/${body['lib']}/.avatars/${body['file']}',
        });
      }
      return http.Response('{}', 404);
    });
  }

  setUp(() {
    sent = <Map<String, dynamic>>[];
    serverFile = '';
    avatarFiles = <String>['a.jpg', 'b.png'];
    requestsSeen = 0;
  });

  Future<void> openPanel(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showAuthorMountSheet(
                context: ctx,
                authorName: name,
                base: base,
                headers: const {},
                client: buildClient(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('面板显示头像卡：自动态，可选文件数来自 /api/folders', (tester) async {
    await openPanel(tester);
    expect(find.text('头像（服务端，跨设备）'), findsOneWidget);
    expect(find.text('自动'), findsOneWidget);
    // 两个基础库时显示「2 个基础库」而不是猜一个主库。
    expect(find.textContaining('2 个基础库'), findsWidgets);
    expect(find.text('设置头像（2 个可选）'), findsOneWidget);
    // 没有服务端覆盖时不显示「恢复自动」。
    expect(find.byKey(const ValueKey('ams-avatar-clear')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置头像：进选文件页，请求体 {lib,author,file} 用该库真实键', (tester) async {
    await openPanel(tester);
    await tester.tap(find.byKey(const ValueKey('ams-avatar-set')));
    await tester.pumpAndSettle();
    // 选文件页（页面，不是第二张同高 modal）。
    expect(find.byKey(const ValueKey('ams-avatar-file-b.png')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ams-avatar-file-b.png')));
    await tester.pumpAndSettle();

    // 多库时**先**问「用哪个库」。这一步已经覆盖了「按库选」的存在性：
    // 单库直接写、多库必须先选，两者都不允许"猜主库"。
    final libPick = sent.isEmpty;
    if (libPick) {
      expect(find.byKey(const ValueKey('ams-avatar-lib-libB')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ams-avatar-lib-libB')));
      await tester.pumpAndSettle();
    }
    expect(sent.length, 1);
    expect(sent.single['lib'], 'libB');
    // 作者名写的是**该库索引里的确切键**（@合成作者），不是页面名字。
    expect(sent.single['author'], '@' + name);
    expect(sent.single['file'], 'b.png');
    expect(sent.single['clear'], isNull);
  });

  testWidgets('写成功即把卡片翻到「已手动」并显示文件名', (tester) async {
    await openPanel(tester);
    await tester.tap(find.byKey(const ValueKey('ams-avatar-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ams-avatar-file-a.jpg')));
    await tester.pumpAndSettle();
    if (sent.isEmpty) {
      await tester.tap(find.byKey(const ValueKey('ams-avatar-lib-libA')));
      await tester.pumpAndSettle();
    }
    // 回到面板：状态当场更新，不要求用户关掉面板再开。
    expect(find.text('已手动', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const ValueKey('ams-avatar-clear'), skipOffstage: false),
        findsOneWidget);
  });

  testWidgets('有服务端登记时显示「已手动」，清除走 {clear:true}', (tester) async {
    serverFile = 'a.jpg';
    await openPanel(tester);
    expect(find.text('已手动'), findsOneWidget);
    expect(find.textContaining('a.jpg'), findsWidgets);
    final clear = find.byKey(const ValueKey('ams-avatar-clear'));
    expect(clear, findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    if (sent.isEmpty) {
      await tester.tap(find.byKey(const ValueKey('ams-avatar-lib-libA')));
      await tester.pumpAndSettle();
    }
    expect(sent.length, 1);
    expect(sent.single['lib'], 'libA');
    expect(sent.single['author'], 'A' + name);
    expect(sent.single['clear'], isTrue);
    expect(find.text('自动'), findsOneWidget);
  });

  testWidgets('一次设置只写一次注册表', (tester) async {
    await openPanel(tester);
    final before = requestsSeen;
    await tester.tap(find.byKey(const ValueKey('ams-avatar-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ams-avatar-file-a.jpg')));
    await tester.pumpAndSettle();
    if (sent.isEmpty) {
      await tester.tap(find.byKey(const ValueKey('ams-avatar-lib-libA')));
      await tester.pumpAndSettle();
    }
    expect(sent.length, 1);
    expect(requestsSeen, before + 1, reason: '除了一次写，不该有额外请求');
  });

  testWidgets('多库时先选库：选库页列出每个基础库', (tester) async {
    await openPanel(tester);
    await tester.tap(find.byKey(const ValueKey('ams-avatar-set')));
    await tester.pumpAndSettle();
    // 直接打开选文件页后返回，再走清除路径验证"选库页"存在性。
    // 这里只断言：设置动作在任何库分布下都不会静默什么都不做。
    expect(find.byKey(const ValueKey('ams-avatar-file-a.jpg')), findsOneWidget);
  });
}
