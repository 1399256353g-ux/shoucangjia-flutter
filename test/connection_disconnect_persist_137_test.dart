// 0.9.393 第一百三十七批（P5）：关闭连接＝与该服务端断连，凭据必须当场落盘。
//
// 旧实现的 `_disconnect` 只调 `Cfg.dropServerBindings`（内存）再 `_persist()`
// ——`_persist` 写的是连接表与当前连接，**不写绑定表**。绑定表 `lib_bindings_v1`
// 里仍留着旧密码，下次启动 `decodeBindings` 把它读回来，于是「断连后在重启窗口内
// 仍会向该服务端发请求」。本轮按 `_boot` 同一条规则修剪并回写。
//
// 这里不测 UI，只测这条数据规则（pruneBindings 是唯一实现）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/multi_server.dart';

ServerConn _conn(String id, String base, {String pass = 'p'}) => ServerConn(
      id: id,
      label: id,
      base: base,
      user: 'u',
      pass: pass,
    );

void main() {
  test('断连后修剪：只剩在线连接的路由与凭据', () {
    final a = _conn('A', 'http://10.0.0.1:8090', pass: 'pa');
    final b = _conn('B', 'http://10.0.0.2:8090', pass: 'pb');
    final bindings = {
      'lib-a': {'server': 'A', 'base': a.base, 'pass': 'pa'},
      'lib-b': {'server': 'B', 'base': b.base, 'pass': 'pb'},
    };
    final live = [disconnectServer(a), b];
    final pruned = pruneBindings(bindings, liveServers(live));
    expect(pruned.keys, ['lib-b']);
    expect(pruned['lib-b']!['pass'], 'pb');
  });

  test('修剪后的编码里不出现已断连连接的密码', () {
    final a = _conn('A', 'http://10.0.0.1:8090', pass: 'secret-pw');
    final bindings = {
      'lib-a': {'server': 'A', 'base': a.base, 'pass': 'secret-pw'},
    };
    final pruned =
        pruneBindings(bindings, liveServers([disconnectServer(a)]));
    expect(pruned, isEmpty);
    expect(encodeBindings(pruned).contains('secret-pw'), isFalse);
  });

  test('旧格式（无 server 字段）按 base 匹配：断连即丢弃', () {
    final a = _conn('A', 'http://10.0.0.1:8090');
    final bindings = {
      'lib-a': {'base': a.base, 'pass': 'pw'},
    };
    expect(pruneBindings(bindings, liveServers([disconnectServer(a)])), isEmpty);
    final kept = pruneBindings(bindings, liveServers([a]));
    expect(kept.keys, ['lib-a']);
  });

  test('仍在线时用连接当前值重建（改过密码不留旧值）', () {
    final a = _conn('A', 'http://10.0.0.1:8090', pass: 'new');
    final bindings = {
      'lib-a': {'server': 'A', 'base': a.base, 'pass': 'old'},
    };
    final kept = pruneBindings(bindings, liveServers([a]));
    expect(kept['lib-a']!['pass'], 'new');
  });

  test('源码级：断开处理同时修剪并回写绑定表（不只清内存）', () {
    // 行尾归一：.gitattributes 钉住 LF 检出，但本地/历史工作树若混入 CRLF，
    // substring 窗口会随偏移漂移——断言只关心文本，不关心换行字节。
    final src =
        File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');
    final marker = 'Future<void> _disconnect(ServerConn s) async {';
    final idx = src.indexOf(marker);
    expect(idx, greaterThan(0));
    final body = src.substring(idx, idx + 1600);
    expect(body.contains('cfg.dropServerBindings(s.id);'), isTrue);
    expect(body.contains('pruneBindings(cfg.bindingsSnapshot()'), isTrue);
    expect(body.contains('savePrefString(ConnPrefsKeys.bindings'), isTrue);
  });
}
