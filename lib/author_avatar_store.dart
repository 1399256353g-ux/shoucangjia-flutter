/// 作者头像手动设置（本机覆盖，0.9.41）。
///
/// 背景：owner 指定的头像优先级是「手动设置 > 爬虫获取 > 自动生成」。
/// 前两项此前只靠爬虫落盘的 `_avatar/` 与 `av` 字段，客户端没有「手动指定」
/// 的入口——某个作者被爬虫取了张不好看的头像时只能等下次爬取。
///
/// 这里做**本机**覆盖：作者主页长按头像，可从该作者任意作品图里挑一张设为
/// 头像，也可一键清除回到爬虫/自动结果。覆盖只写本机 SharedPreferences，
/// 不上传、不改媒体文件、不改服务端数据；换设备/重装后回到原头像。
///
/// 2026-11-23 批 A：库内 `<库>/.avatars/<file>` 头像改为走服务端
/// `POST /api/avatar/set` 注册（跨设备生效）；本机覆盖仍用于普通作品图。
/// 两种来源的优先级不变：手动 > 爬虫 > 自动。
///
/// 键按**作者名**（服务端 `/api/authors.json` 本身就是按名字合并的，
/// 同名即同一作者），所以作者总览、排行榜、作者主页三处入口看到的是同一张。
///
/// owner 2026-11-27：作者在平台侧改名后，服务端已按平台 uid（`sec_uid`）把
/// 新旧名字并成一个人，但**本机手动头像仍是按旧名字存的**——改名后就找不到，
/// 头像退回爬虫/自动结果。
///
/// 现在新增 `uid:<sec_uid>` 形式的键：
///  - 写入时若调用方给了 uid，就存 uid 键（下次改名不受影响）；
///  - 读取时先查名字键（兼容历史数据），再查 uid 键；
///  - 老数据不动、不迁移——迁移要写盘，而写盘失败一次就会丢用户设置。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'cover_ext.dart' show isServerImagePath;
import 'http_error_text.dart';
import 'media_path.dart';
import 'media_priority.dart' show pickAuthorAvatarPath;
import 'prefs_json.dart';

/// 本机覆盖表：`作者名 -> 媒体路径`（JSON object）。
const String kAuthorAvatarPrefsKey = 'author_avatar_overrides_v1';

/// 覆盖表的键：作者名去掉首尾空白。
String authorAvatarKey(String name) => name.trim();

/// 平台 uid 形式的键。uid 为空时返回空串（调用方据此退回名字键）。
///
/// 用 `uid:` 前缀与作者名分开命名空间：作者名可能是任意文本（含冒号），
/// 不加前缀就可能与真实作者名撞键。
String authorAvatarUidKey(String uid) {
  final u = uid.trim();
  if (u.isEmpty) return '';
  return 'uid:$u';
}

/// 只接受能作为媒体地址的相对/绝对图片路径，避免把任意字符串写进偏好。
///
/// 绝对地址判定转发 `media_path.isAbsoluteMediaUrl`（忽略大小写协议）。旧写法
/// 自己写了 `startsWith('http://')`，于是 `HTTP://nas/x.jpg`（从浏览器地址栏
/// 复制、大小写不归一）被当成非法值**静默丢弃**：
///
/// ```
/// encodeAuthorAvatarOverrides({'a': 'HTTP://nas/x.jpg'})  -> {}   ← 实测
/// ```
///
/// 用户点完「设为头像」以为存上了，重启就回原头像。
bool _validAvatarValue(String v) {
  final s = v.trim();
  // 空串是**「恢复自动」的记号**（`clearToAuto` 写、`overrideFor` 读），
  // 不是坏值：放行，但它只在 store 内部有语义，不会被当成图片路径去请求。
  if (s.isEmpty) return true;
  if (s.length > 600) return false;
  return s.startsWith('/') || isAbsoluteMediaUrl(s);
}

/// 解析偏好里的覆盖表；坏数据按空表处理（不抛异常、不影响启动）。
Map<String, String> parseAuthorAvatarOverrides(String? raw) {
  final out = <String, String>{};
  final j = decodePrefJson(raw);
  if (j is! Map) return out;
  for (final e in j.entries) {
    final k = authorAvatarKey('${e.key}');
    final v = '${e.value}';
    if (k.isEmpty || !_validAvatarValue(v)) continue;
    out[k] = v.trim();
  }
  return out;
}

