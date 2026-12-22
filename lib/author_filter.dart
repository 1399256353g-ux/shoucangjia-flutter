/// J10：作者筛选工具的纯逻辑。
///
/// 维度：
///   - 基础库多选 / 旧分组多选（同一维度内取并集，任一命中即可）
///   - 等级多选（D/C/B/A/S）
///   - 作品类型多选（视频/图片/合集/图文）
/// 不同维度之间叠加（AND）；某个维度空集合表示不限制。
/// 另提供 `/api/lib/<id>/index.json` 的 `kinds` 解析与结果计数。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'author_grade.dart';
import 'prefs_json.dart';
import 'level_names.dart';
import 'lib_id.dart';
import 'library_badge.dart' show LibEntryKind;
import 'http_json.dart';
import 'json_num.dart';

import 'work_forms.dart';
import 'stable_order.dart';

class AuthorBigNode {
  final String id;
  final String name;
  const AuthorBigNode({required this.id, required this.name});
}

class AuthorLibNode {
  final String id;
  final String name;
  final String bigId;
  const AuthorLibNode({
    required this.id,
    required this.name,
    this.bigId = '',
  });
}

/// 作者筛选状态；全部为空即“未筛选”。
class AuthorFilterState {
  /// J10 旧维度：基础库 / 旧分组 `big_id`（保留以兼容历史数据与测试）。
  final Set<String> basics;
  final Set<String> bigs;

  /// L5 新维度：单元库（作者总览/推荐/排行统一按此筛选）。
  final Set<String> units;

  /// P3：顶级节点（＝每个连接的媒体库根）维度。
  ///
  /// 与 [units] 是包含关系：选中某个顶级节点即收敛到它的整棵子树，
  /// 两条维度同时存在时按「单元库维度内取并集」的既有语义合并——
  /// 顶级节点命中同样算库维度命中，不会与单元库筛选互相覆盖。
  final Set<String> tops;
  final Set<String> grades;
  final Set<String> types;

  AuthorFilterState({
    Set<String>? basics,
    Set<String>? bigs,
    Set<String>? units,
    Set<String>? tops,
    Set<String>? grades,
    Set<String>? types,
  })  : basics = {...?basics},
        bigs = {...?bigs},
        units = {...?units},
        tops = {...?tops},
        grades = {...?grades},
        types = {...?types};

  bool get isActive =>
      basics.isNotEmpty ||
      bigs.isNotEmpty ||
      units.isNotEmpty ||
      tops.isNotEmpty ||
      grades.isNotEmpty ||
      types.isNotEmpty;

  int get activeCount =>
      basics.length +
      bigs.length +
      units.length +
      tops.length +
      grades.length +
      types.length;

  AuthorFilterState copy() => AuthorFilterState(
        basics: basics,
        bigs: bigs,
        units: units,
        tops: tops,
        grades: grades,
        types: types,
      );

  /// 去掉「作品类型」维度后的副本。
  ///
  /// owner 2026-12-08：「作者排行榜筛选里就不该有作品筛选」。排行榜每行是
  /// **作者**，没有作品类型数据；而筛选是全 App 共享并落盘的，在推荐页勾过
  /// 的作品类型会被带到排行榜，把整张榜筛空且看不出原因。
  AuthorFilterState withoutWorkTypes() => AuthorFilterState(
        basics: basics,
        bigs: bigs,
        units: units,
        tops: tops,
        grades: grades,
      );

  void clear() {
    basics.clear();
    bigs.clear();
    units.clear();
    tops.clear();
    grades.clear();
    types.clear();
  }

  void toggleBasic(String id) {
    if (id.isEmpty) return;
    if (!basics.remove(id)) basics.add(id);
  }

  void toggleBig(String id) {
    if (id.isEmpty) return;
    if (!bigs.remove(id)) bigs.add(id);
  }

