import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'api_url.dart';
import 'cover_cache.dart';
import 'cover_revision.dart';
import 'cover_menu.dart';
import 'cover_upload.dart';
import 'card_action_button.dart';
import 'card_metrics.dart';
import 'grid_spec.dart';
import 'lib_card_prefetch.dart';
import 'color_codec.dart';
import 'library_badge.dart';
import 'library_corner_badge.dart';
import 'level_names.dart';
import 'library_tree.dart';
import 'lib_names.dart';
import 'lib_cover.dart';
import 'media_resize.dart';
import 'media_root_cover.dart';
import 'home_action.dart';
import 'json_num.dart' show sumSat;
import 'lib_refresh_button.dart';
import 'scroll_decode.dart';
import 'scroll_viewport.dart';
import 'star_store.dart';
import 'text_clip.dart';
import 'text_numerals.dart';
import 'unit_cover_store.dart';
import 'unit_library.dart';
import 'work_plays.dart';
import 'toast.dart';
import 'text_styles.dart';

/// L5-C：卡片封面（空串表示用默认图）。由调用方解析 `_cover/` 与播放量。
typedef CoverOf = String Function(BasicLib basic);
typedef UnitCoverOf = String Function(UnitLibrary unit);

/// owner 2026-11-23：按「基础库 id + 单元库 rel」生成卡片封面菜单动作。
/// 返回 null 表示该卡片没有封面入口（例如缺少基础库 id）。
typedef CoverMenuOf = CoverMenuActions? Function(String libId, String unitRel);

/// owner 2026-11-22：卡片「快速刷新」。返回一句话结果用于提示；
/// 返回 null 表示不提示（例如被防抖拦下）。
typedef LibRefreshOf = Future<String?> Function(String libId, String unitRel);

// ---------------------------------------------------------------------------
// 库卡片统一规格（单元库卡片 / 基础库卡片共用）
//
// 两类卡片只允许在「面积」上不同：圆角、底部渐变、信息层级（名称 → 作者/
// 作品 → 服务器）与文字比例必须一致。外层间距由调用方网格
// （padding 12 / spacing 10）统一控制，卡片本身不再自带外边距。
// ---------------------------------------------------------------------------

/// 库卡片圆角（单元库与基础库必须一致）。
///
/// 0.9.288：数字本身收到 `card_metrics.kCardRadius`——作者总览卡、
/// 基础库页作者卡用的是同一个 12，此前三处各写一份。
const double kLibCardRadius = kCardRadius;

/// 库卡片网格外边距（主页 / 单元库页 / 星标页统一）。
///
/// 间距与列上限现在只在本文件的 [kUnitLibGrid] / [kBasicLibGrid] 里出现
/// （`grid_spec.dart`），页面 delegate 与首屏预热读同一份规格：此前这里
/// 还有 `kLibGridSpacing = 10`，与 `gridDelegate` 里的字面量 10 两处各写
/// 一遍，改一处另一处不跟，预热张数与实际列数就对不上。
const EdgeInsets kLibGridPadding = EdgeInsets.symmetric(horizontal: 12);

/// 星标页网格外边距：顶部与左右同主页，底部留 24（滚动到末尾不贴着任务栏）。
///
/// 单独定义是为了让「页面 padding」与「预热用的可用高度」读同一个值：
/// 此前星标页的预热把上下内边距写成 `paddingY: 18`（注释写 (12+24)/2），
/// 而网格自己是 `fromLTRB(12, 12, 12, 24)`——一处改成 one 个数字时
/// 另一处不会跟，预热张数就默默偏离。
const EdgeInsets kStarredGridPadding = EdgeInsets.fromLTRB(12, 12, 12, 24);

/// 卡片底部在线/离线圆点色（owner 2026-11-25：绿点在线、红点离线，简约）。
const Color kCardOnlineColor = Color(0xFF4CAF50);
const Color kCardOfflineColor = Color(0xFFE53935);

/// 库卡片底部信息层的统一渐变。
const LinearGradient kLibCardGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0x00000000), Color(0xC7000000)],
);

/// P3：首页顶级单元库卡片上的词条色块边长（逻辑像素）。
///
/// 尺寸固定、不随层级变化——「形状与尺寸一致」是词条体系的硬约束，
/// 三种词条只在边框/底纹/图案上区分。
/// 库卡片底部信息层：词条（基础库才有）→ 名称 → 统计 → 服务器。
///
/// [dense] 用于网格更小的基础库卡片（字号/内边距各缩一档），层级与
/// 相对字重保持一致，避免两套卡片各写一份排版。
class LibCardInfo extends StatelessWidget {
  final Widget? badge;
  final String title;
  final String stats;
  final String server;
  final bool dense;

  /// owner 2026-11-25：连接状态改成绿/红圆点，不再写字。
  /// null = 不显示圆点（非媒体库卡片）。
  final bool? online;

  /// 所属单元库 id（`rel` 或 `node:rel`）；给出时标题追加该库 emoji 后缀。
  /// 与作者词条共用同一套 emoji 规则，保证「词条看到什么，卡片标题就是什么」。
  final String unitId;

  const LibCardInfo({
    super.key,
    this.badge,
    required this.title,
    required this.stats,
    this.server = '',
    this.dense = false,
    this.unitId = '',
    this.online,
  });

  @override
  Widget build(BuildContext context) {
    // D2：所有库卡片标题统一去掉目录名前的排序序号（受「省略编号」开关控制）；
    // 再追加所属单元库的 emoji 后缀（与作者卡片词条同一套规则）。
    // 0.9.352：名字的回落（空 → id）由调用方用 `libEntryTitle` 做好再传进来——
    // 本组件不知道这个标题对应的是基础库还是单元库，不能自己猜一个 id 回落。
    final titleText =
        LibraryBadge.labelWithEmoji(LibraryBadge.stripIndex(title), unitId);
    return Container(
      padding: dense
          ? const EdgeInsets.fromLTRB(10, 22, 10, 8)
          : const EdgeInsets.fromLTRB(12, 26, 12, 10),
      decoration: const BoxDecoration(gradient: kLibCardGradient),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badge != null) ...[
            badge!,
            const SizedBox(height: 4),
          ],
          Text(titleText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: dense ? 13 : 15,
                  height: 1.2,
                  color: Colors.white,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          // L14 第三十七出口：库卡片底部统计行是 `N 作者 · M 作品` 两个计数
          // （单元库卡与基础库卡共用本组件，两处一起收口）。同一个库多一位
          // 作者/作品就重写一次：`9 作者` → `10 作者` 位数一变，紧跟的
          // 「作者」「作品」与 ` · ` 分隔符的起点就横挪，卡片标题下的重心跟着跳。
          // 设置页的同一条读数（第三十三/三十四出口）早已走唯一出口，卡片这
          // 半边是漏抄。只换字体特性，10.5px / white70 原样。
          Text(stats,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: withTabularNumerals(
                  const TextStyle(fontSize: 10.5, color: Colors.white70))),
          if (server.isNotEmpty || online != null)
            // owner 2026-12-11：小绿点与旁边 IP 的**垂直高度对不齐**。
            // 圆点 7×7 居中在文字整行盒里，而文字行盒含 ascent/descent，
            // 视觉上圆点偏高。这里把圆点也放进与文字同高的盒子居中，
            // 并让文字行高严格等于字号（height: 1），两者中线重合。
            Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
              // owner 2026-11-25：在线绿点 / 离线红点，简约不占字。
              if (online != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: online! ? kCardOnlineColor : kCardOfflineColor,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(server,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(
                            fontSize: 10,
                            height: 1,
                            color: Colors.white54)),
              ),
            ]),
        ],
      ),
    );
  }
}

/// 子树里**本机播放量最高**的基础库（按该库全部作品次数之和，饱和求和）。
///
/// 「哪个基础库播得最多」此前有两份实现且**结论不同**：
///  - `main._topPlayedBasic` 用 `sumSat(次数)`（整库累计）；
///  - `unit_library_view.topPlayedInUnit` 只取**单条作品**的最大次数。
///
/// 两者在「A 库两条各 5 次、B 库一条 7 次」时给出不同答案，于是同一张
/// 单元库卡片在首页（走 main）与单元库页（走 view）显示两张不同的封面——
/// 而两边都“算对了”，只是用了两个问题。
///
/// 口径按 `media_priority.dart` 文件头写的那条：单元库取**播放量最高的基础库**，
/// 再取该基础库的封面。全部为 0（或没有记录）时返回 null，由调用方决定兜底。
BasicLib? topPlayedBasicOf(UnitLibrary unit) {
  BasicLib? best;
  var bestPlays = 0;
  for (final b in unit.allBasics) {
    // 饱和求和：prefs 里一条写成 int 上限的记录会让 `max+max` 回绕成负数，
    // 该基础库被当成「没播过」——封面从「最高播放」退化成首张图。
    final plays = _basicPlays(b);
    if (plays > bestPlays) {
      bestPlays = plays;
      best = b;
    }
  }
  return best;
}

/// 单元库子树里「本机播放量最高且有缩略图」的作品：所属基础库 + 次数 + 缩略图。
///
/// 基础库的选择走 [topPlayedBasicOf]（与 `main._unitCoverUrl` 同一个答案），
/// 缩略图取该库里 `topPlayed` 选出的那一张（图文优先、同分更新）。
/// 该缩略图不可用（空/非图片）时返回 null，调用方继续走下一级。
({BasicLib basic, int count, String thumb})? topPlayedInUnit(UnitLibrary unit) {
  final basic = topPlayedBasicOf(unit);
  if (basic == null) return null;
  final counts = WorkPlaysStore.countsFor(basic.id);
  final best = topPlayed(counts);
  final th = best?.thumb.trim() ?? '';
  if (th.isEmpty) return null;
  return (basic: basic, count: best!.count, thumb: th);
}

