/// 本机「不感兴趣」集合的唯一读写源。
///
/// 0.9.545（第 230 批）：此前这套数据是**只写不读**的——
/// `hidden_works_v1` 只在播放页 `_hideCurrentWork()` 里追加，全仓没有任何
/// 列表装配处去读它过滤作品，所以「点不感兴趣」除了当轮跳下一条之外
/// 没有任何效果，重进列表该作品照常出现。只有设置页的「恢复已隐藏」
/// 会读这个键。
///
/// 现在收成一处：
///  - 内存态只有本类的 [hidden]（`ValueNotifier`），落盘只走
///    `readPrefStringList` / `savePrefStringList`；
///  - 过滤只有 [filterWorksHidden] 一个函数，列表装配处直接调用，
///    不再各自维护 `Set<String>` 或各自的 `contains`。
///
/// 键仍是 `pref_keys.dart` 的 [kHiddenWorksPrefsKey]（字面量只有一份）。
library;

import 'package:flutter/foundation.dart';

import 'pref_keys.dart';
import 'prefs_json.dart';
import 'work_key.dart';

/// 本机已隐藏的作品键集合（`库/作品 id`，见 [workKey]）。
///
/// 只读订阅用 [addListener]；写入只经 [hide] / [clear] / [ensureLoaded]。
final ValueNotifier<Set<String>> hiddenWorks =
    ValueNotifier<Set<String>>(const <String>{});

Future<void>? _load;
Future<void> _write = Future<void>.value();

Future<void> _saveHidden() {
  final snapshot = hiddenWorks.value.toList();
  return _write = _write.then(
      (_) => savePrefStringList(kHiddenWorksPrefsKey, snapshot));
}

/// 从本机偏好载入一次（幂等）。读不到等于空集合，与 `readPrefStringList`
/// 同一条口径。
Future<void> ensureHiddenWorksLoaded() => _load ??= _readHidden();

Future<void> _readHidden() async {
  final list = await readPrefStringList(kHiddenWorksPrefsKey);
  hiddenWorks.value = list.toSet();
}

/// 某条作品是否已被隐藏。键为空（缺作品 id）时永不隐藏。
bool isWorkHidden({required String lib, required String id}) {
  final key = workKey(lib: lib, id: id);
  if (key.isEmpty) return false;
  return hiddenWorks.value.contains(key);
}

/// 隐藏一条作品：先更新内存集合（界面立即生效），再落盘。
Future<void> hideWork({required String lib, required String id}) async {
  final key = workKey(lib: lib, id: id);
  if (key.isEmpty) return;
  await ensureHiddenWorksLoaded();
  if (hiddenWorks.value.contains(key)) return;
  hiddenWorks.value = <String>{...hiddenWorks.value, key};
  await _saveHidden();
}

/// 恢复（撤销隐藏）指定的作品键，返回真正被移除的条数。
///
/// owner 2026-12-07 清单 2-7：「恢复不感兴趣改为选择界面」——原来只有
/// 「全部恢复」一个入口，误点一条也得把所有隐藏一起放开。这里只移除**传入
/// 的键**，其余记录原样保留，落盘仍走 `savePrefStringList` 同一条入口，
/// 不引入第二份读写实现。
Future<int> restoreHiddenWorks(Iterable<String> keys) async {
  await ensureHiddenWorksLoaded();
  final want = <String>{
    for (final k in keys)
      if (k.trim().isNotEmpty) k.trim()
  };
  if (want.isEmpty) return 0;
  final kept = <String>{
    for (final k in hiddenWorks.value)
      if (!want.contains(k)) k
  };
  final removed = hiddenWorks.value.length - kept.length;
  if (removed == 0) return 0;
  hiddenWorks.value = kept;
  await _saveHidden();
  return removed;
}

/// 清空全部隐藏记录，返回清掉的条数。
Future<int> clearHiddenWorksStore() async {
  await ensureHiddenWorksLoaded();
  final n = hiddenWorks.value.length;
  hiddenWorks.value = const <String>{};
  await _saveHidden();
  return n;
}

