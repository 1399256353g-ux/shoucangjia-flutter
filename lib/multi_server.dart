// J7 多网络连接：一个 NAS 地址（IP:端口）就是一条「连接」。
//
// 规则：
//  - 可添加多条连接，每条有独立地址与账号；
//  - P5 连接语义：关闭一条连接＝与该服务端**断连**——不再向它发任何请求、
//    密码字段立即清空（不保存明文），重新开启必须重新输入密码；
//  - 多个连接指向同一个库（库 id 相同）时只显示一份，优先取靠前且可见的连接；
//  - 删除连接只删除本机配置，不动 NAS 数据。
//
// 本文件只放纯逻辑（解析 / 合并 / 去重 / 映射），便于单测。

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'json_num.dart';
import 'lib_id.dart' show relOf;
import 'media_path.dart' show isMediaPath;
import 'node_key.dart' show nodeKey;
import 'prefs_json.dart' show decodePrefJson, readPrefString;
import 'rel_path.dart' show normalizeRelPath;
import 'server_origin.dart';
import 'text_fold.dart';

class ServerConn {
  final String id;
  final String label;
  final String base;
  final String user;
  final String pass;

  /// 是否处于「已连接」状态。false 表示已断连：不参与聚合与请求，
  /// 且 [pass] 必为空（断连时清掉，重开要重新输入）。
  final bool enabled;

  const ServerConn({
    required this.id,
    required this.label,
    required this.base,
    required this.user,
    required this.pass,
    this.enabled = true,
  });

  String get title => label.trim().isEmpty ? base : label.trim();

  /// 供 UI 卡片使用的名称：**没填就是空串**，不回退成网址（owner 2026-11-24）。
  ///
  /// 历史问题：媒体库卡片取 `title`，而 `title` 在 label 为空时回退成 `base`，
  /// 于是首页卡片上只显示一串 `http://192.168.x.x:8090`，库名完全消失。
  /// 这里只返回用户真正填过的名称，空串交由调用方回退到「媒体库根目录名」。
  String get cardLabel => label.trim();

  /// 历史字段名（旧代码/旧测试用 `visible` 表达同一件事）。
  bool get visible => enabled;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'base': base,
        'user': user,
        'pass': pass,
        'enabled': enabled,
      };

  ServerConn copyWith({
    String? label,
    String? base,
    String? user,
    String? pass,
    bool? enabled,
  }) =>
      ServerConn(
        id: id,
        label: label ?? this.label,
        base: base ?? this.base,
        user: user ?? this.user,
        pass: pass ?? this.pass,
        enabled: enabled ?? this.enabled,
      );

  static ServerConn? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final base = normalizeBase('${raw['base'] ?? ''}');
    if (base.isEmpty) return null;
    var id = '${raw['id'] ?? ''}'.trim();
    if (id.isEmpty) id = 'srv-${base.hashCode.abs()}';
    // 新格式 `enabled`；旧格式只有 `visible`，按同一语义读入。
    // 不能写 `!= false`：`0` / `"false"` / `"0"` 都不是布尔 false，
    // 于是被断连的旧记录读回来又变成「已连接」，且密码重新保留。
    final enabled = boolOf(
        raw.containsKey('enabled') ? raw['enabled'] : raw['visible'], true);
    return ServerConn(
      id: id,
      label: '${raw['label'] ?? ''}'.trim(),
      base: base,
      user: '${raw['user'] ?? 'zzx'}',
      // 断连的连接不保留任何凭据（历史数据里可能还留着，读入即丢弃）。
      pass: enabled ? '${raw['pass'] ?? ''}' : '',
      enabled: enabled,
    );
  }
}

/// 断开一条连接：清密码、置未连接。调用方负责落盘。
//
// 断连后的连接不再参与合并、不再发请求，界面上显示叉号；
// 重新开启只能通过 [reconnectServer] 输入密码。
ServerConn disconnectServer(ServerConn s) =>
    s.copyWith(enabled: false, pass: '');

/// 重新连接：写入用户刚输入的密码并恢复启用状态。
ServerConn reconnectServer(ServerConn s, String pass) =>
    s.copyWith(enabled: true, pass: pass);

/// 可以发起请求 / 参与聚合的连接。
List<ServerConn> liveServers(List<ServerConn> all) =>
    [for (final s in all) if (s.enabled) s];

