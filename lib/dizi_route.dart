import 'dart:math' show sqrt;

import 'package:flutter/material.dart';

Rect? cardBounds(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

Rect playerBounds(Size size, Rect? origin, double open) {
  final screen = Offset.zero & size;
  return Rect.lerp(origin ?? Rect.fromCenter(
      center: screen.center, width: size.width * .6, height: size.height * .6),
      screen, open)!;
}

class PlayerRoute extends PageRouteBuilder<void> {
  final Rect? origin;

  PlayerRoute({required WidgetBuilder builder, this.origin})
      : super(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 160),
          reverseTransitionDuration: const Duration(milliseconds: 130),
          pageBuilder: (context, _, __) => builder(context),
        );

  bool get inTransition => controller!.isAnimating;

  // 反解二次缓出曲线，让缩小比例跟手，松手直接从当前位置返回。
  double get backProgress {
    final remaining = 1 - controller!.value;
    return remaining * remaining;
  }

  set backProgress(double progress) {
    controller!.value = 1 - sqrt(progress.clamp(0.0, .999));
  }

  void cancelBack() => controller!.forward();

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    // 上层路由的 secondaryAnimation 也会触发这里。保持 Transform 节点，
    // 全开时跳过卡片插值和尺寸除法，避免换父节点导致播放器重新挂载。
    if (animation.isCompleted) {
      return Transform.translate(offset: Offset.zero, child: child);
    }
    final size = MediaQuery.sizeOf(context);
    final rect = playerBounds(size, origin, 1 - backProgress);
    return Transform(
      transform: Matrix4.diagonal3Values(
          rect.width / size.width, rect.height / size.height, 1)
        ..setTranslationRaw(rect.left, rect.top, 0),
      child: child,
    );
  }
}

// Descendant horizontal controls enter the gesture arena first.
class DiziRoute<T> extends PageRouteBuilder<T> {
  DiziRoute({required WidgetBuilder builder, super.settings})
      : super(
          allowSnapshotting: false,
          transitionDuration: const Duration(milliseconds: 180),
          reverseTransitionDuration: const Duration(milliseconds: 150),
          pageBuilder: (context, _, __) => builder(context),
        );

  bool _tracking = false;

  Future<void> _finish(double velocity, {bool cancel = false}) async {
    if (!_tracking) return;
    _tracking = false;
    final motion = controller!;
    if (!cancel && (velocity > 700 || (velocity > -700 && motion.value < .68))) {
      await navigator!.maybePop();
    }
    if (isCurrent) motion.animateTo(1, curve: Curves.easeOut);
  }

  // ModalRoute caches buildPage. The slide listens directly to the route
  // animation, so pointer updates only move the composited page. Keeping
  // the route controller as the sole progress source also lets Navigator
  // expose the previous overlay entry on the first non-completed frame.
  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation) {
    final page = super.buildPage(context, animation, secondaryAnimation);
    // 窗口尺寸与主题只影响滑动外壳，不让它们使路由的页面缓存失效。
    return Builder(builder: (context) => _slide(context, animation, page));
  }

  Widget _slide(BuildContext context, Animation<double> animation, Widget page) {
    final width = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) {
        _tracking = isCurrent && !isFirst && animation.isCompleted;
      },
      onHorizontalDragUpdate: (d) {
        if (!_tracking) return;
        controller!.value = (animation.value - d.delta.dx / width)
            .clamp(.001, 1.0).toDouble();
      },
      onHorizontalDragCancel: () => _finish(0, cancel: true),
      onHorizontalDragEnd: (d) => _finish(d.primaryVelocity ?? 0),
      child: SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(animation),
        child: RepaintBoundary(
          child: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: page,
          ),
        ),
      ),
    );
  }
}
