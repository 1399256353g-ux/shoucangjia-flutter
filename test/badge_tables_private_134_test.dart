import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_corner_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';

/// 0.9.390 第一百三十四批：三处同构收口。
///
/// 1. 角标的图案表 / 颜色表收成私有：对外只经 `patternFor` / `colorFor` 读，
///    `setPattern` / `setColor` 写。0.9.388 已把「是否显式」收进私有
///    `_CornerChoice`，值表却仍是公开可变 Map——`pattern[kind] = 7` 跳过
///    「改值 → 通知 → 落盘」，设置页自己看着变了、其它角标停在旧图案。
/// 2. 媒体库「没设自定义色」时，下级也要与它上屏的颜色一致（P1：顶级色向下
///    继承）。此前只在链上找到「设过色」的层才继承；没设过的媒体库卡片靠
///    自动配色拿到了色块，下级却各自配色，同一棵结构两个颜色。
/// 3. `LibraryBadge.load()` 填完值要通知：外观 `applyStyleJson` 是六个
///    `_apply*` 里唯一不自增 revision 的，单独 load 一次已渲染词条不刷新。
///
/// 隐私：全部合成 id / 合成颜色 / 源码文本扫描，零媒体内容、零截图。
UnitLibrary _tree() {
  BasicLib b(String id, String rel) =>
      BasicLib(id: id, name: id, rel: rel, bigId: '', authors: 0, works: 0);
  LibNode n(String rel) => LibNode(id: rel, rel: rel, name: rel);
  final deep = UnitLibrary(
    node: n('TOP/MID'),
    basics: [b('basic-deep', 'TOP/MID/Deep')],
    children: const [],
  );
  final mid = UnitLibrary(
    node: n('TOP'),
    basics: [b('basic-mid', 'TOP/Mid')],
    children: [deep],
  );
  return UnitLibrary(
    node: const LibNode(id: 'secret', rel: '', name: 'SECRET'),
    basics: const [],
    children: [mid],
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LibraryBadge.custom.clear();
    LibraryBadge.topCustom.clear();
    LibraryBadge.basicCustom.clear();
    LibraryBadge.applySourceJson(const <String, dynamic>{});
    LibraryBadge.applySourceJson(const <String, dynamic>{}, basic: true);
    LibraryBadge.topOfUnit.clear();
    LibraryBadge.emoji.clear();
    LibraryCornerBadge.resetDefaults();
  });

  group('角标值表私有：唯一写入口', () {
    final src = File('lib/library_corner_badge.dart').readAsStringSync();

    test('源码里没有公开的 pattern / color 表', () {
      expect(src.contains('Map<LibBadgeKind, int> pattern ='),
          isFalse, reason: '图案表必须私有');
      expect(src.contains('Map<LibBadgeKind, int> color ='),
          isFalse, reason: '颜色表必须私有');
      expect(src.contains('static final Map<LibBadgeKind, int> _pattern'), isTrue);
      expect(src.contains('static final Map<LibBadgeKind, int> _color'), isTrue);
    });

    test('读函数行为不变：默认值 / 设置后读取', () async {
      for (final k in LibBadgeKind.values) {
        expect(LibraryCornerBadge.patternFor(k), kDefaultCornerPattern[k]);
        expect(LibraryCornerBadge.colorFor(k), kDefaultCornerColor[k]);
      }
      await LibraryCornerBadge.setPattern(LibBadgeKind.unit, 5);
      await LibraryCornerBadge.setColor(LibBadgeKind.unit, 0xFF123456);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit), 5);
      expect(LibraryCornerBadge.colorFor(LibBadgeKind.unit), 0xFF123456);
      // 其它层级不动
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.top),
          kDefaultCornerPattern[LibBadgeKind.top]);
    });

    test('写入口每次变更都通知一次；真空操作不通知', () async {
      var n = 0;
      void onRev() => n++;
      LibraryCornerBadge.revision.addListener(onRev);
      addTearDown(() => LibraryCornerBadge.revision.removeListener(onRev));
      await LibraryCornerBadge.setColor(LibBadgeKind.top, 0xFF010203);
      expect(n, 1);
      // 同一个值再写：真空操作
      await LibraryCornerBadge.setColor(LibBadgeKind.top, 0xFF010203);
      expect(n, 1);
      await LibraryCornerBadge.setPattern(LibBadgeKind.top, 6);
      expect(n, 2);
      await LibraryCornerBadge.resetKind(LibBadgeKind.top);
      expect(n, 3);
    });

    test('落盘 → 读回：值经读函数可见', () async {
      await LibraryCornerBadge.setPattern(LibBadgeKind.basic, 7);
      await LibraryCornerBadge.setColor(LibBadgeKind.basic, 0xFFABCDEF);
      LibraryCornerBadge.resetDefaults();
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic),
          kDefaultCornerPattern[LibBadgeKind.basic]);
      await LibraryCornerBadge.load();
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic), 7);
      expect(LibraryCornerBadge.colorFor(LibBadgeKind.basic), 0xFFABCDEF);
    });
  });

  group('媒体库未设色时下级拿到它上屏的颜色', () {
    setUp(() {
      LibraryBadge.topOfUnit.addAll(topOfUnitIds(_tree()));
    });

    test('单元库：与媒体库卡片同色（不是自己的自动色）', () {
      final libColor = LibraryBadge.colorForUnit('TOP');
      expect(LibraryBadge.colorForUnit('TOP/MID'), libColor);
      expect(LibraryBadge.colorForUnit('node:TOP/MID'), libColor,
          reason: 'node: 前缀必须归一');
    });

    test('基础库词条：同一色', () {
      final libColor = LibraryBadge.colorForUnit('TOP');
      expect(LibraryBadge.basicColorFor('basic-deep', 'TOP/MID'), libColor);
    });

    test('媒体库设了自定义色：整棵继承（回归）', () {
      LibraryBadge.topCustom['TOP'] = 0xFF112233;
      expect(LibraryBadge.colorForUnit('TOP/MID'), 0xFF112233);
      expect(LibraryBadge.basicColorFor('basic-deep', 'TOP/MID'), 0xFF112233);
    });

    test('媒体库显式「自动分配」：向下不分发，下级回到自己的自动色', () {
      LibraryBadge.applySourceJson({'TOP': 'auto'});
      expect(LibraryBadge.colorForUnit('TOP/MID'),
          LibraryBadge.autoColorOf('TOP/MID'));
    });
  });

  group('LibraryBadge.load() 填完值要通知', () {
    test('单独 load 一次也自增 revision', () async {
      var n = 0;
      void onRev() => n++;
      LibraryBadge.revision.addListener(onRev);
      addTearDown(() => LibraryBadge.revision.removeListener(onRev));
      // 外观 applyStyleJson 内部本就自增一次，load 末尾再补一次——两次都
      // 必须发生在「填完值之后」，否则监听方读到的是半填状态（第二条用例
      // 证明读到的是新值）。这里只要求 load 必然通知，且不早退。
      final before = LibraryBadge.revision.value;
      await LibraryBadge.load();
      expect(LibraryBadge.revision.value, greaterThan(before));
    });

    test('load 后监听方读到的是新值', () async {
      LibraryBadge.custom['lib-x'] = 0xFF445566;
      await LibraryBadge.save();
      LibraryBadge.custom.clear();
      int? seen;
      void onRev() => seen = LibraryBadge.colorValueAt('lib-x');
      LibraryBadge.revision.addListener(onRev);
      addTearDown(() => LibraryBadge.revision.removeListener(onRev));
      await LibraryBadge.load();
      expect(seen, 0xFF445566);
    });

    test('源码：外观落盘不自增、load 末尾补一次', () {
      final src = File('lib/library_badge.dart').readAsStringSync();
      final loadAt = src.indexOf('static Future<void> load() async {');
      expect(loadAt, greaterThan(0));
      final body = src.substring(loadAt);
      final catchAt = body.indexOf('} catch (_) {}');
      expect(catchAt, greaterThan(0));
      // 外观那行在后、_bump 在 catch 之后：单独 load 也通知。
      final styleAt = body.indexOf('applySourceJson(');
      final bumpAt = body.indexOf('_bump()', catchAt);
      expect(styleAt, greaterThan(0));
      expect(bumpAt, greaterThan(catchAt), reason: 'load 末尾（catch 之后）必须有 _bump()');
    });
  });

  test('旧版写在 topCustom 的单元库颜色仍能读取（不回退自动色）', () {
    LibraryBadge.custom.clear();
    LibraryBadge.topCustom.clear();
    LibraryBadge.topCustom['U-legacy'] = 0xFF334455;
    expect(LibraryBadge.colorForUnit('U-legacy'), 0xFF334455);
    expect(LibraryBadge.colorValueAt('U-legacy'), 0xFF334455);
  });
}