/// 已断连的连接数量（>0 时主页左上角显示叉号）。
int disconnectedCount(List<ServerConn> all) =>
    all.where((s) => !s.enabled).length;

/// 规范化地址：去空格、补协议、去尾部斜杠；**无法成为可用地址时返回空串**。
///
/// 旧实现有两处顺序/大小写缺口，实测都会产出「看起来像地址、其实打不通」的串：
///
/// ```
/// 'http://'          -> 先剥尾斜杠变成 'http:'，再补协议 -> 'http://http:'（host=http）
/// 'HTTP://NAS:8090'  -> startsWith('http://') 为 false（大小写敏感）
///                        -> 'http://HTTP://NAS:8090'（host=http，端口无）
/// ```
///
/// 前者是「用户只填了协议」的常见中间态，后者是 owner 从浏览器地址栏
/// 复制大写协议的结果。两种都会让该连接的所有请求打到不存在的主机上，
/// 界面只显示「连接失败」，看不出是地址被自己改坏了。
///
/// 所以这里先认协议（http/https，忽略大小写）、再剥尾斜杠、最后用
/// `Uri` 校验 host 非空；不合法返回空串，由调用方按「地址不能为空」处理。
String normalizeBase(String raw) {
  final input = raw.trim();
  if (input.isEmpty) return '';
  // 全角折叠只用于**识别**：折叠是严格一对一的（长度不变），所以折叠串上的
  // 下标可以直接拿去切原串——路径段保持用户输入的原样，不被改写。
  //
  // 中文输入法打出的 `nas：8090`（全角冒号）此前会被 `Uri` 编成
  // `host = nas%EF%BC%9A8090`，是「语法合法、永远连不上」的地址；
  // `http://nas:８０９０`（全角数字）则直接落到「地址不能为空」。
  final folded = foldFullWidthAscii(input);
  final m = RegExp(r'^(https?):/*', caseSensitive: false).firstMatch(folded);
  var scheme = 'http';
  var start = 0;
  if (m != null) {
    scheme = m.group(1)!.toLowerCase();
    start = m.end;
  } else if (folded.contains('://')) {
    // 非 http(s) 协议（ftp/file/...）：本 App 只说 http(s)，不猜着改。
    return '';
  }
  final tailOrig = input.substring(start);
  final tailFold = folded.substring(start);
  // 去尾部所有 `/`：在折叠串上定位长度，再按同一长度切原串。
  var end = tailFold.length;
  while (end > 0 && tailFold.codeUnitAt(end - 1) == 0x2F) {
    end--;
  }
  if (end == 0) return '';
  final bodyOrig = tailOrig.substring(0, end);
  final bodyFold = tailFold.substring(0, end);
  // 主机段里的空白一律去掉再校验：`Uri.tryParse('http:// nas:8090')` **不报错**，
  // 它把空格编进主机名（`host == '%20nas'`），产出一个「语法合法、永远连不上」
  // 的地址。这类输入几乎全是手输/复制时的多余空格（`http:// nas`、
  // `nas :8090`），去掉空白正是用户本意；真正的空格文件名只可能出现在路径里，
  // 而连接地址不带路径。校验仍然在下面照常做（去掉后可能变成空主机）。
  final cut = bodyFold.indexOf('/');
  final authority = cut < 0 ? bodyFold : bodyFold.substring(0, cut);
  // 分隔符本身也归一成半角 `/`：中文输入法里 `／`（U+FF0F）就是斜杠。
  // 漏掉这一步时 `http://nas／8090` 会把 `／8090` 当成路径粘在主机上
  // （host 变成 `nas%EF%BC%8F8090`），`http://nas：8090／path` 更直接
  // 得到一个解析失败的串 → 用户看到「地址不能为空」。
  // 分隔符之后的字符仍保留原样：那是路径内容，不是用户写错的分隔符。
  final tail = cut < 0 ? '' : '/${bodyOrig.substring(cut + 1)}';
  final cleanAuthority = authority.replaceAll(RegExp(r'\s+'), '');
  if (cleanAuthority.isEmpty) return '';
  final url = '$scheme://$cleanAuthority$tail';
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return '';
  // 端口越界同样只是「看起来是地址」：`Uri` 接受 `:0` 与 `:65536`，但
  // 一个用不出站连接、一个超出 16 位范围，请求只会失败且看不出原因。
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return '';
  return url;
}

