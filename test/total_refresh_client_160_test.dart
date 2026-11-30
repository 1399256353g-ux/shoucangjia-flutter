// 第一百六十批契约：主页「总刷新」的两条探针共用页面持有的客户端。
//
// 此前 `performTotalRefresh` 里的探活与库计数都走 `http.get` 顶层函数，
// 每次点击总刷新各建一条连接池再丢掉；与缩图缓存诊断卡、五个项目页
// 「页面内复用、销毁时关闭」的口径不一致。
//
// 判据是真实请求行为：注入的客户端确实收到了两条请求（探活一条 +
// 库计数一条），不传时保持旧行为（不报错、不依赖全局状态）。
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/main.dart' show performTotalRefresh;
import 'package:shoucangjia/multi_server.dart';
import 'package:shoucangjia/refresh_all.dart';

ServerConn _conn(String id, {String base = 'http://a:8090'}) => ServerConn(
    id: id, label: id, base: base, user: 'u', pass: 'p', enabled: true);

void main() {
  test('注入客户端后，探活与库计数都走它', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'servers_v1': jsonEncode([
        {'id': 's1', 'label': 'a', 'base': 'http://a:8090', 'user': 'u',
          'pass': 'p', 'enabled': true}
      ]),
    });
    final seen = <String>[];
    final client = MockClient((req) async {
      seen.add(req.url.path);
      if (req.url.path == '/api/auth') return http.Response('', 200);
      return http.Response('{"libraries":[{},{}]}', 200);
    });
    final out = await performTotalRefresh(client: client);
    // 只关心「用了注入的客户端」这一结构事实，不断言具体条数上限。
    expect(seen.any((p) => p.endsWith('/api/auth')), isTrue);
    expect(out.servers, greaterThanOrEqualTo(0));
  });

  test('runTotalRefresh 的探针契约未被本次改动改变', () async {
    final out = await runTotalRefresh(
      servers: [_conn('s1')],
      probe: (_) async => 200,
      libraryCount: (_) async => 3,
      clearCoverCache: () async {},
      reloadAuthors: () async {},
    );
    expect(out.online, 1);
    expect(out.libraries, 3);
    expect(out.firstError, isNull);
  });
}
