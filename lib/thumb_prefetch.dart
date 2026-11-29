/// 0.9.26：首屏缩略图预热。
///
/// 列表页数据到手时，先把「首屏 + 一屏」可见的封面按显示宽度拉进图片缓存，
/// 避免 GridView 逐张发请求造成的首屏空白/闪烁。
///
/// 只做三件事：算要预热几张（纯函数，可单测）、去重、限量并发。
/// 不做重试、不落盘、不上传；预热失败就是失败，交给卡片自身再请求一次。
library;

import 'dart:async';
import 'dart:collection';

import 'package:flutter/widgets.dart';

import 'cover_cache.dart';
import 'decode_plan.dart';
import 'grid_geometry.dart';
import 'layout_metric.dart';
import 'perf_diagnostics.dart';
import 'thumb_image.dart';
import 'time_labels.dart';

/// 首屏需要预热的封面张数。
///
/// [viewportWidth] / [viewportHeight] 为页面可用尺寸；网格参数与
/// `SliverGridDelegateWithMaxCrossAxisExtent` 保持一致。
/// 默认预热 2 屏（首屏 + 一屏），上限 [maxItems] 张。
int firstScreenThumbCount({
  required double viewportWidth,
  required double viewportHeight,
  double maxCrossAxisExtent = 150,
  double padding = 10,

  /// 左右内边距与纵向内边距分开（不给则都用 [padding]）。
  ///
  /// `GridView` 的 padding 本来是四边各自的：作者页是
  /// `fromLTRB(12, 4, 12, 16)`（上 4 下 16），主页卡片区是 `all(10)`。
  /// 只给一个对称值时，宽高两头的可用尺寸都会被算偏：宽多算 4、高少算 8，
  /// 首屏预热的张数就跟着偏。
  double? paddingX,
  double? paddingY,
  double crossSpacing = 8,
  double mainSpacing = 8,
  double aspectRatio = 0.72,

  /// 与 delegate 的 `mainAxisExtent` 同义：给了固定行高时**不再**按
  /// `列宽 / aspectRatio` 推算。作者页网格就是这种（`mainAxisExtent:
  /// AuthorGridCard.extent`），高度与宽度无关；旧写法按比例估算行高，
  /// 每屏多算行，预热的是屏幕外的封面。
  double? mainAxisExtent,
  int screens = 2,
  int maxItems = 24,
}) {
  if (maxItems <= 0) return 0;
  // 尺寸必须是**有限**值才往下算：`NaN <= 0` 与 `infinity <= 0` 都是 false，
  // 只判 `<= 0` 的守卫拦不住它们，后面的 `.ceil()` 会抛
  // `Unsupported operation: Infinity or NaN toInt`（实测
  // `firstScreenThumbCount(viewportHeight: double.nan)` 直接抛）。
  final vw = finiteOr(viewportWidth, 0);
  final vh = finiteOr(viewportHeight, 0);
  // 内边距非有限不是「没有内边距」，而是「无法判断可用空间」——按 0 张
  // 预热收手（旧契约：`paddingX: double.infinity` → 0）。直接当成 0 会让
  // 一个坏参数悄悄变成「整屏都预热」，那是把错误方向反过来。
  final rawPx = (paddingX ?? padding) * 2;
  final rawPy = (paddingY ?? padding) * 2;
  if (!rawPx.isFinite || !rawPy.isFinite) return 0;
  final usableW = vw - rawPx;
  final usableH = vh - rawPy;
  if (usableW <= 0 || usableH <= 0) return 0;
  // 列数/列宽与 Flutter delegate 同一规则（grid_geometry 唯一实现）。
  // 旧写法 `ceil((usableW + crossSpacing) / stride)` 分子多加了一个间距，
  // 宽 400、max 150、间距 8 时算出 3 列（正确也是 3），但宽 376 左右会多算一列
  // ——首屏会多预热一整列看不见的封面。
  final cols = gridColumnCount(
    crossAxisExtent: usableW,
    maxCrossAxisExtent: maxCrossAxisExtent,
    spacing: crossSpacing,
  );
  final tileW = gridTileWidth(
    crossAxisExtent: usableW,
    columns: cols,
    spacing: crossSpacing,
  );
  if (tileW <= 0) return 0;
  // delegate 的真实行高：`mainAxisExtent ?? 列宽 / childAspectRatio`。
  final fixed = mainAxisExtent;
  final tileH = (fixed != null && fixed.isFinite && fixed > 0)
      ? fixed
      : gridTileHeight(
          tileWidth: tileW,
          aspectRatio: aspectRatio <= 0 ? 0.72 : aspectRatio,
        );
  if (tileH <= 0) return 0;
  final rowStride = tileH + mainSpacing;
  // 行距被传成 0/负数（调用方 spacing 配错）时不能进除法：除出 infinity
  // 再 ceil 就是同一个异常。至少按一行算。
  var rows = rowStride.isFinite && rowStride > 0
      ? ceilDim(usableH * (screens < 1 ? 1 : screens) / rowStride, fallback: 1)
      : 1;
  if (rows < 1) rows = 1;
  final n = cols * rows;
  return n > maxItems ? maxItems : n;
}