/// 解析连接列表；坏数据跳过，重复地址只保留第一条。
List<ServerConn> decodeServers(String? raw) {
  final j = decodePrefJson(raw);
  if (j is! List) return const [];
  final out = <ServerConn>[];
  final seenBase = <String>{};
  final seenId = <String>{};
  for (final e in j) {
    final s = ServerConn.fromJson(e);
    if (s == null) continue;
    if (!seenBase.add(s.base)) continue;
    if (!seenId.add(s.id)) continue;
    out.add(s);
  }
  return out;
}

String encodeServers(List<ServerConn> servers) =>
    jsonEncode([for (final s in servers) s.toJson()]);

/// 新版没有连接但旧版存了单条 `base` 时，自动迁移为第一条连接。
/// [hasDisconnectHistory] 为真时不补位：连接表为空是因为用户把最后一条也断开了，
/// 按旧三键重建等于复活一条用户明确关掉的连接。
List<ServerConn> migrateLegacy({
  required List<ServerConn> servers,
  required String base,
  required String user,
  required String pass,
  bool hasDisconnectHistory = false,
}) {
  if (servers.isNotEmpty) return servers;
  if (hasDisconnectHistory) return servers;
  final b = normalizeBase(base);
  if (b.isEmpty) return servers;
  return [
    ServerConn(id: 'legacy', label: '默认连接', base: b, user: user, pass: pass)
  ];
}

/// 一条连接抓到的库列表 / 库树。
class ServerLibraries {
  final ServerConn server;
  final List<Map<String, dynamic>> libraries;
  final Map<String, dynamic>? tree;
  final String? error;

  const ServerLibraries({
    required this.server,
    this.libraries = const [],
    this.tree,
    this.error,
  });
}

/// 给库/树节点补上来源连接字段，便于切换时路由到正确的 IP。
///
/// 五个键的拼装只有 `server_origin.withServerOrigin` 一处（读取侧是
/// `serverOriginOf`）：键名此前在一处写、五处读，改名或补 trim 时
/// 同一条记录在不同页面就会变成两种身份。
Map<String, dynamic> _tag(Map raw, ServerConn s) => withServerOrigin(
      raw,
      id: s.id,
      base: s.base,
      label: s.cardLabel,
      user: s.user,
      pass: s.pass,
    );

/// 聚合已注册库：按库 id 去重，先出现的连接优先。
List<Map<String, dynamic>> mergeRegisteredLibraries(
    List<ServerLibraries> snapshots) {
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  for (final snap in snapshots) {
    if (!snap.server.visible) continue;
    for (final raw in snap.libraries) {
      final m = Map<String, dynamic>.from(raw);
      final id = '${m['id'] ?? ''}'.trim();
      if (id.isEmpty || !seen.add(id)) continue;
      out.add(_tag(m, snap.server));
    }
  }
  return out;
}

