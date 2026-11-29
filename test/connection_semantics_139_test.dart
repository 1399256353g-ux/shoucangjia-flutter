import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/multi_server.dart';

/// 0.9.395（第一百三十九批）· P5 连接语义：
/// 「关闭单个媒体库连接后即和对应服务端断连，左上角变更为叉号，
///   重新开启要重新输入密码。」
///
/// 0.9.393 已把「断连即清盘上凭据」补上。本批核对**整条语义链**里
/// 剩下的可测部分：断连后连接不参与聚合、不保留任何凭据（含旧格式读入）、
/// 重开必须写入新密码；以及「关闭单个媒体库」在界面上是指**该连接**，
/// 不是全局开关——源码级钉住这一点。
/// 隐私：只用合成地址 / 合成密码，不读任何真实配置。
void main() {
  group('断连 = 与该服务端断连', () {
    test('断连后：不参与聚合、密码清空、计数 +1', () {
      final a = ServerConn(
          id: 'a', label: 'A', base: 'http://127.0.0.1:1', user: 'u', pass: 'p1');
      final b = ServerConn(
          id: 'b', label: 'B', base: 'http://127.0.0.1:2', user: 'u', pass: 'p2');

      final off = disconnectServer(a);
      expect(off.enabled, isFalse);
      expect(off.pass, isEmpty);
      expect(off.user, 'u', reason: '账号不是凭据，保留用于重连提示');
      expect(off.base, a.base, reason: '地址保留，否则「重新开启」会丢目标');

      final all = [off, b];
      expect(liveServers(all).map((s) => s.id), ['b']);
      expect(disconnectedCount(all), 1);
    });

    test('重开必须写入新密码：旧密码不会残留', () {
      final a = ServerConn(
          id: 'a', label: 'A', base: 'http://127.0.0.1:1', user: 'u', pass: 'old');
      final off = disconnectServer(a);
      expect(off.pass, isEmpty);
      final on = reconnectServer(off, 'new');
      expect(on.enabled, isTrue);
      expect(on.pass, 'new');
      expect(on.pass, isNot('old'));
    });

    test('落盘往返：断连的连接读回来仍无密码、仍不参与聚合', () {
      final off = disconnectServer(ServerConn(
          id: 'a', label: 'A', base: 'http://127.0.0.1:1', user: 'u', pass: 'p'));
      final back = ServerConn.fromJson(off.toJson());
      expect(back, isNotNull);
      expect(back!.enabled, isFalse);
      expect(back.pass, isEmpty);
      expect(liveServers([back]), isEmpty);
    });

    test('旧格式（visible:false）读入即丢密码，不会被读回成已连接', () {
      final back = ServerConn.fromJson(<String, dynamic>{
        'id': 'a',
        'base': 'http://127.0.0.1:1',
        'user': 'u',
        'pass': 'leftover',
        'visible': false,
      });
      expect(back!.enabled, isFalse);
      expect(back.pass, isEmpty);
    });

    test('字符串 false / 0 不被当成已连接', () {
      for (final raw in <Object>['false', '0', 0]) {
        final back = ServerConn.fromJson(<String, dynamic>{
          'id': 'a',
          'base': 'http://127.0.0.1:1',
          'pass': 'leftover',
          'enabled': raw,
        });
        expect(back!.enabled, isFalse, reason: '$raw 必须读成未连接');
        expect(back.pass, isEmpty, reason: '$raw 不得带回旧密码');
      }
    });
  });

  group('开关的粒度是「单个媒体库」', () {
    test('连接设置页的开关按每条连接各一个，且断开走 _disconnect', () {
      final src = File('lib/main.dart').readAsStringSync();
      // 每条连接一个 Switch，值就是该连接自身的 enabled 状态。
      expect(src.contains('onChanged: (v) =>'), isTrue);
      expect(src.contains('v ? _reconnect(s) : _disconnect(s)'), isTrue);
      // 断连有两件事：清内存绑定 + 回写盘（0.9.393 的同一份 pruneBindings）。
      final start = src.indexOf('Future<void> _disconnect(ServerConn s)');
      expect(start, greaterThan(0));
      final body = src.substring(start, start + 2400);
      expect(body.contains('cfg.dropServerBindings(s.id)'), isTrue);
      expect(body.contains('pruneBindings('), isTrue);
      expect(body.contains('ConnPrefsKeys.bindings'), isTrue);
      expect(body.contains('disconnectServer(x)'), isTrue);
    });

    test('重开走密码对话框：不复用旧密码、空密码不放行', () {
      final src = File('lib/main.dart').readAsStringSync();
      final start = src.indexOf('Future<void> _reconnect(ServerConn s)');
      expect(start, greaterThan(0));
      final body = src.substring(start, start + 2600);
      expect(body.contains("labelText: '密码'"), isTrue);
      expect(body.contains('obscureText: true'), isTrue);
      expect(body.contains('密码不能为空'), isTrue);
      expect(body.contains('reconnectServer(s, pw)'), isTrue);
      // 不允许把旧密码直接传回去。
      expect(body.contains('pass: s.pass'), isFalse);
    });

    test('主页左上角：有断连显示叉号徽标，全部在线时不显示', () {
      final src = File('lib/main.dart').readAsStringSync();
      // 徽标只读 disconnectedCount 这一个判定，不自己数 enabled。
      expect(src.contains('disconnected = disconnectedCount(all)'), isTrue);
      expect(RegExp(r"all\.where\(\(s\) => !s\.enabled\)\.length").hasMatch(src),
          isFalse,
          reason: '界面不得自己再数一遍断连连接');
    });
  });
}
