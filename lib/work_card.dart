import 'card_metrics.dart';
import 'cover_cache.dart';
import 'decode_plan.dart';
import 'grid_spec.dart';
import 'media_resize.dart';
import 'text_numerals.dart';
import 'watch_progress.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// 全站唯一的工作（作品）卡片样式。
///
/// 规则（owner 定稿）：
///  - 封面铺满，圆角统一 10
///  - 标题最多 2 行，类型紧跟标题，二者都叠在封面上，不额外占位
///  - 底部半透明渐变保证可读性
///  - 时长 / 张数 / 已完成 / 进度统一画在这一处
///
/// 所有页面（作者主页、作品页、收藏夹、搜索、基础库）都必须用这个组件，
/// 不允许各自再写一套卡片。
class WorkCard extends StatefulWidget {
  /// 作品卡圆角：数字在 `card_metrics.kWorkCardRadius`（与库卡片 12 不同，
  /// 作品卡更密、圆角更小，单独立名的独立决定）。
  static const double radius = kWorkCardRadius;

  /// 卡片宽高比：唯一数字在 `grid_spec.kWorkGrid.aspectRatio`
  /// （页面 delegate 与首屏预热都从那里读）。
  static double get aspect => kWorkGrid.aspectRatio;

  final String title;
  final String typeLabel;
  final String coverUrl;
  final Iterable<String> alternateUrls;
  final Map<String, String> headers;
  final VoidCallback? onTap;
  /// 右下角：时长 / 图片张数。
  final String? badge;
  /// 关注的库/作品 id：传入后卡片内的进度角标与进度条
  /// 只在 `WatchProgressStore.revision` 变化时局部重建，不重建整卡。
  final String? watchLib;
  final String? watchId;

  const WorkCard({
    super.key,
    required this.title,
    required this.typeLabel,
    required this.coverUrl,
    this.alternateUrls = const [],
    this.headers = const {},
    this.onTap,
    this.badge,
    this.watchLib,
    this.watchId,
  });

  @override
  State<WorkCard> createState() => _WorkCardState();
}

List<String> workCardImageUrls(Iterable<String> urls) => <String>{
  for (final url in urls)
    if (url.isNotEmpty) ...[
      withImageWidth(url, kWorkImageWidth),
      originalPictureUrl(url),
    ],
}.toList(growable: false);

class _WorkCardState extends State<WorkCard> {
  /// 桌面端悬停描边（0.9.70）：改用 ValueNotifier 只驱动描边这一层。
  ///
  /// 旧实现是 `setState`，鼠标划过网格时每张被扫到的卡片都会重建整个
  /// 封面子树（CachedNetworkImage / ClipRRect / 标题渐变），滚动中频繁
  /// enter/exit 就成了桌面端掉帧的一个来源。现在悬停切换不再重建卡片。
  final ValueNotifier<bool> _hover = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final scheme = Theme.of(context).colorScheme;
    final missing = ColoredBox(
      key: const ValueKey('work-cover-missing'),
      color: scheme.surfaceContainerHighest,
      child: Center(child: Icon(Icons.broken_image_outlined,
          color: scheme.onSurfaceVariant)),
    );
    final primary = workCardImageUrls([w.coverUrl]);
    late final remaining = workCardImageUrls(w.alternateUrls)
        .where((url) => !primary.contains(url)).toList();
    Widget image(int index) {
      final next = index - primary.length;
      if (next >= 0 && next >= remaining.length) return missing;
      final url = next < 0 ? primary[index] : remaining[next];
      return CachedNetworkImage(
        cacheManager: DiziCache.manager,
        imageUrl: url,
        placeholder: (_, __) => ColoredBox(color: scheme.surfaceContainerHighest),
        httpHeaders: w.headers,
        memCacheWidth: workCardDecodeWidth(MediaQuery.devicePixelRatioOf(context)),
        fit: BoxFit.cover,
        fadeInDuration: Duration.zero,
        errorWidget: (_, __, ___) => image(index + 1),
      );
    }
    // 不要在这里套 RepaintBoundary：卡片被顶部栏部分遮住时，悬停触发的
    // 局部重绘只会重画可见区域，露出的那一段没有像素缓存，表现就是整卡
    // 重新出现、被遮住的部分一片空白。
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _hover.value = true,
      onExit: (_) => _hover.value = false,
      child: InkWell(
      onTap: w.onTap,
      borderRadius: BorderRadius.circular(WorkCard.radius),
      // 悬停只做外圈描边，不铺色，避免盖住底部标题/类型。
      hoverColor: Colors.transparent,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WorkCard.radius),
        child: Stack(fit: StackFit.expand, children: [
          image(0),
          // 标题 + 类型：压在封面底部
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 18, 6, 5),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xB3000000)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      w.title.trim().isEmpty ? '未命名' : w.title.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.25,
                          color: Colors.white,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      w.typeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 9.5,
                          color: Colors.white.withValues(alpha: 0.85)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (w.badge != null && w.badge!.isNotEmpty)
            Positioned(
              right: 4,
              bottom: 4,
              // L14：角标是时长读数（`3:07`），每秒/每档都在变；比例字形下
              // 1 比 0 窄，同一张卡切换作品时右对齐的角标会左右横跳。
              child: Text(w.badge!,
                  style: const TextStyle(
                      fontSize: 10,
                      color: Colors.white70,
                      fontFeatures: kTabularNumerals)),
            ),
          // G10：进度角标/进度条单独监听观看记录，只重建这一小块。
          if (w.watchId != null && w.watchId!.isNotEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: _WatchProgressLayer(
                  lib: w.watchLib ?? '',
                  id: w.watchId!,
                ),
              ),
            ),
          // 桌面端悬停指示：只画一圈描边，不覆盖信息区。
          // 描边由 ValueNotifier 局部驱动，悬停切换不触发整卡重建。
          ValueListenableBuilder<bool>(
            valueListenable: _hover,
            builder: (_, hover, __) => hover
                ? Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: const ValueKey('work-card-hover'),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(WorkCard.radius),
                          border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 2),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ]),
      ),
      ),
    );
  }
}

/// 卡片内的观看进度层：只监听**这条作品**的变更通知。
///
/// 0.9.71：旧实现监听全局 `revision`，播放中每 3 秒一次 `record()` 会让
/// 网格里所有卡片（包括没有观看记录的）重建进度层；现在按作品 id 取
/// 各自的 [WatchProgressStore.listenable]，互不影响。
class _WatchProgressLayer extends StatelessWidget {
  final String lib;
  final String id;

  const _WatchProgressLayer({required this.lib, required this.id});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: WatchProgressStore.listenable(lib, id),
      builder: (context, _) {
        final wp = WatchProgressStore.of(lib, id);
        final done = wp?.done ?? false;
        final progress = (wp != null && !wp.done) ? wp.fraction : 0.0;
        if (!done && progress <= 0.01) return const SizedBox.shrink();
        return Stack(fit: StackFit.expand, children: [
          if (done)
            Positioned(
              left: 4,
              top: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(4)),
                child: const Text('已看完',
                    style: TextStyle(
                        fontSize: 10,
                        color: Colors.white,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          if (progress > 0.01)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SizedBox(
                height: 2,
                child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.black26,
                    minHeight: 2),
              ),
            ),
        ]);
      },
    );
  }
}