/// 聚合 v2 库树：单元库与基础库都按 id 去重。
///
/// 同时把**整棵树的单元库封面指针**（`nodes` / `bigLibraries` / `groups` 里
/// 的 `cover.u`）合并成一张表随结果带出。
///
/// owner 2026-11-25：「单元库选过往封面，返回界面就恢复原样」。
/// 根因不是服务端——`/api/libraries.json` 下发的 6 条指针一条不少，而是客户端
/// 建树只从 `/api/nodes` 的 `covers` 取，那里只有被 owner 标记为节点的那些 rel
/// （实测 31 条里仅 4 条带封面）。第 3 层那 2 条不在 marks 里，指针永远到不了
/// 卡片；卡片靠本地 `_override` 撑过当场，页面一重建就回落。
///
/// owner 2026-11-26：这张表的键**必须带连接**。rel 是相对各自媒体库根的路径，
/// 两台服务端各有一个同名目录时 rel 完全一样；只按 rel 合并，B 的指针会被
/// A 的同名 rel 认领（先到先得），卡片拿着 A 的连接去请求 B 的文件，必然 404——
/// 而且封面“看起来设了又没设”。与 `buildUnitTree` 的 `_nodeKeyOf` 同一条规则。
Map<String, dynamic>? mergeLibraryTrees(List<ServerLibraries> snapshots) {
  final seenBig = <String>{};
  final seenBasic = <String>{};
  final bigs = <Map<String, dynamic>>[];
  final basics = <Map<String, dynamic>>[];
  // `<连接>\u0001<归一化 rel>` → 封面媒体路径。先到先得（与其它字段口径一致）。
  final unitCovers = <String, String>{};
  var any = false;
  for (final snap in snapshots) {
    if (!snap.server.visible || snap.tree == null) continue;
    final t = snap.tree!;
    final rb = t['bigLibraries'];
    final rs = t['basicLibraries'];
    // `basicLibraries` 是唯一必需字段：新服务端已不再下发 `bigLibraries`，
    // 旧写法把两者都当必需 → 每一条快照都被跳过、`any` 恒 false →
    // 整棵树返回 null（首页于是「零基础库」）。旧分组缺失只是没有旧分组。
    if (rs is! List) continue;
    any = true;
    if (rb is List) {
      for (final raw in rb) {
        if (raw is! Map) continue;
        final id = '${raw['id'] ?? ''}'.trim();
        if (id.isEmpty || !seenBig.add(id)) continue;
        bigs.add(_tag(raw, snap.server));
      }
    }
    for (final raw in rs) {
      if (raw is! Map) continue;
      final id = '${raw['id'] ?? ''}'.trim();
      if (id.isEmpty || !seenBasic.add(id)) continue;
      basics.add(_tag(raw, snap.server));
    }
    collectUnitCovers(t, unitCovers, snap.server.id);
  }
  if (!any) return null;
  return <String, dynamic>{
    'bigLibraries': bigs,
    'basicLibraries': basics,
    if (unitCovers.isNotEmpty) 'unitCovers': unitCovers,
  };
}

/// 单元库封面指针的键：`<连接>\u0001<归一化 rel>`。
///
/// 与 [UnitCoverStore] 的键、`buildUnitTree` 的 `_nodeKeyOf` 同一套作用域：
/// 「哪个连接下的哪个目录」才是唯一身份，rel 单独不唯一。
String unitCoverKey(String serverId, String rel) =>
    nodeKey(serverId, normalizeUnitRel(rel));

/// 从一棵 v2 树的三个节点数组里收集封面指针，键带连接（见 [unitCoverKey]）。
///
/// 与 `gallery_server.js` 下发时的口径保持一致：只认 `cover` 对象里的 `u`，
/// 且必须是媒体路径（`/media/...`）。rel 归一化走 [normalizeUnitRel]，
/// 与服务端 `unitRelKey` 同一套规则，避免「写进去、读不回来」。
///
/// 0.9.327：由私有改为公开——首页聚合与 `LibMeta.load`（单库作用域）原本
/// 只有前者读得到 `libraries.json` 的整棵树，后者只读 `/api/nodes` 的
/// `covers`（那里只有被标记成节点的 rel 才带指针），于是同一张单元库卡片
/// 在首页有 owner 设过的封面、从设置页进单元库页就退回自动封面。
void collectUnitCovers(
    Map<String, dynamic> tree, Map<String, String> out, String serverId) {
  for (final key in const ['nodes', 'bigLibraries', 'groups']) {
    final arr = tree[key];
    if (arr is! List) continue;
    for (final raw in arr) {
      if (raw is! Map) continue;
      final rel = normalizeUnitRel('${raw['rel'] ?? raw['path'] ?? ''}');
      if (rel.isEmpty) continue;
      final cover = raw['cover'];
      if (cover is! Map) continue;
      final u = '${cover['u'] ?? ''}'.trim();
      if (u.isEmpty || !isMediaPath(u)) continue;
      out.putIfAbsent(unitCoverKey(serverId, rel), () => u);
    }
  }
}

