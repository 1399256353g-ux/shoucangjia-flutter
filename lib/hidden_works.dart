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

bool _loaded = false;

/// 从本机偏好载入一次（幂等）。读不到等于空集合，与 `readPrefStringList`
/// 同一条口径。
Future<void> ensureHiddenWorksLoaded() async {
  if (_loaded) return;
  _loaded = true;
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
  await savePrefStringList(kHiddenWorksPrefsKey, hiddenWorks.value.toList());
}

/// 清空全部隐藏记录，返回清掉的条数。
Future<int> clearHiddenWorksStore() async {
  final n = hiddenWorks.value.length;
  hiddenWorks.value = const <String>{};
  await savePrefStringList(kHiddenWorksPrefsKey, const <String>[]);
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
  _loaded = true;
  hiddenWorks.value = items;
}
