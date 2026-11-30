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
/// 修法不新增机制：删除与断连共用 `_forgetDisconnected`；指向不存在连接的
/// 死记号由 `_persist` 里 `_liveDisconnectMarks` 的一次统一过滤剪掉——不再
/// 由某个调用点「顺手」剪（0.9.430 收口：原来 `_disconnect` 里那次 keepOnly
/// 与删除/重连两处各剪一次，同一条规则有三个落点）。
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

  test('重连与删除都走同一个抹除出口', () {
    // 断连表的原始写入出口仍是两个函数：_rememberDisconnected /
    // _forgetDisconnected；_persist 里的那次写回是同一份过滤后的值，
    // 不另立一份表操作。
    final writes = RegExp(r"savePrefString\(\s*DisconnectedPrefs\.key")
        .allMatches(src)
        .length;
    expect(writes, 3,
        reason: '写入点 = _rememberDisconnected / _forgetDisconnected / _persist 剪枝写回');
    expect(src.contains('keepOnly'), isFalse,
        reason: '死记号不再由调用点各自剪，统一在 _persist');
  });

  test('_forgetDisconnected 只做「去掉这条」，不剪别的', () {
    final f = window('Future<void> _forgetDisconnected', 700);
    expect(f.contains('if (x != id) x'), isTrue);
    expect(f.contains('next.length == ids.length'), isTrue,
        reason: '没有可删的项时不写盘');
  });

  test('_persist 用存活连接过滤断连表并写回', () {
    final p = window('Future<void> _persist() async {', 2400);
    expect(p.contains('_liveDisconnectMarks(stored)'), isTrue,
        reason: '旧三键的判定只看存活连接的记号');
    expect(p.contains('DisconnectedPrefs.encode(disconnected)'), isTrue,
        reason: '剪过的表要写回盘，否则下次启动又被死记号堵住');
    final m = window('List<String> _liveDisconnectMarks', 400);
    expect(m.contains('for (final x in servers) x.id'), isTrue,
        reason: '存活集合就是当前连接表');
  });
}
