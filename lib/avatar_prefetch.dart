/// 作者头像首屏预热（**唯一实现**）。
///
/// 为什么要有这个文件（0.9.289 · 第六十六批）：
///
/// 「空路径排掉 → `cfg.mediaUrl` → `w=` → 按显示尺寸算解码宽度 → 带该库的
/// 鉴权头 → 交给 `prefetchThumbItems`」这一段，在 `main.dart` 里有两份：
///
/// ```
/// _RankPageState._prefetchRankAvatars   avatar 键 + 榜单筛选后的行库
/// _AuthorGridPageState._prefetchAvatars av 键 + 每行自带 _lib
/// ```
///
/// 两份「各自都算对了」，所以不报错也没有第二份实现可对比；但空路径的排法
/// （`cfg.mediaUrl('')` 返回的是 base 本身）、`w=` 的宽度、解码宽度公式都是
/// 同一个判定。任一处改成「多预热一行」或「按 200 解码」，同一张头像在两个
/// 列表里就有两个缓存键——首屏白拉一次，进另一个列表再解码一次。
///
/// 这里只收「一张头像怎么变成一次预热请求」；**预热多少张**由调用方按自己
/// 的列表/网格几何算（排行榜按行数与行高，作者网格按 `LibGridSpec`）。
library;

import 'author_grid.dart' show avatarDecodeWidth;
import 'media_resize.dart';
import 'thumb_prefetch.dart';

/// 一张待预热的头像：媒体路径 + 它所属的库（决定鉴权与地址前缀）。
typedef AvatarPrefetchItem = ({String path, String lib});

/// 把一批头像解析成预热请求（纯逻辑：不排队、不联网，便于单测）。
///
/// 顺序与语义：
///  1. 空路径（含纯空白）**先排掉**——`cfg.mediaUrl('')` 返回的是服务器根
///     地址而不是空串，不去就会把 `/` 当图片请求一次；
///  2. 按完整请求（地址 + 鉴权头）去重——**先于** [limit] 截断：同一位作者
///     在一批结果里出现两次时，「去重后不足 limit 张」不能靠后面的项补位
///     之外再多算一张。此前这里只截断不去重，`prefetchThumbItems` 再去重，
///     于是「预热了 n 张」的返回值比计划数少，调用方按返回值对账时会误判
///     为部分失败；
///  3. 再按 [limit] 截断（limit 指的是「最多预热几张非空头像」）；
///  4. 地址加 `w=`（`media_resize.kAvatarImageWidth`，与头像控件同值）；
///  5. 鉴权头随图走，由 [headersOf] 给出。
List<ThumbPrefetchItem> avatarPrefetchRequests(
  Iterable<AvatarPrefetchItem> items, {
  required int limit,
  required String Function(String path, String lib) urlOf,
  required Map<String, String> Function(String lib) headersOf,
}) {
  if (limit <= 0) return const <ThumbPrefetchItem>[];
  final out = <ThumbPrefetchItem>[];
  // 去重键与 `prefetchThumbItems` 同口径：地址 + 鉴权头。预热器自己的去重
  // 只认地址，鉴权头不同（跨连接同路径）会被它当成同一张、留下第一份头。
  final seen = <String>{};
  for (final it in items) {
    if (out.length >= limit) break;
    final path = it.path.trim();
    if (path.isEmpty) continue;
    final url = withImageWidth(urlOf(path, it.lib), kAvatarImageWidth);
    final headers = headersOf(it.lib);
    if (!seen.add(avatarRequestKey(url: url, headers: headers))) continue;
    out.add((url: url, headers: headers));
  }
  return out;
}

/// 预热请求的去重键：地址 + 排序后的鉴权头。
///
/// 只按地址去重时，两个连接上同一路径的图会被合成一次请求、带上前者的
/// 鉴权头 —— 后者那台机器看到的是 401，预热等于没做。键里带鉴权头后，
/// 两张图各预热一次，各自命中自己的缓存条目（`CachedNetworkImageProvider`
/// 的缓存键含头）。
String avatarRequestKey({
  required String url,
  required Map<String, String> headers,
}) {
  if (headers.isEmpty) return url;
  final keys = headers.keys.toList()..sort();
  final b = StringBuffer(url);
  for (final k in keys) {
    b
      ..write("|")
      ..write(k)
      ..write("=")
      ..write(headers[k]);
  }
  return b.toString();
}

/// 预热一批作者头像，返回实际入队张数。
///
/// - [limit]：最多预热几张，由调用方的几何算出来；
/// - [displaySize]：头像控件的逻辑边长（`AuthorAvatar.rankSize` / `gridSize`）；
/// - [devicePixelRatio]：与卡片渲染同一个值；
/// - [urlOf] / [headersOf]：地址与鉴权头的解析入口，必须与头像控件用的是
///   同一套（页面上是全局 `cfg.mediaUrl` / `cfg.headersFor`，基础库页是
///   页面注入的绑定表）。这里只注入、不自己拼 base。
int prefetchAvatarItems(
  Iterable<AvatarPrefetchItem> items, {
  required int limit,
  required double displaySize,
  required double devicePixelRatio,
  required String Function(String path, String lib) urlOf,
  required Map<String, String> Function(String lib) headersOf,
}) {
  final requests = avatarPrefetchRequests(
    items,
    limit: limit,
    urlOf: urlOf,
    headersOf: headersOf,
  );
  if (requests.isEmpty) return 0;
  final px = avatarDecodeWidth(
    displaySize: displaySize,
    devicePixelRatio: devicePixelRatio,
  );
  return prefetchThumbItems(
    requests,
    limit: requests.length,
    decodeWidth: px,
  );
}
