import 'count_label.dart';
import 'dart:convert';
import 'json_num.dart';
import 'text_numerals.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'mount_revision.dart';
import 'package:http/http.dart' as http;
import 'http_json.dart';
import 'http_error_text.dart';

import 'card_metrics.dart';
import 'grid_spec.dart';
import 'work_card_prefetch.dart';
import 'author_avatar.dart';
import 'author_avatar_store.dart';
import 'author_avatar_view.dart';
import 'author_uid_index.dart';
import 'avatar_prefetch.dart';
import 'author_index.dart';
import 'author_letter_bar.dart';
import 'home_action.dart';
import 'category_tree_page.dart';
import 'library_revision.dart';
import 'lib_id.dart' show relOf;
import 'library_tree.dart';
import 'stable_order.dart';
import 'media_priority.dart';
import 'scroll_decode.dart';
import 'work_card.dart';
import 'hidden_works.dart';
import 'work_forms.dart';
import 'work_cover.dart';
import 'author_grade.dart';
import 'ui_copy.dart';
import 'unit_author_groups.dart'
    show
        authorCreateSummary,
        authorDirForName,
        authorDirError,
        unitAuthorCreateUrl,
        unitAuthorsUrl;
import 'author_badge_row.dart';
import 'library_badge.dart';
import 'lib_names.dart';
import 'error_text.dart';
import 'status_color.dart';
import 'confirm_dialog.dart';
import 'toast.dart';
import 'loading_view.dart';
import 'load_error_view.dart';
import 'api_timeout.dart';
import 'text_styles.dart';

/// 作者卡片头像：手动设置 > 爬虫脚本（服务端下发 `av`）> 自动生成（作品图兜底）。
/// 同级按时间新→旧；都为空时由调用方回退到「首字」占位。
String pickAuthorAvatar({
  String manual = '',
  String av = '',
  String fallback = '',
  int manualAt = 0,
  int crawlerAt = 0,
  int autoAt = 0,
}) =>
    pickAvatarPath(
      manual: manual,
      crawler: av,
      auto: fallback,
      manualAt: manualAt,
      crawlerAt: crawlerAt,
      autoAt: autoAt,
    );

/// 作品分页是否**还有下一批**（唯一判据）。
///
/// 翻页终止条件此前写的是 `works.length >= total`，`total` 直接取响应里的
/// `j['total']`。服务端漏给 / 给 0 / 给负数时 `intOf` 得到 0，条件恒真，
/// 第一次滚动就 `return`——几百上千件的库永久只剩第一页 60 件，而底部读数按已载入数
/// 写「共 60 件」，看起来像「这个库就这么多」，静默截断且无从察觉。
///
/// 现在只有一条判断路径：
///  - 上一批**没装满一页** → 服务端已经给不满了，到底了（总数即使多报也以
///    实际下发为准，否则会对着空批次无限翻页）；
///  - 上一批**装满一页** → 只要总数未知（`total <= 0`，不可信）或已载入还没
///    到总数，就继续拉。
///
/// 不用「total 晚点到再补一次」这种二次兜底：判据本身与 total 是否到达无关。
bool worksPageHasMore({
  required int loaded,
  required int total,
  required int lastBatch,
  required int pageSize,
}) {
  if (lastBatch < pageSize) return false;
  return total <= 0 || loaded < total;
}

/// M10：基础库页面「作者视图 / 作品视图」双视图。
///
/// 数据来源（服务端）：
///  - `GET /api/lib/<id>/index.json`  → 作者列表（id/name/works/kinds）
///  - `GET /api/lib/<id>/works.json?offset&limit` → 库内全部作品（分页）
///
/// 本页不直接依赖全局 cfg：URL/鉴权/媒体地址由调用方注入，
/// 避免 lib 包与 main.dart 之间形成循环导入。
/// 在 isolate 里解析 works.json：把 UTF-8 解码 + JSON 解析都移出 UI 线程。
/// 基础库单页几十到上百条，主线程解析会直接卡住首帧。
Map<String, dynamic> _parseWorksPayload(List<int> bytes) =>
    jsonOfBytes(bytes) as Map<String, dynamic>;

/// 类型计数（**全量口径**）：把 `/api/lib/<id>/index.json` 里每个作者的
/// `kinds`（形如 `p:album` / `v:single`，服务端按全库聚合）还原成四类作品数。
///
/// 为什么不能用 `workTypeCounts(works)`：`works` 只是**已载入的那几页**
/// （每页 60 条）。lib-003 有 276 件时，类型菜单写「视频 8」、tab 写
/// 「作品 276」——同一个筛选面板上两个自相矛盾的读数，而且往下滚还会
/// 一路变大。这与上一轮修掉的「作品 tab 拿已载入条数冒充总数」是同一个
/// 缺口，只是位置换到了类型菜单里。
///
/// `kinds` 的键是 `t:kind`，与 [workFilterType] 的判定输入同形；这里把键
/// 还原成一个最小作品 Map 再走同一条判定，**不另建第二份类型映射表**——
/// 否则服务端多一种形态、客户端两处映射就对不上。
///
/// 索引里没有任何 `kinds`（老索引/形状不对）时返回空表，调用方回退到
/// 已载入条数的旧口径。
Map<String, int> typeCountsFromKinds(Iterable<dynamic> authors) {
  final out = <String, int>{for (final t in workFilterOrder) t: 0};
  var any = false;
  for (final a in authors) {
    if (a is! Map) continue;
    final kinds = a['kinds'];
    if (kinds is! Map) continue;
    for (final e in kinds.entries) {
      final key = '${e.key}';
      final cut = key.indexOf(':');
      final t = cut < 0 ? key : key.substring(0, cut);
      final kind = cut < 0 ? '' : key.substring(cut + 1);
      final n = intOf(e.value);
      if (n <= 0) continue;
      any = true;
      final f = workFilterType(<String, dynamic>{'t': t, 'kind': kind});
      // 饱和累加（[addSat]，全 App 唯一实现）：`kinds` 是服务端按全库聚合
      // 的普通 JSON 数字，某个作者的计数被写成 int 上限（坏数据/占位值的
      // 常见形态）时，`(out[f] ?? 0) + n` 在 int64 上静默回绕成负数——
      // 类型菜单因此显示 0，而同一屏的 tab 写着「作品 276」，用户只会以为
      // 这个库没有视频。与 `libraryTotals` / `unit_library.works` /
      // `AuthorGrade.score` 同一条口径：计数只停止增长，不变负。
      out[f] = addSat(out[f] ?? 0, n);
    }
  }
  return any ? out : const <String, int>{};
}

/// 把 `/api/unit/authors.json` 的合并卡片转成和单库 `index.json` 同形的
/// `{authors:[{id,name,works,...}]}`，且**只保留在本库有目录的那些作者**。
///
/// owner 2026-11-28：「作者没有真正在 app 中合并」。本页是「一个基础库的作者
/// 列表」：同名作者在兄弟库也有目录时应该只有一张卡（作品数是合计）。
/// 单元库接口给的是合并后的行（`files` 里有多个 `lib|authorDir`），
/// 而本页只展示“在本库有目录”的作者——否则同一个单元库下每个基础库页
/// 都会把所有作者列一遍。
///
/// 返回 null 表示这份响应不可用（形状不对），调用方回退单库索引。
/// 仅供单测：不导出任何新语义，只是把私有解析器暴露给测试。
///
/// 用 `ForTest` 后缀而不是把它改成公开：生产代码里应该只有一处调用点
/// （本页 `_loadAuthors`），公开出去就会有人从别的页面再叫一次。
Map<String, dynamic>? mergedAuthorsInLibForTest(
        List<int> bytes, String libId) =>
    _mergedAuthorsInLib(bytes, libId);

/// 合并行补齐类型分布：`kinds` **只在单库索引里**，单元库卡片不带。
///
/// owner 2026-12-06 的类型分布行（`视频 12 · 图片 3 · 合集 1`）读的是
/// `typeCountsFromKinds([a])` → `a['kinds']`。而 0.9.370 起作者列表改由
/// `/api/unit/authors.json` 的合并卡片构建，那些卡片只有 `name/names/works/
/// av/bio/files`——**没有 `kinds`**。于是只要 `sourceUnitId` 非空（本页正常
/// 进入方式），每张作者卡的类型分布行都恒为空：同一屏再选类型筛选，菜单
/// 上写着各类数量、卡片上却一片空白，看起来像「这位作者没有类型信息」。
///
/// 这里只做补齐：单库索引里已有的 `kinds` 按作者目录（`authorDir`，其次
/// 按归一名字）搬进合并行；已有 `kinds` 的行原样保留，查不到的行也原样
/// 保留（不编 0，不显示假分布）。作品数、头像、简介、顺序一概不动。
Map<String, dynamic> attachKindsFromLibIndex(
    Map<String, dynamic> merged, Map<String, dynamic> libIndex) {
  final byDir = <String, dynamic>{};
  final byName = <String, dynamic>{};
  for (final a in listOf(libIndex['authors'])) {
    if (a is! Map) continue;
    final kinds = a['kinds'];
    if (kinds is! Map || kinds.isEmpty) continue;
    final name = '${a['name'] ?? ''}'.trim();
    final raw = '${a['name_raw'] ?? ''}'.trim();
    // 目录名规则只有 `authorDirForName` 一处：这里不能自己拼 `'@'+name`，
    // 否则 `name_raw` 带 `＠` 全角前缀的作者永远对不上。
    final dir = authorDirForName(name, nameRaw: raw);
    if (dir.isNotEmpty) byDir.putIfAbsent(dir, () => kinds);
    final key = authorMatchKey(name.isNotEmpty ? name : raw);
    if (key.isNotEmpty) byName.putIfAbsent(key, () => kinds);
  }
  final rows = <Map<String, dynamic>>[];
  for (final r in listOf(merged['authors'])) {
    if (r is! Map) continue;
    final row = Map<String, dynamic>.from(r);
    final own = row['kinds'];
    if (own is! Map || own.isEmpty) {
      final dir = '${row['authorDir'] ?? ''}'.trim();
      dynamic kinds = dir.isEmpty ? null : byDir[dir];
      if (kinds == null) {
        final key = authorMatchKey('${row['name'] ?? ''}');
        if (key.isNotEmpty) kinds = byName[key];
      }
      // 只补成型的数据；空表不写回去（否则 `typeCountsFromKinds` 仍返回空，
      // 却让「有没有类型信息」这件事变得不可判定）。
      if (kinds is Map && kinds.isNotEmpty) row['kinds'] = kinds;
    }
    rows.add(row);
  }
  return <String, dynamic>{'authors': rows};
}

/// 单元库合并结果是否**可用**（非空才允许覆盖单库索引）。
///
/// 唯一判定，`_loadAuthors` 只调它。
///
/// `_mergedAuthorsInLib` 返回空表有两种来源：①本库确实一个作者都没有；
/// ②单元库卡片的成员目录没对上是本库（`sourceUnitId` 过期、目录名带序号或
/// 全角 `＠`、单元库解析到了别的目录）。两种情况在返回值上完全一样，而旧
/// 写法一律用空表替换刚拿到的单库索引——作者页整页空白，搜索框里也一个人
/// 都搜不到，用户看到的是「这个库的作者全丢了」，而不是「合并没成功」。
///
/// 上面那段 catch 的注释写的是「宁可少合并，不要空白」，失败会回退；
/// 空结果走的却是相反的路。这里把同一个取舍提前到判定处：**空＝不可用**，
/// 保留单库作者列表（少合并，但仍能看、能点、能删）。
bool mergedAuthorsUsable(Map<String, dynamic>? merged) =>
    merged != null && listOf(merged['authors']).isNotEmpty;