/// 一条待预热的缩略图：地址 + 该图自己的鉴权头。
///
/// 鉴权头必须**随图走**：收藏夹/搜索/推荐这些列表可能跨库（跨连接），
/// 同一批预热里两张图要带两种 `Authorization`。此前每处调用点自己维护
/// 一个 `Map<String, Map<String,String>>`（键是带缩略参数的 URL），
/// 四份写法里只有两份记得把 `withImageWidth` 之后的那份地址当键，
/// 另外两份拿原地址当键——预热时查不到头，请求 401，白拉一次。
typedef ThumbPrefetchItem = ({String url, Map<String, String> headers});

/// 预热一批缩略图：`trim → 去空 → 按图地址去重 → 限量 → 交给 [ThumbPrefetch]`。
///
/// **唯一实现**（0.9.287）：这段流程此前在四个地方各写一遍——
/// `basic_lib_page._prefetchFirstScreen`、`main._prefetchFirstScreen`、
/// `main._prefetchAvatars`、`main._prefetchRankAvatars`——四份各自维护
/// `urls` 列表与 `headers` 表，去重键一份用原地址、一份用带参地址，
/// provider 构造一段用 `run`、一段用 `runWith`。参数（几何、解码宽度、
/// 图片来源）依旧由调用方决定，这里只收「怎么把一批图排上队」。
///
/// [limit] 是「最多预热几张」，调用方用 `LibGridSpec.prefetchCount` 或
/// `firstScreenRowCount` 算出来；[decodeWidth] 必须与卡片渲染用的是同一个数
/// （`decode_plan`），否则缓存键不同、预热白做。
///
/// 返回实际入队张数（去重后可能少于 [limit]）。
int prefetchThumbItems(
  Iterable<ThumbPrefetchItem> items, {
  required int limit,
  required int decodeWidth,
}) {
  if (limit <= 0) return 0;
  final seen = <String>{};
  final keys = <String>[];
  final urls = <String>[];
  final headers = <String, Map<String, String>>{};
  for (final it in items) {
    if (keys.length >= limit) break;
    final u = it.url.trim();
    if (u.isEmpty) continue;
    // 同一张图在两张卡片上重复出现（同名库、同一张自定义封面、同一作者
    // 在两个列表里）时只拉一次：以第一次出现的鉴权头为准。
    //
    // 去重键 = 地址 + 解码宽度。卡片是按 `memCacheWidth` 取图的（作者网格
    // 58dp、排行榜 42dp、播放页 38dp，同一张头像在三个位置解码宽度各不同），
    // 只按地址去重时「排行榜先预热过」会把作者网格那次判成重复而跳过——
    // 进作者页仍逐张二次解码。两者是缓存里的两条不同条目，必须各预热一次。
    final k = prefetchDedupeKey(u, decodeWidth);
    if (!seen.add(k)) continue;
    keys.add(k);
    urls.add(u);
    headers[u] = it.headers;
  }
  if (urls.isEmpty) return 0;
  ThumbPrefetch.instance.run(
    urls,
    limit: urls.length,
    keyOf: (u) => prefetchDedupeKey(u, decodeWidth),
    provider: (u) => thumbImageProvider(
      u,
      decodeWidth: decodeWidth,
      headers: headers[u] ?? const <String, String>{},
      cacheManager: DiziCache.manager,
    ),
  );
  return urls.length;
}

