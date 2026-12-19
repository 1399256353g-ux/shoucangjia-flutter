// 「各库总播放量/水滴数排行榜」聚合逻辑（纯函数，便于测试）。
//
// 输入：
//  - libs:  /api/libraries 返回的 libraries 列表（含 id/name/baseOk/indexOk）
//  - stats: 以库 id 为键的作者统计（/api/author_stats.json 的 authors 或整份内容）
//  - metric: 'play' 或 'drop'
//
// 规则：
//  - 离线库（baseOk/indexOk 明确为 false）不参与排行
//  - 没有取到统计的库（stats 缺失）同样不参与，避免把网络失败当成 0
//  - 总播放量 = 作者 p 之和；总水滴数 = 作者 dr 之和
//  - 按所选指标降序，同分按库名、id 稳定排序
library;

import 'http_json.dart';
import 'json_num.dart';
import 'label_fallback.dart';

class LibraryRankRow {
  final String id;
  final String name;
  final int plays;
  final int drops;
  final bool online;
  /// 是否是服务端注册表里的**默认库**（`/api/libraries` 的 `default`）。
  ///
  /// 0.9.317：字段原名 `current`，界面写「当前」——那是单库时代的说法。
  /// 多库里没有任何一个库是「当前」，只有服务端指定的默认库；口径统一后
  /// 词条文字与网络设置/库管理的「默认」一致。
  final bool isDefault;
  final int rank;

  /// 这一行所属的单元库与媒体库（owner 2026-12-08 的层级筛选）。
  /// 归属由调用方按 `path` 前缀算好传进来，这里只存。
  final String unitId;
  final String unitName;
  final String topId;
  final String topName;

  const LibraryRankRow({
    required this.id,
    required this.name,
    required this.plays,
    required this.drops,
    required this.online,
    required this.isDefault,
    required this.rank,
    this.unitId = '',
    this.unitName = '',
    this.topId = '',
    this.topName = '',
  });

  int score(String metric) => metric == 'drop' ? drops : plays;

  /// 只改名次的副本；其余字段**全部原样带过去**。
  ///
  /// 0.9.598：`rankOrder` 原先手写 `LibraryRankRow(...)` 重建每一行，
  /// 漏了 `unitId/unitName/topId/topName` 四个归属字段——于是「各库排行」
  /// 页面只要切一次指标（`rankOrder` 是重新排名的唯一出口），所有行的
  /// 归属就变成空串：页面上方的「媒体库 / 单元库」两个下拉只剩「全部」
  /// （`_levelFilterBar` 靠 `topId`/`unitId` 收集选项），已经选中的层级筛选
  /// 也当场失效（`_filteredRows` 比的是这两个字段），点进库页时的来源词条
  /// 一起消失。重建式拷贝每加一个字段都要记得同步一次，正是这个缺口的根
  /// 因，所以改成显式 copy（新增字段不会再用「忘记加一行」的方式丢掉）。
  LibraryRankRow withRank(int value) => LibraryRankRow(
        id: id,
        name: name,
        plays: plays,
        drops: drops,
        online: online,
        isDefault: isDefault,
        rank: value,
        unitId: unitId,
        unitName: unitName,
        topId: topId,
        topName: topName,
      );
}

/// 库在线判定：`baseOk` / `indexOk` 任一为假即离线。
///
/// 不能写 `== false`：服务端把这两个字段发成 `0` / `"false"` / `"no"` 时
/// 裸比较一个都不认，离线库会被当成在线去请求 author_stats，排行榜里显示
/// 0 播放（看起来像「数据丢了」）。三态解析只有 `json_num.boolOrNull` 一份。
bool libraryOnline(Map<String, dynamic> lib) {
  final base = boolOrNull(lib['baseOk']);
  if (base != null && !base) return false;
  final index = boolOrNull(lib['indexOk']);
  if (index != null && !index) return false;
  return true;
}

/// 把 `id → 名字` 表按显示名升序排好（同名再按 id，保证稳定）。
///
/// 层级筛选的下拉项靠它排序。规则放在这里而不是页面里：页面自己写比较器
/// 会形成第二套排序口径，契约测试也不允许页面持有比较器。
/// 按显示名给 id 列表排序（层级筛选树用）。
List<String> sortedIdsByName(
    Iterable<String> ids, String Function(String id) nameOf) {
  final list = ids.toList();
  list.sort((x, y) {
    final c = nameOf(x).compareTo(nameOf(y));
    return c != 0 ? c : x.compareTo(y);
  });
  return list;
}

/// 按显示名给榜单行排序（单元库展开区里的基础库列表）。
List<LibraryRankRow> sortedRowsByName(
    List<LibraryRankRow> rows, String Function(LibraryRankRow r) nameOf) {
  final list = [...rows];
  list.sort((x, y) {
    final c = nameOf(x).compareTo(nameOf(y));
    return c != 0 ? c : x.id.compareTo(y.id);
  });
  return list;
}

List<MapEntry<String, String>> sortedByName(Map<String, String> m) {
  final list = m.entries.toList();
  list.sort((x, y) {
    final c = x.value.compareTo(y.value);
    return c != 0 ? c : x.key.compareTo(y.key);
  });
  return list;
}


/// 从一份 author_stats 响应中取出 authors 映射。
Map<String, dynamic> statsAuthors(dynamic raw) {
  final m = mapOrNull(raw);
  if (m == null) return const {};
  return mapOrNull(m['authors']) ?? const {};
}