Map<String, dynamic>? _mergedAuthorsInLib(List<int> bytes, String libId) {
  Object? raw;
  try {
    raw = jsonOfBytes(bytes);
  } catch (_) {
    return null;
  }
  if (raw is! Map) return null;
  final cards = raw['cards'];
  if (cards is! List) return null;
  final want = libId.trim();
  final out = <Map<String, dynamic>>[];
  for (final c in cards) {
    if (c is! Map) continue;
    final files = c['files'];
    if (files is! List) continue;
    // 本库的成员：取该库那条（同一作者在一个库里理论上只有一条）。
    Map? mine;
    for (final f in files) {
      if (f is Map && '${f['lib'] ?? ''}'.trim() == want) {
        mine = f;
        break;
      }
    }
    if (mine == null) continue;
    final name = '${c['name'] ?? ''}'.trim();
    final dir = '${mine['authorDir'] ?? ''}'.trim();
    if (name.isEmpty && dir.isEmpty) continue;
    out.add(<String, dynamic>{
      'name': name.isNotEmpty ? name : dir,
      'authorDir': dir,
      // 作品数是**合计**（同名作者跨库相加），与本页以前的口径不同但正确：
      // 用户看到的是这个人的总量。
      'works': intOf(c['works']),
      'av': '${c['av'] ?? ''}',
      'bio': '${c['bio'] ?? ''}',
      // 来源标记：告诉调用方这是单元库范围合并后的行。
      '_merged': true,
      '_fileCount': files.length,
      // owner 2026-12-03：这一行必须带上「他属于哪几个基础库」。
      //
      // 之前只保留了本库那一条，`libs` 整个丢掉——于是点开作者页时
      // 调用方只能填当前库，作品只显示这一库的，看起来就是「没合并」。
      // 现在把全部成员库带上，作者页直接用它去取作品。
      '_libs': [
        for (final f in files)
          if (f is Map && '${f['lib'] ?? ''}'.trim().isNotEmpty)
            '${f['lib']}'.trim(),
      ],
      // 成员目录（`lib|authorDir`）：作者页要按目录精确取作品。
      '_dirs': [
        for (final f in files)
          if (f is Map)
            '${f['lib'] ?? ''}'.trim() + '|' + '${f['authorDir'] ?? ''}'.trim(),
      ],
    });
  }
  return <String, dynamic>{'authors': out};
}

class BasicLibPage extends StatefulWidget {
  final BasicLib basic;
  final Uri Function(String path, {String? lib}) urlOf;
  final Map<String, String> Function([String? lib]) headersOf;
  final String Function(String path, {String? lib}) mediaUrlOf;
  /// 打开作者主页。
  ///
  /// owner 2026-12-03：「根本就不是合成一个作者数据，各处只调用这一个数据」
  /// 「感觉就根本没合并，就是把其他库的东西选择显示到当前界面」。
  ///
  /// 此前只传作者**名字**，调用方只能填 `libs: [当前库]`——于是作者页
  /// 打开时只认一个库，要等它自己再去问挂载接口才可能并入别的库，而那一步
  /// 依赖分组数据、且各页规则不一致。现在把合并卡本身传出去：
  /// 卡片里已经写明「这个人属于哪几个库」，作者页直接用，不再二次推断。
  final void Function(String authorName, List<String> libs) onOpenAuthor;
  final void Function(List<dynamic> works, int index)? onPlay;

  /// 作者来源词条：本基础库所属单元库的名称与配色（由调用方按单元库树算出）。
  final String sourceLabel;
  final int sourceColor;

  /// 所属单元库 id（仅用于词条的 emoji 后缀与层级外观）。
  ///
  /// 0.9.291：此前本页手写词条容器，既不显示 emoji、也不用
  /// `LibraryBadge.decorationFor` 的层级边框/底纹，圆角更是 `circular(4)`
  /// ——同一位作者在作者总览卡与基础库页作者卡上**词条长得不一样**
  /// （同一张卡的两处渲染，属于本批要收的那一类）。
  final String sourceUnitId;

  /// 所属媒体库（顶级单元库）名称与 id。
  ///
  /// owner 2026-11-27：「词条还是没下发…媒体库词条啊」——作者卡上只有
  /// 单元库一级，属于哪个媒体库看不出来。页面自己拿不到单元库树的父级
  /// （本页只收一个基础库），所以由调用方（有 `unitTree` 的那一层）算好传入；
  /// 空串＝不贴（单连接旧形态没有媒体库这一层，不编造）。
  final String sourceMediaLabel;
  final String sourceMediaId;

  /// 同一**直接上级单元库**下的全部基础库（新建作者时可多选）。
  ///
  /// owner 2026-11-28：「新建时可以选择在哪些基础库有作品，列出所属单元库下
  /// 所有基础库以供选择，选择后本地自动创建好文件夹」。
  ///
  /// 由调用方（持有单元库树的那一层）传入；空列表＝页面建不了作者目录，
  /// 右上角入口直接不显示（不拿本页单个基础库去猜）。
  final List<BasicLib> siblingBasics;

  /// 媒体库词条配色（由调用方按同一份顺序算出）。
  ///
  /// 必须由调用方传，不能在本页自己 `colorForUnit(sourceMediaId)`：不带
  /// `order` 时会退到 id 散列，而作者卡/首页/media 卡片走的是注册表顺序——
  /// 同一个媒体库在两处是两个颜色，两边各自都「算得出一个色」。
  final int sourceMediaColor;

  /// 本基础库自己的词条色（P1「基础库词条可自定义」）。
  ///
  /// null ＝ 本页自己按 [LibraryBadge.basicColorFor] 算（基础库设置页、测试）。
  /// 从作者卡/作品列表进来的调用方**必须传**：卡片走的是 `_AuthorBadge`
  /// 里那条 `basicColorFor(id, unitId, order: 注册表顺序)` 链，本页不带 order
  /// 只能退到 id 散列——同一个作者在两页两个颜色（`author_badge_row` 的
  /// `unitColor` 就是为解决同构问题加的）。
  final int? basicColor;

  /// 这一页上这颗基础库词条实际用的颜色：调用方给了就用，没给才自己算。
  /// 唯一取值处，渲染与测试共用，避免「卡片一处、页面另一处」。
  int get effectiveBasicColor => _colorForBasic(basic.id);

  /// 某个基础库在本页用的词条色（**唯一计算点**）。
  ///
  /// owner 2026-12-06：合并作者的卡片要按来源库逐条贴词条，于是这里要算
  /// 不止一个库的颜色。但「怎么算」仍然只能有一份——否则同一批基础库在
  /// 卡片、设置页、筛选面板会各拿一个色。
  int _colorForBasic(String id) {
    if (id == basic.id && basicColor != null) return basicColor!;
    return LibraryBadge.basicColorFor(id, sourceUnitId);
  }

  /// 删除单件作品（干跑 / 确认两段），由调用方注入。
  ///
  /// owner 2026-12-06：「基础库页面添加个管理按钮，可对作品作者进行批量管理」。
  ///
  /// 删除必须走**同一套**服务端逻辑（回收站 + 手动名单可撤销），所以这里
  /// 只收一个回调，不在本页再写一份 `POST /api/work/delete`——那会变成
  /// 第二条删除实现，两边规则一漂移就会出现「这页删进了回收站、那页直删」。
  final Future<Map<String, dynamic>?> Function(String lib, String id,
      {bool confirm})? onDeleteWork;

  /// 作品批量移动（第 29/30 条：基础库页管理条）。
  ///
  /// 与删除同一条口径：移动规则只在服务端 `POST /api/work/move` 一处，
  /// 本页只把选中的**作品对象**交给调用方注入的流程，不另写移动链。
  /// 为空表示这个入口不提供移动（例如从库排行打开时未接线）。
  final Future<bool> Function(
      BuildContext context, List<Map<String, dynamic>> works)? onMoveWorks;

  const BasicLibPage({
    super.key,
    required this.basic,
    required this.urlOf,
    required this.headersOf,
    required this.mediaUrlOf,
    required this.onOpenAuthor,
    this.onPlay,
    this.sourceLabel = '',
    this.sourceColor = LibraryBadge.gray,
    this.sourceUnitId = '',
    this.sourceMediaLabel = '',
    this.sourceMediaId = '',
    this.sourceMediaColor = LibraryBadge.gray,
    this.basicColor,
    this.siblingBasics = const <BasicLib>[],
    this.onDeleteWork,
    this.onMoveWorks,
  });

  @override
  State<BasicLibPage> createState() => _BasicLibPageState();
}