/// 预热去重键：**地址 + 解码宽度**。
///
/// 解码宽度是缓存条目的组成部分（`ResizeImage` 把目标宽度算进缓存键），
/// 它与地址共同决定「这次预热会不会让卡片直接命中」。只看地址时，同一张
/// 图片在 42dp 处预热成功，会让 58dp 处那次判成重复跳过——正好是用户看到的
/// 「排行榜里先看过头像，进作者页还是逐张跳图」。
///
/// 宽度非正（不裁切，直接按原图）时只用地址，与 `thumbImageProvider` 的
/// 「decodeWidth <= 0 不包 ResizeImage」同一口径。
String prefetchDedupeKey(String url, int decodeWidth) =>
    decodeWidth <= 0 ? url : "$url|w=$decodeWidth";

/// 列表（非网格）首屏需要预热的行数。
///
/// 排行榜这类 `ListTile` 列表按固定行高估算：默认预热 2 屏、上限 [maxItems] 行。
/// [rowExtent] 取一行（含分隔线）的实际逻辑高度，**必须由调用方给出**：
/// 0.9.289 之前它有一个 72 的默认值，而排行榜实测行步进是 68（67 + 1dp 分隔线），
/// 多算约 7% —— 预热了屏幕外的最后一行。一个“看起来合理”的默认值就是
/// 第二份几何，调用方不写也能编过。
int firstScreenRowCount({
  required double viewportHeight,
  required double rowExtent,
  int screens = 2,
  int maxItems = 12,
}) {
  // 同上的有限性守卫：`NaN <= 0` 为 false，裸判 `<= 0` 拦不住。
  if (maxItems <= 0) return 0;
  final vh = finiteOr(viewportHeight, 0);
  final re = finiteOr(rowExtent, 0);
  if (vh <= 0 || re <= 0) return 0;
  final h = vh * (screens < 1 ? 1 : screens);
  final n = ceilDim(h / re, fallback: 1);
  if (n < 1) return 1;
  return n > maxItems ? maxItems : n;
}

/// 预热统计（诊断信息页读取）。
class ThumbPrefetchStats {
  int requested = 0;
  int loaded = 0;
  int failed = 0;
  int skipped = 0;

  /// 本轮预取的在途并发峰值（诊断用）。
  int peakActive = 0;

  /// 排队等待的峰值（诊断用）。
  int peakWaiting = 0;
  DateTime? lastRun;

  int get pending => requested - loaded - failed;

  String get lastRunText {
    final t = lastRun;
    if (t == null) return '尚未预热';
    return clockHms(t);
  }
}

/// 全局预热器：只有一个实例，多页共用去重表与统计。
class ThumbPrefetch extends ChangeNotifier {
  ThumbPrefetch({
    this.maxConcurrent = 6,
    this.scrollMaxConcurrent = 4,
    this.seenLimit = 600,
  })  : assert(maxConcurrent > 0),
        assert(scrollMaxConcurrent > 0),
        assert(seenLimit > 0);

  static final ThumbPrefetch instance = ThumbPrefetch();

  final int maxConcurrent;

  /// 滚动/惯性期间的并发上限（停下后恢复 [maxConcurrent]）。
  /// owner 2026-11-20：iOS 大量读取时排队过重，4/2 提到 6/4；服务端
  /// 缩图缓存命中后单张很轻，提高并发主要是降低排队而非加压。
  final int scrollMaxConcurrent;
  final int seenLimit;

  final ThumbPrefetchStats stats = ThumbPrefetchStats();
  final Set<String> _seen = <String>{};
  final Queue<String> _seenOrder = Queue<String>();

  /// 已登记但尚未跑完（排队/在途）的 URL。淘汰时不能把它们踢出
  /// 去重表，否则同一张图会被再次预热、重复解码。
  final Set<String> _pending = <String>{};
  late final DecodeBudget budget = DecodeBudget(
    limit: maxConcurrent,
    scrollLimit: scrollMaxConcurrent,
  );
  int _active = 0;

  /// 正在预热的张数（诊断用）。
  int get active => _active;

  bool get busy => _active > 0;

  /// 当前是否处于滚动收紧状态（诊断/单测用）。
  bool get scrolling => budget.scrolling;

  /// 当前实际生效的并发上限。
  int get effectiveLimit => budget.effectiveLimit;

  /// 由 [ScrollDecodeScope] 上报滚动状态。
  void setScrolling(bool value) => budget.setScrolling(value);

  /// 清掉去重表与统计（仅内存，用于诊断页手动重置）。
  void reset() {
    _seen.clear();
    _seenOrder.clear();
    stats
      ..requested = 0
      ..loaded = 0
      ..failed = 0
      ..skipped = 0
      ..peakActive = 0
      ..peakWaiting = 0
      ..lastRun = null;
    notifyListeners();
  }

