import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.414 · P5 收尾：断连表只增不减。
///
/// `servers_disconnected_v1` 的唯一作用是「表非空 → 旧的单连接三键落空」
/// （`DisconnectedPrefs.legacyAfterDisconnect`），这条判定本身是对的；问题在
/// **谁往里写、谁往外删**：
///  - 断连时写入（`_rememberDisconnected`）；
///  - 重新连上时删除（`_forgetDisconnected`）；
///  - **删除连接时不删**——被删掉的那条永远不会重新连上，它的 id 就永远留在
///    表里。此后哪怕主连接在线、旧三键完全可用，`_persist` 也一直把旧三键
///    写成空串，「恢复」那一刻永远不到。
///
/// 修法不新增机制：删除与断连共用 `_forgetDisconnected`，断连时顺手把指向
/// 不存在连接的死记号剪掉（同一张表的一次过滤）。
void main() {
  final src = File('lib/main.dart').readAsStringSync();

  String window(String marker, [int n = 1400]) {
    final i = src.indexOf(marker);
    expect(i, greaterThanOrEqualTo(0), reason: '找不到 $marker');
    final end = i + n < src.length ? i + n : src.length;
    return src.substring(i, end);
  }

  test('删除连接时抹掉它的断连记号', () {
    final del = window('Future<void> _delete(ServerConn s) async {');
    final body = del.substring(0, del.indexOf('/// P5：关闭连接'));
    expect(body.contains('_forgetDisconnected(s.id)'), isTrue,
        reason: '删除的连接不会再连上，记号必须在这里抹掉');
  });

  test('重连与断连都走同一个抹除出口，不另写一份表操作', () {
    // 全文件只有一处 encode(DisconnectedPrefs.key)，即 _rememberDisconnected
    // 与 _forgetDisconnected 两个函数各自的那次写入；写入出口不增加。
    final writes = RegExp(r"savePrefString\(\s*DisconnectedPrefs\.key")
        .allMatches(src)
        .length;
    expect(writes, 2,
        reason: '断连表的写入点应当只有 _rememberDisconnected / _forgetDisconnected');
    expect(src.contains('keepOnly'), isTrue,
        reason: '断连后按存活连接剪枝');
  });

  test('_forgetDisconnected 能剪掉指向不存在连接的死记号', () {
    final f = window('Future<void> _forgetDisconnected', 700);
    expect(f.contains('Set<String>? keepOnly'), isTrue);
    expect(f.contains('keepOnly.contains(x)'), isTrue);
    expect(f.contains('next.length == ids.length'), isTrue,
        reason: '没有可删的项时不写盘');
  });
}
