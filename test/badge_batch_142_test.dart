import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/basic_lib_page.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';
import 'dart:io';

/// 第一百四十二批（0.9.398）契约：
///  1. 基础库页作者卡必须贴基础库词条（三级词条都要贴到位置）；
///  2. 生成资格只有末级单元库（结构表单一判据）；
///  3. 后缀 / 外观的「显式选过」与「从未设过」可区分，且落盘往返；
///  4. 同一个库 `allowCustom` 与否只有一个颜色；
///  5. 设置页折叠摘要计数与列表同源。
void main() {
  BasicLib basic(String id) => BasicLib(
      id: id, name: id, rel: id, bigId: '', authors: 1, works: 1);

  UnitLibrary buildTree() {
    final leaf = UnitLibrary(
      node: const LibNode(id: 'LEAF', rel: 'TOP/MID/LEAF', name: 'LEAF'),
      basics: <BasicLib>[basic('lib-leaf')],
      children: const <UnitLibrary>[],
    );
    final mid = UnitLibrary(
      node: const LibNode(id: 'MID', rel: 'TOP/MID', name: 'MID'),
      basics: const <BasicLib>[],
      children: <UnitLibrary>[leaf],
    );
    final top = UnitLibrary(
      node: const LibNode(
          id: 'TOP', rel: 'TOP', name: 'TOP', serverId: 's1', serverBase: 'http://n'),
      basics: const <BasicLib>[],
      children: <UnitLibrary>[mid],
    );
    // 结构根下面才是各连接的媒体库根（与真实树同形）：只有包一层根，
    // `parentOfUnitIds` 才会登记 TOP → media:s1（否则 TOP 被当成根、没上级）。
    return UnitLibrary(
      node: const LibNode(
          id: 'media:s1', rel: '', name: 'NAS', serverId: 's1', serverBase: 'http://n'),
      basics: const <BasicLib>[],
      children: <UnitLibrary>[top],
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LibraryBadge.custom.clear();
    LibraryBadge.topCustom.clear();
    LibraryBadge.basicCustom.clear();
    LibraryBadge.topOfUnit.clear();
    LibraryBadge.parentOfUnit.clear();
    LibraryBadge.applyStyleJson(null);
    await LibraryBadge.load();
  });

  group('1. 基础库页作者卡贴基础库词条', () {
    testWidgets('调用方给色 → 页面用它（与卡片同一条链）', (tester) async {
      final page = BasicLibPage(
        basic: basic('lib-001'),
        urlOf: (path, {lib}) => Uri.parse('http://127.0.0.1:1$path'),
        headersOf: ([lib]) => const <String, String>{},
        mediaUrlOf: (path, {lib}) => 'http://127.0.0.1:1$path',
        onOpenAuthor: (_, __) {},
        basicColor: 0xFF123456,
      );
      expect(page.effectiveBasicColor, 0xFF123456);
    });

    test('没给色时页面自己算 basicColorFor（设置页/测试路径）', () {
      final page = BasicLibPage(
        basic: basic('lib-001'),
        urlOf: (path, {lib}) => Uri.parse('http://127.0.0.1:1$path'),
        headersOf: ([lib]) => const <String, String>{},
        mediaUrlOf: (path, {lib}) => 'http://127.0.0.1:1$path',
        onOpenAuthor: (_, __) {},
        sourceUnitId: 'A/B',
      );
      expect(page.effectiveBasicColor,
          LibraryBadge.basicColorFor('lib-001', 'A/B'));
    });

    test('源码：作者卡带基础库词条，且走唯一取值处', () {
      final src = File('lib/basic_lib_page.dart').readAsStringSync();
      expect(src.contains('kind: LibEntryKind.basic'), isTrue,
          reason: '基础库词条必须贴到作者卡上（owner：「基础库词条啊！！！」）');
      expect(src.contains('color: widget.effectiveBasicColor'), isTrue);
      expect(RegExp(r'LibraryBadge\.basicColorFor\(').allMatches(src).length, 1,
          reason: '页面只在一处算基础库色，其余走 effectiveBasicColor');
    });

    test('源码：调用方（main.openBasic）传 basicColor，且带注册表顺序', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('basicColor: LibraryBadge.basicColorFor('), isTrue,
          reason: '卡片走的是带 order 的链，页面自己算会退到 id 散列');
      expect(src.contains('order: UnitBadgeRegistry.orderOr(unitOrder)'),
          isTrue);
    });
  });

  group('2. 生成资格：只有末级单元库', () {
    test('有下级的不是末级；没有下级的是末级', () {
      final root = buildTree();
      LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
      LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));

      expect(LibraryBadge.isLeafUnitFor('TOP'), isFalse);
      expect(LibraryBadge.isLeafUnitFor('MID'), isFalse);
      expect(LibraryBadge.isLeafUnitFor('LEAF'), isTrue);
    });

    test('node: 前缀与裸 rel 是同一个库', () {
      final root = buildTree();
      LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
      LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));
      expect(LibraryBadge.isLeafUnitFor('node:TOP/MID/LEAF'),
          LibraryBadge.isLeafUnitFor('TOP/MID/LEAF'),
          reason: '带 node: 前缀的写法必须与裸 rel 判成同一个库');
      expect(LibraryBadge.isLeafUnitFor('node:TOP/MID'),
          LibraryBadge.isLeafUnitFor('TOP/MID'));
    });

    test('空 id / secret / 结构未知都不谎报「没资格」', () {
      expect(LibraryBadge.isLeafUnitFor(''), isFalse);
      expect(LibraryBadge.isLeafUnitFor('secret'), isFalse);
      expect(LibraryBadge.isLeafUnitFor('X/Y'), isTrue,
          reason: '没有证据说它有下级，就按末级处理');
    });

    test('设置页副标题用的是同一个判据', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('LibraryBadge.isLeafUnitFor(id)'), isTrue);
      expect(RegExp(r'非末梢').hasMatch(src), isFalse,
          reason: '内部结构叫法不进界面');
    });
  });

  group('3. 显式选过 vs 从未设过（后缀 / 外观）', () {
    test('新装都不是显式', () {
      expect(LibraryBadge.isEmojiExplicit('A'), isFalse);
      expect(LibraryBadge.isStyleExplicit(LibEntryKind.top), isFalse);
    });

    test('后缀：选了「无后缀」也能与从未设过区分', () async {
      await LibraryBadge.setEmoji('A', '');
      expect(LibraryBadge.ownEmoji('A'), '');
      expect(LibraryBadge.isEmojiExplicit('A'), isTrue);
      expect(LibraryBadge.isEmojiExplicit('B'), isFalse);
    });

    test('后缀：已显式且值没变是真空操作（不通知）', () async {
      await LibraryBadge.setEmoji('A', '🔥');
      final v = LibraryBadge.revision.value;
      await LibraryBadge.setEmoji('A', '🔥');
      expect(LibraryBadge.revision.value, v);
    });

    test('后缀：落盘往返保留值与标记；旧盘（纯值表）出现过的 id 算显式', () async {
      await LibraryBadge.setEmoji('A', '🔥');
      await LibraryBadge.setEmoji('B', '');
      final raw = LibraryBadge.encodeEmoji();
      expect(raw.contains('"ex"'), isTrue);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'lib_badge_emoji_v1': raw,
      });
      await LibraryBadge.load();
      expect(LibraryBadge.ownEmoji('A'), '🔥');
      expect(LibraryBadge.isEmojiExplicit('A'), isTrue);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'lib_badge_emoji_v1': '{"C":"⭐"}',
      });
      await LibraryBadge.load();
      expect(LibraryBadge.isEmojiExplicit('C'), isTrue,
          reason: '旧盘写下过后缀就是显式选过');
    });

    test('外观：选中默认值仍算显式；恢复默认同时撤标记', () async {
      final d = LibraryBadge.styleFor(LibEntryKind.unit);
      await LibraryBadge.setStyle(LibEntryKind.unit, d);
      expect(LibraryBadge.isStyleExplicit(LibEntryKind.unit), isTrue);
      await LibraryBadge.resetStyle(LibEntryKind.unit);
      expect(LibraryBadge.isStyleExplicit(LibEntryKind.unit), isFalse);
      expect(LibraryBadge.styleFor(LibEntryKind.unit), d);
    });

    test('外观：只落显式档位，读回不把「从未设过」变成「设过」', () async {
      const thick = EntryStyle(
          borderWidth: 2.0, borderAlpha: 0.8, fillAlpha: 0.8);
      await LibraryBadge.setStyle(LibEntryKind.basic, thick);
      final raw = LibraryBadge.encodeStyle();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'lib_entry_style_v1': raw,
      });
      await LibraryBadge.load();
      expect(LibraryBadge.isStyleExplicit(LibEntryKind.basic), isTrue);
      expect(LibraryBadge.isStyleExplicit(LibEntryKind.author), isFalse);
      expect(LibraryBadge.styleFor(LibEntryKind.basic).borderWidth, 2.0);
    });
  });

  group('4. 一个库只有一个颜色', () {
    test('本层设过色时只有一个答案', () {
      final root = buildTree();
      LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
      LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));
      LibraryBadge.topCustom['TOP'] = 0xFF445566;
      LibraryBadge.custom['MID'] = 0xFF112233;

      expect(LibraryBadge.colorForUnit('MID'), 0xFF112233);
    });

    test('源码：colorForUnit 已无 allowCustom 参数（声明即失效）', () {
      final src = File('lib/library_badge.dart').readAsStringSync();
      expect(src.contains('bool allowCustom'), isFalse,
          reason: '声明了却不再被读的参数 = 调用方以为能改结果；已整段删除');
      expect(RegExp(r'if \(allowCustom\) \{').hasMatch(src), isFalse,
          reason: '同一张色表查两遍、其中一遍被 allowCustom 关掉 = 两个答案');
    });
  });

  group('5. 折叠摘要计数与列表同源', () {
    test('源码：后缀按显式标记、外观计入摘要', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('LibraryBadge.isEmojiExplicit('), isTrue);
      expect(src.contains('LibraryBadge.isStyleExplicit('), isTrue);
      expect(src.contains(' · 外观 '), isTrue);
    });
  });
}
