import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_corner_badge.dart';
import 'package:shoucangjia/multi_server.dart';

/// 第一百五十一批：P5「断连要真的断」与 P4「角标候选格/首帧」两处收口。
///
/// 断连那半边钉的是**跨重启语义**：断连把密码清成空串后，连接表里那条
/// 记录与「新装没连过」无法区分；只要 `migrateLegacy` 还按旧三键补位，
/// 用户断开的连接就会在下次启动带着旧密码复活。
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LibraryCornerBadge.resetDefaults();
  });

  group('P5 断连名单', () {
    test('decode 只收非空字符串，坏数据返回空表', () {
      expect(DisconnectedPrefs.decode(null), isEmpty);
      expect(DisconnectedPrefs.decode(''), isEmpty);
      expect(DisconnectedPrefs.decode('  '), isEmpty);
      expect(DisconnectedPrefs.decode('not json'), isEmpty);
      expect(DisconnectedPrefs.decode('{"a":1}'), isEmpty);
      expect(DisconnectedPrefs.decode('["srv-1","", " ", 3, "srv-2"]'),
          <String>['srv-1', 'srv-2']);
    });

    test('encode/decode 往返且去空白项', () {
      final s = DisconnectedPrefs.encode(<String>['srv-2', '', '  ', 'srv-1']);
      expect(jsonDecode(s), <String>['srv-2', 'srv-1']);
      expect(DisconnectedPrefs.decode(s), <String>['srv-2', 'srv-1']);
    });

    test('表的规范形只有一处：去空白、丢空串、按首次出现去重', () {
      // 写侧此前自己手写了去重循环，读侧 decode 却原样保留重复项——
      // 同一条连接断连两次，表里就出现两条，读到的「断连条数」与真实
      // 连接数对不上。现在 canonical 是唯一出口，两侧都过它。
      const raw = '["srv-1"," srv-1 ","srv-2","srv-1",""," "]';
      expect(DisconnectedPrefs.decode(raw), <String>['srv-1', 'srv-2']);
      expect(jsonDecode(DisconnectedPrefs.encode(<String>[' srv-1', 'srv-2', 'srv-1'])),
          <String>['srv-1', 'srv-2']);
    });

    test('有断连记录 → 旧三键一律落空；没有 → 原样保留', () {
      final cleared = DisconnectedPrefs.legacyAfterDisconnect(
        disconnectedIds: <String>['srv-1'],
        base: 'http://10.0.0.2:5244',
        user: 'zzx',
        pass: 'secret',
      );
      expect(cleared.base, isEmpty);
      expect(cleared.user, isEmpty);
      expect(cleared.pass, isEmpty);

      final kept = DisconnectedPrefs.legacyAfterDisconnect(
        disconnectedIds: const <String>[],
        base: 'http://10.0.0.2:5244',
        user: 'zzx',
        pass: 'secret',
      );
      expect(kept.base, 'http://10.0.0.2:5244');
      expect(kept.user, 'zzx');
      expect(kept.pass, 'secret');
    });

    test('migrateLegacy：有断连史时不按旧三键重建', () {
      final revived = migrateLegacy(
        servers: const <ServerConn>[],
        base: 'http://10.0.0.2:5244',
        user: 'zzx',
        pass: 'secret',
      );
      expect(revived, hasLength(1), reason: '无断连史：新装应补位');

      final blocked = migrateLegacy(
        servers: const <ServerConn>[],
        base: 'http://10.0.0.2:5244',
        user: 'zzx',
        pass: 'secret',
        hasDisconnectHistory: true,
      );
      expect(blocked, isEmpty, reason: '用户断开了最后一条：不得复活');
    });

    test('serversFromPrefs 把断连表接进补位判定（真实读盘路径）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'base': 'http://10.0.0.2:5244',
        'user': 'zzx',
        'pass': 'secret',
        DisconnectedPrefs.key: DisconnectedPrefs.encode(<String>['srv-1']),
      });
      final sp = await SharedPreferences.getInstance();
      final list = serversFromPrefs(sp);
      expect(list, isEmpty, reason: '有断连记号时不得从旧三键补出连接');
      expect(list.any((s) => s.pass == 'secret'), isFalse);
    });

    test('无断连记号时 serversFromPrefs 仍按旧三键补位（不误伤新装）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'base': 'http://10.0.0.2:5244',
        'user': 'zzx',
        'pass': 'secret',
      });
      final sp = await SharedPreferences.getInstance();
      final list = serversFromPrefs(sp);
      expect(list, hasLength(1));
      expect(list.single.pass, 'secret');
    });

    test('断连连接读入时密码恒为空（历史数据里残留也不保留）', () {
      final s = ServerConn.fromJson({
        'id': 'srv-1',
        'base': 'http://10.0.0.2:5244',
        'user': 'zzx',
        'pass': 'stale',
        'enabled': false,
      });
      expect(s, isNotNull);
      expect(s!.pass, isEmpty);
      expect(s.enabled, isFalse);
    });

    test('disconnectServer / reconnectServer 是对称的', () {
      const a = ServerConn(
          id: 'srv-1', label: 'A', base: 'http://h', user: 'u', pass: 'p');
      final off = disconnectServer(a);
      expect(off.enabled, isFalse);
      expect(off.pass, isEmpty);
      final on = reconnectServer(off, 'new');
      expect(on.enabled, isTrue);
      expect(on.pass, 'new');
      expect(liveServers(<ServerConn>[off, on]), hasLength(1));
      expect(disconnectedCount(<ServerConn>[off, on]), 1);
    });
  });

  group('P4 角标候选格', () {
    test('候选格逐项去重：调色板自带重复也不出双格', () {
      LibraryCornerBadge.resetDefaults();
      final cur = LibraryCornerBadge.colorFor(LibBadgeKind.basic);
      final choices = LibraryCornerBadge.colorChoices(
        kind: LibBadgeKind.basic,
        palette: <int>[0xFF111111, 0xFF111111, cur, 0xFF222222],
      );
      expect(choices.toSet().length, choices.length);
      expect(choices.where((c) => c == cur), hasLength(1));
      expect(choices.where((c) => c == 0xFF111111), hasLength(1));
      expect(choices.first, cur, reason: '当前色排第一格');
    });

    test('真实调色板下候选格无重复且含当前色', () {
      for (final k in LibBadgeKind.values) {
        final choices = LibraryCornerBadge.colorChoices(
            kind: k, palette: LibraryBadge.palette);
        expect(choices.toSet().length, choices.length, reason: k.name);
        expect(choices.first, LibraryCornerBadge.colorFor(k), reason: k.name);
      }
    });

    test('applyJson 只在写完之后 bump 一次', () {
      LibraryCornerBadge.resetDefaults();
      var notices = 0;
      void listener() => notices++;
      LibraryCornerBadge.revision.addListener(listener);
      addTearDown(
          () => LibraryCornerBadge.revision.removeListener(listener));

      final before = LibraryCornerBadge.revision.value;
      LibraryCornerBadge.applyJson(<String, dynamic>{
        'pattern': <String, dynamic>{'top': 4, 'unit': 5, 'basic': 6},
        'color': <String, dynamic>{
          'top': '#112233',
          'unit': '#445566',
          'basic': '#778899',
        },
      });
      expect(notices, 1, reason: '一次应用只通知一次');
      expect(LibraryCornerBadge.revision.value, before + 1);
    });

    test('applyJson 写完后读到的就是最终值（无中间帧）', () {
      LibraryCornerBadge.resetDefaults();
      late List<int> seen;
      void listener() {
        // 通知时刻回读：必须已经是读盘值，而不是默认值。
        seen = [
          LibraryCornerBadge.patternFor(LibBadgeKind.top),
          LibraryCornerBadge.colorFor(LibBadgeKind.top),
        ];
      }

      LibraryCornerBadge.revision.addListener(listener);
      addTearDown(
          () => LibraryCornerBadge.revision.removeListener(listener));

      LibraryCornerBadge.applyJson(<String, dynamic>{
        'pattern': <String, dynamic>{'top': 3},
        'color': <String, dynamic>{'top': '#102030'},
      });
      expect(seen[0], 3);
      expect(seen[1], 0xFF102030);
    });

    test('applyJson 的图案照旧夹到合法范围', () {
      LibraryCornerBadge.applyJson(<String, dynamic>{
        'pattern': <String, dynamic>{'top': 999, 'unit': -3},
      });
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.top),
          kDefaultCornerPattern[LibBadgeKind.top]);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit),
          kDefaultCornerPattern[LibBadgeKind.unit]);
    });
  });

  group('源码把关', () {
    test('_persist 按断连表写旧三键，且判定只在 DisconnectedPrefs 一处', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('legacyAfterDisconnect'), isTrue);
      expect(src.contains('_rememberDisconnected'), isTrue);
      expect(src.contains('_forgetDisconnected'), isTrue);
    });

    test('migrateLegacy 的补位判定只有一处（hasDisconnectHistory）', () {
      final src = File('lib/multi_server.dart').readAsStringSync();
      final hits = RegExp(r'if \(hasDisconnectHistory\) return servers;')
          .allMatches(src)
          .length;
      expect(hits, 1);
      expect(src.contains('DisconnectedPrefs.key'), isTrue);
    });

    test('applyJson 里 bump 只在末尾一次', () {
      final src = File('lib/library_corner_badge.dart').readAsStringSync();
      final start = src.indexOf('static void applyJson');
      final end = src.indexOf('static void resetDefaults');
      final body = src.substring(start, end);
      final bumps = RegExp(r'_bump\(\);').allMatches(body).length;
      expect(bumps, 1);
    });
  });
}