/// 序列化覆盖表（键排序，便于测试与 diff）。
///
/// 值是**空串**的条目必须原样写盘：它是「恢复自动」的记号（见
/// [AuthorAvatarStore.clearToAuto]），丢掉它等于用户点的按钮没生效。
///
/// 旧实现里 `.trim()` 不留任何空串，但这条规则在同一个文件里还有一份
/// `_validAvatarValue`——两处各判一次，改一处漏一处。现在只走它。
String encodeAuthorAvatarOverrides(Map<String, String> m) {
  final keys = m.keys.where((k) => k.trim().isNotEmpty).toList()..sort();
  final out = <String, String>{};
  for (final k in keys) {
    final v = m[k];
    if (v == null || !_validAvatarValue(v)) continue;
    out[k.trim()] = v.trim();
  }
  return jsonEncode(out);
}

/// 服务端自定义头像的媒体地址特征：
///  - 旧落点：`/media/<lib>/@manual-avatar/<作者>/_avatar/...`；
///  - 批 A（2026-11-23）：`/media/<lib>/.avatars/<file>`。
///
/// 上传/注册的头像由服务端下发后，作者页与索引都会返回这些前缀，
/// 客户端据此判断「恢复自动」是否有服务端覆盖需要清理。
bool isManualAvatarPath(String? path) {
  final p = path ?? '';
  return p.contains('/@manual-avatar/') ||
      p.contains('/%40manual-avatar/') ||
      p.contains('/.avatars/');
}

/// 服务端头像「按文件注册」接口（批 A，2026-11-23）：`POST /api/avatar/set`。
/// set `{lib, author, file}`；clear `{lib, author, clear:true}`。
const String kAuthorAvatarSetPath = '/api/avatar/set';

/// 服务端头像文件名：只允许不含路径分隔符的 JPG/PNG/WebP。
///
/// 服务端从 `<库>/.avatars/<file>` 解析，客户端不传路径，避免目录穿越。
///
/// 扩展名判定转发 `cover_ext.isServerImagePath`：这条规则此前在本文件写成
/// `RegExp(r'\.(?:jpe?g|png|webp)$')`，与 `media_resize._imageExt` 是同一组
/// 四个扩展名的第二份。服务端加/减一种格式时两处必须同时改，漏一处就是
/// 「能显示但注册不上」或「缩图参数被当成非法地址」。
bool isServerAvatarFileName(String file) {
  final f = file.trim();
  if (f.isEmpty || f.length > 160) return false;
  if (f.contains('/') || f.contains('\\') || f.contains('..')) return false;
  return isServerImagePath(f);
}

/// 路径是否落在服务端头像目录 `<库>/.avatars/` 里（含百分号编码的 `%2E`）。
///
/// 只用于**提示**：这类文件本来走「按文件注册」跨设备生效，但格式不在
/// 服务端白名单（gif/avif/bmp）时注册不了——旧行为是静默退化成「只存本机」，
/// 点完没有任何反馈，用户以为跨设备生效了。
bool isServerAvatarDirPath(String? path) {
  final p = (path ?? '').toLowerCase();
  return p.contains('/.avatars/') || p.contains('/%2eavatars/');
}

/// 从媒体地址解析 `<库>/.avatars/<file>`，返回库 id 与文件名；否则 null。
///
/// 只认精确的三段式 `/media/<lib>/.avatars/<file>`；旧目录
/// `@manual-avatar/...` 不是「按文件注册」的来源，交给旧上传链路处理。
({String lib, String file})? serverAvatarFileFromPath(String? mediaPath) {
  // 先剥 `?query` / `#fragment`：`av` 里的头像地址可能带缓存参数
  // （`/media/lib/.avatars/a.jpg?w=200`）。旧写法直接按 `/` 切三段，
  // 文件段是 `a.jpg?w=200`，`isServerAvatarFileName` 判为非法 → 返回 null，
  // 于是「设置头像」静默退化成**只存本机**（跨设备不生效），而那张图本身
  // 完全可以用于注册。实测 `serverAvatarFileFromPath(
  // '/media/lib/.avatars/a.jpg?w=200')` 返回 null。
  // `/media/` 尾部走 `mediaRelOrNull`：前缀判定与切片同一个出口（自己 trim），
  // 不再手写 `substring(7)`——那是这条规则在第四个文件里的第二份拷贝。
  final rest = mediaRelOrNull(stripMediaSuffix(mediaPath ?? ''));
  if (rest == null) return null;
  final parts = rest.split('/');
  if (parts.length != 3 || parts[1] != '.avatars') return null;
  final lib = decodeComponentOrRaw(parts[0]);
  final file = decodeComponentOrRaw(parts[2]);
  if (lib.isEmpty || !isServerAvatarFileName(file)) return null;
  return (lib: lib, file: file);
}

