import 'package:flutter/material.dart';

import 'swipe_physics.dart';

/// 位移用页宽为单位，向左为正。手势归舞台，图片层不再参加手势竞争。
class PictureSlide extends StatelessWidget {
  const PictureSlide({
    super.key,
    required this.position,
    required this.index,
    required this.count,
    required this.picture,
  });

  final Animation<double> position;
  final int index;
  final int count;
  final Widget Function(int) picture;

  static int target(double offset, double velocity, int step) {
    final landing = pageSwipeTarget(
      page: 1 + offset,
      fromPage: 1,
      velocity: -velocity,
      maxPage: 2,
    );
    return landing == 1 + step ? step : 0;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: position,
    builder: (_, __) {
      final offset = position.value;
      final other = index + offset.sign.toInt();
      Widget page(int i) => FractionalTranslation(
        key: ValueKey(i),
        translation: Offset(i - index - offset, 0),
        child: picture(i),
      );
      return Stack(fit: StackFit.expand, children: [
        page(index),
        if (other != index && other >= 0 && other < count) page(other),
      ]);
    },
  );
}
