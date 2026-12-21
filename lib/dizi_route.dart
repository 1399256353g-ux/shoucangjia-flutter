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
class DiziRoute<T> extends MaterialPageRoute<T> {
  DiziRoute({required super.builder, super.settings});

  // 非播放页面的推入/返回动画：原先沿用 MaterialPageRoute 的 300ms，
  // 整屏横滑看起来拖沓（owner 2026-12-21）。缩短并改用缓出曲线，
  // 只影响转场时长/手感，不改变跟手右拉返回逻辑。
  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  bool _tracking = false;

  Future<void> _finish(double velocity, {bool cancel = false}) async {
    if (!_tracking) return;
    _tracking = false;
    final motion = controller!;
    if (!cancel && (velocity > 700 || (velocity > -700 && motion.value < .68))) {
      await navigator!.maybePop();
    }
    if (isCurrent) motion.forward();
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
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
            .animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic)),
        child: child,
      ),
    );
  }
}
