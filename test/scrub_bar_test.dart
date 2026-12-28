import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/player_controls.dart';

void main() {
  testWidgets('从按钮横拖跨重建连续预览，取消不提交，点按与竖滑独立', (t) async {
    final ends = <bool>[];
    final positions = <double>[];
    var taps = 0;
    var pages = 0;
    var active = false;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (_, refresh) => Stack(children: [
        Positioned(
          key: const ValueKey('player-taskbar'),
          bottom: 0, left: 0, right: 0, height: 56,
          child: ProgressDrag(
            hold: () {}, release: () {},
            start: (p) {
              positions.add(p.dx);
              refresh(() => active = true);
            },
            move: (p) => positions.add(p.dx),
            finish: (commit) {
              ends.add(commit);
              refresh(() => active = false);
            },
            onPageDrag: (_, __) => pages++,
            child: IgnorePointer(
              ignoring: active,
              child: TextButton(onPressed: () => taps++, child: const Text('1')),
            ),
          ),
        ),
      ]),
    ))));
    final center = t.getCenter(find.byType(TextButton));
    for (final commit in [true, false]) {
      final gesture = await t.startGesture(center);
      await gesture.moveBy(const Offset(60, 0));
      await t.pump();
      expect(active, isTrue);
      await gesture.moveBy(const Offset(80, -5));
      await t.pump();
      expect(positions.last, center.dx + 140);
      if (commit) {
        await gesture.up();
      } else {
        await gesture.cancel();
      }
      await t.pumpAndSettle();
    }
    expect(ends, [true, false]);
    expect(taps, 0);
    expect(pages, 0);
    await t.tapAt(center);
    await t.dragFrom(center, const Offset(0, -120));
    await t.pumpAndSettle();
    expect(taps, 1);
    expect(pages, 1);
    expect(ends, [true, false]);
  });


  testWidgets('拖动气泡随进度更新并在轨道两端夹紧', (tester) async {
    final fraction = ValueNotifier(0.25);
    await tester.pumpWidget(MaterialApp(home: Center(
      child: SizedBox(width: 400, child: ScrubBar(
        active: true, visible: true, fraction: fraction, labelFor: (_) => '01',
      )),
    )));
    final bubble = find.byType(ScrubBubble);
    final track = tester.getRect(find.byType(ScrubBar));
    for (final f in [0.25, 0.75, 0.0, 1.0]) {
      fraction.value = f;
      await tester.pump();
      final rect = tester.getRect(bubble);
      expect(rect.left, greaterThanOrEqualTo(track.left));
      expect(rect.right, lessThanOrEqualTo(track.right));
      if (f > 0 && f < 1) expect(rect.center.dx, track.left + 400 * f);
    }
  });

  group('呼出式进度条几何', () {
    test('滑块按比例落在轨道内', () {
      expect(scrubKnobX(trackWidth: 100, fraction: 0.5), 50);
      expect(scrubKnobX(trackWidth: 300, fraction: 0.25), 75);
    });

    test('两端夹住半径，半个圆不出界', () {
      final r = kScrubKnobRadius;
      expect(scrubKnobX(trackWidth: 400, fraction: 0), r);
      expect(scrubKnobX(trackWidth: 400, fraction: 1), 400 - r);
    });

    test('越界比例被夹紧，不会画出轨道', () {
      expect(scrubKnobX(trackWidth: 400, fraction: -3), kScrubKnobRadius);
      expect(scrubKnobX(trackWidth: 400, fraction: 9), 400 - kScrubKnobRadius);
    });

    test('宽度非法时退化，不崩', () {
      expect(scrubKnobX(trackWidth: 0, fraction: 0.5), 0);
      expect(scrubKnobX(trackWidth: -10, fraction: 0.5), 0);
    });

    test('细条比放大态更细，且贴合任务栏上缘的高度常量', () {
      expect(kScrubThinHeight, lessThan(kScrubActiveHeight));
      expect(kScrubThinHeight, lessThanOrEqualTo(3));
      expect(kScrubThinHoldMs, greaterThanOrEqualTo(2000));
    });
  });
}
