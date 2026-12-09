// 第二百五十批：各库排行「切指标重排」后，层级归属不许丢。
//
// 缺口（0.9.597 线上版本）：`library_rank.rankOrder` 是「按指标重新排名」的
// 唯一出口，而它用 `LibraryRankRow(...)` 逐字段重建每一行，只带了
// `id/name/plays/drops/online/isDefault/rank` —— 漏了 owner 2026-12-08 加的
// 层级归属 `unitId/unitName/topId/topName`。于是各库排行页只要点一下
// 「总水滴数」：
//   * 顶部「媒体库 / 单元库」下拉的选项来自 `topId`/`unitId`，当场只剩「全部」；
//   * 已经选中的层级筛选（`_filteredRows` 比这两个字段）当场失效，列表回全量；
//   * 点进库页时的来源词条（`sourceLabel/sourceMediaLabel`）一起变空。
// 这不是「少显示一个字段」，是同一份行数据被另一个出口换成了残缺副本。
//
// 只断言纯数据（不截图、不启页面、不碰媒体）。
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_rank.dart';

void main() {
  const ownership = <String,
      ({String unitId, String unitName, String topId, String topName})>{
    'a': (unitId: 'u1', unitName: '单元一', topId: 't1', topName: '媒体一'),
    'b': (unitId: 'u2', unitName: '单元二', topId: 't1', topName: '媒体一'),
  };
  final libs = <Map<String, dynamic>>[
    {'id': 'a', 'name': 'A', 'baseOk': true, 'indexOk': true},
    {'id': 'b', 'name': 'B', 'baseOk': true, 'indexOk': true},
  ];
  final stats = <String, Map<String, dynamic>>{
    'a': {
      'x': {'p': 100, 'dr': 1},
    },
    'b': {
      'x': {'p': 10, 'dr': 50},
    },
  };

  test('buildLibraryRank 带出归属', () {
    final rows = buildLibraryRank(
      libs: libs,
      stats: stats,
      metric: 'play',
      ownership: ownership,
    );
    final a = rows.firstWhere((r) => r.id == 'a');
    expect(a.unitId, 'u1');
    expect(a.unitName, '单元一');
    expect(a.topId, 't1');
    expect(a.topName, '媒体一');
  });

  test('切指标重排后归属仍在（四个字段逐行保留）', () {
    final rows = buildLibraryRank(
      libs: libs,
      stats: stats,
      metric: 'play',
      ownership: ownership,
    );
    final byDrop = rankOrder(rows, 'drop');
    expect(byDrop.map((e) => e.id).toList(), ['b', 'a'], reason: '水滴多的在前');
    expect(byDrop.map((e) => e.rank).toList(), [1, 2]);
    for (final r in byDrop) {
      final o = ownership[r.id]!;
      expect(r.unitId, o.unitId, reason: '${r.id} 的单元库归属丢了（层级筛选会失效）');
      expect(r.unitName, o.unitName);
      expect(r.topId, o.topId, reason: '${r.id} 的媒体库归属丢了（下拉会只剩「全部」）');
      expect(r.topName, o.topName);
    }
  });

  test('反复切换指标归属不会逐次衰减', () {
    var rows = buildLibraryRank(
      libs: libs,
      stats: stats,
      metric: 'play',
      ownership: ownership,
    );
    for (var i = 0; i < 6; i++) {
      rows = rankOrder(rows, i.isEven ? 'drop' : 'play');
    }
    for (final r in rows) {
      final o = ownership[r.id]!;
      expect(r.unitId, o.unitId);
      expect(r.topId, o.topId);
    }
  });

  test('无归属数据时保持空串（不编造）', () {
    final rows = buildLibraryRank(libs: libs, stats: stats, metric: 'play');
    final reordered = rankOrder(rows, 'drop');
    for (final r in reordered) {
      expect(r.unitId, '');
      expect(r.topId, '');
    }
  });

  test('withRank 只换名次，其余字段逐个相同', () {
    final rows = buildLibraryRank(
      libs: libs,
      stats: stats,
      metric: 'play',
      ownership: ownership,
    );
    final r = rows.first;
    final moved = r.withRank(9);
    expect(moved.rank, 9);
    expect(moved.id, r.id);
    expect(moved.name, r.name);
    expect(moved.plays, r.plays);
    expect(moved.drops, r.drops);
    expect(moved.online, r.online);
    expect(moved.isDefault, r.isDefault);
    expect(moved.unitId, r.unitId);
    expect(moved.topId, r.topId);
  });
}
