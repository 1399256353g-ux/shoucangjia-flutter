import 'package:flutter/material.dart'
    show Border, BorderRadius, BoxDecoration, Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';

/// 0.9.359：渲染层把底纹与边框拆成两层（边框不参与布局测量），
/// `LibraryBadge.decorationFor` 已删。测试要「一眼看形状」时用这个本地合成体：
/// 圆角取两层中任一（两层的圆角必须相同），边框取前景层，底纹取填充层。
BoxDecoration _entryDeco(LibEntryKind kind, int argb) {
  final fill = LibraryBadge.fillDecorationFor(kind, argb);
  final border = LibraryBadge.borderDecorationFor(kind);
  return BoxDecoration(
    color: fill.color,
    borderRadius: fill.borderRadius,
    border: border.border,
  );
}


UnitLibrary _tree() {
  BasicLib b(String id, String name, String rel) =>
      BasicLib(id: id, name: name, rel: rel, bigId: '', authors: 0, works: 0);
  LibNode n(String rel) => LibNode(id: rel, rel: rel, name: rel);

  final deep = UnitLibrary(
    node: n('TOP/MID'),
    basics: [b('basic-deep', 'Deep', 'TOP/MID/Deep')],
    children: const [],
  );
  final mid = UnitLibrary(
    node: n('TOP'),
    basics: [b('basic-mid', 'Mid', 'TOP/Mid')],
    children: [deep],
  );
  final other = UnitLibrary(
    node: n('OTHER'),
    basics: [b('basic-other', 'Other', 'OTHER/Thing')],
    children: const [],
  );
  return UnitLibrary(
    node: const LibNode(id: 'secret', rel: '', name: 'SECRET'),
    basics: const [],
    children: [mid, other],
  );
}

