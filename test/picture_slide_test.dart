import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/picture_slide.dart';
import 'package:shoucangjia/swipe_physics.dart';

void main() {
  test('慢拖按距离，轻扫按速度，逆向松手不误翻', () {
    expect(PictureSlide.target(.08, 0, 1), 0);
    expect(PictureSlide.target(.20, 0, 1), 1);
    expect(PictureSlide.target(-.05, 450, -1), -1);
    expect(PictureSlide.target(.04, 450, 1), 0);
  });

  testWidgets('跟手移动四分之一页，两图连续，松手在视频翻页时长内吸附', (t) async {
    final offset = AnimationController(
      vsync: t, lowerBound: -1, upperBound: 1, value: 0,
    );
    addTearDown(offset.dispose);
    await t.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: PictureSlide(
        position: offset, index: 1, count: 3,
        picture: (i) => SizedBox(key: ValueKey('p$i')),
      ),
    ));
    Finder page(int i) => find.byKey(ValueKey('p$i'));
    final width = t.getSize(page(1)).width;
    offset.value = .25;
    await t.pump();
    expect(t.getTopLeft(page(1)).dx, -width * .25);
    expect(t.getTopLeft(page(2)).dx, width * .75);
    offset.animateTo(1, duration: pageTurnDuration, curve: pageTurnCurve);
    await t.pump();
    await t.pump(pageTurnDuration ~/ 2);
    expect(t.getTopLeft(page(2)).dx, inExclusiveRange(0, width * .75));
    await t.pump(pageTurnDuration ~/ 2);
    expect(t.getTopLeft(page(2)).dx, 0);
    offset.value = -.1;
    await t.pump();
    expect(page(0), findsOneWidget);
    expect(page(2), findsNothing);
    offset.value = 0;
    await t.pump();
    expect(page(0), findsNothing);
  });
}
