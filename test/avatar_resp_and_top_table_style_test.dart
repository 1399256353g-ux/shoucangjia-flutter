import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_avatar_store.dart';
import 'package:shoucangjia/library_badge.dart';

String _lib(String f) => File('lib/$f').readAsStringSync();

void main() {
  group('0.9.403 · 头像接口响应只有一个解析口（服务端回 v 文件名，不是 u 路径）', () {
    test('服务端响应 {v, lib} → 媒体路径，且与 serverAvatarFileFromPath 互逆', () {
      final p = parseAuthorAvatarSetResponse(
          const <String, dynamic>{'ok': true, 'v': 'a_b.jpg'}, fallbackLib: 'L1');
      expect(p, '/media/L1/.avatars/a_b.jpg');
      final back = serverAvatarFileFromPath(p);
      expect(back, isNotNull);
      expect(back!.lib, 'L1');
      expect(back.file, 'a_b.jpg');
    });

    test('lib 缺失用请求里的库；中文库名编码后可逆', () {
      final p = parseAuthorAvatarSetResponse(
          const <String, dynamic>{'v': 'x.png'}, fallbackLib: '中文库');
      expect(serverAvatarFileFromPath(p)?.lib, '中文库');
    });

    test('文件名不合法 → 空串（不能报成功却什么都没变）', () {
      expect(
          parseAuthorAvatarSetResponse(
              const <String, dynamic>{'v': 'a.gif'}, fallbackLib: 'L1'),
          isEmpty);
      expect(
          parseAuthorAvatarSetResponse(
              const <String, dynamic>{'u': '/media/L1/.avatars/a.jpg'},
              fallbackLib: 'L1'),
          isEmpty,
          reason: '客户端不能继续认一个服务端从来没返回过的键');
    });

    test('源码：两个写入口都只走 parseAuthorAvatarSetResponse', () {
      final code = _lib('main.dart');
      final hits = RegExp(r'parseAuthorAvatarSetResponse\(').allMatches(code);
      expect(hits.length, greaterThanOrEqualTo(2),
          reason: 'set 与裁切上传两处，解析只在 helper 里');
      // 头像写接口的响应里没有 u，读它会永远拿到空串。
    });
  });

  group('0.9.403 · 颜色归属：topCustom 只认媒体库根，基础库同名不串色', () {
    setUp(() {
      LibraryBadge.custom.clear();
      LibraryBadge.topCustom.clear();
      LibraryBadge.basicCustom.clear();
      LibraryBadge.topOfUnit.clear();
      LibraryBadge.parentOfUnit.clear();
    });

    test('基础库 rel 与媒体库根同名：基础库词条不得显示媒体库的颜色', () {
      LibraryBadge.topOfUnit['node:media:A'] = 'node:media:A';
      LibraryBadge.topOfUnit['media:A'] = 'media:A';
      LibraryBadge.topCustom['media:A'] = 0xFFFF0000;
      LibraryBadge.topOfUnit['SAME'] = 'SAME';
      LibraryBadge.topOfUnit['SAME/SUB'] = 'SAME';

      expect(LibraryBadge.hasColorAt('node:SAME'), isFalse,
          reason: '同名不等于同一个人：基础库 rel 撞上媒体库名不算自己设过色');
      expect(LibraryBadge.colorForUnit('node:SAME'), isNot(0xFFFF0000));
    });

    test('媒体库根自己的色照常读到（含 node: 形态）', () {
      LibraryBadge.topOfUnit['node:media:A'] = 'node:media:A';
      LibraryBadge.topCustom['media:A'] = 0xFF00FF00;
      expect(LibraryBadge.colorForUnit('node:media:A'), 0xFF00FF00);
      expect(LibraryBadge.colorForUnit('media:A'), 0xFF00FF00);
    });

    test('恢复自动：设色 → 清空，读端与写端一致（不留残留）', () async {
      LibraryBadge.topOfUnit['node:media:A'] = 'node:media:A';
      await LibraryBadge.setTopColor('node:media:A', 0xFF010203);
      expect(LibraryBadge.topColorFor('media:A'), 0xFF010203);
      expect(LibraryBadge.colorForUnit('media:A'), 0xFF010203);
      final v = LibraryBadge.revision.value;
      await LibraryBadge.setTopColor('node:media:A', null);
      expect(LibraryBadge.topColorFor('media:A'), isNull);
      expect(LibraryBadge.colorForUnit('media:A'), isNot(0xFF010203));
      expect(LibraryBadge.revision.value, greaterThan(v));
    });

    test('非媒体库根的 id 不往 topCustom 写（它不是媒体库，没有顶级色）', () async {
      await LibraryBadge.setTopColor('SOME/UNIT', 0xFF112233);
      expect(LibraryBadge.topColorFor('SOME/UNIT'), isNull);
      expect(LibraryBadge.custom['SOME/UNIT'], isNull);
    });

    test('setColor 对媒体库根写进 topCustom；设同一个值不重复涨 revision', () async {
      LibraryBadge.topOfUnit['node:media:A'] = 'node:media:A';
      await LibraryBadge.setColor('node:media:A', 0xFF445566);
      expect(LibraryBadge.topColorFor('media:A'), 0xFF445566);
      final v = LibraryBadge.revision.value;
      await LibraryBadge.setColor('node:media:A', 0xFF445566);
      expect(LibraryBadge.revision.value, v, reason: '值没变不该通知');
    });
  });
}