/// 从服务端 base 里取出可读的主机标注（`192.168.2.4:8090`）。
///
/// owner 2026-11-25：「媒体库卡片最下面补上 ip 地址标注，在线标识搞个
/// 绿色原点就可以了，不在线就变红色就行，简约一点」。
/// 卡片底部不再写「已连接」这类文字，只留一个圆点 + 地址。
/// 解析失败时返回原串（不清空，至少能看到配了什么）。
///
/// 补协议走 `api_url.baseForJoin`（= `multi_server.normalizeBase`），
/// **不自己判 `contains('://')`**：那条判定是「这个串有没有协议」的第二份
/// 实现，而且比连接配置层窄——实测
///
/// ```
/// hostLabelOf('nas：8090')        -> 'nas%EF%BC%9A8090'  ← 全角冒号被当成主机名
/// hostLabelOf('http://NAS:８０９０') -> 'http://NAS:８０９０'  ← 全角数字整串回落
/// ```
///
/// 卡片底部是 owner 用来认「这张卡是哪个 NAS」的唯一线索，露出
/// `nas%EF%BC%9A8090` 等于没有标注。归一后全角会被折叠，与连接实际能连上
/// 的地址是同一个（`normalizeBase` 成功就说明这条连接存得下、请求打得通）。
String hostLabelOf(String serverBase) {
  final raw = serverBase.trim();
  if (raw.isEmpty) return '';
  // 归一后为空 = 这条串本来就不是可连接地址（`http://`、`//nas:8090`）：
  // 原样返回，别把用户配的串吞成空白。
  final base = baseForJoin(raw);
  if (base.isEmpty) return raw;
  try {
    final u = Uri.parse(base);
    if (u.host.isEmpty) return raw;
    return u.hasPort ? '${u.host}:${u.port}' : u.host;
  } catch (_) {
    return raw;
  }
}
/// 本机明确恢复自动时，跳过该节点的旧指针，继续查找下级。
String unitManualCoverUrl(UnitLibrary unit, {
  String Function(String path, String? libId)? route,
  bool ignoreSelf = false,
  bool selfOnly = false,
}) {
  final hit = unit.manualCoverSource(
    selfOnly: selfOnly,
    localOf: (u) => ignoreSelf && identical(u, unit) ? '' : UnitCoverStore.rawOf(
        UnitCoverStore.unitKey(u.rel, serverId: u.node.serverId)),
  );
  if (hit == null) return '';
  if (hit.local) return hit.path;
  final source = hit.owner.node.serverBase.trim();
  final base = source.isEmpty ? unit.node.serverBase.trim() : source;
  return manualCoverUrl(hit.path, build: (path, libId) => base.isEmpty
      ? (route?.call(path, libId) ?? '')
      : '${baseForJoin(base)}$path');
}


/// 单元库封面 URL（优先级高 → 低）：
///  1. 调用方解析好的 [customUrl]（主页/单元库页的完整封面链）；
///  2. owner 手动设置且已解析到当前服务器的封面（零散调用处只能拿相对
///     媒体路径时，用节点自带 serverBase 拼）；
///  3–5. 自定义 `_cover/<version>` → **爬虫封面 `cv`** → 最高播放作品 → 首张作品
///     （顺序本体在 `lib_cover.kCoverSourceOrder`，本函数不再自己排）。
///
/// 0.9.281：这里此前**漏了爬虫一级**——`main._unitCoverUrl` 自己写了一版
/// `crawlerOfUnit()`，而卡片直连的 `unitCoverUrl` 没有，于是同一张单元库卡
/// 在首页（走 main）有封面、在单元库页（走本函数）是灰的。两级现在共用
/// `resolveCover`。
String unitCoverUrl(
  UnitLibrary unit, {
  String customUrl = '',
  String Function(BasicLib basic, String thumb)? thumbUrlOf,
  String firstThumb = '',
  bool ignoreManual = false,
  String Function(String path, String? libId)? route,
}) {
  final preset = customUrl.trim();
  // 调用方已解析好的地址（自定义封面，鉴权/路由由调用方掌握）优先。
  if (!ignoreManual && preset.isNotEmpty) return preset;
  // 0.9.35：owner 手动设的单元库封面（服务端 `cover.u`）。
  // 解析（trim / 确认媒体路径 / 取库段）只有 `lib_cover.manualCoverUrl` 一处；
  // 本函数只负责拿所在连接拼绝对地址。
  final key = UnitCoverStore.unitKey(unit.rel, serverId: unit.node.serverId);
  final auto = ignoreManual || UnitCoverStore.isAuto(key);
  final manual = unitManualCoverUrl(unit, ignoreSelf: auto, selfOnly: true,
      route: route);
  if (manual.isNotEmpty) return manual;
  final owner = unit.coverLib;
  String resolve(BasicLib b, String path) {
    if (thumbUrlOf != null) return thumbUrlOf(b, path);
    final base = b.serverBase.isEmpty ? unit.node.serverBase : b.serverBase;
    return absoluteMediaUrl(base, lib: b.id, path: path);
  }

  final own = resolveUnitCover(unitRel: unit.rel,
      version: auto ? '' : unit.node.coverVersion, ext: unit.node.coverExt);
  if (own.path.isNotEmpty && owner != null) return resolve(owner, own.path);

  for (final child in rankedCoverChildren(unit, _basicPlays)) {
    if (child is UnitLibrary) {
      final url = unitCoverUrl(child, thumbUrlOf: thumbUrlOf, route: route);
      if (url.isNotEmpty) return url;
    } else {
      final b = child as BasicLib;
      final local = UnitCoverStore.rawOf(
          UnitCoverStore.basicKey(b.id, serverId: b.serverId));
      if (local != null && local.isNotEmpty) return local;
      final url = basicCoverUrl(b, ignoreCustom: local != null,
          resolve: (path) => resolve(b, path));
      if (url.isNotEmpty) return url;
    }
  }
  final alias = unitManualCoverUrl(unit, ignoreSelf: true, route: route);
  if (alias.isNotEmpty) return alias;
  return owner == null || firstThumb.isEmpty ? '' : resolve(owner, firstThumb);
}

int _basicPlays(BasicLib b) =>
    sumSat(WorkPlaysStore.countsFor(b.id).values.map((p) => p.count));

/// 只比较直属下级。单元库按其子树累计，同分保留目录顺序。
List<Object> rankedCoverChildren(UnitLibrary unit, int Function(BasicLib) plays) {
  final rows = <({Object child, int count, int index})>[];
  for (final child in unit.children) {
    rows.add((child: child, count: sumSat(child.allBasics.map(plays)),
        index: rows.length));
  }
  for (final b in unit.basics) {
    rows.add((child: b, count: plays(b), index: rows.length));
  }
  rows.sort((a, b) => a.count == b.count
      ? a.index.compareTo(b.index) : b.count.compareTo(a.count));
  return [for (final row in rows) row.child];
}

Map<String, String> unitHeadersOf(
  UnitLibrary unit,
  Map<String, String> Function([String? lib])? headersOf,
) {
  if (headersOf == null) return const <String, String>{};
  final basics = unit.allBasics;
  return basics.isEmpty ? headersOf(null) : headersOf(basics.first.id);
}

/// 基础库卡片/基础库页的封面 URL（优先级高 → 低）：
///  1. [preset]：调用方已解析好的地址（手动 `_cover/` 等）；
///  2. 爬虫脚本抓到的封面（服务端索引 `cv`）；
///  3. 本库「App 播放量最高」作品的封面（有图文作品时优先图文图片）；
///  4. 服务端下发的首张作品封面 `fc`（[BasicLib.firstCover]）；
///  5. 空串 → 卡片回退默认图标。
String basicCoverUrl(BasicLib basic,
    {String preset = '', String firstThumb = '', bool ignoreCustom = false,
      String Function(String path)? resolve}) {
  final p = ignoreCustom ? '' : preset.trim();
  if (p.isNotEmpty) return p;
  if (!ignoreCustom && basic.coverUrl.isNotEmpty) {
    if (resolve != null) return resolve(basic.coverUrl);
    return absoluteMediaUrl(basic.serverBase, lib: basic.id, path: basic.coverUrl);
  }
  final top = topPlayed(WorkPlaysStore.countsFor(basic.id));
  // `fc` 只在调用方没指定时兜底用，保证「库 → 封面」只有一套取値口径。
  final fb = firstThumb.trim().isNotEmpty ? firstThumb : basic.firstCover;
  // 基础库的 `_cover/` 在库根（`resolveBasicCover` 里写死空 rel），
  // 与单元库的 `<rel>/_cover/` 语义分开。
  // 顺序本体在 `lib_cover.kCoverSourceOrder`（`main._basicCoverUrl` 同一条）。
  final hit = resolveBasicCover(
    version: ignoreCustom ? '' : basic.coverVersion,
    ext: basic.coverExt,
    crawlerThumb: basic.crawlerCover,
    bestThumb: top?.thumb ?? '',
    firstThumb: fb,
  );
  if (hit.path.isEmpty) return '';
  if (resolve != null) return resolve(hit.path);
  return absoluteMediaUrl(basic.serverBase, lib: basic.id, path: hit.path);
}

/// L5 卡片体系：单元库卡片 > 基础库卡片 > 作品卡片（尺寸递减）。
///
/// 主页只铺「单元库」卡片 + 一个「星标基础库」入口；
/// 点进单元库才看到它的下级单元库与基础库卡片。
class UnitLibraryHomeView extends StatefulWidget {
  final UnitLibrary tree;
  final Set<String> stars;
  final void Function(UnitLibrary unit) onOpenUnit;
  final void Function(UnitLibrary unit) onToggleUnitStar;
  final void Function(BasicLib b) onTapBasic;
  final VoidCallback onOpenStars;
  final UnitCoverOf? unitCoverOf;

  /// 鉴权头（按基础库 id）；为空时封面请求不带头（公开媒体）。
  final Map<String, String> Function([String? lib])? headersOf;

  /// C2：本地选图上传封面；为空时不显示卡片上的封面按钮。
  final CoverUploader? coverUploader;