  void toggleUnit(String id) {
    if (id.isEmpty) return;
    if (!units.remove(id)) units.add(id);
  }

  void toggleTop(String id) {
    if (id.isEmpty) return;
    if (!tops.remove(id)) tops.add(id);
  }

  void toggleGrade(String g) {
    if (g.isEmpty) return;
    if (!grades.remove(g)) grades.add(g);
  }

  void toggleType(String t) {
    if (t.isEmpty) return;
    if (!types.remove(t)) types.add(t);
  }

  /// 单条作者是否命中当前筛选。
  /// [basicId]/[bigId] 为空表示无法归类：只在未选库维度时通过。
  bool matches({
    required String basicId,
    required String bigId,
    String unitId = '',
    String topId = '',
    required String grade,
    required Set<String> workTypes,
  }) {
    if (basics.isNotEmpty ||
        bigs.isNotEmpty ||
        units.isNotEmpty ||
        tops.isNotEmpty) {
      final byBasic = basicId.isNotEmpty && basics.contains(basicId);
      final byBig = bigId.isNotEmpty && bigs.contains(bigId);
      final byUnit = units.isNotEmpty && idFormsOf(unitId).any(units.contains);
      // P3：顶级节点是单元库的祖先，选中它即收敛整棵子树。
      final byTop = tops.isNotEmpty && idFormsOf(topId).any(tops.contains);
      // 库维度内取并集：基础库 / 旧分组 / 单元库 / 媒体库任一命中即可。
      if (!byBasic && !byBig && !byUnit && !byTop) return false;
    }
    if (grades.isNotEmpty) {
      if (grade.isEmpty || !grades.contains(grade)) return false;
    }
    if (types.isNotEmpty) {
      if (workTypes.isEmpty) return false;
      if (!workTypes.any(types.contains)) return false;
    }
    return true;
  }

  /// 生成一行简短摘要，例如「基础库 2 · 其他历史筛选 1 · 等级 A/S · 视频/图文」。
  ///
  /// 四个库维度（top/unit/basic/big）此前各自写了一遍「取名字 → 排序 → 拼接」
  /// ——同一段 5 行代码四份拷贝，改一处就分叉。这里只留一条：[_namesPart]。
  String summary({
    Map<String, String> basicNames = const {},
    Map<String, String> bigNames = const {},
    Map<String, String> unitNames = const {},
    Map<String, String> topNames = const {},
  }) {
    final parts = <String>[
      // 0.9.313：界面上不再出现内部结构术语，统一叫「媒体库」。
      // 一级 = 每个连接的库根 → 「媒体库」；旧 `bigs` 只剩历史筛选。
      if (tops.isNotEmpty)
        _namesPart(levelName(LibEntryKind.top), tops, topNames),
      if (units.isNotEmpty)
        _namesPart(levelName(LibEntryKind.unit), units, unitNames),
      if (basics.isNotEmpty)
        _namesPart(levelName(LibEntryKind.basic), basics, basicNames),
      if (bigs.isNotEmpty) _namesPart(kLegacyFilterLabel, bigs, bigNames),
      if (grades.isNotEmpty)
        '等级 ${AuthorGrade.gradesDescending.where(grades.contains).join('/')}',
      if (types.isNotEmpty)
        workFilterOrder.where(types.contains).map(workFilterLabel).join('/'),
    ];
    return parts.isEmpty ? '未筛选' : parts.join(' · ');
  }
}

/// 旧 `big_id` 维度在界面上的叫法（**唯一一处**）。
///
/// 0.9.354：面板分节标题写「其他历史筛选」、摘要写「历史分组」，同一个筛选
/// 条件在一处叫一个名字。用户按摘要里的词去面板里找，找不到「历史分组」。
/// 现在两处都读这个常量：改名只改一行，不会再分叉。
const String kLegacyFilterLabel = '其他历史筛选';