  /// 按显示尺寸预取图片。[provider] 需与卡片实际使用的 provider 同为
  /// `CachedNetworkImageProvider` + 同宽度 `ResizeImage`，否则缓存键不匹配。
  /// [keyOf] 是去重键（默认就是地址）。同一地址在不同解码宽度下是两条
  /// 缓存条目，调用方（`prefetchThumbItems`）必须把宽度编进键里；不给时
  /// 行为与旧版一致。
  Future<int> run(
    Iterable<String> urls, {
    required ImageProvider Function(String url) provider,
    int limit = 24,
    String Function(String url)? keyOf,
  }) {
    return runWith(
      urls,
      limit: limit,
      keyOf: keyOf,
      fetch: (u) => loadImage(provider(u)),
    );
  }

  /// 实际预热入口（把「取图」注入进来，便于单测）。
  Future<int> runWith(
    Iterable<String> urls, {
    required Future<bool> Function(String url) fetch,
    int limit = 24,
    String Function(String url)? keyOf,
  }) async {
    if (limit <= 0) return 0;
    final todo = <String>[];
    for (final raw in urls) {
      final u = raw.trim();
      if (u.isEmpty) continue;
      if (!_mark(keyOf == null ? u : keyOf(u))) {
        stats.skipped++;
        continue;
      }
      todo.add(u);
      if (todo.length >= limit) break;
    }
    if (todo.isEmpty) return 0;
    stats.requested += todo.length;
    stats.lastRun = DateTime.now();
    notifyListeners();

    Future<void> one(String url) async {
      if (budget.waiting > stats.peakWaiting) {
        stats.peakWaiting = budget.waiting;
      }
      _active++;
      if (_active > stats.peakActive) stats.peakActive = _active;
      var ok = false;
      try {
        ok = await fetch(url);
      } catch (_) {
        ok = false;
      } finally {
        _active--;
        _pending.remove(url);
      }
      if (ok) {
        stats.loaded++;
      } else {
        stats.failed++;
        // 失败不留在去重表里，下次进页面还能再试。
        _forget(url);
      }
    }

    // 并发由 [budget] 统一把关：滚动期间自动收紧，不打断在途请求。
    final pending = <Future<void>>[];
    for (final url in todo) {
      if (budget.waiting > stats.peakWaiting) {
        stats.peakWaiting = budget.waiting;
      }
      pending.add(budget.run(() => one(url)));
    }
    await Future.wait(pending);
    // 解码并发峰值上报给本地诊断日志（不联网）。
    PerfDiagnostics.instance.recordDecode(
      active: stats.peakActive,
      waiting: stats.peakWaiting,
      limit: effectiveLimit,
    );
    notifyListeners();
    return todo.length;
  }

  /// 标记为已预热；返回 false 表示重复（已在表里或正在预热）。
  bool _mark(String url) {
    if (!_seen.add(url)) return false;
    _seenOrder.add(url);
    _pending.add(url);
    _evictOverflow();
    return true;
  }

  /// 去重表超限时淘汰最旧的**已完成**项；排队/在途项即使最旧也保留，
  /// 避免被再次入队造成重复请求与重复解码。
  void _evictOverflow() {
    while (_seenOrder.length > seenLimit) {
      String? victim;
      for (final candidate in _seenOrder) {
        if (!_pending.contains(candidate)) {
          victim = candidate;
          break;
        }
      }
      if (victim == null) return; // 全都在途，允许短暂超出上限
      _seenOrder.remove(victim);
      _seen.remove(victim);
    }
  }

  void _forget(String url) {
    if (_seen.remove(url)) _seenOrder.remove(url);
  }
}

/// 把 `ImageProvider` 解析到图片缓存里，返回是否成功。
///
/// 不用 `precacheImage` 是为了不依赖 `BuildContext`（页面 dispose 后
/// 仍可能有一次在途预热），失败也不抛异常。
Future<bool> loadImage(ImageProvider provider) {
  final stream = provider.resolve(ImageConfiguration.empty);
  final done = Completer<bool>();
  late ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, sync) {
      stream.removeListener(listener);
      if (!done.isCompleted) done.complete(true);
    },
    onError: (e, st) {
      stream.removeListener(listener);
      if (!done.isCompleted) done.complete(false);
    },
  );
  stream.addListener(listener);
  return done.future;
}