/// 汇总单个库的播放/水滴。
///
/// 用饱和加法（[addSat]）：服务端把某个作者的计数写成 int 上限时，
/// 两个库条目相加就能让总播放量变成负数（实测 `max + max = -2`），
/// 排行榜把该库排到最后并显示负值。
///
/// **负值不参与累加**：服务端下发 `p: -100` 这类条目时（计数器重置出错、
/// 占位值），旧实现直接相加，一个 `-100` 就能把整库的总播放量拉成
/// 负数（实测 `{'p': -100} + {'p': 50}` → `-50`），排行榜那行读作
/// 「-50 播放」，看起来像「播放量被扣掉了」。计数单价不存在负数，
/// 负条目按 0 计，与 `json_num.sumSat` / `AuthorGrade.score` 同一条口径。
({int plays, int drops}) libraryTotals(Map<String, dynamic> stats) {
  var plays = 0, drops = 0;
  for (final v in stats.values) {
    if (v is! Map) continue;
    final p = intOf(v['p']);
    final d = intOf(v['dr']);
    if (p > 0) plays = addSat(plays, p);
    if (d > 0) drops = addSat(drops, d);
  }
  return (plays: plays, drops: drops);
}

/// 排序规则（**唯一**）：指标分降序 → 播放量降序 → 库名升序 → id 升序。
///
/// 四级键里最后一级（id）保证唯一（[buildLibraryRank] 已按 id 去重），所以
/// 结果与入参顺序无关；不要去掉 id 这一级——只到库名为止时，两个同名库
/// （`(8) 🦶` 与 `(9) 🦶` 去序号后同名）名次会随服务端下发顺序变。
///
/// 0.9.319：这段比较器此前只存在于 [buildLibraryRank] 内部，页面切换指标时
/// 只改了 `score` 的取值，**没有重新排序**——「总播放量」榜前几名切到
/// 「总水滴数」后，右侧数字换成水滴数、左边名次仍是播放量的名次，两个字段
/// 互相矛盾。现在排序独立出口，切指标直接复用同一套规则。
int compareLibraryRank(LibraryRankRow a, LibraryRankRow b, String metric) {
  final c = b.score(metric).compareTo(a.score(metric));
  if (c != 0) return c;
  final p = b.plays.compareTo(a.plays);
  if (p != 0) return p;
  final n = a.name.compareTo(b.name);
  if (n != 0) return n;
  return a.id.compareTo(b.id);
}

/// 按所选指标重新排名（不改变行本身，只改顺序与 `rank`）。
List<LibraryRankRow> rankOrder(List<LibraryRankRow> rows, String metric) {
  final sorted = [...rows]..sort((a, b) => compareLibraryRank(a, b, metric));
  // 名次是唯一被改的字段：归属（单元库/媒体库）必须跟着行走，
  // 否则切一次指标就把层级筛选与库页来源词条一起清空（见 [withRank]）。
  return [
    for (var i = 0; i < sorted.length; i++) sorted[i].withRank(i + 1),
  ];
}

List<LibraryRankRow> buildLibraryRank({
  required List<Map<String, dynamic>> libs,
  required Map<String, Map<String, dynamic>> stats,
  required String metric,
  String? defaultLib,
  Map<String, ({String unitId, String unitName, String topId, String topName})>
      ownership = const {},
}) {
  final rows = <LibraryRankRow>[];
  final seen = <String>{};
  for (final lib in libs) {
    final id = '${lib['id'] ?? ''}';
    if (id.isEmpty) continue;
    // 同一个库 id 出现两次（聚合时两台服务端报同一个库、或旧格式重注册）
    // 会产出两行**完全等键**的记录：`score`/`plays`/`name`/`id` 四项全相等，
    // 而 `List.sort` 不保证稳定——同一份数据刷两次，两行名次岔开（1/2 变 2/1）。
    // 库 id 是唯一标识，重复项按第一条计入（与 `lib_id` 去重同一口径）。
    if (!seen.add(id)) continue;
    final online = libraryOnline(lib);
    if (!online) continue;
    final st = stats[id];
    if (st == null) continue; // 统计不可用，视为离线
    final t = libraryTotals(st);
    final own = ownership[id];
    rows.add(LibraryRankRow(
      id: id,
      // 回落规则与设置页/筛选面板共用 `labelOrId`：只判 `isEmpty` 时，
      // 服务端下发纯空格名字会把一条看不见的空白画成榜上库名。
      name: labelOrId(id, '${lib['name'] ?? ''}'),
      plays: t.plays,
      drops: t.drops,
      online: online,
      isDefault: defaultLib != null && defaultLib == id,
      rank: 0,
      unitId: own?.unitId ?? '',
      unitName: own?.unitName ?? '',
      topId: own?.topId ?? '',
      topName: own?.topName ?? '',
    ));
  }
  // 排序与名次只由 [rankOrder] 一处产出（与页面切指标时同一套规则）。
  return rankOrder(rows, metric);
}

bool matchesRankScope(String id, String unitId, {
  required Set<String> basics,
  required Set<String> units,
}) => basics.isNotEmpty ? basics.contains(id) : units.isEmpty || units.contains(unitId);

/// 按筛选集合过滤榜行（库排行专用，纯函数，便于直接测试）。
///
/// 判定顺序：基础库集合非空 → 只认基础库 id；否则单元库集合非空 → 认单元库 id；
/// 都为空 → 全部。页面不再自己写这段逻辑，避免「树里是 A 套 id、行里是 B 套」。
List<LibraryRankRow> filterRankRows(
  List<LibraryRankRow> rows, {
  Set<String> basics = const <String>{},
  Set<String> units = const <String>{},
}) {
  if (basics.isEmpty && units.isEmpty) return [...rows];
  return [
    for (final r in rows)
      if (matchesRankScope(r.id, r.unitId, basics: basics, units: units))
        r,
  ];
}