  /// owner 2026-11-23：封面入口（本地选图 / 过往封面 / 恢复自动 / 清除）。
  /// 为空时回退到只有「本地选图」的旧入口。
  final CoverMenuOf? coverMenuOf;

  /// P3：顶级单元库卡片的连接状态（三态）。
  ///
  /// 返回 `null` = 未知（不画圆点）、`true` = 在线（绿点）、
  /// `false` = 已断连（红点）。
  ///
  /// 这里以前传的是文案串「已连接/已断连」，卡片再拿 `== '已连接'` 反推
  /// 布尔——文案一改（本地化、加粗、加空格）圆点就永远是红的，而两条
  /// 「同一个事实」的写法还会各自漂移。现在只传布尔，判定只有一处。
  final bool? Function(UnitLibrary unit)? statusOf;

  /// P3：顶级单元库卡片只用 owner 设过的封面（自定义 `_cover/` 或服务端
  /// `cover.u`）；空串表示未设封面 → 卡片用词条色块占位，**不取自动封面**。
  final UnitCoverOf? topCoverOf;

  /// owner 2026-11-22：卡片快速刷新；为空不显示刷新按钮。
  final LibRefreshOf? refreshOf;

  const UnitLibraryHomeView({
    super.key,
    required this.tree,
    required this.stars,
    required this.onOpenUnit,
    required this.onToggleUnitStar,
    required this.onTapBasic,
    required this.onOpenStars,
    this.unitCoverOf,
    this.headersOf,
    this.coverUploader,
    this.coverMenuOf,
    this.statusOf,
    this.topCoverOf,
    this.refreshOf,
  });

  @override
  State<UnitLibraryHomeView> createState() => _UnitLibraryHomeViewState();
}

class _UnitLibraryHomeViewState extends State<UnitLibraryHomeView> {
  /// 首页要铺的卡片：**媒体库**。
  ///
  /// owner 2026-12-03：「完全没变化」——因为首页根本没走 `tops`，
  /// 一直直接取 `widget.tree.children`。而单连接时它就是那 5 个
  /// **单元库**，于是首页永远显示 5 张单元库卡片，看起来像 5 个媒体库。
  ///
  /// 现在按同一套结构判定：
  ///  - 多连接：children 里有 `media:` 根 → 它们才是媒体库；
  ///  - 单连接：树根本身就是媒体库，children 是单元库 → 只铺 1 张卡。
  List<UnitLibrary> get _homeUnits {
    final t = widget.tree;
    if (t.children.any((c) => c.isMediaRoot)) {
      return [for (final c in t.children) if (!c.isEmpty) c];
    }
    if (t.children.isEmpty) return const <UnitLibrary>[];
    return <UnitLibrary>[t];
  }

  /// 首页媒体库网格的**可见**尺寸（0.9.314）。
  ///
  /// 它是整页 `ListView` 里 `shrinkWrap` 的一块：`LayoutBuilder` 给出的高度
  /// 是 infinity（滚动方向不受约束），而按 `MediaQuery.size`（整窗口）算
  /// 又多出上方「媒体库 N 个」计数行与星标入口卡——两个数都不是这块网格
  /// 真正在屏幕里的高度。
  ///
  /// 现在从渲染树取：视口高度 − 本块在视口内的纵向偏移，再用自身高度收顶
  /// （几何唯一实现在 `scroll_viewport.visibleViewportOf`）。
  final GlobalKey _gridKey = GlobalKey();
  Size? _gridViewport;

  @override
  void initState() {
    super.initState();
    _schedulePrefetch();
    // owner 2026-11-30：手动设封面后本页要立刻换图。本页拿到的是打开时
    // 那一份 unit 快照，coverVersion 不会自己变；封面地址现在带
    // cr=<coverRevision> 查询串，所以本页跟着重建就能穿透图片缓存。
    coverRevision.addListener(_onCoverChanged);
  }

  void _onCoverChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    coverRevision.removeListener(_onCoverChanged);
    super.dispose();
  }

  /// C2：选本地图上传封面（媒体库根/单元库/基础库），结果提示。
  Future<void> _pickCover(String libId, String unitRel) =>
      pickCoverWithToast(this, widget.coverUploader, libId, unitRel);

  @override
  void didUpdateWidget(covariant UnitLibraryHomeView old) {
    super.didUpdateWidget(old);
    if (!identical(old.tree, widget.tree) ||
        old.unitCoverOf != widget.unitCoverOf) {
      _schedulePrefetch();
    }
  }

  void _schedulePrefetch() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetchCovers());
  }

  /// 0.9.30：主页单元库首屏封面预热。
  ///
  /// 卡片封面按 480px 取图（服务端已预热），但首屏仍是逐张请求，卡片会先露
  /// 底色/图标。数据一到就按网格几何预热首页可见的几张。
  ///
  /// 0.9.286：几何/去重/张数上限全部交给 `lib_card_prefetch`（唯一实现）。
  /// 这里此前自己算了一遍 `firstScreenThumbCount`、自己排 URL、不去重，
  /// 与星标页/单元库页各一份，三份的上下内边距还不一样。
  void _prefetchCovers() {
    if (!mounted) return;
    final units = _homeUnits;
    if (units.isEmpty) return;
    // 尺寸未知（首帧还没经过帧后测量）时不预热：拿窗口顶替一次
    // 就再也不会被纠正，多拉的正是屏幕外那一行。
    final viewport = _gridViewport;
    if (viewport == null) return;
    final mq = MediaQuery.maybeOf(context);
    if (mq == null) return;
    prefetchLibCovers(
      viewport: viewport,
      grid: kUnitLibGrid,
      padding: kLibGridPadding,
      decodeWidth: kUnitLibGrid.decodeWidth(mq.devicePixelRatio),
      // 惰性 `map`：`prefetchLibCovers` 只求值到配额用完为止。写成列表字面量
      // 会先把**每一张**卡片的封面链跑一遍（几百个基础库 = 几百次
      // `basicCoverUrl`），再只用前 8 张的结果。
      items: units.map((u) => (
            cover: widget.topCoverOf?.call(u) ?? '',
            headers: unitHeadersOf(u, widget.headersOf),
          )),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 0.9.6：星标数量/点亮状态与 StarStore 保持一致。
    return AnimatedBuilder(
      animation: StarStore.instance,
      builder: (context, _) => _buildView(context),
    );
  }

  Widget _buildView(BuildContext context) {
    final liveStars =
        StarStore.instance.ready ? StarStore.instance.ids : widget.stars;
    final units = _homeUnits;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StarredEntryCard(count: liveStars.length, onTap: widget.onOpenStars),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(children: [
            const Icon(Icons.layers_outlined, size: 18),
            const SizedBox(width: 6),
            // P3：首页只列顶级单元库（＝各连接的媒体库根）。
            //
            // 0.9.360：这一行标题与右上角计数此前各自写死「媒体库」
            // （13 号与「N 个媒体库」两处）。改名时只改到一处，就会变成
            // 「媒体库 … 3 个单元库」；两处都读 [levelName] 同一份表。
            Text(levelName(LibEntryKind.top),
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600)),
            const Spacer(),
            // L14 第二十二个出口：这一行右端是媒体库个数，注册/移除一个库就变一次。
            // 它排在 `Spacer()` 之后、贴着行尾：比例字形下 `9 个` → `10 个` 位数一变，
            // 整段读数连左端起点一起横挪，同一屏下面的星标计数却在原处。
            // 只换字体特性，11px / grey 原样。
            Text('${units.length} 个${levelName(LibEntryKind.top)}',
                style: withTabularNumerals(
                    const TextStyle(fontSize: 11, color: Colors.grey))),
          ]),
        ),
        if (units.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
            child: Text('暂无媒体库，请在设置中检查连接和文件结构',
                style: kHintTextStyle),
          ),
        // 与其他卡片一样铺成网格，单元库卡片尺寸更大。
        if (units.isNotEmpty)
          Builder(builder: (c) {
            // 帧后读一次几何（布局阶段不写状态）：`shrinkWrap` 网格的
            // `LayoutBuilder` 高度恒为 infinity，用它当「首屏高度」等于
            // 永远只预热一行。
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final v = visibleViewportOf(_gridKey);
              if (v == null || v == _gridViewport) return;
              _gridViewport = v;
              _schedulePrefetch();
            });
            return GridView.builder(
              key: _gridKey,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: kLibGridPadding,
              gridDelegate: kUnitLibGrid.delegate,
              itemCount: units.length,
              itemBuilder: (_, i) {
                final u = units[i];
                // 「代表基础库」只有 `UnitLibrary.coverLib` 一处判定。
                final coverLib = u.coverLib?.id ?? '';
                // P3：首页卡片＝顶级单元库卡片。只用 owner 设过的封面，
                // 未设则用该顶级单元库的词条色块占位，不再拿作品图冒充库封面。
                return UnitLibraryCard(
                  unit: u,
                  topCard: true,
                  online: widget.statusOf?.call(u),
                  coverUrl:
                      widget.topCoverOf?.call(u) ?? '',
                  coverUrlOf: widget.topCoverOf,
                  headers: unitHeadersOf(u, widget.headersOf),
                  starred: liveStars.contains(u.id),
                  onToggleStar: () => widget.onToggleUnitStar(u),
                  onTap: () => widget.onOpenUnit(u),
                  coverMenu: widget.coverMenuOf == null ? null : MediaRootCover(u.id).menu,
                  onQuickRefresh: widget.refreshOf == null || coverLib.isEmpty
                      ? null
                      : () => widget.refreshOf!(coverLib, u.rel),
                  onSetCover: widget.coverMenuOf != null
                      ? null
                      : (widget.coverUploader == null || coverLib.isEmpty
                          ? null
                          : () => _pickCover(coverLib, u.rel)),
                );
              },
            );
          }),
      ],
    );
  }
}