class _BasicLibPageState extends State<BasicLibPage>
    with SingleTickerProviderStateMixin {
  // owner 2026-11-19：单页从 120 降到 60，降低一次性解码/建卡的数量，
  // 避免基础库（几百到上千件）翻页时内存与解码压力叠加导致崩溃。
  static const int _pageSize = 60;

  // owner 2026-11-19：「作品」在前，「作者」在后；进入基础库默认停在作品页。
  late final TabController _tabs =
      TabController(length: 2, vsync: this, initialIndex: 0);
  final ScrollController _worksScroll = ScrollController();
  final ScrollController _authorScroll = ScrollController();
  final TextEditingController _authorSearch = TextEditingController();

  List<Map<String, dynamic>> authors = [];
  List<dynamic> works = [];

  /// 本库原始作者索引（`/api/lib/<id>/index.json`）。
  ///
  /// 作者列表展示用的是**单元库合并行**（`_merged`），但批量删作者要按
  /// 作者 id 取本库作品，而合并行的 id 不是本库索引 id。所以保留这份原始
  /// 索引，删作者时用它把「名字 → 本库作者 id → 本库作品 id」映射出来。
  Map<String, dynamic>? _libIndex;

  /// 作者搜索词：仅本地过滤当前基础库的作者，不发请求（owner 2026-11-22）。
  String _authorQuery = '';
  List<Map<String, dynamic>>? _authorShownCache;
  List<String> _authorShownKeys = const <String>[];

  /// 作者 → `av` 头像路径（`/api/authors.json` 下发；空表示无头像）。
  final Map<String, String> _authorAv = <String, String>{};

  /// 作者 → 兜底头像（该作者第一件作品的缩略图）。
  final Map<String, String> _authorFallback = <String, String>{};

  /// 作者 → `/api/author_stats.json` 统计（用于等级词条）。
  final Map<String, dynamic> _authorStats = <String, dynamic>{};

  /// 作品类型多选筛选（空集合 = 全部）；只在本地过滤，不影响接口分页。
  final Set<String> _typeFilter = <String>{};

  /// 各类型数量（**已载入条数**口径）：作品分页更新时算一次，避免每次 build
  /// 全量重扫。只在索引拿不到全量 `kinds` 时兜底。
  Map<String, int> _typeCounts = const <String, int>{};

  /// 各类型数量（**全量**口径）：来自 `/api/lib/<id>/index.json` 的
  /// `authors[].kinds`，见 [typeCountsFromKinds]。空表表示这一层不可用。
  Map<String, int> _typeCountsFull = const <String, int>{};
  int total = 0;

  /// 上一批实际回来的条数（0 = 还没拉过）。分页终止判据用它判断「是否装满
  /// 一页」，而不是拿不可信的 `total` 当唯一依据，见 [worksPageHasMore]。
  int _lastBatch = 0;
  bool loadingAuthors = true;
  bool loadingWorks = true;
  bool loadingMore = false;
  String? err;

  /// 刷新失败时的顶部提示（保留上次结果，不整屏顶掉）。
  ///
  /// 本页有两个运行期重读入口：别人重建本库索引后 `LibDataRevision.bump`
  /// 触发的 `_loadWorks(reset: true)`，以及从别的页返回 / 挂载分组变化后的
  /// `_loadAuthors()`。此前这两条路一失败就把整页写成「读取失败」且没有
  /// 重试按钮——服务端数据其实没变，用户只能退出页面再进来。
  String? _warnWorks;
  String? _warnAuthors;

  /// 是否成功读到过一次作品 / 作者。
  ///
  /// 首屏失败仍走整页错误页（带重试）；手里已有读数时，后续刷新失败只挂
  /// `_warnWorks` / `_warnAuthors`，不清列表、不置 [err]。
  bool _hasLoadedWorks = false;
  bool _hasLoadedAuthors = false;

  // ── 管理（多选）状态 ────────────────────────────────────────────────
  //
  // owner 2026-12-06：「基础库页面添加个管理按钮，可对作品作者进行批量管理」
  // 「删除合并作者时，可选择删一处基础库还是删全部，删除有二次确认」。
  //
  // 只在本页做选择与确认；真正的删除走调用方注入的 `onDeleteWork`，
  // 与服务端回收站/撤销是同一套，不在本页另写第二条删除链。
  bool managing = false;

  /// 已选作品 id。
  final Set<String> selectedIds = <String>{};

  /// 已选作者名（作者维度批量删除用）。
  final Set<String> selectedAuthors = <String>{};

  /// 当前管理的是哪一维：作品 / 作者。
  ///
  /// 维度不再另存一份可变状态，直接由标签页决定：管理条挂在两个标签页
  /// **之上**，用户既能点管理条上的两个按钮，也能直接点/左右滑 Tab。
  /// 此前 `manageAuthors` 是独立字段，只有那两个按钮会写它——直接切 Tab
  /// 时页面已经换了，管理条却还按旧维度计数、全选、删除，作用在另一维的
  /// 选中集合上（第 223 批只修了按钮那一条路径）。现在只有一个来源，
  /// 管理条与眼前卡片不可能再对不上。
  bool get manageAuthors => _tabs.index == 1;
  bool batchBusy = false;

  /// 「卡片快速刷新」第 4 步：本库索引被重建后，作品/作者都回到第一页重拉。
  late final ValueNotifier<int> _libRev = ValueNotifier<int>(0);

  /// 作品网格 / 作者网格自己的可用尺寸（0.9.300）。
  ///
  /// 此前两个预热入口都拿 `MediaQuery.size`（整个窗口）：本页网格上方压着
  /// TabBar + 搜索框/筛选行，实际可用高度常只有窗口的七成——按窗口算两屏
  /// 就会多拉一整行看不见的封面/头像。预热的几何必须是网格自己的约束。
  /// 布局阶段只写字段、不 `setState`（与作者页头部测量同一做法）。
  Size? _worksViewport;
  Size? _authorsViewport;

  void _onLibDataChanged() {
    final v = LibDataRevision.revisionOf(widget.basic.id);
    if (v == _libRev.value) return;
    _libRev.value = v;
    if (!mounted) return;
    _worksScroll.jumpTo(0);
    _loadAuthors();
    _loadAvatars();
    _loadAuthorStats();
    _loadWorks(reset: true);
  }

  @override
  void initState() {
    super.initState();
    _worksScroll.addListener(_onScroll);
    _tabs.addListener(_onTabChanged);
    LibDataRevision.listenable(widget.basic.id).addListener(_onLibDataChanged);
    // owner 2026-12-02：「其他库没有同步啊，各自显示自己的，卡片也是」。
    // 挂载分组在别的页面被改过时，本页握着的作者列表就是旧的——
    // 订阅全局信号，一响就重新取作者（分组决定「谁和谁算一个人」）。
    mountRevision.addListener(_onMountChanged);
    hiddenWorks.addListener(_onHiddenWorksChanged);
    _libRev.value = LibDataRevision.revisionOf(widget.basic.id);
    _loadAuthors();
    _loadAvatars();
    _loadAuthorStats();
    _loadWorks(reset: true);
  }

  @override
  void dispose() {
    mountRevision.removeListener(_onMountChanged);
    hiddenWorks.removeListener(_onHiddenWorksChanged);
    LibDataRevision.listenable(widget.basic.id)
        .removeListener(_onLibDataChanged);
    _tabs.removeListener(_onTabChanged);
    _libRev.dispose();
    _worksScroll.removeListener(_onScroll);
    _worksScroll.dispose();
    _authorScroll.dispose();
    _authorSearch.dispose();
    _tabs.dispose();
    super.dispose();
  }

  /// 本机隐藏集合变了（播放页点了「不感兴趣」）：清缓存重排作品网格。
  void _onHiddenWorksChanged() {
    if (!mounted) return;
    setState(() {
      _filteredCache = null;
      _pruneSelectionToVisible();
    });
  }

  /// 挂载分组变了（别的页面刚改过）：重取作者列表与头像。
  ///
  /// 只重取、不做增量：「谁和谁算一个人」是全局事实，增量合并迟早漏。
  void _onMountChanged() {
    if (!mounted) return;
    _loadAuthors();
    _loadAvatars();
    _loadAuthorStats();
  }

  /// 标签页变化：管理条维度由标签页决定（`manageAuthors`），所以这里
  /// 必须重建；同时清掉「离开的那一维」的选中集合，与原来两个维度按钮的
  /// 语义一致（切维度不带走上一维的勾选）。
  ///
  /// 管理按钮退出管理态时清空的两个集合不变；这里只在管理态下做事，
  /// 非管理态零副作用。
  void _onTabChanged() {
    if (_tabs.index == 1) {
      _scheduleAuthorPrefetch();
    }
    if (!managing) return; // 非管理态：管理条不存在，标签页切换本身就会重建页面。
    setState(() {
      if (_tabs.index == 1) {
        selectedIds.clear();
      } else {
        selectedAuthors.clear();
      }
    });
  }

  /// 三份数据（作者列表 / `av` / 兜底图）任一到手都可能补齐首屏头像，
  /// 都已就绪时发一次预热；不在 build 里做，放帧后。
  void _scheduleAuthorPrefetch() {
    if (!mounted || authors.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _prefetchAuthors();
    });
  }

  void _onScroll() {
    if (!_worksScroll.hasClients) return;
    final pos = _worksScroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 600) _loadWorks();
  }

  /// 新建作者：选基础库（可多选）+ 名字，在选中的每个基础库下建 `@作者` 目录。
  ///
  /// owner 2026-11-28：「新建时可以选择在哪些基础库有作品，列出所属单元库下
  /// 所有基础库以供选择，选择后本地自动创建好文件夹」。
  ///
  /// 只调服务端已有的 `POST /api/unit/authors/create`（它幂等：目录已存在返回
  /// 409，不改任何已有文件）。不失败已创建的那几个。
  Future<void> _openNewAuthor() async {
    final basics = widget.siblingBasics;
    if (basics.isEmpty) return;
    final picked = <String>{widget.basic.id}; // 默认带上本页这个库
    final nameCtl = TextEditingController();
    // owner 2026-12-06：「win版新建作者还是没uid设置」。
    // 作者总览页的建作者框早有 UID，基础库页这一处漏了——同一个动作两个
    // 入口两套表单，用户在这里没法把新作者并到已有作者上。
    final uidCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('新建作者'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                key: const ValueKey('new-author-name'),
                controller: nameCtl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: kAuthorNameFieldLabel,
                  isDense: true,
                ),
                onChanged: (_) => setD(() {}),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('new-author-uid'),
                controller: uidCtl,
                decoration: const InputDecoration(
                  labelText: 'UID（可选）',
                  hintText: '填了就能与同 UID 的目录合并',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('哪些基础库有他的作品（可多选）', style: kHintTextStyle),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final b in basics)
                      CheckboxListTile(
                        key: ValueKey('new-author-lib-${b.id}'),
                        dense: true,
                        value: picked.contains(b.id),
                        title: Text(b.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        onChanged: (v) => setD(() {
                          if (v == true) {
                            picked.add(b.id);
                          } else {
                            picked.remove(b.id);
                          }
                        }),
                      ),
                  ]),
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('取消')),
            FilledButton(
              key: const ValueKey('new-author-ok'),
              onPressed: (nameCtl.text.trim().isEmpty || picked.isEmpty)
                  ? null
                  : () => Navigator.pop(c, true),
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final dir = authorDirForName(nameCtl.text);
    final bad = authorDirError(dir);
    if (bad != null) {
      _snack(bad);
      return;
    }
    var made = 0;
    var existed = 0;
    final failed = <String>[];
    for (final lib in picked) {
      try {
        final r = await http
            .post(
              Uri.parse(unitAuthorCreateUrl(widget.urlOf('').toString())),
              headers: {
                ...widget.headersOf(lib),
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'lib': lib,
                'name': nameCtl.text.trim(),
                // 留空不传：服务端按「没有手动 uid」处理。
                if (uidCtl.text.trim().isNotEmpty) 'uid': uidCtl.text.trim(),
              }),
            )
            .timeout(kTimeoutWrite);
        if (r.statusCode == 409) {
          existed++;
        } else if (r.statusCode == 200) {
          made++;
        } else {
          failed.add(lib);
        }
      } catch (_) {
        failed.add(lib);
      }
    }
    if (!mounted) return;
    _snack(authorCreateSummary(
        made: made, existed: existed, failed: failed.length));
    if (made > 0) await _loadAuthors();
  }

  void _snack(String msg) => showToast(this, msg, replace: true);

  Future<void> _loadAuthors() async {
    if (mounted) setState(() {
      // 已有读数时重读不置 loading：只是再读一遍，不能让整页先退回转圈。
      if (!_hasLoadedAuthors) loadingAuthors = true;
      err = null;
      _warnAuthors = null;
    });
    try {
      final r = await http
          .get(
              widget.urlOf('/api/lib/${widget.basic.id}/index.json',
                  lib: widget.basic.id),
              headers: widget.headersOf(widget.basic.id))
          .timeout(kTimeoutRead);
      if (r.statusCode != 200) throw httpErrorText(r.statusCode);
      // 解析放到 isolate：避免大 payload 在 UI 线程卡顿/掉帧。
      var j = await compute(_parseWorksPayload, r.bodyBytes);
      // 留一份**本库原始索引**：批量删作者时要用它把作者名映射回作者 id，
      // 再按 id 取该作者的全部作品（合并行的 id 不是本库索引 id，不能直接用）。
      _libIndex = Map<String, dynamic>.from(j);
      // 全量类型计数必须**在换成本库作者行之前**取：kinds 只在单库索引里，
      // `_mergedAuthorsInLib` 产出的合并行没有这个字段。
      final fullCounts = typeCountsFromKinds(listOf(j['authors']));
      // owner 2026-11-28：「作者没有真正在 app 中合并」。
      //
      // 根因：本页读 `/api/lib/<本库>/index.json`，它只含**本库**作者，
      // 天然不知道同名作者在别的基础库也有目录，于是同一人被拆成多张卡。
      // 合并信息只在单元库范围：`/api/unit/authors.json?unit=<直接上级单元库>`
      // ——实测一个单元库 21 张卡里 3 张是多文件夹合并的。
      //
      // 现在：先按单元库取合并后的作者行，再只保留“在本库有目录”的那些。
      // 拿不到单元库标识时保持旧行为（不猜）。
      final unitRel = relOf(widget.sourceUnitId);
      if (unitRel.isNotEmpty) {
        try {
          final ur = await http
              .get(
                  Uri.parse(
                      unitAuthorsUrl(widget.urlOf('').toString(), unitRel)),
                  headers: widget.headersOf(widget.basic.id))
              .timeout(kTimeoutReadSlow);
          if (ur.statusCode == 200) {
            final merged = _mergedAuthorsInLib(ur.bodyBytes, widget.basic.id);
            final libIndex = _libIndex ?? const <String, dynamic>{};
            // `_mergedAuthorsInLib` 返回**空表**有两种含义：本库确实没有作者，
            // 或者单元库卡片的成员目录没对上本库（目录名带序号/`＠` 全角、
            // 或单元库解析成了别的目录）。两者在返回值上不可区分，而旧写法
            // 一律用空表盖掉刚拿到的单库索引——作者页整页空白，连搜索框都
            // 找不到一个人。这与上面 catch 的注释「宁可少合并，不要空白」
            // 直接冲突：失败会回退，空结果却不会。
            //
            // 现在只在合并结果**非空**时才替换：空结果按「这一份不可用」处理，
            // 保留单库作者列表（少合并，但仍能看、能点、能删）。
            if (mergedAuthorsUsable(merged)) {
              j = attachKindsFromLibIndex(merged!, libIndex);
            }
          }
        } catch (_) {
          // 合并接口取不到时退回单库索引：宁可少合并，不要空白。
        }
      }
      final list = <Map<String, dynamic>>[];
      for (final a in listOf(j['authors'])) {
        if (a is Map) list.add(Map<String, dynamic>.from(a));
      }
      // 有首字母索引条后，列表必须按名称分组排列，否则「跳到某字母」
      // 会落在列表中间、上下都还有该字母的作者。作品数只作为同组内的次序。
      // 首字母分组只按名称分；同组内按作品数降序。两者都相等时（跨库同名
      // 作者合并后很常见，比如两个库各有一位「@小林」且作品数相同）没有
      // 任何次序依据——`List.sort` 不稳定，于是「刷新一下两位作者换位置」。
      // 用稳定排序保持服务端下发顺序：结果可复现，且不会因为多一条无关
      // 作者而把整段顺序重排。
      stableSort(list, (x, y) {
        final c = compareAuthorNames('${x['name'] ?? x['name_raw'] ?? ''}',
            '${y['name'] ?? y['name_raw'] ?? ''}');
        if (c != 0) return c;
        return intOf(y['works']).compareTo(intOf(x['works']));
      });
      if (!mounted) return;
      setState(() {
        authors = list;
        _typeCountsFull = fullCounts;
        _invalidateAuthorShown();
        _hasLoadedAuthors = true;
        loadingAuthors = false;
      });
      // 作者 tab 已在前台就直接预热首屏头像（从其它页返回/搜索后也一样）。
      if (_tabs.index == 1) _scheduleAuthorPrefetch();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loadingAuthors = false;
        if (_hasLoadedAuthors) {
          // 已有作者列表时刷新失败：作者卡与勾选不能被一句错误顶掉，
          // 服务端分组没变，变的只是这一次读取。
          _warnAuthors =
              '${failureLine('刷新', errorText(e))}（显示的是上次结果）';
        } else {
          err = errorText(e);
        }
      });
    }
  }

  /// 搜索词或作者源列表变化：两份缓存**一起**失效。
  ///
  /// 缓存有两份：_authorShownCache（卡片数据）与 _authorShownKeys
  /// （字母分组 / 索引条 / 预热几何）。此前四处只置空前者，后者要等
  /// `_shownAuthors` 的 getter 被读时才算——于是「谁先读」决定 keys 是哪一版：
  ///
  ///  1. `_loadAuthors` 刷新后若读者只走 `_prefetchAuthors`（先读 keys、
  ///     从不读 `_shownAuthors`），预热按**上一次**的名单与字母条宽度算张数，
  ///     网格已按新名单排好，首屏最后一行没预热到；
  ///  2. 搜索词变化时同理，预热用的是旧搜索结果的字母条宽度（索引条可见性
  ///     也会因此错一帧）。
  ///
  /// 现在两份只在 `_shownAuthors` 里一起重算、一起置空，与读取顺序无关。
  void _invalidateAuthorShown() {
    _authorShownCache = null;
    _authorShownKeys = const <String>[];
  }

  /// 作者搜索结果（本地即时过滤，缓存到搜索词/源列表变化为止）。
  List<Map<String, dynamic>> get _shownAuthors {
    final cached = _authorShownCache;
    if (cached != null) return cached;
    final q = _authorQuery;
    final list = q.trim().isEmpty
        ? List<Map<String, dynamic>>.from(authors)
        : authors
            .where((a) =>
                authorMatchesQuery('${a['name'] ?? a['name_raw'] ?? ''}', q))
            .toList(growable: false);
    _authorShownCache = list;
    _authorShownKeys = [
      for (final a in list) '${a['name'] ?? a['name_raw'] ?? ''}',
    ];
    return list;
  }

  void _setAuthorQuery(String v) {
    if (v == _authorQuery) return;
    setState(() {
      _authorQuery = v;
      _invalidateAuthorShown();
      _pruneSelectionToVisible();
    });
    if (_authorScroll.hasClients) _authorScroll.jumpTo(0);
    _scheduleAuthorPrefetch();
  }

  void _clearAuthorQuery() {
    if (_authorQuery.isEmpty) return;
    _authorSearch.clear();
    _setAuthorQuery('');
  }

  /// 作者头像索引：`/api/authors.json` 的 `av`（索引文件里没有头像）。
  Future<void> _loadAvatars() async {
    try {
      final r = await http
          .get(widget.urlOf('/api/authors.json', lib: widget.basic.id),
              headers: widget.headersOf(widget.basic.id))
          .timeout(kTimeoutReadHeavy);
      if (r.statusCode != 200) return;
      final j = jsonOf(r);
      if (j is! Map) return;
      final map = <String, String>{};
      j.forEach((k, v) {
        if (v is! Map) return;
        final av = '${v['av'] ?? ''}'.trim();
        if (av.isNotEmpty) map['$k'] = av;
      });
      if (!mounted) return;
      setState(() {
        _authorAv
          ..clear()
          ..addAll(map);
      });
      // `av` 通常晚于作者列表到达：到了再补一次首屏预热（去重表会挡重复）。
      if (_tabs.index == 1) _scheduleAuthorPrefetch();
    } catch (_) {}
  }

  /// 兜底头像：每个作者第一件作品的缩略图（作品分页更新时重建）。
  void _rebuildAuthorFallback() {
    _authorFallback.clear();
    addFirstThumbPerAuthor(_authorFallback, works, thumbOf: _thumbOf);
  }

  Future<void> _loadAuthorStats() async {
    try {
      final r = await http
          .get(widget.urlOf('/api/author_stats.json', lib: widget.basic.id),
              headers: widget.headersOf(widget.basic.id))
          .timeout(kTimeoutRead);
      if (r.statusCode != 200) return;
      final j = jsonOf(r);
      final authors = j is Map ? j['authors'] : null;
      if (authors is! Map) return;
      if (!mounted) return;
      setState(() {
        _authorStats
          ..clear()
          ..addAll(Map<String, dynamic>.from(authors));
      });
    } catch (_) {}
  }

  Future<void> _loadWorks({bool reset = false}) async {
    if (reset) {
      // 重置只回到第一页，不在请求**之前**清空列表：此前先 `works = []`
      // 再发请求，网络一抖整页就只剩「读取失败」，而服务端数据没变。
      // 现在成功后整批替换，失败时继续显示上一次的结果。
      loadingWorks = !_hasLoadedWorks;
      err = null;
      _warnWorks = null;
    } else {
      if (loadingMore ||
          !worksPageHasMore(
              loaded: works.length,
              total: total,
              lastBatch: _lastBatch,
              pageSize: _pageSize)) {
        return;
      }
      loadingMore = true;
    }
    if (mounted) setState(() {});
    try {
      final r = await http
          .get(
              widget.urlOf(
                  '/api/lib/${widget.basic.id}/works.json'
                  '?offset=${reset ? 0 : works.length}&limit=$_pageSize',
                  lib: widget.basic.id),
              headers: widget.headersOf(widget.basic.id))
          .timeout(kTimeoutReadHeavy);
      if (r.statusCode != 200) throw httpErrorText(r.statusCode);
      final j = jsonOf(r);
      final batch = listOf(j['works']);
      if (!mounted) return;
      setState(() {
        if (reset) works = [];
        works.addAll(batch);
        _lastBatch = batch.length;
        total = intOf(j['total']);
        _filteredCache = null;
        _hasLoadedWorks = true;
        loadingWorks = false;
        loadingMore = false;
        // 类型数量只在作品变化时算一次（原来是每次 build 扫 4 遍全列表）。
        _typeCounts = workTypeCounts(works);
        // 头像兜底跟着作品更新；分页追加时只处理新批次，避免 O(n²) 全量重扫。
        if (reset) {
          _rebuildAuthorFallback();
        } else {
          addFirstThumbPerAuthor(_authorFallback, batch, thumbOf: _thumbOf);
        }
      });
      if (reset) _prefetchFirstScreen();
      // owner 2026-12-09：「最新入库的视频无法显示，要下拉再拉上去才出现」。
      // 服务端已按索引签名即时失效作品缓存；客户端这边列表重载后如果还停在
      // 旧滚动位置，新作品（在列表靠前处）就在视口上方，看起来像没加载。
      // 重置式加载完成后回到顶部，新入库的作品直接可见。
      if (reset && _worksScroll.hasClients) _worksScroll.jumpTo(0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loadingWorks = false;
        loadingMore = false;
        if (reset) {
          if (_hasLoadedWorks) {
            // 重置式重读失败：作品网格与滚动位置保持原样，只提示一句。
            _warnWorks =
                '${failureLine('刷新', errorText(e))}（显示的是上次结果）';
          } else {
            err = errorText(e);
          }
        } else if (err == null) {
          err = errorText(e);
        }
      });
    }
  }

  /// 作者卡最底一行：类型分布（`视频 12 · 图片 3 · 合集 1`）。
  ///
  /// 分类映射**只有一处**：`typeCountsFromKinds` → `workFilterType`。
  ///
  /// 此前这里按 `v:` / `p:` 前缀自己分档：`p:album`（图片合集）与
  /// `p:single`（单图）都被算进「图文」。而同一屏的类型筛选菜单走
  /// `typeCountsFromKinds`，把前者算成「合集」、后者算成「图片」——
  /// 同一个作者、同一份 `kinds`，卡片与菜单给出两套互不相等的数。
  ///
  /// 现在这张卡只负责排版：顺序取 `workFilterOrder`、文字取
  /// `workFilterLabel`、计数取 `typeCountsFromKinds([a])`，与菜单同源。
  static String _kindsLabel(Map<String, dynamic> a) {
    final c = typeCountsFromKinds([a]);
    if (c.isEmpty) return '';
    final parts = <String>[
      // 计数与上一行「N 作品」同一个读数出口（`formatCount`）：卡片上
      // `1.2万 作品` 下面紧跟 `视频 12345` 是同一张卡的两套单位，读数
      // 一过千就对不上，且两边宽度变化幅度不同，整卡右端随同步抖动。
      for (final t in workFilterOrder)
        if ((c[t] ?? 0) > 0) '${workFilterLabel(t)} ${formatCount(c[t] ?? 0)}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.basic;
    return Scaffold(
      appBar: AppBar(
        // 0.9.352：这里原来自拼 `stripIndex(b.name)`，绕过了库名唯一出口。
        // 名字是纯空格时标题整条空白；名字里带旧的「抖音收藏」时这一页仍
        // 原样露出，而设置页/网络设置那页已经按 `displayLibraryName` 回落 id
        // ——同一个库两页两个名字。现在与其它页同一个出口。
        title: Text(libraryDisplayName(b.id, b.name),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          const HomeAction(),
          // owner 2026-12-06：「基础库页面添加个管理按钮，可对作品作者进行批量管理」。
          IconButton(
            key: const ValueKey('basic-manage'),
            tooltip: managing ? '退出管理' : '管理',
            icon: Icon(managing ? Icons.close : Icons.checklist_rtl),
            onPressed: () => setState(() {
              managing = !managing;
              if (!managing) {
                selectedIds.clear();
                selectedAuthors.clear();
              }
            }),
          ),
          // owner 2026-11-28：「新建作者怎么还没添加，加到基础库首页右上角，
          // 新建时可以选择在哪些基础库有作品，列出所属单元库下所有基础库以供
          // 选择，选择后本地自动创建好文件夹」。
          //
          // 没有同级基础库列表时不显示（不拿本页单个库去猜）。
          if (widget.siblingBasics.isNotEmpty)
            IconButton(
              key: const ValueKey('basic-new-author'),
              tooltip: '新建作者',
              icon: const Icon(Icons.person_add_alt_1_outlined),
              onPressed: _openNewAuthor,
            ),
          IconButton(
            key: const ValueKey('basic-categories'),
            tooltip: '分类树',
            icon: const Icon(Icons.account_tree_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => CategoryTreePage(
                basic: b,
                urlOf: widget.urlOf,
                headersOf: widget.headersOf,
                onOpenAuthor: widget.onOpenAuthor,
              ),
            )),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            // L14 第二百二十一出口：两个标签页的读数（`作品 N` / `作者 N`）。
            // 作品页从「已载入 60」涨到「300」、作者页从 99 涨到 100 时，
            // 比例字形下每个数字的字符格宽度不同，两个居中标签会随加载进度
            // 左右横挪；同页作者卡（第二百零一/二百一十九出口）、底部统计行
            // （第三十七出口）都已走唯一出口，tab 这一处是漏抄。
            //
            // 不能写成 `Tab(text: ...)`：`Tab` 内部自己建 `Text`，样式由
            // `_TabStyle` 的 `DefaultTextStyle` 提供（含选中/未选中的颜色插值），
            // 在外面另给一个 `TextStyle` 会把颜色动画顶掉。所以用 `child:`
            // 在标签自己的 context 里取那份继承样式，只补字体特性。
            Tab(
              key: const ValueKey('basic-tab-works'),
              child: Builder(
                builder: (c) => Text(
                  '作品 ${worksCountTabLabel(total: total, fallback: intOf(b.works), loading: loadingWorks)}',
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: withTabularNumerals(DefaultTextStyle.of(c).style),
                ),
              ),
            ),
            Tab(
              key: const ValueKey('basic-tab-authors'),
              child: Builder(
                builder: (c) => Text(
                  '作者 ${loadingAuthors ? '' : formatCount(authors.length)}',
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: withTabularNumerals(DefaultTextStyle.of(c).style),
                ),
              ),
            ),
          ],
        ),
      ),
      // 管理条必须挂在**两个标签页之上**：
      // 此前它写在 `_worksView()` 里，切到「作者」页后整条消失——看不到
      // 已选数量、也没有删除按钮，作者维度等于做不了。
      body: Column(children: [
        if (managing) _manageBar(),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _worksView(),
              _authorsView(),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _authorsView() {
    if (loadingAuthors) {
      return const LoadingView();
    }
    if (authors.isEmpty) {
      // 首屏读不到 → 整页错误 + 重试；读到过就是真的没有作者，不谎报错误。
      if (err != null) return LoadErrorView.loadFailed(err!, onRetry: _loadAuthors);
      return Center(child: Text('该基础库下没有作者', style: kHintTextStyle));
    }
    final shown = _shownAuthors;
    final letters = authorIndexLetters(_authorShownKeys);
    final starts = authorGroupStarts(_authorShownKeys);
    // 索引条是否可见只有 `authorIndexBarVisible` 一处判定：网格内边距、
    // 条带本身、点字母跳转三处都读它，不会出现「条带画了但网格没让位」。
    final hasIndexBar = authorIndexBarVisible(letters);
    return Column(children: [
      if (_warnAuthors != null) _warnBanner(_warnAuthors!),
      _authorSearchBar(),
      Expanded(
        child: LayoutBuilder(builder: (c, cons) {
          // 作者网格自己的约束即预热几何（`_authorsViewport`）：此前预热拿窗口
          // 尺寸，而本页上方还有 TabBar 与搜索框，多算一整行。
          if (cons.biggest != _authorsViewport) {
            _authorsViewport = cons.biggest;
            _scheduleAuthorPrefetch();
          }
          if (shown.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('无匹配作者', style: kHintTextStyle),
                const SizedBox(height: 8),
                TextButton(
                    key: const ValueKey('basic-author-empty-clear'),
                    onPressed: _clearAuthorQuery,
                    child: const Text('清除搜索')),
              ]),
            );
          }
          return Stack(children: [
            GridView.builder(
              controller: _authorScroll,
              // 右侧让出索引条宽度（≥28dp）：字母条只占右边缘条带，
              // 但卡片不能被它压住，否则最后一列点击会被抢。
              padding: basicAuthorGridPadding(hasIndexBar: hasIndexBar),
              gridDelegate: kBasicAuthorGrid.delegate,
              itemCount: shown.length,
              itemBuilder: (c, i) {
                final a = shown[i];
                final name = '${a['name'] ?? a['name_raw'] ?? ''}'.trim();
                final sub = _kindsLabel(a);
                final scheme = Theme.of(c).colorScheme;
                // 管理态·作者维度的选中标识：与作品网格的 `picked` 同一判据
                // （集合里有没有这个名字）、同一组图标/尺寸/颜色，不另立样式。
                // owner 2026-12-06：「作者卡批量管理选择时没有标识让我知道这张卡
                // 已经被选中或是没被选中」——此前点卡只静默改集合，卡片本身
                // 没有任何变化。非管理态一个像素都不变。
                final picked = managing &&
                    manageAuthors &&
                    name.isNotEmpty &&
                    selectedAuthors.contains(name);
                final card = Material(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  // 与作者总览卡同一个圆角（`card_metrics.kCardRadius`），
                  // 此前这里是第三份字面量 12。
                  borderRadius: BorderRadius.circular(kCardRadius),
                  child: InkWell(
                    key: ValueKey('basic-author-${a['id'] ?? i}'),
                    borderRadius: BorderRadius.circular(kCardRadius),
                    // 管理态·作者维度：点卡＝选中/取消这位作者；
                    // 其它情况仍是打开作者主页（不改变原有交互）。
                    onTap: (managing && manageAuthors)
                        ? () => setState(() {
                              if (name.isEmpty) return;
                              if (!selectedAuthors.remove(name)) {
                                selectedAuthors.add(name);
                              }
                            })
                        : () => widget.onOpenAuthor(name, _libsOf(name)),
                    child: Padding(
                      padding: kBasicAuthorCardPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _authorAvatar(
                            key:
                                ValueKey('basic-author-avatar-${a['id'] ?? i}'),
                            context: c,
                            name: name,
                            av: '${a['av'] ?? ''}'.trim(),
                          ),
                          const SizedBox(height: 6),
                          // 词条：媒体库（若有）→ 单元库（去序号）→ 作者等级，与作者总览卡
                          // **同一套渲染**（0.9.291：此前这里是两个手写 Container—圆角 4、
                          // 无 emoji、无层级边框、等级字重不同，于是同一作者在两页词条长得不一样）。
                          // 数据来源仍是本页自己的 `sourceLabel` 与 `_authorStats`；
                          // 可以统一的是渲染，不是每个作者属于哪个库。
                          //
                          // owner 2026-11-27：媒体库这一级由调用方按单元库树注入
                          // （本页只有基础库，拿不到父级）。
                          AuthorBadgeRow(
                            unitLabel: widget.sourceLabel,
                            unitColor: widget.sourceColor,
                            unitId: widget.sourceUnitId,
                            extraChips: <BadgeChipSpec>[
                              if (widget.sourceMediaId.isNotEmpty &&
                                  widget.sourceMediaLabel.isNotEmpty)
                                BadgeChipSpec(
                                  label: widget.sourceMediaLabel,
                                  color: widget.sourceMediaColor,
                                  unitId: widget.sourceMediaId,
                                  kind: LibEntryKind.top,
                                ),
                              // 基础库词条：**有几个来源库就贴几条**。
                              //
                              // owner 2026-12-06：「既然合并，那么作者词条应该都加上啊，
                              // 有几个基础库就加几个」。
                              //
                              // 此前只贴了 `widget.basic` 一条——合并作者在 A/B/C 三个库
                              // 都有目录，卡片上却只有当前这一页的库名，看不出「合并了哪些」。
                              // 现在按合并行自带的 `_libs` 逐库贴；本页那个库始终在列。
                              ..._basicChipsOf(a),
                            ],
                            grade: AuthorGrade.fromStats(_authorStats[name],
                                works: intOf(a['works'])),
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Center(
                              child: Text(name,
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ),
                          // L14 第二百零一出口：基础库作者卡底部的作品数。
                          // 作品增删/被同步清理后这里重写一次；比例字形下
                          // `9 作品` → `10 作品`、`999 → 1k` 位数一变，居中卡片
                          // 里这行比上面的作者名窄，右端会跟着数字宽度横挪，
                          // 整张卡的文字重心抖动。只换字体特性，9.5px / grey 原样。
                          Text('${formatCount(intOf(a['works']))} 作品',
                              style: withTabularNumerals(const TextStyle(
                                  fontSize: 9.5, color: Colors.grey))),
                          // L14 第二百一十九出口：作者卡最底一行的类型分布
                          // （`视频 12 · 图文 3 · 合集 1`，读数入口 `_kindsLabel`）。
                          // 它紧贴在上一行的作品数（第二百零一出口，已等宽）下面，
                          // 同一张居中卡片、同一字号同一颜色：作者新增/清理作品后
                          // `9 → 10`、`999 → 1k` 位数一变，这一行的字符格宽度跟着变，
                          // 与上一行的数字列对不齐，整张卡的右端一起抖。
                          // 只换字体特性，9.5px / grey 与文案、读数入口一字未动。
                          if (sub.isNotEmpty)
                            Text(sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: withTabularNumerals(const TextStyle(
                                    fontSize: 9.5, color: Colors.grey))),
                        ],
                      ),
                    ),
                  ),
                );
                return Stack(children: [
                  card,
                  // 角标叠在卡片上、不接收点击（与作品卡同一个位置与尺寸）。
                  if (managing && manageAuthors)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IgnorePointer(
                        child: Icon(
                          picked
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 20,
                          color: picked ? kStatusOk : Colors.white70,
                        ),
                      ),
                    ),
                ]);
              },
            ),
            if (hasIndexBar)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: kAuthorIndexBarWidth,
                child: _authorIndexBar(
                    letters, starts, cons.maxWidth, hasIndexBar),
              ),
          ]);
        }),
      ),
    ]);
  }

  /// 作者搜索框（本地过滤，不发请求）。
  Widget _authorSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: SizedBox(
        height: kBasicAuthorSearchHeight,
        child: TextField(
          key: const ValueKey('basic-author-search'),
          controller: _authorSearch,
          onChanged: _setAuthorQuery,
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 12.5),
          decoration: InputDecoration(
            isDense: true,
            hintText: '搜索本库作者',
            hintStyle: const TextStyle(fontSize: 12.5, color: Colors.grey),
            prefixIcon: const Icon(Icons.search, size: 18),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 34, minHeight: 34),
            suffixIcon: _authorQuery.isEmpty
                ? null
                : IconButton(
                    key: const ValueKey('basic-author-search-clear'),
                    tooltip: '清除',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: _clearAuthorQuery,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 30, minHeight: 30),
                  ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    );
  }

  /// 右侧竖排首字母索引条；点字母或按住上下滑动滚到该字母首位作者。
  Widget _authorIndexBar(List<String> letters, Map<String, int> starts,
      double viewportWidth, bool hasIndexBar) {
    return AuthorLetterBar(
      keyPrefix: 'basic-author-index-',
      letters: letters,
      width: kAuthorIndexBarWidth,
      // 0.9.433：把网格用的同一个 `hasIndexBar` 传进跳转，不再写死 true——
      // 口径与作者总览同一处（网格内边距、条带挂载、点字母跳转都读它）。
      onLetter: (l) =>
          _jumpToAuthorLetter(l, starts, viewportWidth, hasIndexBar),
    );
  }

  void _jumpToAuthorLetter(String letter, Map<String, int> starts,
      double viewportWidth, bool hasIndexBar) {
    final idx = starts[letter];
    if (idx == null) return;
    final max =
        _authorScroll.hasClients ? _authorScroll.position.maxScrollExtent : 0.0;
    final target = authorGridOffsetForIndex(
      index: idx,
      viewportWidth: viewportWidth,
      maxScrollExtent: max,
      // 与网格实际内边距同源：索引条可见时右侧多让一条条带。
      paddingRight: authorGridPadRight(hasIndexBar: hasIndexBar),
    );
    _authorScroll.animateTo(target,
        duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
  }

  /// 作者卡片头像：手动设置 > 爬虫 `av` > 兜底图（该作者第一件作品的缩略图），
  /// 都没有时回退首字占位。
  ///
  /// 0.9.290：绘制与优先级合成只有一处（`author_avatar_view`）。此前本页自己
  /// 画了一遍，**不监听** `AuthorAvatarStore`——在作者主页手动设的头像，回到
  /// 这里仍然是旧图（真缺陷）；占位样式与解码宽度也都是第二套。
  /// 该作者在合并卡里包含的**全部基础库**（含本库）。
  ///
  /// owner 2026-12-03：「根本就不是合成一个作者数据」——点开作者页必须带上
  /// 全部来源库，只传本库就等于「只显示这一库的作品」。取不到时退回本库。
  ///
  /// 名字比较走 [authorMatchKey]（折叠全角 + 剥 `@` + 小写），**不是字面量**：
  /// 卡片上的作者名来自单元库合并行（`cards[].name`，服务端已去掉目录前缀），
  /// 而 `_libsOf` 的入参来自 `onOpenAuthor` / 选择集合，可能是 `@张三`、`＠张三`
  /// 或带序号前缀的目录名。字面量比较在这几种形态下全部落空 → 点开作者页
  /// 只带本库（「没合并」的老现象），批量删除也判不出这是跨库作者。
  List<String> _libsOf(String name) {
    final key = authorMatchKey(name);
    if (key.isEmpty) return [widget.basic.id];
    for (final a in authors) {
      final n = '${a['name'] ?? a['name_raw'] ?? ''}'.trim();
      if (authorMatchKey(n) != key) continue;
      final raw = a['_libs'];
      if (raw is List) {
        final out = <String>[
          for (final e in raw)
            if ('$e'.trim().isNotEmpty) '$e'.trim(),
        ];
        if (out.isNotEmpty) return out;
      }
      break;
    }
    return [widget.basic.id];
  }

  /// 这位作者在本单元库里涉及的基础库词条（**逐库一条**）。
  ///
  /// owner 2026-12-06：「既然合并，那么作者词条应该都加上啊，有几个基础库就加几个」。
  ///
  /// 来源是合并行自带的 `_libs`（服务端 `/api/unit/authors.json?unit=` 的
  /// `files[]`），名字从 `siblingBasics` 查（同一单元库下的基础库列表，
  /// 调用方已经传进来），颜色走与卡片同一条 `basicColorFor(id, 单元库id)`。
  /// 查不到名字时退回库 id（不编造）。本页那个库始终排在最前。
  List<BadgeChipSpec> _basicChipsOf(Map<String, dynamic> a) {
    final name = '${a['name'] ?? a['name_raw'] ?? ''}'.trim();
    final libs = _libsOf(name);
    final byId = <String, BasicLib>{
      for (final b in widget.siblingBasics) b.id: b,
    };
    // 同一基础库 id 只贴一条词条：服务端合并行 `_libs` 可能带重复 id
    // （同名/同 uid 的多个目录并进一张卡时，不同 `authorDir` 会给出同一条 `lib`），
    // 这里与 `main.LibBadges` 的 `seenIds` 同一口径去重；本页库永远排第一。
    final seen = <String>{widget.basic.id};
    final ordered = <String>[
      widget.basic.id,
      for (final id in libs)
        if (id.trim().isNotEmpty && seen.add(id.trim())) id.trim(),
    ];
    // 本页这个库自己的词条文案：名字去空白后仍空就回落 id（唯一出口
    // `libEntryTitle`），两处都空时不贴空词条。
    final ownLabel = libEntryTitle(widget.basic.id, widget.basic.name);
    final out = <BadgeChipSpec>[
      // 本页这个库排第一，颜色走本页唯一取值处（调用方给的或自己算）。
      //
      // 0.9.563：这里原先写 `if (widget.basic.name.trim().isNotEmpty)` + 裸
      // `label: widget.basic.name`，与下面兄弟库那条（`libEntryTitle`）
      // 是两套回落口径。服务端把名字下发成空串时，合并卡上**本页这个库**
      // 直接消失，而同一位作者在播放页/作者总览卡上（`LibBadges` →
      // `libEntryTitle`）却有这一条词条——同一个库在一张卡上有、另一张卡
      // 没有，看起来就是「他挂载的库里少了一个」。名字空→回落 id 的判定
      // 只允许 `libEntryTitle` 一处，本页排第一也走它。
      if (ownLabel.isNotEmpty)
        BadgeChipSpec(
          label: ownLabel,
          color: widget.effectiveBasicColor,
          unitId: widget.basic.id,
          kind: LibEntryKind.basic,
          // 后缀与颜色同一条链：本库设过 → 所属单元库 → 逐级上行
          // （`basicEmojiFor`）。不传的话绘制层会拿**基础库 id** 去查
          // `emojiFor`，而 `parentOfUnit` 只登记单元库节点，基础库那一跳
          // 永远落空——同一位作者的基础库词条在播放页/作者总览卡上带着
          // 单元库继承来的后缀，在这张合并卡上却是光秃秃的库名。
          emoji: LibraryBadge.basicEmojiFor(
              widget.basic.id, widget.sourceUnitId),
        ),
    ];
    for (final id in ordered) {
      if (id.isEmpty || id == widget.basic.id) continue;
      out.add(BadgeChipSpec(
        // 兄弟库同样只走 `libEntryTitle`：名字空→回落 id、去序号开关都在那里，
        // 不再自己判 `name.trim().isNotEmpty`（同一条规则不要第三份抄写）。
        label: libEntryTitle(id, byId[id]?.name),
        color: widget._colorForBasic(id),
        unitId: id,
        kind: LibEntryKind.basic,
        // 兄弟库与本页同一条后缀链（`siblingBasics` 都挂在同一个直接上级
        // 单元库下，`sourceUnitId` 对它们同样成立）。
        emoji: LibraryBadge.basicEmojiFor(id, widget.sourceUnitId),
      ));
    }
    return out;
  }

  Widget _authorAvatar({
    Key? key,
    required BuildContext context,
    required String name,
    double size = kAvatarBasicAuthorSize,
    /// 合并卡给出的头像（服务端已按「手动 > 爬虫，同级比时间」选优）。
    ///
    /// owner 2026-12-02：「每个地方作者卡头像也不一样」。
    ///
    /// 根因：合并行的 `av` 我们一直没读——渲染只查 `_authorAv[name]`，
    /// 而那张表来自 **本库自己的** `/api/authors.json`。同一作者在 A 库和
    /// B 库各有一张自己的头像，于是「同一张合并卡，在两个库页显示两张脸」。
    /// 现在优先用合并卡那张（全单元库范围择优），本库值只作回落。
    String av = '',
  }) {
    // 本页不是 `main.AuthorAvatar`，手动头像的变更信号要自己接。
    return AnimatedBuilder(
      animation: AuthorAvatarStore.instance,
      builder: (c, _) {
        // `manualAvatarOrNull`：三态——路径（生效）/ 空串（用户显式
        // 「恢复自动」）/ null（没有记录）。本页原先只按名字查，改名后这里退回
        // 爬虫图；现在按 uid 键也查得到，且「恢复自动」不会被旧爬虫图立刻盖回。
        final manualRaw = manualAvatarOrNull(name);
        final picked = resolveAvatarSource(
          manual: manualRaw ?? '',
          manualCleared: manualRaw == '',
          fallback: pickAuthorAvatar(
              av: av.isNotEmpty ? av : (_authorAv[name] ?? ''),
              fallback: _authorFallback[name] ?? ''),
          fallbackLib: widget.basic.id,
        );
        return AuthorAvatarView(
          key: key,
          name: name,
          mediaPath: picked.path,
          lib: picked.lib,
          size: size,
          urlOf: widget.mediaUrlOf,
          headersOf: widget.headersOf,
        );
      },
    );
  }

  /// 作者 tab 首屏头像预热（0.9.290）。
  ///
  /// 此前本页是**唯一没有预热入口**的头像列表：首屏逐张请求，先露占位再跳图。
  /// 整条链复用 `avatar_prefetch.prefetchAvatarItems`（与排行榜、作者总览同一
  /// 份），本页只决定「预热哪些作者」与「几何用哪个网格」。
  void _prefetchAuthors() {
    if (!mounted || authors.isEmpty) return;
    final shown = _shownAuthors;
    if (shown.isEmpty) return;
    // 网格还没排过（首帧）/窗口尺寸未知时不预热：拿窗口尺寸顶替一次就会
    // 多拉一整行，而且再也不会被纠正。尺寸一到手 LayoutBuilder 会重排预热。
    final viewport = _authorsViewport;
    if (viewport == null) return;
    final mq = MediaQuery.of(context);
    final hasIndexBar =
        authorIndexBarVisible(authorIndexLetters(_authorShownKeys));
    // 几何与 `_authorsView` 的 delegate / padding 同源：只读
    // `kBasicAuthorGrid` 与 `basicAuthorGridPadding`，不自己挑数字。
    final n = kBasicAuthorGrid.prefetchCount(
      viewport,
      padding: basicAuthorGridPadding(hasIndexBar: hasIndexBar),
    );
    if (n <= 0) return;
    String avOf(Map<String, dynamic> a) {
      // 与卡片同一条优先序：合并卡的 av 优先，本库值回落。
      final rowAv = '${a['av'] ?? ''}'.trim();
      if (rowAv.isNotEmpty) return rowAv;
      return _authorAv['${a['name'] ?? a['name_raw'] ?? ''}'] ?? '';
    }
    String fbOf(Map<String, dynamic> a) =>
        _authorFallback['${a['name'] ?? a['name_raw'] ?? ''}'] ?? '';
    prefetchAvatarItems(
      [
        for (final a in shown.take(n))
          (
            path: pickAuthorAvatar(av: avOf(a), fallback: fbOf(a)),
            lib: widget.basic.id
          ),
      ],
      limit: n,
      displaySize: kAvatarBasicAuthorSize,
      devicePixelRatio: mq.devicePixelRatio,
      urlOf: (path, lib) => widget.mediaUrlOf(path, lib: lib),
      headersOf: (lib) => widget.headersOf(lib),
    );
  }

  Widget _worksView() {
    if (loadingWorks && works.isEmpty) {
      return const LoadingView();
    }
    if (works.isEmpty) {
      // 同上：首屏失败才走错误页，读到过就是真的没有作品。
      if (err != null) {
        return LoadErrorView.loadFailed(err!, onRetry: () => _loadWorks(reset: true));
      }
      return Center(child: Text('该基础库下没有作品', style: kHintTextStyle));
    }
    final shown = filtered;
    return Column(children: [
      if (_warnWorks != null) _warnBanner(_warnWorks!),
      _worksTopBar(shown),
      if (shown.isEmpty)
        Expanded(
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('该类型下暂无作品', style: kHintTextStyle),
              const SizedBox(height: 8),
              TextButton(
                  onPressed: _typeFilter.isEmpty ? null : _clearTypeFilter,
                  child: const Text('清除筛选')),
            ]),
          ),
        )
      else
        Expanded(child: _worksGrid(shown)),
    ]);
  }

  /// 顶部 warn 横幅：与 `LibraryPage` / `LibraryRankPage` / 作者挂载页 /
  /// 爬虫配置页同一套样式（`statusTint(kStatusWarn)` + 警告图标 + 11px 橙字）。
  Widget _warnBanner(String msg) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        color: statusTint(kStatusWarn),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, size: 16, color: kStatusWarn),
          const SizedBox(width: 6),
          Expanded(
              child: Text(msg,
                  style: const TextStyle(fontSize: 11, color: kStatusWarn))),
        ]),
      );

  // ── 管理条：作品 / 作者两种维度 ─────────────────────────────────────
  //
  // owner 2026-12-06：「基础库页面添加个管理按钮，可对作品作者进行批量管理」
  // 「删除合并作者时，可选择删一处基础库还是删全部，删除有二次确认」。
  Widget _manageBar() {
    final n = manageAuthors ? selectedAuthors.length : selectedIds.length;
    // 「共 N 个」与「全选」都按**当前可见**名单算：作品维度一直用 `filtered`
    // （类型筛选后的可见列表），作者维度此前直接拿 `authors`——作者搜索框
    // 过滤之后点「全选」，被过滤掉、屏幕上看不见的作者也一起进选中集合，
    // 删除时就会删到没打算删的人。可见名单取自作者网格同一个 getter。
    final visibleAuthorNames = manageAuthors
        ? [for (final a in _shownAuthors) _authorNameOf(a)]
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    // 「共 N 个 / 全选」的唯一口径：按当前可见名单算集合，再问「这些是否
    // 都已在选中集合里」。旧写法拿**全局已选数**和可见总数比大小，选中
    // 集合里若留着屏幕外的条目，筛选一窄就会误判成「已全选」。
    final visibleIds = manageAuthors
        ? visibleAuthorNames.toSet()
        : <String>{
            for (final w in filtered)
              if (w is Map && '${w['id'] ?? ''}'.isNotEmpty) '${w['id']}'
          };
    final totalNow = visibleIds.length;
    final Set<String> selNow = manageAuthors ? selectedAuthors : selectedIds;
    final allSel = visibleIds.isNotEmpty && visibleIds.every(selNow.contains);
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(children: [
          TextButton(
            key: const ValueKey('basic-manage-dim-works'),
            // 维度由标签页决定（见 `manageAuthors`），这里只切页 + 清掉
            // 另一维的选中集合；切页后管理条与卡片自动同维。
            onPressed: manageAuthors
                ? () => setState(() {
                      selectedAuthors.clear();
                      _tabs.index = 0;
                    })
                : null,
            child: Text('作品',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        manageAuthors ? FontWeight.normal : FontWeight.bold)),
          ),
          TextButton(
            key: const ValueKey('basic-manage-dim-authors'),
            onPressed: manageAuthors
                ? null
                : () => setState(() {
                      selectedIds.clear();
                      // 管理条维度跟着标签页走：切到「作者」页就是作者维度。
                      _tabs.index = 1;
                    }),
            child: Text('作者',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        manageAuthors ? FontWeight.bold : FontWeight.normal)),
          ),
          const SizedBox(width: 4),
          Text('已选 ${formatCount(n)}',
              style: withTabularNumerals(const TextStyle(fontSize: 12))),
          const SizedBox(width: 6),
          Expanded(
            child: Text('共 ${formatCount(totalNow)} 个',
                style: withTabularNumerals(
                    const TextStyle(fontSize: 11, color: Colors.grey))),
          ),
          TextButton(
            key: const ValueKey('basic-manage-select-all'),
            onPressed: () => setState(() {
              // 两个维度同一件事：可见集合全选 / 全不选。
              if (allSel) {
                selNow.clear();
              } else {
                selNow.addAll(visibleIds);
              }
            }),
            child: Text(allSel ? '取消全选' : '全选',
                style: const TextStyle(fontSize: 12)),
          ),
          if (!manageAuthors)
            TextButton.icon(
              key: const ValueKey('basic-manage-move'),
              onPressed: (batchBusy || n == 0 || widget.onMoveWorks == null)
                  ? null
                  : _moveSelected,
              icon: const Icon(Icons.drive_file_move_outline, size: 16),
              label: const Text('移动', style: TextStyle(fontSize: 12)),
            ),
          TextButton.icon(
            key: const ValueKey('basic-manage-delete'),
            onPressed: (batchBusy || n == 0) ? null : _deleteSelected,
            icon: const Icon(Icons.delete_outline, size: 16, color: kStatusBad),
            label: const Text('删除',
                style: TextStyle(fontSize: 12, color: kStatusBad)),
          ),
        ]),
      ),
    );
  }

  String _authorNameOf(Map<String, dynamic> a) =>
      '${a['name'] ?? a['name_raw'] ?? ''}'.trim();

  /// 本库作者索引里，这个作者名对应的本库作者 id。
  ///
  /// 与 [_libsOf] 同一条名字口径（[authorMatchKey]）：索引里的键可能是
  /// `@张三`，传进来的是合并行的 `张三`（或全角 `＠张三`）。此前按字面量比较，
  /// 差一个 `@` 就取不到 id → 删除合并作者时「只删本库」一条都删不掉，
  /// 而 UI 上明明选中了这个人。
  String _authorIdIn(String name, Map<String, dynamic>? index) {
    final key = authorMatchKey(name);
    if (key.isEmpty) return '';
    for (final a in listOf(index == null ? null : index['authors'])) {
      if (a is! Map) continue;
      final n = '${a['name'] ?? a['name_raw'] ?? ''}'.trim();
      if (authorMatchKey(n) == key) return '${a['id'] ?? ''}'.trim();
    }
    return '';
  }

  /// 某个作者在指定基础库里的作品 id（按作者 id 取 `/api/a/<id>.json`）。
  Future<List<String>> _workIdsOfAuthor(String lib, String authorId) async {
    if (authorId.isEmpty) return const <String>[];
    try {
      final r = await http
          .get(widget.urlOf('/api/a/$authorId.json', lib: lib),
              headers: widget.headersOf(lib))
          .timeout(kTimeoutRead);
      if (r.statusCode != 200) return const <String>[];
      final j = jsonOf(r);
      return [
        for (final w in listOf(j is Map ? j['works'] : null))
          if (w is Map && '${w['id'] ?? ''}'.trim().isNotEmpty)
            '${w['id']}'.trim(),
      ];
    } catch (_) {
      return const <String>[];
    }
  }

  /// 某作者在**别的基础库**里的作者 id（先问该库的作者索引）。
  Future<String> _authorIdInLib(String name, String lib) async {
    try {
      final r = await http
          .get(widget.urlOf('/api/authors.json', lib: lib),
              headers: widget.headersOf(lib))
          .timeout(kTimeoutReadHeavy);
      if (r.statusCode != 200) return '';
      return _authorIdIn(name, jsonMapOf(r));
    } catch (_) {
      return '';
    }
  }

  /// 移动选中的作品：只做作品维度（服务端 `POST /api/work/move` 只认作品）。
  ///
  /// 目标候选 / 二次确认 / 逐条预检都在 `onMoveWorks` 注入的流程里，
  /// 与作者页共用同一条链；本页只负责传作品、清选中、刷新读数。
  Future<void> _moveSelected() async {
    if (batchBusy || manageAuthors) return;
    final mv = widget.onMoveWorks;
    if (mv == null) {
      _snack('这个入口不支持移动');
      return;
    }
    final sel = <Map<String, dynamic>>[
      for (final w in works)
        if (w is Map && selectedIds.contains('${w['id'] ?? ''}'))
          Map<String, dynamic>.from(w),
    ];
    if (sel.isEmpty) {
      _snack('没有可移动的作品');
      return;
    }
    setState(() => batchBusy = true);
    try {
      final moved = await mv(context, sel);
      if (!moved || !mounted) return;
      selectedIds.clear();
      await _loadAuthors();
      await _loadWorks(reset: true);
    } finally {
      if (mounted) setState(() => batchBusy = false);
    }
  }

  /// 删除选中项：作品维度按 id 逐条；作者维度先取全部作品，合并作者可选
  /// 「只删本库」或「删除全部」。两者都要再过一次二次确认。
  Future<void> _deleteSelected() async {
    if (batchBusy) return;
    final del = widget.onDeleteWork;
    if (del == null) {
      _snack('这个入口不支持删除');
      return;
    }
    setState(() => batchBusy = true);
    try {
      final targets = <({String lib, String id})>[];
      if (manageAuthors) {
        final names = selectedAuthors.toList();
        final cross = names.any((n) => _libsOf(n).length >= 2);
        var alsoAll = false;
        if (cross) {
          if (!mounted) return;
          final pick = await showDialog<String>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('删除合并作者'),
              content: const Text(
                  '选中的作者在多个基础库都有目录。要只删除本库这一处，'
                  '还是把所有库里的作品都删掉？\n'
                  '两种都会先做预检，删前再确认一次。',
                  style: kHintTextStyle),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('取消')),
                TextButton(
                    key: const ValueKey('basic-del-here'),
                    onPressed: () => Navigator.pop(c, 'here'),
                    child: const Text('只删本库')),
                FilledButton(
                    key: const ValueKey('basic-del-all'),
                    onPressed: () => Navigator.pop(c, 'all'),
                    child: const Text('删除全部')),
              ],
            ),
          );
          if (pick == null) return;
          alsoAll = pick == 'all';
        }
        for (final name in names) {
          final id = _authorIdIn(name, _libIndex);
          for (final wid in await _workIdsOfAuthor(widget.basic.id, id)) {
            targets.add((lib: widget.basic.id, id: wid));
          }
          if (!alsoAll) continue;
          for (final lib in _libsOf(name)) {
            if (lib == widget.basic.id) continue;
            final other = await _authorIdInLib(name, lib);
            for (final wid in await _workIdsOfAuthor(lib, other)) {
              targets.add((lib: lib, id: wid));
            }
          }
        }
      } else {
        for (final id in selectedIds) {
          targets.add((lib: widget.basic.id, id: id));
        }
      }
      if (targets.isEmpty) {
        _snack('没有可删除的作品');
        return;
      }
      var files = 0;
      final errors = <String>[];
      for (final t in targets) {
        final j = await del(t.lib, t.id);
        if (j == null) {
          errors.add(kNoResponseText);
          continue;
        }
        if (!serviceSaidOk(j)) {
          errors.add(failureTextOf(j));
          continue;
        }
        files += intOf(j['count']);
      }
      if (errors.isNotEmpty) {
        _snack(failureLine('预检', errors.first));
        return;
      }
      if (!mounted) return;
      final ok = await confirmAction(
        context,
        title: '批量删除',
        message: '将删除 ${targets.length} 个作品（$files 个文件）。\n'
            '文件会移到库内回收站，可在「内容维护」里撤销。',
        confirmLabel: '确认删除',
      );
      if (!ok) return;
      var done = 0;
      final errs = <String>[];
      for (final t in targets) {
        final j = await del(t.lib, t.id, confirm: true);
        if (j != null && serviceSaidOk(j)) {
          done++;
        } else {
          errs.add(failureTextOf(j));
        }
      }
      selectedIds.clear();
      selectedAuthors.clear();
      await _loadAuthors();
      await _loadWorks(reset: true);
      _snack(errs.isEmpty
          ? '已删除 $done 个作品'
          : '已删除 $done 个，${failureLine('部分删除', errs.first)}');
    } finally {
      if (mounted) setState(() => batchBusy = false);
    }
  }

  Widget _worksGrid(List<dynamic> filtered) {
    // 滚动时收紧缩略图预取并发（默认 4 → 2），停下立刻恢复。
    return ScrollDecodeScope(
      // 网格自己的约束既是排布依据，也是预热的几何来源（`_worksViewport`）。
      child: LayoutBuilder(builder: (context, cons) {
        if (cons.biggest != _worksViewport) {
          _worksViewport = cons.biggest;
          // 帧后发：不在 build 里启动图片请求。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _prefetchFirstScreen();
          });
        }
        return GridView.builder(
          controller: _worksScroll,
          padding: kBasicWorkGridPadding,
          gridDelegate: kBasicWorkGrid.delegate,
          itemCount: filtered.length + (loadingMore ? 1 : 0),
          itemBuilder: (c, i) {
            if (i >= filtered.length) {
              return const Center(
                  child:
                      SizedBox(width: 18, height: 18, child: InlineSpinner()));
            }
            final w = filtered[i];
            final cover = _coverOf(w);
            final wid = w is Map ? '${w['id'] ?? ''}' : '';
            final picked = managing && !manageAuthors && selectedIds.contains(wid);
            return Stack(children: [
              WorkCard(
                key: ValueKey('basic-work-${w is Map ? w['id'] : i}'),
                title: w is Map ? '${w['ti'] ?? ''}' : '',
                typeLabel: _typeLabel(_workType(w)),
                coverUrl: cover,
                headers: widget.headersOf(widget.basic.id),
                // 只有「作品」维度才让作品卡可点选；切到「作者」维度后
                // 点卡仍然是播放（否则会出现「选了作者、却把作品选中了」）。
                onTap: (managing && !manageAuthors)
                    ? (wid.isEmpty
                        ? null
                        : () => setState(() {
                              if (!selectedIds.remove(wid)) {
                                selectedIds.add(wid);
                              }
                            }))
                    : (widget.onPlay == null
                        ? null
                        : () => widget.onPlay!(filtered, i)),
              ),
              // 管理态的选中角标（点整张卡即切换，不遮住卡片点击面）。
              //
              // 只在**作品维度**出现：作者维度下作品维度的选中集合已被清空
              // （`basic-manage-dim-authors` 里 `selectedIds.clear()`），点作品卡
              // 也仍是播放、不进选择。此前这里只判 `managing`，切到作者维度后
              // 每张作品卡都顶着「未选中」空心圈，看着像能点选、点下去却开始
              // 播放——与作者卡（`managing && manageAuthors` 才画角标）不一致。
              // 判据与 `picked` 同一个条件，只画在真正可选的维度上。
              if (managing && !manageAuthors)
                Positioned(
                  top: 4,
                  right: 4,
                  child: IgnorePointer(
                    child: Icon(
                      picked
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: picked ? kStatusOk : Colors.white70,
                    ),
                  ),
                ),
            ]);
          },
        );
      }),
    );
  }

  /// 封面统一走 work_cover：th → 图文首图 → 视频抽帧（带版本参数避开旧缓存）。
  String _coverOf(dynamic w) => workCoverUrl(
        w,
        lib: widget.basic.id,
        urls: standardCoverUrls(
          lib: widget.basic.id,
          mediaUrlOf: widget.mediaUrlOf,
          urlOf: widget.urlOf,
        ),
      );

  /// 首屏缩略图预热（0.9.26）：作品一到手就先按显示宽度拉首屏可见封面，
  /// provider 与 `WorkCard` 完全一致（同 URL + 同 `ResizeImage` 宽度），
  /// 因此卡片渲染时直接命中缓存，不再先空白再逐张请求。
  void _prefetchFirstScreen() {
    if (!mounted || works.isEmpty) return;
    // 同上：尺寸未知（首帧前）不预热，等 `_worksGrid` 的 LayoutBuilder 报尺寸。
    final viewport = _worksViewport;
    if (viewport == null) return;
    final mq = MediaQuery.of(context);
    final shown = filtered;
    final headers = widget.headersOf(widget.basic.id);
    // 0.9.288：整条链（张数 → 封面 → w= → 解码宽度 → 入队）只有
    // `work_card_prefetch.prefetchWorkCovers` 一处。本页只负责「取哪些作品」
    // 与「带哪个库的鉴权头」。几何与 `_worksGrid` 的 delegate / padding 同源
    // （`kBasicWorkGrid` + `kBasicWorkGridPadding`）。
    prefetchWorkCovers(
      // 网格自己的尺寸（`_worksViewport`），不是窗口：上方还有 TabBar 与
      // 筛选行，按窗口算会把屏幕外的一整行也预热进来。
      viewport: viewport,
      grid: kBasicWorkGrid,
      padding: kBasicWorkGridPadding,
      devicePixelRatio: mq.devicePixelRatio,
      maxItems: shown.length,
      // 惰性 `map`：只有真正入队的那几张才去跑封面链（`_coverOf` 要按
      // th → 图文首图 → 视频抽帧 逐级判断）。写成列表字面量会把已渲染的
      // 60 张全部算一遍，再只用前 24 张的结果。
      items: shown.map((w) => (cover: _coverOf(w), headers: headers)),
    );
  }

  // ---- 作品类型筛选（全部/视频/图文/合集，多选，本地过滤） ----

  // 全站统一的类型顺序与文案：视频、图片、合集、图文。
  static const List<String> _typeOrder = workFilterOrder;

  static String _workType(dynamic w) => workFilterType(w);

  static String _typeLabel(String type) => workFilterLabel(type);

  /// 本地过滤后的作品列表；筛选为空时即全部作品。
  /// 排序：入库时间（默认，新的在前）、播放量、标题。
  WorkSort _sortMode = WorkSort.ingest;

  /// 排序/筛选结果缓存：作品分页追加、类型筛选、排序方式变化时置空，
  /// build 与首屏预热只读缓存，避免每次重排整张列表（基础库上千件）。
  List<dynamic>? _filteredCache;

  /// 本机「不感兴趣」的作品在这里一次性去掉（唯一实现见 `hidden_works`）；
  /// 隐藏集合一变就清缓存重排，不等下次进页面。
  List<dynamic> get filtered => _filteredCache ??= sortWorks(
      filterWorksHidden(filterWorksByType(works, _typeFilter),
          libOf: (w) => widget.basic.id),
      _sortMode);

  /// 类型菜单里的读数：全量口径优先，索引不可用时退回已载入条数。
  int _countOf(String type) => _typeCountsFull.isNotEmpty
      ? (_typeCountsFull[type] ?? 0)
      : (_typeCounts[type] ?? 0);

  /// 类型读数是否可信：索引给了全量，或者作品已经拉完（此时已载入即全量）。
  bool get _countsReady => _typeCountsFull.isNotEmpty || !loadingWorks;

  void _toggleType(String type) {
    setState(() {
      if (!_typeFilter.add(type)) _typeFilter.remove(type);
      _filteredCache = null;
      _pruneSelectionToVisible();
    });
    _prefetchFirstScreen();
  }

  void _clearTypeFilter() {
    if (_typeFilter.isEmpty) return;
    setState(() {
      _typeFilter.clear();
      _filteredCache = null;
      _pruneSelectionToVisible();
    });
    _prefetchFirstScreen();
  }

  /// 选中集合只在**当前可见范围**内成立。
  ///
  /// 管理条把「已选 / 共 N 个 / 全选 / 删除」压在同一行：若类型筛选、作者
  /// 搜索把条目藏起来而选中集合原样留着，就会出现「已选 5 / 共 2 个」——
  /// 全选按钮按旧的「总数 ≤ 已选数」判据冒充「取消全选」，点下去连屏幕外
  /// 的勾选一起清掉；删除键又会删到看不见的条目。这里让选中集合跟随可见
  /// 范围收缩：只减不增，不替用户多选，也不会在不可见时被删。
  void _pruneSelectionToVisible() {
    final ids = <String>{
      for (final w in filtered)
        if (w is Map && '${w['id'] ?? ''}'.isNotEmpty) '${w['id']}'
    };
    selectedIds.retainWhere(ids.contains);
    final names = <String>{
      for (final a in _shownAuthors) _authorNameOf(a)
    }..remove('');
    selectedAuthors.retainWhere(names.contains);
  }

  /// owner 2026-11-22：类型筛选、排序、总数压成一行（约 40dp），
  /// 把竖向空间让给作品网格。类型仍是多选，排序仍保留三项。
  Widget _worksTopBar(List<dynamic> shown) {
    final typeLabel = _typeFilter.isEmpty ? '类型筛选' : '类型 ${_typeFilter.length}';
    return SizedBox(
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          MenuAnchor(
            key: const ValueKey('basic-type-menu-anchor'),
            alignmentOffset: const Offset(0, 4),
            menuChildren: [
              MenuItemButton(
                key: const ValueKey('basic-type-all'),
                onPressed: _clearTypeFilter,
                leadingIcon: Icon(
                  _typeFilter.isEmpty
                      ? Icons.check
                      : Icons.check_box_outline_blank,
                  size: 16,
                ),
                // 「全部」是**该基础库的作品总数**，不是当前内存里的条数：
                // 旧写法插 `works.length`，分页只拉到 60 条时这里写「全部 60」，
                // 与上面 tab 的「作品 300」自相矛盾。total 不可用时退回已载入数；
                // 还在加载时不给读数——此时 works.length 只是已拉到的条数，
                // 写出来会随翻页一路变大。
                child: Text(
                    loadingWorks
                        ? '全部'
                        : '全部 ${formatCount(total > 0 ? total : works.length)}',
                    // L14 第二百一十八出口：类型菜单的「全部 N」与下面四类读数
                    // 都是会变的计数（筛选/同步后整项重写，`999→1k`、`9→10`），
                    // 比例字形下位数一变右侧文字与行尾留白就横挪；同一行右侧的
                    // 作品计数（`basic-works-count`）早已走唯一出口，这里是漏抄。
                    // 只换字体特性，12px 原样。
                    style: withTabularNumerals(const TextStyle(fontSize: 12))),
              ),
              for (final type in _typeOrder)
                CheckboxMenuButton(
                  key: ValueKey('basic-type-$type'),
                  value: _typeFilter.contains(type),
                  onChanged: _countOf(type) == 0 && !_typeFilter.contains(type)
                      ? null
                      : (_) => _toggleType(type),
                  // 读数还没到手时不写数字：拿「已载入几页」冒充总数会随
                  // 翻页一路变大（与「全部」那一项同一处理）。
                  child: Text(
                      _countsReady
                          ? '${_typeLabel(type)} ${formatCount(_countOf(type))}'
                          : _typeLabel(type),
                      style:
                          withTabularNumerals(const TextStyle(fontSize: 12))),
                ),
            ],
            builder: (ctx, controller, _) => TextButton.icon(
              key: const ValueKey('basic-type-menu'),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(Icons.tune, size: 16),
              // `类型 N` 的 N 是勾选的类型数，逐次变化；按钮宽度不该跟着跳。
              label: Text(typeLabel,
                  style: withTabularNumerals(const TextStyle(fontSize: 12))),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const SizedBox(width: 2),
          MenuAnchor(
            key: const ValueKey('basic-sort-menu-anchor'),
            alignmentOffset: const Offset(0, 4),
            menuChildren: [
              for (final s in workSortOrder)
                MenuItemButton(
                  key: ValueKey('basic-sort-${s.name}'),
                  onPressed: () {
                    if (s == _sortMode) return;
                    setState(() {
                      _sortMode = s;
                      _filteredCache = null;
                    });
                    _prefetchFirstScreen();
                  },
                  leadingIcon: Icon(
                    s == _sortMode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 16,
                  ),
                  child: Text(workSortLabel(s),
                      style: const TextStyle(fontSize: 12)),
                ),
            ],
            builder: (ctx, controller, _) => TextButton.icon(
              key: const ValueKey('basic-works-sort'),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(Icons.sort, size: 16),
              label: Text(workSortLabel(_sortMode),
                  style: const TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const Spacer(),
          Text(
              worksCountLabel(
                shown: shown.length,
                loaded: works.length,
                total: total,
                filtered: _typeFilter.isNotEmpty,
                loading: loadingWorks,
              ),
              key: const ValueKey('basic-works-count'),
              // L14：这是计数读数（「共 300 件」「已载入 60 / 共 300 件」），
              // 逐位变化；比例字形下 1 比 0 窄，数字部分会左右跳。字号/颜色不变。
              style: withTabularNumerals(
                  const TextStyle(fontSize: 11, color: Colors.grey))),
        ]),
      ),
    );
  }

  /// 作品缩略图：优先 `th`，其次图文首图 `m[0]`；视频无图时为空。
  /// 作者头像兜底图：现成缩略图优先，其次图文首图（与作品封面同一口径）。
  static String _thumbOf(dynamic w) => workCoverPath(w);
}