/// 某一连接下「rel → 封面指针」的合并表：**唯一优先级链**。
///
/// 两个来源的覆盖面不同，取并集而不是二选一：
///  - `treeCovers`：`/api/libraries.json` 整棵树里带 `cover.u` 的节点，
///    键是 `<连接>␁<rel>`（[unitCoverKey]），覆盖全部层级；
///  - `nodesCovers`：`/api/nodes` 的 `covers`，键是裸 rel，只覆盖被标记为
///    节点的那些目录（实测 31 条里仅 4 条带指针），但它是节点文件夹的
///    **权威来源**（owner 刚在「文件结构」里设过、树快照还没刷新时只有它）。
///
/// 0.9.327 之前这条链在首页 `_loadTree` 与 `LibMeta.load` 各写一遍，且后者
/// 只取了 `nodesCovers`——所以同一张卡在两个入口显示的封面不一样，而两边
/// 各自都「查到了值」。现在只有这里一处排序。
Map<String, String> unitCoverTable({
  required String serverId,
  required Iterable<String> rels,
  required Map<String, String> treeCovers,
  required Map<String, String> nodesCovers,
}) {
  final out = <String, String>{};
  for (final raw in rels) {
    final rel = normalizeUnitRel(raw);
    if (rel.isEmpty) continue;
    final tree = '${treeCovers[unitCoverKey(serverId, rel)] ?? ''}'.trim();
    if (tree.isNotEmpty) {
      out[rel] = tree;
      continue;
    }
    final node = (nodesCovers[rel] ?? nodesCovers['node:$rel'] ?? '').trim();
    if (node.isNotEmpty) out[rel] = node;
  }
  return out;
}

/// 单元库 rel 归一化——与服务端 `unitRelKey` 同一套规则：
/// `\` 与 `/` 等价，去空段与 `.`，`..` 原样保留（由校验层拒绝）。
///
/// 转调 `rel_path.normalizeRelPath`（唯一实现）：本函数原先逐字复制了那段
/// `split(RegExp(r'[\\/]+'))` 循环，是同一规则的**第二份**。两份一旦分叉，
/// 封面键（[unitCoverKey]）与树节点键（`_nodeKeyOf`）会用不同的 rel 去查同一张表，
/// 表现就是「设了封面、返回界面又没了」——而界面两处各看各的都对。
String normalizeUnitRel(String rel) => normalizeRelPath(relOf(rel));

/// 单条绑定记录的唯一拼装口。
///
/// 字段集合必须与 [decodeBindings] 读的字段**完全对称**：
/// 此前 [buildBindings] 与 `main.dart` 的一段内联代码各拼一次 `{base,user,pass,server}`
/// 形状，而 `label` 只有前者写，`decodeBindings` 两边都不读——
/// 一处加字段另两处不跟，就成了「写进去、读不回来」。
Map<String, String> bindingEntry(ServerConn s) => {
      'base': s.base,
      'user': s.user,
      'pass': s.pass,
      'server': s.id,
      // owner 2026-11-24：首页媒体库卡片要显示连接名，绑定必须带上它。
      'label': s.cardLabel,
    };

/// 库 → 连接映射，持久化后启动时就能按库路由。
Map<String, Map<String, String>> buildBindings({
  required List<ServerConn> servers,
  required List<Map<String, dynamic>> libraries,
}) {
  final byId = {for (final s in servers) s.id: s};
  final out = <String, Map<String, String>>{};
  for (final l in libraries) {
    final id = '${l['id'] ?? ''}'.trim();
    final sid = serverOriginOf(l).id;
    if (id.isEmpty || sid.isEmpty) continue;
    final s = byId[sid];
    if (s == null) continue;
    out[id] = bindingEntry(s);
  }
  return out;
}

/// 按当前**在线**连接修剪绑定表。
///
/// P5 的硬要求是「断连后密码立即清除、不再向该服务端发任何请求」。只在断开时
/// 调一次 [Cfg.dropServerBindings] 不够：绑定表同时落盘在 `lib_bindings_v1`，
/// 内存里删了、盘上还在，下次启动 `decodeBindings` 又把旧密码读回来，
/// 库路由依然指向已断连的服务端。
///
/// 所以把「绑定表必须与在线连接一致」做成启动时的一次性修剪：
///  - `server` 不在在线列表 → 整条丢弃（路由与凭据一起消失）；
///  - 旧格式没有 `server` 字段 → 按 base 匹配，匹配不上同样丢弃；
///  - 命中在线连接 → 用连接的当前值重建（用户改过密码时不会留下旧密码）。
Map<String, Map<String, String>> pruneBindings(
  Map<String, Map<String, String>> bindings,
  List<ServerConn> live,
) {
  final byId = {for (final s in live) s.id: s};
  final byBase = {for (final s in live) s.base: s};
  final out = <String, Map<String, String>>{};
  bindings.forEach((libId, b) {
    final sid = '${b['server'] ?? ''}'.trim();
    final s = sid.isNotEmpty
        ? byId[sid]
        : byBase[normalizeBase('${b['base'] ?? ''}')];
    if (s == null) return;
    out[libId] = bindingEntry(s);
  });
  return out;
}