/// 「星标」入口：点进单独的星标页（单元库与基础库都可加入）。
class StarredEntryCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const StarredEntryCard({super.key, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: Material(
        color: Colors.amber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(kCardRadius),
        child: InkWell(
          key: const ValueKey('starred-entry'),
          borderRadius: BorderRadius.circular(kCardRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: [
              const Icon(Icons.star, color: Colors.amber, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('星标',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              // L14：星标入口的计数与上一行「N 个媒体库」同规格（11px / grey），
              // 每点一次星标就重写；后面紧跟的箭头会随位数一起左右挪。
              // 同一屏两处计数走同一出口，一处跳一处不跳更显眼。
              Text(count == 0 ? '未标记' : '$count 个',
                  style: withTabularNumerals(
                      const TextStyle(fontSize: 11, color: Colors.grey))),
              const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 星标页：展示星标的单元库与基础库。
class StarredUnitsPage extends StatefulWidget {
  final List<UnitLibrary> units;

  /// 星标的基础库（与单元库共用 StarStore，用 `basic:` 前缀键区分）。
  final List<BasicLib> basics;
  final void Function(UnitLibrary unit) onOpenUnit;
  final void Function(UnitLibrary unit) onToggleUnitStar;
  final void Function(BasicLib basic)? onTapBasic;
  final void Function(BasicLib basic)? onToggleBasicStar;
  final CoverOf? coverOf;
  final String Function(BasicLib basic)? unitLabelOf;
  final String Function(BasicLib basic)? unitKeyOf;
  final UnitCoverOf? unitCoverOf;

  /// 顶级单元库（媒体库根）的封面链；与主页网格同一个入参。
  ///
  /// owner 2026-12-11（C 组第 28 条）：媒体库卡片在主页走
  /// 「手动指针 > 自定义 `_cover/` > 词条色块」，进星标页后却走通用
  /// `unitCoverUrl`（会回落到子树作品封面），同一张卡片两处封面不一致。
  /// 顶级卡在这里改走主页同一条链。
  final UnitCoverOf? topCoverOf;

  /// 鉴权头（按基础库 id）；为空时封面请求不带头（公开媒体）。
  final Map<String, String> Function([String? lib])? headersOf;

  /// C2：本地选图上传封面；为空时不显示卡片上的封面按钮。
  final CoverUploader? coverUploader;

  /// owner 2026-11-23：卡片封面合并入口。
  final CoverMenuOf? coverMenuOf;

  /// 右上角爬虫配置入口（与主页/详情页单元库卡片一致；非顶级才显示）。
  final void Function(UnitLibrary unit)? onConfigureUnit;

  /// owner 2026-11-22：卡片快速刷新。
  final LibRefreshOf? refreshOf;

  const StarredUnitsPage({
    super.key,
    required this.units,
    this.basics = const <BasicLib>[],
    required this.onOpenUnit,
    required this.onToggleUnitStar,
    this.onTapBasic,
    this.onToggleBasicStar,
    this.coverOf,
    this.unitLabelOf,
    this.unitKeyOf,
    this.unitCoverOf,
    this.topCoverOf,
    this.headersOf,
    this.coverUploader,
    this.coverMenuOf,
    this.onConfigureUnit,
    this.refreshOf,
  });

  @override
  State<StarredUnitsPage> createState() => _StarredUnitsPageState();
}

class _StarredUnitsPageState extends State<StarredUnitsPage> {
  late List<UnitLibrary> units = List<UnitLibrary>.from(widget.units);
  late List<BasicLib> basics = List<BasicLib>.from(widget.basics);

  /// 星标页网格自己的约束（0.9.313）。
  ///
  /// 此前预热拿 `MediaQuery.size`（整个窗口）当网格可用空间，而网格上压着
  /// AppBar：按窗口算出的张数偏多，末行预热的是屏幕外那张封面。现在几何
  /// 与排布同源——网格自己的 `LayoutBuilder`，尺寸未到时不预热。
  Size? _gridViewport;

  @override
  void initState() {
    super.initState();
    // 0.9.32：星标页首屏封面预热。网格几何与主页单元库卡片一致，
    // 只预热一屏，provider/鉴权头与 `UnitLibraryCard` 完全相同。
    _schedulePrefetch();
  }

  void _schedulePrefetch() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetchCovers());
  }

  /// C2：选本地图上传封面（媒体库根/单元库/基础库），结果提示。
  Future<void> _pickCover(String libId, String unitRel) =>
      pickCoverWithToast(this, widget.coverUploader, libId, unitRel);

  void _prefetchCovers() {
    if (!mounted || units.isEmpty) return;
    // 尺寸未知（首帧还没经过 `LayoutBuilder`）时先不预热：拿窗口顶替一次
    // 就再也不会被纠正，多拉的正是屏幕外那一行。
    final viewport = _gridViewport;
    if (viewport == null) return;
    final mq = MediaQuery.maybeOf(context);
    if (mq == null) return;
    prefetchLibCovers(
      viewport: viewport,
      grid: kUnitLibGrid,
      padding: kStarredGridPadding,
      decodeWidth: kUnitLibGrid.decodeWidth(mq.devicePixelRatio),
      // 惰性 `map`：`prefetchLibCovers` 只求值到配额用完为止。写成列表字面量
      // 会先把**每一张**卡片的封面链跑一遍（几百个基础库 = 几百次
      // `basicCoverUrl`），再只用前 8 张的结果。
      items: units.map((u) => (
            // 顶级卡与主页同一条封面链（见 [topCoverOf]）。
            cover: (u.rel.trim().isEmpty
                    ? widget.topCoverOf
                    : widget.unitCoverOf)
                    ?.call(u) ??
                '',
            headers: unitHeadersOf(u, widget.headersOf),
          )),
    );
  }

  void _toggle(UnitLibrary u) {
    setState(() => units.removeWhere((e) => e.id == u.id));
    widget.onToggleUnitStar(u);
    // 少一张卡就少一行预热目标；重算一次，不留指向已移除卡片的请求。
    _schedulePrefetch();
  }

  void _toggleBasic(BasicLib b) {
    setState(() => basics.removeWhere(
        (e) => e.id == b.id && e.serverBase == b.serverBase));
    widget.onToggleBasicStar?.call(b);
    _schedulePrefetch();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('星标'), actions: const [HomeAction()]),
      body: units.isEmpty && basics.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '还没有星标的内容\n在单元库/基础库卡片右侧点星标即可加入',
                  textAlign: TextAlign.center,
                  style: kHintTextStyle,
                ),
              ),
            )
          : ScrollDecodeScope(
              child: LayoutBuilder(builder: (c, cons) {
                // 网格自己的约束既是排布依据，也是预热的几何来源。
                if (cons.biggest != _gridViewport) {
                  _gridViewport = cons.biggest;
                  _schedulePrefetch();
                }
                return ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    if (units.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 10, 16, 2),
                        child: Text('单元库',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    if (units.isNotEmpty)
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: kStarredGridPadding,
                        gridDelegate: kUnitLibGrid.delegate,
                        itemCount: units.length,
                        itemBuilder: (_, i) {
                          final u = units[i];
                          final coverLib = u.coverLib?.id ?? '';
                          // 顶级卡（媒体库根 rel 为空）与主页同一套封面优先级；
                          // 否则星标页会走通用自动封面，两处图不一样（第 28 条）。
                          final isTop = u.rel.trim().isEmpty;
                          final coverOf = isTop
                              ? widget.topCoverOf
                              : widget.unitCoverOf;
                          return UnitLibraryCard(
                            unit: u,
                            topCard: isTop,
                            coverUrl: coverOf?.call(u) ?? '',
                            coverUrlOf: coverOf,
                            headers: unitHeadersOf(u, widget.headersOf),
                            starred: true,
                            onToggleStar: () => _toggle(u),
                            onTap: () => widget.onOpenUnit(u),
                            coverMenu: isTop && widget.coverMenuOf != null
                                ? MediaRootCover(u.id).menu
                                : widget.coverMenuOf?.call(coverLib, u.rel),
                            onQuickRefresh:
                                widget.refreshOf == null || coverLib.isEmpty
                                    ? null
                                    : () => widget.refreshOf!(coverLib, u.rel),
                            onSetCover: widget.coverMenuOf != null
                                ? null
                                : (widget.coverUploader == null ||
                                        coverLib.isEmpty
                                    ? null
                                    : () => _pickCover(coverLib, u.rel)),
                            onConfigure: (widget.onConfigureUnit == null ||
                                    !UnitLibraryCard.canConfigure(u))
                                ? null
                                : () => widget.onConfigureUnit!(u),
                          );
                        },
                      ),
                    if (basics.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 10, 16, 2),
                        child: Text('基础库',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: kLibGridPadding,
                        gridDelegate: kBasicLibGrid.delegate,
                        itemCount: basics.length,
                        itemBuilder: (_, i) {
                          final b = basics[i];
                          return BasicLibCard(
                            basic: b,
                            coverUrl: widget.coverOf?.call(b) ?? '',
                            coverUrlOf: widget.coverOf,
                            headers: widget.headersOf?.call(b.id) ??
                                const <String, String>{},
                            unitLabel: widget.unitLabelOf?.call(b) ?? '',
                            unitKey: widget.unitKeyOf?.call(b) ?? '',
                            onTap: () => widget.onTapBasic?.call(b),
                            coverMenu: widget.coverMenuOf?.call(b.id, ''),
                            onQuickRefresh: widget.refreshOf == null
                                ? null
                                : () => widget.refreshOf!(b.id, ''),
                            onSetCover: widget.coverMenuOf != null
                                ? null
                                : (widget.coverUploader == null
                                    ? null
                                    : () => _pickCover(b.id, '')),
                            starred: true,
                            onToggleStar: () => _toggleBasic(b),
                          );
                        },
                      ),
                    ],
                  ],
                );
              }),
            ),
    );
  }
}

