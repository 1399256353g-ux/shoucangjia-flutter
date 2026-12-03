import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';

/// owner 2026-11-29 队列 P1 / P5：
///  - 设置页每一行必须是**它自己那一级**的词条（此前凡是分组第一行都按
///    媒体库外观画，媒体库下第一级单元库与基础库行都被拉成媒体库长相）；
///  - 设色写哪张表（topCustom / custom）必须与「这行是不是库根」同一个答案；
///  - 关闭单条连接＝断连，左上角与设置页用**同一个叉号**；重连只走一处。
void main() {
  UnitLibrary unit(String id, String rel, {List<UnitLibrary> children = const []}) =>
      UnitLibrary(
        node: LibNode(id: id, rel: rel, name: id),
        basics: const <BasicLib>[],
        children: children,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LibraryBadge.custom.clear();
    LibraryBadge.topCustom.clear();
    LibraryBadge.basicCustom.clear();
    LibraryBadge.applySourceJson(const <String, dynamic>{});
    LibraryBadge.applySourceJson(const <String, dynamic>{}, basic: true);
    LibraryBadge.topOfUnit.clear();
    LibraryBadge.parentOfUnit.clear();
    await LibraryBadge.load();
  });

  group('settingsRowKind 单点判定', () {
    test('结构未加载时一律按单元库（不凭空判成库根）', () {
      expect(LibraryBadge.settingsRowKind('TOP'), LibEntryKind.unit);
      expect(LibraryBadge.settingsRowKind('MID'), LibEntryKind.unit);
    });

    test('库根 → 媒体库词条；下级与中间层 → 单元库词条', () {
      // 「媒体库」= 连接的库根：rel 为空、id 带 `media:`（[UnitLibrary.isMediaRoot]）。
      // 真实树形是 `root(media:<server>) → TOP → MID → LEAF`；条目 ID 是目录名，
      // 不是 rel —— 旧实现拿 `top == unitId || relOf(top) == rel` 比，两个命名
      // 空间永远不等，媒体库行在设置页从来没被认成媒体库。
      final leaf = unit('LEAF', 'TOP/MID/LEAF');
      final mid = UnitLibrary(
        node: const LibNode(id: 'MID', rel: 'TOP/MID', name: 'MID'),
        basics: const <BasicLib>[],
        children: <UnitLibrary>[leaf],
      );
      final top = UnitLibrary(
        node: const LibNode(id: 'TOP', rel: 'TOP', name: 'TOP'),
        basics: const <BasicLib>[],
        children: <UnitLibrary>[mid],
      );
      final media = UnitLibrary(
        node: const LibNode(
            id: 'media:s1', rel: '', name: 'MEDIA', serverId: 's1'),
        basics: const <BasicLib>[],
        children: <UnitLibrary>[top],
      );
      expect(media.isMediaRoot, isTrue);
      LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(media));
      LibraryBadge.topOfUnit.addAll(topOfUnitIds(media));
      expect(LibraryBadge.topOfUnit.containsKey('media:s1'), isFalse);

      expect(LibraryBadge.settingsRowKind('media:s1'), LibEntryKind.top);
      expect(LibraryBadge.settingsRowKind('TOP'), LibEntryKind.unit);
      expect(LibraryBadge.settingsRowKind('MID'), LibEntryKind.unit);
      expect(LibraryBadge.settingsRowKind('LEAF'), LibEntryKind.unit);
      // 顶级色的读写跟这个判定走：库根写 `topCustom`，一级单元库写 `custom`。
      expect(LibraryBadge.isTopSelf('media:s1'), isTrue);
      expect(LibraryBadge.isTopSelf('TOP'), isFalse);
    });

    test('不是任何行根的顶级节点（有多台服务器时）仍按单元库，与卡片同答案', () {
      // 第二台服务器的库根不会被登记成第一棵树的 topOfUnit 键；它是**某一行的
      // 根**（isTop 传 true）但结构上没有 `id → id` 证据，不能凭空按媒体库画。
      final top = unit('TOP', 'TOP', children: <UnitLibrary>[unit('A', 'TOP/A')]);
      LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(top));
      LibraryBadge.topOfUnit.addAll(topOfUnitIds(top));
      for (final id in <String>['TOP', 'node:TOP', 'A', 'node:A', 'secret', 'OTHER']) {
        expect(LibraryBadge.settingsRowKind(id),
            LibraryBadge.entryKindOfUnit(id),
            reason: id);
      }
    });

    test('基础库行恒为基础库词条，与结构无关', () {
      LibraryBadge.topOfUnit['B'] = 'B';
      expect(LibraryBadge.settingsRowKind('B', basic: true), LibEntryKind.basic);
    });

    test('secret 不是库根', () {
      expect(LibraryBadge.settingsRowKind('secret'), LibEntryKind.unit);
    });
  });

  group('源码口径：设置页不再按「分组第一行」猜层级', () {
    test('main.dart 里不再有 isTop 决定词条层级/写哪张表', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('isTop ? LibEntryKind.top : LibEntryKind.unit'), isFalse);
      expect(src.contains('kind: rowKind'), isTrue);
      expect(src.contains('LibraryBadge.settingsRowKind(b.id, basic: true)'), isTrue);
      // 顶级表的读写与「这行是不是库根」同一个判定；两张表只在这一处分流。
      expect(src.contains('if (rowKind == LibEntryKind.top) {'), isTrue);
      expect(src.contains('LibraryBadge.setTopColor(id, argb)'), isTrue);
      expect(src.contains('LibraryBadge.setColor(id, argb)'), isTrue);
      final topWrites = 'LibraryBadge.setTopColor('.allMatches(src).length;
      expect(topWrites, 1, reason: '顶级表只允许一处写入口');
    });

    // 0.9.410：断言方向反转。owner 的 P1 要求「基础库词条可自定义」，
    // 而基础库行此前用 `topLevelOnly: true` 关掉了 emoji 入口——只有颜色
    // 能改、后缀改不了，这条自定义链是半截。现在基础库行与单元库行同一形态
    // （层级仍由 settingsRowKind 给出，只是不再限制只改颜色）。
    test('基础库行层级由 settingsRowKind 给出，且不再关掉 emoji 入口', () {
      final src = File('lib/main.dart').readAsStringSync();
      final j = src.indexOf('settingsRowKind(b.id, basic: true)');
      expect(j, greaterThan(0));
      // `kind:` 在被查字符串**之前**（同一调用里先写键名），窗口必须往前取。
      final seg = src.substring(j < 200 ? 0 : j - 200, j + 60);
      // 层级仍然只问 settingsRowKind（这一条是本组的主旨，不能回退）
      expect(seg.contains('kind:'), isTrue);
      // 但不再用 topLevelOnly 把基础库锁成「只有颜色」
      expect(seg.contains('topLevelOnly: true'), isFalse,
          reason: '基础库词条也应有 emoji 后缀入口');
    });
  });

  group('P5 连接语义：叉号一处、重连一处', () {
    test('左上角与设置页断连档都用叉号', () {
      final status = File('lib/connection_status.dart').readAsStringSync();
      expect(status.contains('Icons.close_rounded'), isTrue);
      expect(status.contains('Icons.link_off'), isFalse);
      final main = File('lib/main.dart').readAsStringSync();
      expect(main.contains('? Icons.close_rounded'), isTrue);
    });

    test('左上角云图标始终进网络连接页（不因是否断连改去向）', () {
      final status = File('lib/connection_status.dart').readAsStringSync();
      expect(status.contains('onTapWithCount'), isTrue);
      final main = File('lib/main.dart').readAsStringSync();
      // owner 2026-12-02：「主页左上角的云图标本来点进去是网络连接，你怎么
      // 改成设置了，瞎改干嘛」。
      //
      // 这个图标的语义就是「连接」本身，任何状态下点它都该进网络连接页。
      // 此处断言**不再**按断连条数分流到设置首页——那会把「看连接」
      // 和「改其它设置」混成一个入口。
      expect(
          main.contains(
              'down > 0 ? const SettingsPage() : const SettingsHubPage()'),
          isFalse,
          reason: '云图标的去向不该随断连状态变化');
      expect(main.contains('builder: (_) => const SettingsPage())'), isTrue,
          reason: '必须直达网络连接页');
    });

    test('重连时另一条在线连接同址不同密码被当面指出', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main.contains('已用另一个密码在线'), isTrue);
    });
  });
}