/// 解析持久化的库映射；坏项跳过。
///
/// 必须把 [buildBindings] 写进去的 `label` 读回来：此前这里只读
/// base/user/pass/server，每次重启后 `serverLabelFor()` 一律返回空串，
/// 首页媒体库卡片上的连接名在首次启动后消失（写进去、读不回来）。
Map<String, Map<String, String>> decodeBindings(String? raw) {
  final j = decodePrefJson(raw);
  if (j is! Map) return const {};
  final out = <String, Map<String, String>>{};
  j.forEach((k, v) {
    if (v is! Map) return;
    final base = normalizeBase('${v['base'] ?? ''}');
    if (base.isEmpty) return;
    out['$k'] = {
      'base': base,
      'user': '${v['user'] ?? 'zzx'}',
      'pass': '${v['pass'] ?? ''}',
      'server': '${v['server'] ?? ''}',
      'label': '${v['label'] ?? ''}',
    };
  });
  return out;
}

String encodeBindings(Map<String, Map<String, String>> bindings) =>
    jsonEncode(bindings);

/// 某个节点/单元库所属的连接（**唯一判定**）。
///
/// 单元库页面（爬虫配置、作者挂载、删除监测）都拿它来决定「向哪台服务器
/// 发请求、用谁的头」。此前这段判定在 `main._openUnitAuthorMount` 与
/// `main._openUnitCrawler` 各写了一遍，且两处都按**地址字符串**找连接：
///
/// ```dart
/// if (s.base == base) { headers = {...}; break; }
/// ```
///
/// `base` 来自节点字段 `serverBase`，而连接表里的 `base` 早已被
/// [normalizeBase] 归一（补协议、去尾斜杠、全角折叠）。用户把地址存成
/// `NAS:8090/`（末尾斜杠）或从地址栏复制成 `HTTP://NAS:8090` 时，两边字符串
/// 永不相等：该单元库的请求于是拿到绑定表里的账号——而那可能是另一台机器
/// 的密码（401/串库），界面只说「加载失败」。
///
/// 现在优先按连接 id（记录自带、聚合时写入，是真正的身份），查不到才按
/// **归一化后**的地址回落。两处页面共用这一份，不再各自比字符串。
ServerConn? serverOfOrigin(
  Iterable<ServerConn> servers,
  ServerOrigin origin, {
  String fallbackBase = '',
}) {
  final sid = origin.id.trim();
  if (sid.isNotEmpty) {
    for (final s in servers) {
      if (s.id == sid) return s;
    }
  }
  final want = normalizeBase(
      origin.base.trim().isNotEmpty ? origin.base : fallbackBase);
  if (want.isEmpty) return null;
  for (final s in servers) {
    if (sameBase(s.base, want)) return s;
  }
  return null;
}

/// 两个 base 是否指向同一台服务器。
///
/// `normalizeBase` 只统一了协议大小写与尾斜杠，**没有把主机名转小写**：
/// 从浏览器地址栏复制来的 `HTTP://NAS:8090` 归一后仍是 `http://NAS:8090`，
/// 与配置里的 `http://nas:8090` 字符串不等。主机名按 RFC 3986 本来就不区分
/// 大小写，所以这里按 `scheme` / `host`（小写）/ `port` 相同、路径逐字相同
/// 来判等——既不会把两台机器判成同一台，也不会因为大写主机名而认不出来。
bool sameBase(String a, String b) {
  final x = normalizeBase(a);
  final y = normalizeBase(b);
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  final ux = Uri.tryParse(x);
  final uy = Uri.tryParse(y);
  if (ux == null || uy == null) return false;
  if (ux.scheme.toLowerCase() != uy.scheme.toLowerCase()) return false;
  if (ux.host.toLowerCase() != uy.host.toLowerCase()) return false;
  if (ux.port != uy.port) return false;
  if (ux.path != uy.path) return false;
  if (ux.query != uy.query) return false;
  return true;
}