/// `/api/avatar/set` 设置请求体。
Map<String, dynamic> authorAvatarSetBody({
  required String lib,
  required String author,
  required String file,
}) =>
    <String, dynamic>{
      'lib': lib.trim(),
      'author': author.trim(),
      'file': file.trim(),
    };

/// `/api/avatar/set` 清除请求体（「恢复自动」）。
Map<String, dynamic> authorAvatarClearBody({
  required String lib,
  required String author,
}) =>
    <String, dynamic>{
      'lib': lib.trim(),
      'author': author.trim(),
      'clear': true,
    };

/// 一个库的头像地址 `/media/<lib>/.avatars/<file>`；库/文件为空的段原样省略。
///
/// 路径格式与 [serverAvatarFileFromPath] 共用「`.avatars` 是中间段」这一条
/// 规则：那边按三段切出来、这边按三段拼回去，两者必须互逆。
String serverAvatarMediaPath({
  required String lib,
  required String file,
}) {
  // 与 [serverAvatarFileFromPath] 互逆：前缀走 libMediaPrefix，文件名段是
  // 一个整段（`Uri.encodeComponent`，与库段同一种编码），不在这里另写一份。
  return libMediaPrefix(lib, '.avatars/${Uri.encodeComponent(file.trim())}');
}

/// 解析 `POST /api/avatar/set` 的**成功**响应 → 该头像的媒体路径；认不出返回空串。
///
/// 0.9.403：服务端返回的是 `{ok, v: <文件名>, lib}`（`v` 是写进
/// `manual_avatars.json` 的那个文件名），客户端此前一直读 `j['u']`——
/// 那个键服务端从来没返回过。于是 set 的**成功**分支拿到空串：
/// 作者页 `av = r.path` 不执行，要等下一次 `authors.json` 读回才换图；
/// 调用方也无法从响应判断「服务端那边到底有没有这个头像」。
/// 这里只认一个来源：`v` + `lib`（缺 lib 用请求里的）。
///
/// 只有文件名不合法（服务端换了格式、或不是 .avatars 里的图）才返回空串，
/// 调用方据此把「写成功但读不回」当失败提示，而不是静默留着旧图。
String parseAuthorAvatarSetResponse(Map<String, dynamic> j, {required String fallbackLib}) {
  final f = '${j['v'] ?? ''}'.trim();
  if (!isServerAvatarFileName(f)) return '';
  final l = '${j['lib'] ?? ''}'.trim();
  return serverAvatarMediaPath(lib: l.isEmpty ? fallbackLib : l, file: f);
}

/// 头像接口 HTTP 状态码 → 可读原因；未知状态码只报数字。
///
/// 400/500 走 [httpErrorText] 的通用归类；只有 404 是本业务特指的。
String authorAvatarApiErrorText(int status) =>
    httpErrorText(status, overrides: const {
      400: '请求格式不对或文件名非法',
      404: '基础库或头像文件不存在',
      500: '服务端写入注册表失败',
    });

/// 作者头像**来源**枚举：决定头像菜单里哪一项是可用的。
///
/// 0.9.394：此前菜单四项永远全开，用户在「本机覆盖」生效时点「清除自定义
/// 头像（回到自动）」走的是服务端 clear，清完之后本机覆盖还在、画面毫无变化；
/// 反之在服务端覆盖生效时点别的东西也分不清哪一层在起作用。来源判定收成
/// 这一处（只读三个已解析好的值，不碰 IO），菜单接线只读它的结果。
enum AvatarSource {
  /// 本机覆盖（`AuthorAvatarStore`，只影响本设备）。
  local,

  /// 服务端注册文件（`LIBDIR/manual_avatars.json`，跨设备生效）。
  server,

  /// 自动（爬虫 / 兜底图）。没有显式覆盖时就是它。
  auto,
}

/// 当前生效的头像来源：服务端覆盖优先于本机覆盖，两者都没有即自动。
AvatarSource avatarSourceOf({
  required bool localOverride,
  required bool serverOverride,
}) {
  if (serverOverride) return AvatarSource.server;
  if (localOverride) return AvatarSource.local;
  return AvatarSource.auto;
}