/// 单元库卡片（大）：与基础库卡片同一形状/排版（圆角 [kLibCardRadius]、
/// 满幅封面 + 底部渐变信息层），只比基础库卡片面积更大。
class UnitLibraryCard extends StatefulWidget {
  /// 与基础库卡片统一的圆角。
  static const double radius = kLibCardRadius;

  final UnitLibrary unit;

  /// 为空表示纯展示卡片（单元库详情页顶部的自身卡片），不显示进入箭头。
  final VoidCallback? onTap;
  final String coverUrl;

  /// 0.9.75：封面地址按需计算（优先级见 [unitCoverUrl]）。
  ///
  /// 传入时优先于 [coverUrl]，并在卡片自己的播放量监听里重新求值——
  /// 播放某个库后只有这张卡重算封面，不必让整页 `setState` 重建网格。
  final String Function(UnitLibrary unit)? coverUrlOf;

  /// 封面请求的鉴权头（媒体接口需要 Basic 认证）。
  final Map<String, String> headers;

  /// 是否已加入星标（单元库 / 基础库）。
  final bool starred;
  final VoidCallback? onToggleStar;

  /// 右上角爬虫配置入口：只有非顶级单元库才显示。
  final VoidCallback? onConfigure;

  /// C2：本地选图上传封面（为空不显示按钮）。
  final VoidCallback? onSetCover;

  /// owner 2026-11-23：封面合并入口。非空时右上角只留一个「封面设置」，
  /// 点击弹出四项菜单；为空时回退到 [onSetCover] 直连选图。
  final CoverMenuActions? coverMenu;

  /// P3：首页顶级单元库卡片。为 true 时**不使用自动封面**，
  /// 未设置封面就用词条色块占位，避免首页拿作品图充当库封面。
  final bool topCard;

  /// 连接状态（三态）：`null` 不画圆点，`true` 绿点，`false` 红点。
  final bool? online;

  /// 快速刷新（该单元库子树里第一个基础库 id 由调用方关入）；
  /// 为空时不显示刷新按钮。
  final Future<String?> Function()? onQuickRefresh;

  const UnitLibraryCard({
    super.key,
    required this.unit,
    this.onTap,
    this.coverUrl = '',
    this.coverUrlOf,
    this.headers = const <String, String>{},
    this.starred = false,
    this.onToggleStar,
    this.onConfigure,
    this.onSetCover,
    this.coverMenu,
    this.topCard = false,
    this.online,
    this.onQuickRefresh,
  });

  /// 顶级单元库（SECRET，rel 为空）没有独立爬虫配置；只有下级单元库才有。
  static bool canConfigure(UnitLibrary unit) => unit.rel.trim().isNotEmpty;

  @override
  State<UnitLibraryCard> createState() => _UnitLibraryCardState();
}

class _UnitLibraryCardState extends State<UnitLibraryCard> {
  /// owner 2026-11-25：封面状态收归 [UnitCoverStore]。
  ///
  /// 原来这里有一份私有 `_coverOverride` / `_coverAuto`，`didUpdateWidget`
  /// 发现 `coverUrl` 变了就把它清空——页面一重建，刚选好的封面就回落成
  /// 树快照里的旧值（「返回界面就恢复原样」）。现在卡片不再自己存一份，
  /// 直接问 store；store 变了由 [UnitCoverStore.revision] 通知所有卡片。
  ///
  /// 键带连接标识：两台服务端的同名目录 rel 一样，只按 rel 存会串封面。
  String get _coverKey => widget.topCard
      ? UnitCoverStore.mediaKey(widget.unit.id)
      : UnitCoverStore.unitKey(widget.unit.rel,
      serverId: widget.unit.node.serverId);

  /// 服务端下发 / 调用方解析出来的「没有本地意见时」的封面地址。
  String _serverCoverUrl() {
    if (widget.topCard) {
      return widget.coverUrlOf?.call(widget.unit) ?? widget.coverUrl;
    }
    // 下级卡片先让 `unitCoverUrl` 按完整封面链求值：它会看
    // `UnitCoverStore` 里的本机意见、子树手动封面、爬虫封面与自动封面。
    //
    // 此前把调用方的**完整链**当 `customUrl` 传进去，函数第一行就原样返回：
    // 刚手动改完、还没写进服务端树快照的下级封面，会被旧自动地址顶掉——
    // 表现就是「手动封面后上级卡片不更新」。`customUrl` 的语义是「已解析好
    // 的自定义封面」，不是整条自动链；只有函数自己算不出来时才回落到调用方。
    final computed = unitCoverUrl(widget.unit);
    if (computed.isNotEmpty) return computed;
    return widget.coverUrlOf?.call(widget.unit) ?? widget.coverUrl;
  }

  String _coverUrlNow() {
    final local = UnitCoverStore.rawOf(_coverKey);
    if (local != null) {
      // 显式「恢复自动」：忽略服务端自定义指针，走自动链。
      if (local.isEmpty) {
        if (widget.topCard) return '';
        return unitCoverUrl(widget.unit, ignoreManual: true);
      }
      return local;
    }
    return _serverCoverUrl();
  }

  Future<void> _openCoverMenu() async {
    final menu = widget.coverMenu;
    if (menu == null) {
      widget.onSetCover?.call();
      return;
    }
    final out = await showCoverMenu(context, menu);
    if (!mounted || out == null) return;
    // 空串＝恢复自动；非空＝用这张图。写入 store 即触发重建，
    // 不再依赖本卡片的 setState（那样页面一重建就丢）。
    UnitCoverStore.applyResult(_coverKey, auto: out.auto, url: out.url);
  }

  @override
  Widget build(BuildContext context) =>
      // 0.9.55：每张卡片单独一层重绘边界——网格滚动、悬停涟漪、
      // 播放次数变化（WorkPlaysStore）只重绘当前卡片，不带动整块网格。
      RepaintBoundary(
        child: widget.topCard
            ? ValueListenableBuilder<int>(
                valueListenable: LibraryBadge.revision,
                builder: (_, __, ___) => _buildCard(context))
            : _buildCard(context),
      );