/// 新增连接时生成稳定且不重复的 id。
String nextServerId(List<ServerConn> servers) {
  var n = servers.length + 1;
  final used = {for (final s in servers) s.id};
  while (used.contains('srv-$n')) {
    n++;
  }
  return 'srv-$n';
}

/// 从本机偏好读取连接表（含旧版单 base 的迁移），不抛异常。
///
/// 这条链此前在 `main` 里抄了五遍（`_boot` / 设置页 / 库页 `load` /
/// 爬虫设置页 / 首页总刷新），每份都自带「读 pref → migrateLegacy」两行。
/// 0.9.327 新增「文件结构页要全部在线连接」的调用点，收成一处再复用它，
/// 避免第六份。
///
/// 第一百二十批（0.9.371）：调用点确实只剩这两处了，但 `main` 里还有
/// **五处**自己 `decodeServers(sp.getString('servers_v1'))` 再 `migrateLegacy`
/// ——它们不是「忘了用这个函数」，而是**已经拿着 `sp`**（同一个函数里还要
/// 读 `active_server_v1` / `lib_bindings_v1` / 版本标记），再调一次
/// `getInstance()` 只是多一次异步等待，于是各自把这两行又写了一遍。
///
/// 现在拆成「拿 sp 的入口」与「解析 sp 的函数」两层：[loadServersFromPrefs]
/// 给只要连接表的人；[serversFromPrefs] 给已经拿着 sp 的人。两者内部同一条
/// 解析，旧 base 迁移规则（`migrateLegacy`）不可能只改到一边。
Future<List<ServerConn>> loadServersFromPrefs({
  String fallbackBase = '',
  String fallbackUser = 'zzx',
  String fallbackPass = '',
}) async {
  try {
    final sp = await SharedPreferences.getInstance();
    return serversFromPrefs(sp,
        fallbackBase: fallbackBase,
        fallbackUser: fallbackUser,
        fallbackPass: fallbackPass);
  } catch (_) {
    return const <ServerConn>[];
  }
}

/// 用**已经读到的** `sp` 解析连接表（含旧版单 base 迁移）。
///
/// [fallbackBase] 等三项是旧格式（只有 `base`/`user`/`pass` 三个键、没有
/// `servers_v1`）时的补位值。调用方手里有什么就用什么，不猜。
List<ServerConn> serversFromPrefs(
  SharedPreferences sp, {
  String fallbackBase = '',
  String fallbackUser = 'zzx',
  String fallbackPass = '',
}) =>
    migrateLegacy(
      servers: decodeServers(sp.getString(ConnPrefsKeys.servers)),
      base: sp.getString(ConnPrefsKeys.legacyBase) ?? fallbackBase,
      user: sp.getString(ConnPrefsKeys.legacyUser) ?? fallbackUser,
      pass: sp.getString(ConnPrefsKeys.legacyPass) ?? fallbackPass,
      // 0.9.407：有断连记录就不按旧三键补位。断连把 pass 清了以后，
      // 「表为空」既可能是新装、也可能是刚断连——旧版本在这里一律补位，
      // 于是断连的连接带着旧密码在下次启动时复活（P5 被这条补位架空）。
      hasDisconnectHistory:
          DisconnectedPrefs.decode(sp.getString(DisconnectedPrefs.key))
              .isNotEmpty,
    );

/// 本机连接表相关的四个偏好键——**只有这里一处定义**。
///
/// 第一百二十五批之前 `'servers_v1'` / `'lib_bindings_v1'` /
/// `active_server_v1` / `'lib'` 四个键在 `main` 与 `connection_status` 里
/// 散着十处字面量：写的时候一处、读的时候另一处，改一个键名就会变成
/// 「写进去读不回来」——正是 `hidden_works_v1` 那次已经踩过的坏法。
class ConnPrefsKeys {
  const ConnPrefsKeys._();

  /// 连接表（JSON 数组，[encodeServers]）。
  static const servers = 'servers_v1';

  /// 库 → 连接的绑定表（JSON 对象，[encodeBindings]）。
  static const bindings = 'lib_bindings_v1';

  /// 当前激活的连接 id（单值字符串）。
  static const active = 'active_server_v1';

  /// 当前库 id（单值字符串）。
  static const lib = 'lib';