/// 作者头像来源优先级：手动覆盖 > 作品自带 `av` / 爬虫作者头像 > 自动兜底图。
///
/// B3（owner 2026-11-19）：此前播放页先看作品自带 `av` 再看手动覆盖，
/// 手动挑的头像会被爬虫结果盖回去。这里把优先级收成一个纯函数，
/// 播放页与其它入口共用，避免两处口径再次分叉。
///
/// 0.9.226：本函数此前自己写了一遍「逐档取第一个非空」，与
/// `media_priority.pickAvatarPath`（封面/头像共用的唯一规则）是**两份实现**。
///
/// 0.9.406：转发对象换成 [pickAuthorAvatarPath]——多一档 [own]（作品自带
/// `av` 与作者级索引 `av` 不是同一档，见那边的说明）。`crawled` 仍走爬虫档，
/// 不传 `own` 时结果与旧实现完全一致（只有爬虫档一个候选）。
String resolveAuthorAvatarPath({
  String? manual,
  String? own,
  String? crawled,
  String? fallback,
  int manualAt = 0,
  int ownAt = 0,
  int crawledAt = 0,
  int fallbackAt = 0,
}) =>
    pickAuthorAvatarPath(
      manual: manual ?? '',
      own: own ?? '',
      crawler: crawled ?? '',
      auto: fallback ?? '',
      manualAt: manualAt,
      ownAt: ownAt,
      crawlerAt: crawledAt,
      autoAt: fallbackAt,
    );

/// 本机覆盖的优先级（0.9.406）：**指定过的生效，被清掉的排最后**。
///
/// 本机覆盖表有两个来源：用户按名字/uid 手动挑的图（`setPath`），以及服务端
/// 注册成功后再写进这里的那条**服务端路径**（与从 `pathFor` 读回来的记录
/// 同形，读端无需区分来源）。两者都落在 `_paths` 里，于是 `pathFor` 的
/// 空串回答有两种意思：
///
///   * 「没有记录」→ 这一档不参与竞争；
///   * 「用户刚刚清掉了」→ 这一档必须排在**其它所有档之后**，否则「恢复自动」
///     会被爬虫图/服务端旧值立刻盖回去（用户点的是一次没有效果的按钮）。
///
/// 旧实现把两种情况都当「空」交给调用方（`manualAvatarFor` 返回 ''，
/// 调用方把它当「没有」），清掉的记录与不存在的记录在优先级链上完全同权。
/// 现在用一个三态类型表达，判定收在这一处。
enum AvatarOverride {
  /// 本机覆盖在这里（路径非空）。
  active,

  /// 这里**显式清掉过**：排到所有档之后。
  cleared,

  /// 这里没有记录。
  none,
}

/// 手动头像全局状态：`ChangeNotifier`，三处作者头像都监听它即时刷新。
class AuthorAvatarStore extends ChangeNotifier {
  AuthorAvatarStore._();

  static final AuthorAvatarStore instance = AuthorAvatarStore._();

  Map<String, String> _paths = <String, String>{};
  bool _ready = false;

  /// 是否已从本机读取过（未读取时按无覆盖处理）。
  bool get ready => _ready;

  /// 已设置手动头像的作者数。
  int get count => _paths.length;

  /// 该作者的手动头像路径；没有返回 null。
  ///
  /// 查找顺序：名字键（历史数据都在这）→ `uid:` 键（改名后仍能找到）。
  /// 传 uid 时两处都查；不传就只查名字，行为与旧版完全一致。
  String? pathFor(String name, {String uid = ''}) {
    final byName = _paths[authorAvatarKey(name)];
    if (byName != null) return byName;
    final uk = authorAvatarUidKey(uid);
    return uk.isEmpty ? null : _paths[uk];
  }

  bool has(String name, {String uid = ''}) => pathFor(name, uid: uid) != null;

  /// 本机覆盖对这一档是什么回答（[AvatarOverride]）。
  ///
  /// 与 [pathFor] 的区别：路径**非空**回答 `active`；空串**在场**回答
  /// `cleared`（用户显式清掉，这一档要排到最后）；键不在回答 `none`。
  /// 查找顺序与 [pathFor] 一致：名字键 → `uid:` 键。
  AvatarOverride overrideFor(String name, {String uid = ''}) {
    final byName = _paths[authorAvatarKey(name)];
    if (byName != null) return byName.isEmpty ? AvatarOverride.cleared : AvatarOverride.active;
    final uk = authorAvatarUidKey(uid);
    if (uk.isEmpty) return AvatarOverride.none;
    final byUid = _paths[uk];
    if (byUid == null) return AvatarOverride.none;
    return byUid.isEmpty ? AvatarOverride.cleared : AvatarOverride.active;
  }