/// 列表装配处的唯一过滤：按每条作品的 `库/作品 id` 去掉本机已隐藏的条目。
///
/// [libOf] 由调用方给（跨库列表同一条作品可能来自不同基础库），
/// 这里不猜库——猜错就会把「另一库的同 id 作品」也一起藏掉。
List<dynamic> filterWorksHidden(
  List works, {
  required String Function(dynamic work) libOf,
}) {
  final hidden = hiddenWorks.value;
  if (hidden.isEmpty || works.isEmpty) return works;
  final out = <dynamic>[];
  for (final w in works) {
    final key = workKey(
      lib: libOf(w),
      id: '${(w is Map ? w['id'] : null) ?? ''}',
    );
    if (key.isEmpty || !hidden.contains(key)) out.add(w);
  }
  return out;
}

/// 测试用：清空内存态并允许重新载入。
@visibleForTesting
void resetHiddenWorksForTest({Set<String> items = const <String>{}}) {
  _load = Future<void>.value();
  hiddenWorks.value = items;
}

// ── 恢复界面（owner 清单 2-7）──────────────────────────────────────────
//
// owner 2026-12-07：「恢复不感兴趣改为选择界面」——原来只有一个「全部恢复」
// 按钮，误点一条也要把全部隐藏一起放开。这里只放**纯逻辑**（按库分组、
// 勾选状态），页面在 `main.dart`；读写仍只有上面那几个函数。

/// 一条隐藏作品在恢复界面里的一行。
///
/// [key] 就是落盘的 `库/作品 id`（[workKey] 的原样输出），[libId] 只用于
/// 分组与显示；作品 id 单独留一份，方便将来的跳转。
class HiddenEntry {
  final String key;
  final String libId;
  final String workId;

  const HiddenEntry({
    required this.key,
    required this.libId,
    required this.workId,
  });
}

/// 把一个隐藏键拆回「库 / 作品 id」。键里没有 `/` 时库为空（旧数据里
/// 另一库也可能给出裸 id，那时只按 id 显示，不猜库）。
class WorkKeyParts {
  final String lib;
  final String id;
  const WorkKeyParts(this.lib, this.id);
}

WorkKeyParts splitWorkKey(String key) {
  final k = key.trim();
  if (k.isEmpty) return const WorkKeyParts('', '');
  final at = k.indexOf('/');
  if (at <= 0 || at >= k.length - 1) return WorkKeyParts('', k);
  return WorkKeyParts(k.substring(0, at), k.substring(at + 1));
}

/// 隐藏集合 → 恢复界面的行，按库分组、组内按作品 id 稳定排序。
///
/// 排序键只用 id 本身（不读任何作者名/标题），库序按码点。
List<HiddenEntry> hiddenEntriesOf(Iterable<String> keys) {
  final seen = <String>{};
  final rows = <HiddenEntry>[];
  for (final raw in keys) {
    final key = raw.trim();
    if (key.isEmpty || !seen.add(key)) continue;
    final parts = splitWorkKey(key);
    rows.add(HiddenEntry(key: key, libId: parts.lib, workId: parts.id));
  }
  rows.sort((a, b) {
    final c = a.libId.compareTo(b.libId);
    return c != 0 ? c : a.workId.compareTo(b.workId);
  });
  return rows;
}

/// 恢复界面的选择状态：全选 / 全不选。
///
/// 只改**传入的可见集合**——与基础库页管理条同一口径，屏幕外的条目不会被
/// 顺手带上。
Set<String> toggleAllHidden(
  Set<String> selected,
  Iterable<String> visible, {
  required bool select,
}) {
  final out = <String>{...selected};
  final vis = <String>{
    for (final k in visible)
      if (k.trim().isNotEmpty) k.trim()
  };
  if (select) {
    out.addAll(vis);
  } else {
    out.removeAll(vis);
  }
  return out;
}

/// 可见集合是否已全部选中（空集合不算已全选）。
bool allHiddenSelected(Set<String> selected, Iterable<String> visible) {
  var any = false;
  for (final k in visible) {
    final t = k.trim();
    if (t.isEmpty) continue;
    any = true;
    if (!selected.contains(t)) return false;
  }
  return any;
}