  /// P3：顶级单元库词条色块（无文字，避免与标题重复）。
  ///
  /// 底色取该库生效的顶级词条色，边框/底纹取 [LibEntryKind.top] 的外观，
  /// 图案与左上角角标同源（[paintCornerGlyph]），三层信息不打架：
  /// 角标说「这是顶级库」，色块说「属于哪个顶级库、什么颜色」。
  /// 媒体库卡片上的词条。
  ///
  /// owner 2026-11-26（第三次提同一件事）：
  /// > 「媒体库词条弄得个星图标就只贴在个首页媒体库卡上，这块不知道在搞
  /// >   什么东西，有点蠢」「词条还是没下发，还是没粘贴」
  ///
  /// 旧实现只画了一个**没有文字**的图案块（注释说「名字就在下方标题里，
  /// 重复是噪声」）。可词条的作用是「这是哪个媒体库、什么颜色、什么后缀」，
  /// 一个色点根本承载不了——用户看到的就是一个星图标，等于没贴词条。
  ///
  /// 现在贴真正的文字词条（与单元库页标题、基础库卡片同一套
  /// `LibBadgeChip`：去序号名称 + emoji 后缀 + 该层级真实外观）。
  Widget _topEntrySwatch(UnitLibrary unit) {
    return ValueListenableBuilder<int>(
      valueListenable: LibraryBadge.revision,
      builder: (_, __, ___) {
        final order = UnitBadgeRegistry.order;
        final media = UnitBadgeRegistry.mediaForUnit(unit.badgeId);
        final mediaName = UnitBadgeRegistry.mediaNames[media];
        final argb = LibraryBadge.colorForUnit(unit.badgeId, order: order);
        if (!widget.topCard && !unit.isMediaRoot) {
          return Row(children: [
            if (mediaName != null && media != unit.badgeId) ...[
              Flexible(child: LibBadgeChip(
                label: libEntryTitle(media, mediaName),
                color: LibraryBadge.colorForUnit(media, order: order),
                unitId: media,
                order: order,
                kind: LibEntryKind.top,
              )),
              const SizedBox(width: 4),
            ],
            Flexible(child: LibBadgeChip(
              label: libEntryTitle(unit.id, unit.name),
              color: argb,
              unitId: unit.badgeId,
              order: order,
            )),
          ]);
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: LibBadgeChip(
            key: ValueKey('unit-top-entry-${unit.id}'),
            order: order,
            label: libEntryTitle(unit.id, unit.name),
            color: argb,
            unitId: unit.badgeId,
            kind: LibEntryKind.top,
          ),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unit = widget.unit;
    // owner 2026-11-25：卡片底部改为「圆点 + IP 地址」，不再用 serverLabel。
    final showCrawler =
        widget.onConfigure != null && UnitLibraryCard.canConfigure(unit);
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(UnitLibraryCard.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey(
            widget.onTap == null ? 'unit-head-${unit.id}' : 'unit-${unit.id}'),
        borderRadius: BorderRadius.circular(UnitLibraryCard.radius),
        onTap: widget.onTap,
        // 封面铺满整张卡片；不贴来源词条；名称与统计压在底部渐变上。
        child: SizedBox.expand(
          key: ValueKey('unit-card-${unit.id}'),
          child: Stack(children: [
            // 封面铺满（自定义封面优先，其次自动获取）。
            Positioned.fill(
              child: ValueListenableBuilder<int>(
                // 0.9.74：只监听本单元库子树内的库，播放别的库不再重建这张卡。
                valueListenable: WorkPlaysStore.libsListenable(
                    unit.allBasics.map((b) => b.id)),
                // owner 2026-11-25：封面改动也走通知，不再靠卡片自己的
                // setState——那份状态在页面重建时会丢。
                builder: (_, __, ___) => ValueListenableBuilder<int>(
                  valueListenable: UnitCoverStore.revision,
                  builder: (_, __, ___) => _UnitCoverFill(
                    key: ValueKey('unit-cover-${unit.id}'),
                    grid: kUnitLibGrid,
                    localRoot: widget.topCard && UnitCoverStore.rawOf(_coverKey) != null,
                    url: _coverUrlNow(),
                    headers: widget.headers,
                    fallbackIcon: Icons.folder_copy_outlined,
                    tint: widget.topCard
                        ? LibraryBadge.colorForUnit(unit.badgeId, order: UnitBadgeRegistry.order)
                        : null,
                    libId: unit.coverLib?.id ?? '',
                  ),
                ),
              ),
            ),
            // 底部渐变：与基础库卡片共用同一信息层排版。
            //
            // 0.9.191：这里曾试过给单元库卡也加一条本级词条，结果词条文字与
            // 下方标题完全重复（同一张卡上同一个名字出现两次），属于为「三层级
            // 差异化」硬凑的表现。层级已经由左上角图案角标（P4）与卡片在图里的
            // 位置（首页＝顶级、单元库页＝下级）表达，不再重复；词条仍只在
            // 作者/基础库卡上表示「属于哪个单元库」。
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: LibCardInfo(
                // owner 2026-11-26：媒体库卡片要贴**带文字**的词条
                // （含 emoji 后缀），不再是只有图案的色点。
                badge: _topEntrySwatch(unit),
                // 0.9.352：标题先走「去序号 + 名字空回落 id」，不再直接传
                // `unit.name`——名字没下发时卡片标题整条空白，而同一个库的
                // 词条（`labels` → `labelOrId`）却显示 id。
                title: libEntryTitle(unit.id, unit.name),
                unitId: unit.id,
                stats: '${formatCount(unit.authors)} 作者 · '
                    '${formatCount(unit.works)} 作品',
                // owner 2026-11-25：底部只留「绿/红圆点 + IP 地址」，
                // 不再写「已连接」这类文字（简约）。
                server: hostLabelOf(unit.node.serverBase),
                // 只有顶级卡片表达「这个媒体库连不连得上」；下级卡片
                // 与连接表无关，一律不画。
                online: widget.topCard ? widget.online : null,
              ),
            ),
            // P4：左上角种类角标（形状尺寸统一，仅图案不同）。
            //
            // 0.9.395：这里原先按「rel 为空即媒体库根」自己判一次。那张
            // 词条侧的结构表（`topOfUnit`）另有 `isTopSelf` 这个唯一判定，
            // 于是同一条卡片上「词条说是单元库、角标说是媒体库」可以同时
            // 成立（`rel` 与 `topOfUnit` 在挂载组/单节点两种来源下措辞
            // 不完全一致）。角标种类复用同一个判定，不再自带第二条规则。
            Positioned(
              left: kCornerBadgeInset,
              top: kCornerBadgeInset,
              child: LibCornerBadge(
                kind: LibraryCornerBadge.kindOf(
                    isTop: LibraryBadge.isTopSelf(unit.id)),
              ),
            ),
            // 与基础库卡片一致的右上角操作区（封面 / 爬虫配置 / 星标）。
            // owner 2026-12-08：「库卡片有了封面那个点击动画效果就消失了」。
            // 波纹画在 `Material` 层，而封面不透明、铺满整卡，把它整个盖住。
            // 这里在最上层补一层透明 `Material` + `InkWell` 专门画波纹。
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius:
                      BorderRadius.circular(UnitLibraryCard.radius),
                  onTap: widget.onTap,
                  splashColor: scheme.onSurface.withValues(alpha: 0.18),
                  highlightColor: scheme.onSurface.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              top: kCardActionInset,
              right: kCardActionInset,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.onQuickRefresh != null)
                  LibQuickRefreshButton(
                    libId: unit.coverLib?.id ?? unit.id,
                    onRefresh: widget.onQuickRefresh,
                  ),
                if (widget.coverMenu != null)
                  cardActionButton(
                    buttonKey: ValueKey('unit-cover-btn-${unit.id}'),
                    tooltip: '封面设置',
                    icon: Icons.image_outlined,
                    onPressed: _openCoverMenu,
                  )
                else if (widget.onSetCover != null)
                  cardActionButton(
                    buttonKey: ValueKey('unit-cover-btn-${unit.id}'),
                    tooltip: '本地选图作封面',
                    icon: Icons.image_outlined,
                    onPressed: widget.onSetCover,
                  ),
                if (showCrawler)
                  cardActionButton(
                    buttonKey: ValueKey('unit-crawler-${unit.id}'),
                    tooltip: '爬虫配置',
                    icon: Icons.settings_ethernet,
                    onPressed: widget.onConfigure,
                  ),
                if (widget.onToggleStar != null)
                  _StarButton(
                    key: ValueKey('unit-star-${unit.id}'),
                    starred: widget.starred,
                    onTap: widget.onToggleStar!,
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// 单元库封面：铺满整张卡片；无图时显示默认图标。
class _UnitCoverFill extends StatelessWidget {
  final String url;
  final Map<String, String> headers;
  final IconData fallbackIcon;

  /// 卡片所属的网格规格（单元库 260 / 基础库 220）：显示宽度与解码宽度
  /// 都从它取，不再自己存一个数字。
  final LibGridSpec grid;

  /// P3：无封面时的占位底色（顶级单元库用词条色块，不用自动封面）。
  final int? tint;
  final bool localRoot;

  /// 该封面属于哪个库：用于「卡片快速刷新」按库精确淘汰缓存。
  final String libId;

  const _UnitCoverFill({
    super.key,
    required this.url,
    required this.headers,
    required this.fallbackIcon,
    this.grid = kBasicLibGrid,
    this.tint,
    this.localRoot = false,
    this.libId = '',
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = tint;
    final fallback = Container(
      key: t == null ? null : const ValueKey('unit-cover-tint'),
      color: t == null
          ? scheme.surfaceContainerHighest
          : Color(t),
      alignment: Alignment.center,
      child: t == null ? Icon(fallbackIcon, size: 34, color: scheme.primary) : null,
    );
    if (url.isEmpty) return fallback;
    if (localRoot) {
      return Image.file(File(url), fit: BoxFit.cover,
          cacheWidth: grid.decodeWidth(MediaQuery.devicePixelRatioOf(context)),
          errorBuilder: (_, __, ___) => fallback);
    }
    // 登记「URL → 库」，刷新该库时才能精确删掉它的封面缓存。
    DiziCache.noteUrl(libId, withImageWidth(url, kCardImageWidth));
    return CachedNetworkImage(
      cacheManager: DiziCache.manager,
      // 0.9.24：卡片封面按 480px 取图（服务端 `w=` 缩放并缓存），
      // 避免把爬虫/自定义封面的原始大图整张传给客户端。
      imageUrl: withImageWidth(url, kCardImageWidth),
      httpHeaders: headers,
      // 0.9.119：按卡片真实显示宽度解码（单元库 260dp / 基础库 220dp），
      // 与首屏预热用同一个函数，同一张封面不会因解码宽度不同而二次解码。
      // 0.9.288：公式与显示宽度都收到网格规格（`LibGridSpec.decodeWidth`），
      // 页面不再自己挑 220/260。
      memCacheWidth: grid.decodeWidth(MediaQuery.devicePixelRatioOf(context)),
      fit: BoxFit.cover,
      fadeInDuration: Duration.zero,
      errorWidget: (_, __, ___) => fallback,
    );
  }
}

/// 星标按钮：本地状态立即反馈（点亮/取消），再回调保存。
class _StarButton extends StatefulWidget {
  final bool starred;
  final VoidCallback onTap;

  const _StarButton({super.key, required this.starred, required this.onTap});

  @override
  State<_StarButton> createState() => _StarButtonState();
}

class _StarButtonState extends State<_StarButton> {
  late bool _on = widget.starred;

  @override
  void didUpdateWidget(covariant _StarButton old) {
    super.didUpdateWidget(old);
    if (old.starred != widget.starred) _on = widget.starred;
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _on ? '取消星标' : '星标',
      style: cardOverlayStyle,
      iconSize: 22,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      icon: Icon(_on ? Icons.star : Icons.star_border,
          color: _on ? Colors.amber : Colors.white70),
      onPressed: () {
        setState(() => _on = !_on);
        widget.onTap();
        showToast(this, _on ? '已加入星标' : '已取消星标', duration: const Duration(milliseconds: 900));
      },
    );
  }
}

/// 单元库详情：下级单元库卡片 + 基础库卡片网格。
class UnitLibraryPage extends StatefulWidget {
  final UnitLibrary unit;
  final Set<String> stars;
  final void Function(UnitLibrary unit) onOpenUnit;
  final void Function(UnitLibrary unit) onToggleUnitStar;
  final void Function(BasicLib b) onTapBasic;
  final void Function(BasicLib b)? onToggleBasicStar;
  final CoverOf? coverOf;
  final UnitCoverOf? unitCoverOf;

  /// 鉴权头（按基础库 id）；为空时封面请求不带头（公开媒体）。
  final Map<String, String> Function([String? lib])? headersOf;

  /// L5-D：非顶级单元库可配置独立爬虫（SECRET 顶级不显示入口）。
  final void Function(UnitLibrary unit)? onConfigureUnit;

  // owner 2026-11-29（三次纠正）：「是只能出现在作者主页，不在其他地方」。
  // 单元库页不再有挂载入口：挂载是作者维度的事（打开某人才看得到他分布
  // 在哪些库/文件夹），入口只有作者主页一个。

  /// C2：本地选图上传封面；为空时不显示卡片上的封面按钮。
  final CoverUploader? coverUploader;

  /// owner 2026-11-23：卡片封面合并入口。
  final CoverMenuOf? coverMenuOf;

  /// owner 2026-11-22：卡片快速刷新。
  final LibRefreshOf? refreshOf;

  const UnitLibraryPage({
    super.key,
    required this.unit,
    required this.stars,
    required this.onOpenUnit,
    required this.onToggleUnitStar,
    required this.onTapBasic,
    this.onToggleBasicStar,
    this.coverOf,
    this.unitCoverOf,
    this.headersOf,
    this.onConfigureUnit,
    this.coverUploader,
    this.coverMenuOf,
    this.refreshOf,
  });

  @override
  State<UnitLibraryPage> createState() => _UnitLibraryPageState();
}

class _UnitLibraryPageState extends State<UnitLibraryPage> {
  /// 两类卡片网格**各自的**可见尺寸（0.9.315）。
  ///
  /// 0.9.313 把「整窗口」换成了内容区的 `LayoutBuilder` 约束，但那个约束是
  /// **整块内容区**（含另一个网格与两条标题行），不是任一个网格「在屏幕里」
  /// 的高度：下级单元库网格只占顶部一两行，基础库网格在它下面，按内容区高度
  /// 算就会给屏幕外的那个网格也预热一整屏。
  ///
  /// 现在一个网格一把 key，几何全部走 `scroll_viewport.visibleViewportOf`
  /// （唯一实现）：滚出屏幕的网格可见高度为 0，`prefetchCount` 自己收手。
  final GlobalKey _childrenGridKey = GlobalKey();
  final GlobalKey _basicsGridKey = GlobalKey();

  /// 内容区约束，只用于「窗口尺寸变了就重算一次」，**不作为**预热几何。
  Size? _pageSize;

  @override
  void initState() {
    super.initState();
    _schedulePrefetch();
  }

  /// C2：选本地图上传封面（媒体库根/单元库/基础库），结果提示。
  Future<void> _pickCover(String libId, String unitRel) =>
      pickCoverWithToast(this, widget.coverUploader, libId, unitRel);

  @override
  void didUpdateWidget(covariant UnitLibraryPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.unit, widget.unit) ||
        old.coverOf != widget.coverOf ||
        old.unitCoverOf != widget.unitCoverOf) {
      _schedulePrefetch();
    }
  }

  void _schedulePrefetch() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetchCovers());
  }

  /// 0.9.31：单元库页首屏封面预热。
  ///
  /// 进单元库后第一屏是下级单元库卡片与基础库卡片，两者此前都是逐张请求，
  /// 会先露底色再出图。
  ///
  /// 0.9.286：两类卡片各走一次 `prefetchLibCovers`（唯一实现）。这里原来自已
  /// 算两遍张数、写一个局部 `add()` 做去重，与另两个页面又各一份。
  void _prefetchCovers() {
    if (!mounted) return;
    final unit = widget.unit;
    final mq = MediaQuery.maybeOf(context);
    if (mq == null) return;

    // 下级单元库卡片（260 / 1.02）。配额只来自 `kUnitLibGrid.maxPrefetch`：
    // 此前这里另写 `maxItems: 6`，与规格里的 8 两个上限并存，谁说了算没人
    // 写得清（同一个网格两处配额）。
    final childrenViewport = visibleViewportOf(_childrenGridKey);
    if (childrenViewport != null && unit.children.isNotEmpty) {
      prefetchLibCovers(
        viewport: childrenViewport,
        grid: kUnitLibGrid,
        padding: kLibGridPadding,
        decodeWidth: kUnitLibGrid.decodeWidth(mq.devicePixelRatio),
        items: unit.children.map((sub) => (
              cover: widget.unitCoverOf?.call(sub) ?? '',
              headers: unitHeadersOf(sub, widget.headersOf),
            )),
      );
    }

    // 基础库卡片（220 / 0.92，与 `BasicLibCard` 同一条封面解析）。
    // 它在下级单元库网格下面，首屏常常还没露出来——可见高度 0 就不预热。
    final basicsViewport = visibleViewportOf(_basicsGridKey);
    if (basicsViewport != null && unit.basics.isNotEmpty) {
      prefetchLibCovers(
        viewport: basicsViewport,
        grid: kBasicLibGrid,
        padding: kLibGridPadding,
        decodeWidth: kBasicLibGrid.decodeWidth(mq.devicePixelRatio),
        items: unit.basics.map((b) => (
              cover: basicCoverUrl(b,
                  preset: widget.coverOf?.call(b) ?? '',
                  firstThumb: b.firstCover),
              headers: widget.headersOf?.call(b.id) ?? const <String, String>{},
            )),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // 0.9.6：星标走 StarStore，入栈后其它页面改动也能即时反映。
    return AnimatedBuilder(
      animation: StarStore.instance,
      builder: (context, _) => _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    // 原 `StatelessWidget` 字段在这里落地成局部变量，保持下面的构建代码不动。
    final unit = widget.unit;
    final stars = widget.stars;
    final coverOf = widget.coverOf;
    final unitCoverOf = widget.unitCoverOf;
    final headersOf = widget.headersOf;
    final onOpenUnit = widget.onOpenUnit;
    final onToggleUnitStar = widget.onToggleUnitStar;
    final onTapBasic = widget.onTapBasic;
    final onConfigureUnit = widget.onConfigureUnit;
    final liveStars = StarStore.instance.ready ? StarStore.instance.ids : stars;
    // 只列直属基础库；下级基础库跟随各自的单元库，避免 SECRET 直通全部。
    final sorted = unit.basics;
    return Scaffold(
      appBar: AppBar(
          title: Text(LibraryBadge.labelWithEmoji(
              libEntryTitle(unit.id, unit.name), unit.id)),
          actions: [
            const HomeAction(),
            if (onConfigureUnit != null && UnitLibraryCard.canConfigure(unit))
              IconButton(
                key: ValueKey('unit-crawler-${unit.id}'),
                tooltip: '爬虫配置',
                icon: const Icon(Icons.settings_ethernet),
                onPressed: () => onConfigureUnit(unit),
              ),
          ]),
      body: LayoutBuilder(builder: (c, cons) {
        // 内容区约束只用来判断「窗口尺寸变了没有」：两个网格是 `ListView` 里的
        // `shrinkWrap` 块，这个约束不是它们任何一个的可见高度（几何在
        // `visibleViewportOf` 里按各自的 key 读）。
        if (cons.biggest != _pageSize) {
          _pageSize = cons.biggest;
          _schedulePrefetch();
        }
        return ScrollDecodeScope(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              // 进入单元库后不再重复显示自身卡片，直接从下级单元库/基础库开始。
              if (unit.children.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 2),
                  child: Text('下级单元库',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                GridView.builder(
                  key: _childrenGridKey,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: kLibGridPadding,
                  gridDelegate: kUnitLibGrid.delegate,
                  itemCount: unit.children.length,
                  itemBuilder: (c, i) {
                    final sub = unit.children[i];
                    final coverLib = sub.coverLib?.id ?? '';
                    return UnitLibraryCard(
                      unit: sub,
                      coverUrl: unitCoverOf?.call(sub) ?? '',
                      coverUrlOf: unitCoverOf,
                      headers: unitHeadersOf(sub, headersOf),
                      starred: liveStars.contains(sub.id),
                      onToggleStar: () => onToggleUnitStar(sub),
                      onTap: () => onOpenUnit(sub),
                      onConfigure: onConfigureUnit == null
                          ? null
                          : () => onConfigureUnit(sub),
                      coverMenu: widget.coverMenuOf?.call(coverLib, sub.rel),
                      onQuickRefresh:
                          widget.refreshOf == null || coverLib.isEmpty
                              ? null
                              : () => widget.refreshOf!(coverLib, sub.rel),
                      onSetCover: widget.coverMenuOf != null
                          ? null
                          : (widget.coverUploader == null || coverLib.isEmpty
                              ? null
                              : () => _pickCover(coverLib, sub.rel)),
                    );
                  },
                ),
              ],
              if (sorted.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(levelName(LibEntryKind.basic),
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                GridView.builder(
                  key: _basicsGridKey,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: kLibGridPadding,
                  gridDelegate: kBasicLibGrid.delegate,
                  itemCount: sorted.length,
                  itemBuilder: (c, i) => BasicLibCard(
                    basic: sorted[i],
                    coverUrl: coverOf?.call(sorted[i]) ?? '',
                    coverUrlOf: coverOf,
                    headers: headersOf?.call(sorted[i].id) ?? const {},
                    unitLabel: libEntryTitle(unit.id, unit.name),
                    unitKey: unit.badgeId,
                    starred: liveStars.contains(basicStarKey(sorted[i].id,
                        serverId: sorted[i].serverId)),
                    onToggleStar: widget.onToggleBasicStar == null
                        ? null
                        : () => widget.onToggleBasicStar!(sorted[i]),
                    onTap: () => onTapBasic(sorted[i]),
                    coverMenu: widget.coverMenuOf == null
                        ? null
                        : widget.coverMenuOf!
                            .call(sorted[i].id, ''),
                    onQuickRefresh: widget.refreshOf == null
                        ? null
                        : () => widget.refreshOf!(
                            sorted[i].id, unit.id),
                    onSetCover: widget.coverMenuOf != null
                        ? null
                        : (widget.coverUploader == null
                            ? null
                            : () => _pickCover(sorted[i].id, '')),
                  ),
                ),
              ],
            ],
          ),
        );
      }),
    );
  }
}

/// 基础库卡片（中）：来源词条、名称、作者/作品数。
class BasicLibCard extends StatefulWidget {
  final BasicLib basic;
  final VoidCallback onTap;
  final String coverUrl;

  /// 0.9.75：封面地址按需计算（优先级见 [basicCoverUrl]）。
  ///
  /// 传入时优先于 [coverUrl]；卡片在自己的播放量监听里重新求值，
  /// 播放某个基础库后只有这张卡重算封面，网格其余卡片不重建。
  final String Function(BasicLib basic)? coverUrlOf;

  /// 封面请求的鉴权头（媒体接口需要 Basic 认证）。
  final Map<String, String> headers;

  /// 所属单元库（节点文件夹）。只有单元库有资格生成位置词条；
  /// 为空表示该卡片不在单元库语境下，不显示词条。
  final String unitLabel;
  final String unitKey;

  /// C2：本地选图上传封面（为空不显示按钮）。
  final VoidCallback? onSetCover;

  /// owner 2026-11-23：封面合并入口（非空时右上角只留一个「封面设置」）。
  final CoverMenuActions? coverMenu;

  /// owner 2026-11-22：快速刷新（重建索引 → 重拉快照 → 清本库封面缓存）。
  /// 为空时不显示刷新按钮。
  final Future<String?> Function()? onQuickRefresh;

  /// 星标状态与切换入口（基础库也可加入星标）。
  final bool starred;
  final VoidCallback? onToggleStar;

  const BasicLibCard({
    super.key,
    required this.basic,
    required this.onTap,
    this.coverUrl = '',
    this.coverUrlOf,
    this.headers = const <String, String>{},
    this.onQuickRefresh,
    this.unitLabel = '',
    this.unitKey = '',
    this.onSetCover,
    this.coverMenu,
    this.starred = false,
    this.onToggleStar,
  });

  /// 词条文本：与卡片标题/作者词条同一个出口（去序号 + 名字空回落 id）。
  ///
  /// 0.9.353：这里原来只调 `LibraryBadge.stripIndex(name)`——服务端把单元库
  /// 名字下发成空串/纯空格时，卡片词条变成一条没有文字的色块，而同一个库的
  /// 标题（`libEntryTitle`）显示的是 id。`badgeText` 是「名字空就回落」这条
  /// 规则在同一张卡上的第二个入口，现在直接转发 [libEntryTitle]。
  /// [idForFallback] 传这条词条**代表的那一层**的 id（有单元库就是单元库 id，
  /// 没有才是基础库 id），否则会回落成另一层的 id。
  static String badgeText(String idForFallback, String? name) =>
      libEntryTitle(idForFallback, name);

  @override
  State<BasicLibCard> createState() => _BasicLibCardState();
}

class _BasicLibCardState extends State<BasicLibCard> {
  /// owner 2026-11-25：与单元库卡片同一处状态（[UnitCoverStore]）。
  /// 原来这里也有一份私有覆盖，页面重建即丢——同一个 bug 的第二份拷贝。
  /// 键带连接标识（同 [UnitCoverStore.unitKey] 的理由）。
  String get _coverKey =>
      UnitCoverStore.basicKey(widget.basic.id, serverId: widget.basic.serverId);

  String _coverUrlNow() {
    final local = UnitCoverStore.rawOf(_coverKey);
    if (local != null && local.isNotEmpty) return local;
    final auto = local != null; // 空串＝显式恢复自动
    return basicCoverUrl(
      widget.basic,
      preset: auto
          ? ''
          : (widget.coverUrlOf?.call(widget.basic) ?? widget.coverUrl),
      firstThumb: widget.basic.firstCover,
      ignoreCustom: auto,
    );
  }

  Future<void> _openCoverMenu() async {
    final menu = widget.coverMenu;
    if (menu == null) {
      widget.onSetCover?.call();
      return;
    }
    final out = await showCoverMenu(context, menu);
    if (!mounted || out == null) return;
    UnitCoverStore.applyResult(_coverKey, auto: out.auto, url: out.url);
  }

  Widget _badge() {
    final unitId = UnitBadgeRegistry.badgeUnit(widget.basic.serverId,
        widget.unitKey.isEmpty ? widget.unitLabel : widget.unitKey);
    // 后缀与颜色走同一个分发链：本库设过用本库，否则向上逐级到单元库/媒体库。
    // 此前只在有单元库时拼后缀，且拼的是**单元库**的后缀：基础库自己设的
    // 后缀在这张卡上永远不出现（作者卡那排基础库词条却会出现）——同为
    // 「基础库词条」，两张卡的后缀来源不同。
    final emoji = LibraryBadge.basicEmojiFor(widget.basic.id, unitId);
    final text = BasicLibCard.badgeText(widget.basic.id, widget.basic.name);
    final color = colorFromArgb(LibraryBadge.basicColorFor(widget.basic.id, unitId,
        order: UnitBadgeRegistry.order));
    final basic = LibBadgeChip(
      // 截断走 text_clip：按 UTF-16 单元数切会切开 emoji 代理对，
      // 词条本身带库 emoji 后缀（`emoji`），切点正好落在 emoji 上时
      // 卡片上就是一个替换方块。
      label: clipWithEllipsis(text, 10),
      color: argbOfColor(color),
      unitId: widget.basic.id,
      parentId: unitId,
      order: List.of(UnitBadgeRegistry.order),
      // 后缀已算好，交给 chip 绘制层直接使用（不传空 unitId 让它去查——
      // 那样基础库 id 会被当成单元库 id，拿到的是另一层的后缀）。
      emoji: emoji.isEmpty ? '' : emoji,
      kind: LibEntryKind.basic,
    );
    final media = UnitBadgeRegistry.mediaForUnit(unitId);
    final name = UnitBadgeRegistry.mediaNames[media];
    final showUnit = widget.unitLabel.isNotEmpty && unitId != media;
    if (name == null && !showUnit) return basic;
    final order = List.of(UnitBadgeRegistry.order);
    return Row(children: [
      if (name != null) ...[
        Flexible(child: LibBadgeChip(
          label: libEntryTitle(media, name),
          color: LibraryBadge.colorForUnit(media, order: order),
          unitId: media,
          order: order,
          kind: LibEntryKind.top,
        )),
        const SizedBox(width: 3),
      ],
      if (showUnit) ...[
        Flexible(child: LibBadgeChip(
          label: widget.unitLabel,
          color: LibraryBadge.colorForUnit(unitId, order: order),
          unitId: unitId,
          order: order,
        )),
        const SizedBox(width: 3),
      ],
      Flexible(child: basic),
    ]);
  }

  @override
  Widget build(BuildContext context) =>
      // 0.9.55：与单元库卡片一致，网格里每张卡各自一层重绘边界。
      RepaintBoundary(child: _buildCard(context));

  Widget _buildCard(BuildContext context) {
    final basic = widget.basic;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(kLibCardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('basic-card-${basic.id}'),
        borderRadius: BorderRadius.circular(kLibCardRadius),
        onTap: widget.onTap,
        // 与单元库卡片一致：封面铺满整张卡片，信息压在底部渐变上。
        child: Stack(fit: StackFit.expand, children: [
          ValueListenableBuilder<int>(
            // 0.9.74：基础库封面只依赖自己的播放量，按库通知即可。
            valueListenable: WorkPlaysStore.libListenable(basic.id),
            // owner 2026-11-25：封面改动同单元库卡片一样走 store 通知。
            builder: (_, __, ___) => ValueListenableBuilder<int>(
              valueListenable: UnitCoverStore.revision,
              builder: (_, __, ___) => _UnitCoverFill(
                key: ValueKey('basic-cover-${basic.id}'),
                url: _coverUrlNow(),
                headers: widget.headers,
                fallbackIcon: Icons.folder_outlined,
                libId: basic.id,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LibCardInfo(
              badge: ValueListenableBuilder<int>(
                valueListenable: LibraryBadge.revision,
                builder: (_, __, ___) => _badge(),
              ),
              // 0.9.352：同上，基础库卡片标题不允许因名字缺失而空白。
              title: libEntryTitle(basic.id, basic.name),
              unitId: widget.unitKey,
              stats: '${formatCount(basic.authors)} 作者 · '
                  '${formatCount(basic.works)} 作品',
              // owner 2026-12-11：媒体库卡改成了「IP:端口」的写法，下级卡片
              // 有 IP 的地方也要一致。基础库有 serverBase 就按主机解析显示，
              // 没有才回落到连接标签；样式与媒体库卡共用同一个 LibCardInfo。
              server: basic.serverBase.trim().isNotEmpty
                  ? hostLabelOf(basic.serverBase)
                  : basic.serverLabel,
              dense: true,
            ),
          ),
          // P4：基础库（末梢）角标；形状尺寸与上层一致。
          // owner 2026-12-08：基础库卡片与单元库卡片同一根因——`InkWell` 的
          // 波纹画在 `Material` 层，被不透明封面盖住。补一层透明 `Material`
          // + `InkWell` 专门画波纹，叠在封面之上。
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(kLibCardRadius),
                onTap: widget.onTap,
                splashColor: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.18),
                highlightColor: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.08),
              ),
            ),
          ),
          // 非 const：LibCornerBadge 构造时要把「调用方有没有给 key」留一份
          // （见 library_corner_badge.dart 的 effectiveKey）。
          Positioned(
            left: kCornerBadgeInset,
            top: kCornerBadgeInset,
            // 0.9.409：基础库档不再写死——此前固定传 `basic`，用户把
            // 「基础库」这一档设成别的图案后，卡片仍是默认图案，设置页与
            // 卡片对不上。
            // 0.9.411：但 0.9.409 的替代写法 `kindOf()` 不带任何事实，
            // 结果恒为 unit——基础库卡片画的是中间层图案，等于换个方式
            // 又没生效。现在把「这是基础库」这个事实显式传进去：档位判定
            // 仍是 kindOf 一处，调用点只提供结构事实。
            child: LibCornerBadge(kind: LibraryCornerBadge.kindOf(isBasic: true)),
          ),
          if (widget.coverMenu != null ||
              widget.onSetCover != null ||
              widget.onQuickRefresh != null ||
              widget.onToggleStar != null)
            Positioned(
              top: kCardActionInset,
              right: kCardActionInset,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.onQuickRefresh != null)
                  LibQuickRefreshButton(
                    libId: basic.id,
                    onRefresh: widget.onQuickRefresh,
                  ),
                if (widget.coverMenu != null || widget.onSetCover != null)
                  cardActionButton(
                    buttonKey: ValueKey('basic-cover-btn-${basic.id}'),
                    tooltip: widget.coverMenu != null ? '封面设置' : '本地选图作封面',
                    icon: Icons.image_outlined,
                    onPressed: _openCoverMenu,
                  ),
                if (widget.onToggleStar != null)
                  _StarButton(
                    key: ValueKey('basic-star-${widget.basic.id}'),
                    starred: widget.starred,
                    onTap: widget.onToggleStar!,
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}