  /// 本机覆盖里**是否有这个显式清掉的记号**（不区分名字键/uid 键）。
  bool isCleared(String name, {String uid = ''}) =>
      overrideFor(name, uid: uid) == AvatarOverride.cleared;

  /// 「恢复自动」：不是删记录，而是写一条**空串记号**——告诉优先级链
  /// 「用户把这一档关掉了，请排到最后」。
  ///
  /// 0.9.406 之前 `clear` 直接删键，于是「恢复自动」与「从没设过」在下游
  /// 完全同权：删完的下一帧，爬虫图（或服务端旧值）立刻又赢了，用户看到
  /// 头像没变。现在 `_validAvatarValue` 放行空串（只用于这个记号），
  /// 读端由 [overrideFor] 区分三态。
  Future<void> clearToAuto(String name, {String uid = ''}) async {
    final k = authorAvatarKey(name);
    if (k.isEmpty) return;
    final uk = authorAvatarUidKey(uid);
    final next = <String, String>{..._paths};
    if (uk.isNotEmpty) {
      next[uk] = '';
      next.remove(k); // 名字键让位给 uid 键，与 setPath 同一条规则
    } else {
      next[k] = '';
    }
    _paths = next;
    _ready = true;
    notifyListeners();
    await _persist();
  }

  /// 彻底删掉这一档的记录（连同清掉记号）。
  ///
  /// 与 [clearToAuto] 的区别：这里回答 `none`（这一档不参与竞争）。
  /// 只在「服务端确实已经清掉了覆盖」时用——例如服务端 clear 成功、
  /// 本机原本记的是服务端注册路径，此时本机不该再留一条清掉记号去
  /// 压住本机自己以前的手动选择。
  Future<void> forget(String name, {String uid = ''}) async {
    final k = authorAvatarKey(name);
    final uk = authorAvatarUidKey(uid);
    final hasKey = _paths.containsKey(k) ||
        (uk.isNotEmpty && _paths.containsKey(uk));
    if (!hasKey) return;
    final next = <String, String>{..._paths}..remove(k);
    if (uk.isNotEmpty) next.remove(uk);
    _paths = next;
    _ready = true;
    notifyListeners();
    await _persist();
  }

  /// 从 SharedPreferences 读一次；失败按空处理。
  Future<void> load() async {
    _paths = parseAuthorAvatarOverrides(
        await readPrefString(kAuthorAvatarPrefsKey));
    _ready = true;
    notifyListeners();
  }

  /// 设为该作者的头像。返回 false 表示路径不合法。
  ///
  /// 传了 [uid] 时写 `uid:` 键（改名后仍能命中），同时清掉同作者的名字键，
  /// 避免两份记录给出两个答案（名字键优先，留着就等于「改了名还是旧图」）。
  Future<bool> setPath(String name, String mediaPath, {String uid = ''}) async {
    final k = authorAvatarKey(name);
    final v = mediaPath.trim();
    if (k.isEmpty || !_validAvatarValue(v)) return false;
    final uk = authorAvatarUidKey(uid);
    final next = <String, String>{..._paths};
    if (uk.isNotEmpty) {
      next[uk] = v;
      next.remove(k); // 名字键让位给 uid 键，避免两份并存
    } else {
      next[k] = v;
    }
    _paths = next;
    _ready = true;
    notifyListeners();
    await _persist();
    return true;
  }

  /// 清除该作者的手动头像（回到爬虫/自动结果）。
  ///
  /// 名字键与 uid 键一起清：只清一个的话，另一个还会把旧头像捞回来。
  Future<void> clear(String name, {String uid = ''}) async {
    final k = authorAvatarKey(name);
    final uk = authorAvatarUidKey(uid);
    final hasKey = _paths.containsKey(k) ||
        (uk.isNotEmpty && _paths.containsKey(uk));
    if (!hasKey) return;
    final next = <String, String>{..._paths}..remove(k);
    if (uk.isNotEmpty) next.remove(uk);
    _paths = next;
    _ready = true;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() => savePrefString(
      kAuthorAvatarPrefsKey, encodeAuthorAvatarOverrides(_paths));

  /// 仅供测试：注入初始状态。
  @visibleForTesting
  void debugSeed(Map<String, String> m) {
    _paths = parseAuthorAvatarOverrides(encodeAuthorAvatarOverrides(m));
    _ready = true;
    notifyListeners();
  }
}