void main() {
  setUp(() {
    LibraryBadge.custom.clear();
    LibraryBadge.topCustom.clear();
    LibraryBadge.basicCustom.clear();
    LibraryBadge.topOfUnit.clear();
  });

  test('顶级单元库色向下继承给其下单元库（结构表，不看名称文本）', () {
    final root = _tree();
    final topOf = topOfUnitIds(root);
    expect(topOf['TOP'], 'TOP');
    expect(topOf['TOP/MID'], 'TOP');
    expect(topOf['OTHER'], 'OTHER');
    // 根自身（SECRET）没有上级
    expect(topOf.containsKey('secret'), isFalse);

    LibraryBadge.topOfUnit.addAll(topOf);
    LibraryBadge.topCustom['TOP'] = 0xFF112233;

    // 未设自定义色的下级单元库继承顶级色
    expect(LibraryBadge.colorForUnit('TOP/MID'), 0xFF112233);
    // 另一个顶级单元库不受影响
    expect(LibraryBadge.colorForUnit('OTHER'), isNot(0xFF112233));
  });

  test('单元库自定义色优先于继承色', () {
    final root = _tree();
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));
    LibraryBadge.topCustom['TOP'] = 0xFF112233;
    LibraryBadge.custom['TOP/MID'] = 0xFFAABBCC;
    expect(LibraryBadge.colorForUnit('TOP/MID'), 0xFFAABBCC);
    expect(LibraryBadge.colorForUnit('node:TOP/MID'), 0xFFAABBCC);
  });

  test('基础库自定义色优先级最高：本库 > 单元库 > 顶级 > 自动', () {
    final root = _tree();
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));
    LibraryBadge.topCustom['TOP'] = 0xFF112233;

    // 只有继承
    expect(LibraryBadge.basicColorFor('basic-deep', 'TOP/MID'), 0xFF112233);
    // 单元库自定义
    LibraryBadge.custom['TOP/MID'] = 0xFF445566;
    expect(LibraryBadge.basicColorFor('basic-deep', 'TOP/MID'), 0xFF445566);
    // 基础库自定义最高
    LibraryBadge.basicCustom['basic-deep'] = 0xFF778899;
    expect(LibraryBadge.basicColorFor('basic-deep', 'TOP/MID'), 0xFF778899);
  });

  test('撤销顶级色后回到自动配色（不残留继承）', () {
    final root = _tree();
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));
    LibraryBadge.topCustom['TOP'] = 0xFF112233;
    expect(LibraryBadge.colorForUnit('TOP/MID'), 0xFF112233);
    LibraryBadge.topCustom.remove('TOP');
    // 0.9.390：撤销后链上已无「设过色」的层，但媒体库根本身仍在按自动配色
    // 上屏（它的卡片拿到了一个色块）——下级必须与它同色，而不是各自自动配色。
    final libColor = LibraryBadge.colorForUnit('TOP');
    expect(LibraryBadge.colorForUnit('TOP/MID'), libColor);
    // 媒体库显式选「自动分配」= 这一层不下发：仍回到本层自动色。
    // 期望值在改来源**之前**取：autoColorOf 对 'TOP' 本就与自动色无关，
    // 但先算出来读起来更清楚。
    final midAuto = LibraryBadge.autoColorOf('TOP/MID');
    // 表里存的是线上写法 'auto' / 'custom'，不是枚举名（枚举名读回来会
    // 落进 default 分支 = 继承），所以这里写 'auto'。
    LibraryBadge.applySourceJson({'TOP': 'auto'});
    expect(LibraryBadge.colorForUnit('TOP/MID'), midAuto);
    LibraryBadge.applySourceJson(const <String, dynamic>{});
  });

  test('词条层级判定：媒体库 / 单元库 / 基础库 / 作者四档，且无 other', () {
    final root = _tree();
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));
    // 0.9.400：「媒体库词条」只给**连接的库根**（`media:<server>`，rel 为空）。
    // 真实结构里库根自己不登记进 topOfUnit（topOfUnitIds 从 root.children 起走），
    // 所以旧断言「TOP 这个单元库 = 媒体库档」原本靠的是「表里查不到就当中继」
    // 这条推断——它同时也是设置页「媒体库」行永远拿不到 topCustom 的根因。
    // 现在判定与 UnitLibrary.isMediaRoot 同源：库根是媒体库，下面的单元库是单元库。
    expect(UnitLibrary(
      node: const LibNode(
          id: 'media:s1', rel: '', name: 'MEDIA', serverId: 's1'),
      basics: const <BasicLib>[],
      children: const <UnitLibrary>[],
    ).isMediaRoot, isTrue);
    expect(LibraryBadge.entryKindOfUnit('media:s1'), LibEntryKind.top);
    // `node:` 只剥一层，剥完是 `media:s1` —— 不构造语义不存在的 `node:media:`。
    expect(LibraryBadge.entryKindOfUnit('TOP'), LibEntryKind.unit);
    expect(LibraryBadge.entryKindOfUnit('TOP/MID'), LibEntryKind.unit);
    expect(LibraryBadge.entryKindOfUnit('OTHER'), LibEntryKind.unit);
    // owner 2026-11-26：删掉 `other` 档（「其它（作者卡等）」没人知道控制哪里）。
    // 无归属词条按「单元库」画，不再单列一档。
    expect(LibraryBadge.entryKindOfUnit('secret'), LibEntryKind.unit);
    expect(LibraryBadge.entryKindOfUnit(''), LibEntryKind.unit);
    expect(LibraryBadge.entryKindOfUnit('未知库'), LibEntryKind.unit);
    // 0.9.345：规则原文是四种（媒体库/单元库/基础库/作者）。删 `other`
    // 是因为那一档没有调用点；作者那一档此前借用了 `unit` 的外观，
    // 现在独立成 `author`，设置页能单独调它。
    expect(LibEntryKind.values.length, 4,
        reason: '规则规定四种词条；少一档就会有一类词条无法自定义');
    expect(LibEntryKind.values.contains(LibEntryKind.author), isTrue);
    expect(LibEntryKind.values.map((e) => e.name), isNot(contains('other')));
  });

  test('三层级词条外观：圆角与内边距一致，只有边框/底纹不同', () {
    final kinds = LibEntryKind.values;
    final decos = [
      for (final k in kinds) _entryDeco(k, 0xFF336699)
    ];
    // 圆角完全一致（形状一致）
    final radii = {
      for (final d in decos) (d.borderRadius as BorderRadius).topLeft.x
    };
    expect(radii.length, 1);
    // 边框宽度两两不同（媒体库最粗、基础库最细）。
    // 边框画在 decoration 里（与原始实现同路径）。
    final widths = [for (final d in decos) (d.border as Border).top.width
    ];
    expect(widths[0] > widths[1], isTrue);
    expect(widths[1] > widths[2], isTrue);
    // 底纹透明度各不相同
    final alphas = {
      for (final d in decos) (d.color as Color).a
    };
    expect(alphas.length, kinds.length);
  });
}
