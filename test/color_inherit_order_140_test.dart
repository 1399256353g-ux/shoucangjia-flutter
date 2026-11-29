import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';

/// owner 2026-11-29：0.9.395 遗留清单第 4 条——本层设过色、来源表写着继承
/// 上级时，本层词条与它下级的分发链必须给出同一个答案。此前 colorForUnit
/// 先按来源表分支（inheritTop → 直接上行），而下级分发链走 _upstreamOf 把
/// 本层当分发源——同一条链两个说法。现在 colorForUnit 先看本层值。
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
    return top;
  }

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

  test('本层有值 + 来源表说 inheritTop → 本层词条用本层值', () async {
    final root = buildTree();
    LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));

    const local = 0xFF112233;
    await LibraryBadge.setTopColor('TOP', 0xFF445566);
    await LibraryBadge.setColor('MID', local);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'lib_colors_v1': '{"MID":${0xFF112233}}',
    });
    await LibraryBadge.load();
    expect(LibraryBadge.sourceFor('MID'), BadgeColorSource.inheritTop);

    expect(LibraryBadge.colorForUnit('MID'), local);
  });

  test('同一场景下，子级分发链仍把 MID 当分发源 → 两处答案一致', () async {
    final root = buildTree();
    LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));

    const local = 0xFF112233;
    await LibraryBadge.setTopColor('TOP', 0xFF445566);
    await LibraryBadge.setColor('MID', local);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'lib_colors_v1': '{"MID":${0xFF112233}}',
    });
    await LibraryBadge.load();

    expect(LibraryBadge.colorForUnit('LEAF'), local);
    expect(LibraryBadge.basicColorFor('lib-leaf', 'LEAF'), local);
    expect(LibraryBadge.colorForUnit('MID'), LibraryBadge.colorForUnit('LEAF'));
  });

  test('来源 autoAssign 仍旧优先：本层残留旧值不得顶掉自动配色', () async {
    final root = buildTree();
    LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));

    await LibraryBadge.setColor('MID', 0xFF112233);
    await LibraryBadge.setSource('MID', BadgeColorSource.autoAssign);
    const order = <String>['TOP', 'MID', 'LEAF'];
    final auto = LibraryBadge.autoColorOf('MID', order: order);
    expect(LibraryBadge.colorForUnit('MID', order: order), auto);
  });

  // 0.9.398 起本条按「一个库只有一个答案」更新（不是放宽）：此前
  // `allowCustom:false` 只跳过第一趟查色、第二趟又查同一张表，于是同一个库
  // 在卡片上（allowCustom 默认 true）显示本层色、在派生路径上显示上一层色。
  // 现在 `allowCustom` 只影响「来源=自定义却没有值」时是否回落自动配色，
  // 本层有值就以本层为准——与 [hasOwnColor] / 分发链早就是这个口径。
  test('本层有值时 allowCustom 与否同一个答案（只影响固定自定义的空值回落）',
      () async {
    final root = buildTree();
    LibraryBadge.parentOfUnit.addAll(parentOfUnitIds(root));
    LibraryBadge.topOfUnit.addAll(topOfUnitIds(root));

    await LibraryBadge.setTopColor('TOP', 0xFF445566);
    await LibraryBadge.setColor('MID', 0xFF112233);

    expect(LibraryBadge.colorForUnit('MID', allowCustom: false), 0xFF112233,
        reason: '本层设过色就以本层为准，派生路径不能给出另一个值');
    expect(LibraryBadge.colorForUnit('MID', allowCustom: false),
        LibraryBadge.colorForUnit('MID'),
        reason: '同一个库在两处必须同色');
  });
}