  /// 旧版单连接留下的三个键（只读，用于 [migrateLegacy]）。
  static const legacyBase = 'base';
  static const legacyUser = 'user';
  static const legacyPass = 'pass';
}

/// 「激活的连接是哪一条」——**唯一判定**。
///
/// `main` 里这段「读 `active_server_v1` → 在列表里找 id → 找不到取第一条」
/// 此前抄了四遍（`_boot` / 设置页 `_load` / 注册新库时选服务器 / 其它读表处），
/// 每份都自己决定「id 不在列表里时怎么办」：三份取第一条、一份返回 null。
/// 那点差别在设置页是「当前连接显示错了」，在注册库是「写到了另一台服务器」。
///
/// 规则固定为：id 命中就用它；否则取第一条；列表为空返回 null。
ServerConn? activeServerOf(List<ServerConn> servers, String activeId) {
  if (servers.isEmpty) return null;
  for (final s in servers) {
    if (s.id == activeId) return s;
  }
  return servers.first;
}

/// 「已断连」名单：被用户关闭过的连接 id，跨重启保留。
///
/// 为什么单独存一张表：断连时 [ServerConn.pass] 被清成空串，整条记录与
/// 「从没连过、密码留空」在连接表里长得一模一样。而 [migrateLegacy]
/// 的补位规则是「连接表为空 → 用旧的三个键建一条」——断连只清内存再落盘时，
/// 如果旧键（`base`/`user`/`pass`）没被一起清，下次启动就会按旧密码把那条
/// 连接重新建出来，断连形同虚设（P5 原始要求：「重新开启要重新输入密码」）。
///
/// 写入点只有一处：[DisconnectedPrefs.legacyAfterDisconnect]。
class DisconnectedPrefs {
  const DisconnectedPrefs._();

  /// 已断连的连接 id（JSON 字符串数组）。
  static const key = 'servers_disconnected_v1';

  /// 解析；坏数据/空表都返回空列表（不抛异常）。
  ///
  /// 表的**规范形**在这里定：去空白、丢空串、按首次出现顺序去重。
  /// 此前只有写侧（`_rememberDisconnected`）自己手写了去重循环，而
  /// `decode` 原样保留重复项——同一条连接断连两次就可能在表里出现两次，
  /// 读的那一方看到的「断连条数」与真实连接数对不上。现在读/写两侧
  /// 共用 [canonical]，任何调用点都不再各自去重。
  static List<String> decode(String? raw) =>
      canonical(decodeRaw(raw));

  /// 同 [decode]，但不净化——只给 [canonical] 内部用。
  static List<String> decodeRaw(String? raw) {
    final j = decodePrefJson(raw);
    if (j is! List) return const <String>[];
    return <String>[
      for (final e in j)
        if (e is String) e,
    ];
  }

  /// 表的规范形：去空白、丢空串、按首次出现顺序去重（唯一实现）。
  static List<String> canonical(Iterable<String> ids) {
    final seen = <String>{};
    final out = <String>[];
    for (final id in ids) {
      final t = id.trim();
      if (t.isEmpty) continue;
      if (seen.add(t)) out.add(t);
    }
    return out;
  }

  static String encode(Iterable<String> ids) =>
      jsonEncode(canonical(ids));

  /// 断连后「旧的单连接三个键」应当落成什么：有断连记录就是全空，
  /// 否则原样返回。唯一判定——调用方不自己比 id。
  static ({String base, String user, String pass}) legacyAfterDisconnect({
    required Iterable<String> disconnectedIds,
    required String base,
    required String user,
    required String pass,
  }) =>
      disconnectedIds.isNotEmpty
          ? (base: '', user: '', pass: '')
          : (base: base, user: user, pass: pass);
}

/// 从偏好读「激活的连接 id」（缺键 / 读盘失败都为空串）。
Future<String> readActiveServerId() async =>
    await readPrefString(ConnPrefsKeys.active) ?? '';

/// 「激活的连接」从偏好一步取到（读 id + 在给定列表里解析）。
///
/// 给不持有 `sp` 的调用点用；持有 `sp` 的地方走 [activeServerOf] 即可。
Future<ServerConn?> activeServerFromPrefs(List<ServerConn> servers) async =>
    activeServerOf(servers, await readActiveServerId());
