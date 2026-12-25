import 'package:flutter/foundation.dart';

import 'library_tree.dart' show toggleStar;
import 'pref_keys.dart' show kStarredLibsPrefsKey;
import 'prefs_json.dart';
import 'unit_cover_store.dart' show UnitCoverStore;

/// 0.9.6：星标（单元库 / 基础库）全局状态。
///
/// 星标原先只存在 `_LibraryPageState.stars` 里，各页面拿的是入栈时的
/// `Set` 快照，所以在子页点亮/取消后，父页或更深一层页面仍是旧值
/// （返回后图标不变、星标计数不对）。这里用单例 + `ChangeNotifier`
/// 持有唯一真相，页面监听它即可即时同步。
/// 基础库星标键：带 `basic:` 前缀 + 连接作用域的基础库键，避免与单元库 id 撞。
String basicStarKey(String basicId, {String serverId = ''}) =>
    'basic:${UnitCoverStore.basicKey(basicId, serverId: serverId)}';

/// 是否为「基础库星标」键（旧数据/单元库星标都不带该前缀）。
bool isBasicStarKey(String id) => id.startsWith('basic:');

/// 基础库星标键 → 去除 `basic:` 前缀后的存储键（用于从 `_latestBasics` 取回）。
String? basicKeyOfStar(String id) =>
    isBasicStarKey(id) ? id.substring('basic:'.length) : null;

class StarStore extends ChangeNotifier {
  StarStore._();

  static final StarStore instance = StarStore._();

  /// 与既有偏好键保持一致，升级时不丢用户星标。
  /// 键名只在 `pref_keys.dart` 一处定义（本机偏好键同属一件资产）。
  static const String prefKey = kStarredLibsPrefsKey;

  List<String> _ids = const <String>[];
  bool _ready = false;

  /// 是否已从本地读取过（未读取时页面回落到构造参数里的快照，便于测试）。
  bool get ready => _ready;

  /// 保持标记顺序（星标页按标记时间倒序展示依赖顺序）。
  List<String> get ordered => List<String>.unmodifiable(_ids);

  Set<String> get ids => Set<String>.unmodifiable(_ids);

  int get count => _ids.length;

  bool contains(String id) => _ids.contains(id);

  /// 从 SharedPreferences 读取一次；失败按空处理，不影响首页其它内容。
  Future<void> load() async {
    // 读盘判定只有 `prefs_json.readPrefStringList` 一处（读不到 = 空）。
    _ids = await readPrefStringList(prefKey);
    _ready = true;
    notifyListeners();
  }

  /// 用服务端星标覆盖本机（保持顺序），并写回本机偏好。
  Future<void> applyRemote(List<String> ids) async {
    _ids = List<String>.from(ids);
    _ready = true;
    notifyListeners();
    await savePrefStringList(prefKey, _ids);
  }

  /// 切换某个单元库/基础库的星标；最大数量由 [toggleStar] 控制（20）。
  Future<void> toggle(String id) async {
    _ids = toggleStar(_ids, id);
    _ready = true;
    notifyListeners();
    await savePrefStringList(prefKey, _ids);
  }

  /// 仅供测试：注入初始状态。
  @visibleForTesting
  void debugSeed(Iterable<String> ids) {
    _ids = List<String>.from(ids);
    _ready = true;
    notifyListeners();
  }

  /// 仅供测试：回到未初始化状态，避免单例跨用例污染。
  @visibleForTesting
  void debugReset() {
    _ids = const <String>[];
    _ready = false;
  }
}