/// 单个库维度的摘要片段：`<标题> 名字/名字`。
///
/// 名字排序用 [stableSort]：同一个 id 在 `names` 里缺省时回落 id，两个 id
/// 指向同一个显示名（服务端两台主机同名库）时裸 `sort` 会换位——摘要文字
/// 每次刷新不一样，看起来像「筛选条件变了」。
String _namesPart(String label, Set<String> ids, Map<String, String> names) {
  final list = [for (final id in ids) names[id] ?? id];
  stableSort(list, (a, b) => a.compareTo(b));
  return '$label ${list.join('/')}';
}

/// 把基础库 id/名称/旧分组 id 组装成节点列表，按 rel/名称稳定排序。
List<AuthorLibNode> authorLibNodes(Iterable<AuthorLibNode> nodes) {
  final seen = <String>{};
  final out = <AuthorLibNode>[];
  for (final n in nodes) {
    if (n.id.isEmpty || !seen.add(n.id)) continue;
    out.add(n);
  }
  out.sort((a, b) {
    final c = a.name.compareTo(b.name);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  return out;
}

/// `/api/lib/<id>/index.json` 的 `kinds` 键（如 `v:single`）转换为
/// 作者主页使用的作品筛选分类（video/post/collection/picture）。
String authorTypeFromKind(String kind) {
  switch (kind.trim()) {
    case 'v:chapters':
    case 'p:album':
      return workFilterCollection;
    case 'p:post':
      return workFilterPost;
    case 'v:single':
      return workFilterVideo;
    case 'p:single':
      return workFilterPicture;
    default:
      return '';
  }
}

/// 解析单个基础库索引里的作者作品类型：作者名 → 类型集合。
/// 坏数据（非 Map、非数字计数、计数为 0）全部忽略，不抛异常。
Map<String, Set<String>> authorTypesFromIndex(dynamic indexJson) {
  final out = <String, Set<String>>{};
  if (indexJson is! Map) return out;
  final authors = listOf(indexJson['authors']);
  for (final e in authors) {
    if (e is! Map) continue;
    final name = '${e['name'] ?? ''}'.trim();
    if (name.isEmpty) continue;
    final kinds = e['kinds'];
    if (kinds is! Map) continue;
    final set = out[name] ??= <String>{};
    for (final k in kinds.entries) {
      // 计数值可能是 `3` 也可能是 `"3"`：intOf 两种都认。
      // 此前这里写成 `k.value is num ? intOf(...) : intOf(...)`——两个分支逐字相同，
      // 读起来像「数字和字符串分开处理」，实际是同一个调用的死分支。
      final n = intOf(k.value);
      if (n <= 0) continue;
      final t = authorTypeFromKind('${k.key}');
      if (t.isNotEmpty) set.add(t);
    }
    if (set.isEmpty) out.remove(name);
  }
  return out;
}

/// 合并多个基础库的作者类型（同一作者可能出现在多个库）。
Map<String, Set<String>> mergeAuthorTypes(
    Iterable<Map<String, Set<String>>> parts) {
  final out = <String, Set<String>>{};
  for (final p in parts) {
    for (final e in p.entries) {
      (out[e.key] ??= <String>{}).addAll(e.value);
    }
  }
  return out;
}


/// 作者筛选状态的落盘键（唯一）。
///
/// owner 2026-11-29：「app 可记住筛选的设置，下次点开时还是上一次的设置」。
/// 原先 [AuthorFilterShared] 只活在本进程内存里：杀掉 App 再进来一律回到空。
/// 现在点「应用」就写，「一键清空」也写（写空筛选＝记住「没用筛选」）。
const String kAuthorFilterPrefKey = 'author_filter_v1';

/// 读盘时只收非空字符串 id，其它一律丢弃（坏数据不炸整页）。
Set<String> _idsOf(Object? raw) => {
      if (raw is List)
        for (final e in raw)
          if (e is String && e.isNotEmpty) e,
    };

/// 落盘格式：每个维度一个字符串数组，缺省即空集。
Map<String, dynamic> authorFilterToJson(AuthorFilterState s) => {
      'basics': s.basics.toList(),
      'bigs': s.bigs.toList(),
      'units': s.units.toList(),
      'tops': s.tops.toList(),
      'grades': s.grades.toList(),
      'types': s.types.toList(),
    };

/// 从落盘 JSON 还原；结构不对返回空筛选（不猜、不造条件）。
AuthorFilterState authorFilterFromJson(Object? raw) {
  if (raw is! Map) return AuthorFilterState();
  return AuthorFilterState(
    basics: _idsOf(raw['basics']),
    bigs: _idsOf(raw['bigs']),
    units: _idsOf(raw['units']),
    tops: _idsOf(raw['tops']),
    grades: _idsOf(raw['grades']),
    types: _idsOf(raw['types']),
  );
}

/// J11：全 App 共享的作者筛选状态。
///
/// 作者总览、排行榜、搜索、推荐共用同一份筛选；在任一页面调整后，
/// 其余页面下次可见时自动沿用，并立即刷新自身列表。
class AuthorFilterShared extends ValueNotifier<AuthorFilterState> {
  AuthorFilterShared() : super(AuthorFilterState());

  /// 落盘：点「应用」/「一键清空」都写，写完下次启动读回。
  void _persist(AuthorFilterState s) {
    savePrefString(kAuthorFilterPrefKey, jsonEncode(authorFilterToJson(s)));
  }

  /// 启动时读回上次的筛选；读不到或坏数据保持空筛选。
  Future<void> load() async {
    final raw = await readPrefJson(kAuthorFilterPrefKey);
    final s = authorFilterFromJson(raw);
    if (s.isActive) value = s;
  }

  /// 应用一次筛选结果（由筛选面板返回）。
  void apply(AuthorFilterState next) {
    value = next;
    _persist(next);
  }

  /// 清空所有维度。
  void clearAll() {
    value = AuthorFilterState();
    _persist(value);
  }
}

/// 每页筛选的落盘键：`{页面: {basics:[], units:[], ...}}`。
///
/// owner 2026-12-11：「筛选没有记忆功能，筛选设置选项保存到本地软件数据」。
/// 每个页面独立保存，互不影响。
const String kPageFilterPrefKey = 'page_filters_v1';

/// 读取某页上次的筛选；没有或坏数据返回空筛选。
Future<AuthorFilterState> loadPageFilter(String page) async {
  await _pageWrites;
  final raw = await readPrefJson(kPageFilterPrefKey);
  if (raw is Map && raw[page] is Map) {
    return authorFilterFromJson(raw[page]);
  }
  return AuthorFilterState();
}

// 各页共用一个 JSON 键，读改写必须按提交顺序执行。
Future<void> _pageWrites = Future<void>.value();

Future<void> savePageFilter(String page, AuthorFilterState s) {
  final snapshot = authorFilterToJson(s);
  return _pageWrites = _pageWrites.then((_) async {
    final raw = await readPrefJson(kPageFilterPrefKey);
    final m = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    m[page] = snapshot;
    await savePrefString(kPageFilterPrefKey, jsonEncode(m));
  });
}

/// 全局单例；页面只读 [value]，通过 [apply]/[clearAll] 修改。
final AuthorFilterShared authorFilter = AuthorFilterShared();

/// J11：把共享筛选应用到任意列表。
///
/// 各页面只需要提供「单条是否命中」的 [match]，过滤/未过滤两种分支
/// 与列表复制策略集中在这里，避免每个页面各写一套导致行为漂移。
List<T> applyAuthorFilter<T>(
  Iterable<T> items,
  AuthorFilterState filter,
  bool Function(T item, AuthorFilterState filter) match,
) {
  if (!filter.isActive) return List<T>.from(items);
  return items.where((e) => match(e, filter)).toList(growable: false);
}
