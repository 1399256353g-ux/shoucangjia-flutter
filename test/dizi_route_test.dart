import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/dizi_route.dart';

void main() {
  test('卡片与屏幕端点可逆，播放完成后遮挡下层', () {
    const size = Size(400, 800);
    const card = Rect.fromLTWH(10, 20, 100, 150);
    expect(playerBounds(size, card, 0), card);
    expect(playerBounds(size, card, 1), Offset.zero & size);
    expect(playerBounds(size, card, .5).width, 250);
    final route = PlayerRoute(builder: (_) => const SizedBox());
    expect(route.opaque, isTrue);
    expect(route.transitionDuration.inMilliseconds, 160);
    expect(route.reverseTransitionDuration.inMilliseconds, 130);
  });

  testWidgets('播放器从卡片推入、跟手缩回和取消共用页面', (tester) async {
    const home = Key('under');
    const top = Key('player');
    const card = Rect.fromLTWH(24, 64, 120, 200);
    var builds = 0;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(key: home)));
    final size = tester.getSize(find.byKey(home));
    final route = PlayerRoute(
      origin: card,
      builder: (_) {
        builds++;
        return const Scaffold(key: top);
      },
    );
    Navigator.of(tester.element(find.byKey(home))).push(route);
    await tester.pump();
    // 路由推入首帧页面还在 Offstage，等一帧进入可见再取 State；
    // 这是 Flutter 路由的正常挂载时序，不是页面重建。
    await tester.pump(const Duration(milliseconds: 1));
    final state = tester.state(find.byKey(top));
    await tester.pumpAndSettle();
    final before = builds;
    route.backProgress = .25;
    await tester.pump();
    final expected = playerBounds(size, card, .75);
    expect(tester.getTopLeft(find.byKey(top)), expected.topLeft);
    expect(tester.getBottomRight(find.byKey(top)), expected.bottomRight);
    expect(find.byKey(home), findsOneWidget);
    route.cancelBack();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(top)), Offset.zero);
    expect(tester.state(find.byKey(top)), same(state));
    expect(builds, before);
    expect(find.byKey(home), findsNothing);
  });

  testWidgets('中部右拉返回，横向控件先消费', (tester) async {
    const home = Key('home');
    var moved = false;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(key: home)));
    Navigator.of(tester.element(find.byKey(home))).push(DiziRoute<void>(
      builder: (_) => Scaffold(body: Align(
        alignment: Alignment.topCenter,
        child: GestureDetector(
          onHorizontalDragUpdate: (_) => moved = true,
          behavior: HitTestBehavior.opaque,
          child: const SizedBox(width: 800, height: 100),
        ),
      )),
    ));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(200, 50), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(moved, isTrue);
    expect(find.byKey(home), findsNothing);
    await tester.dragFrom(const Offset(200, 300), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(home), findsOneWidget);
  });

  testWidgets('右拉按像素移动，首帧露出下层，取消后恢复且不重建页面', (tester) async {
    const home = Key('under');
    const top = Key('top');
    var builds = 0;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(key: home)));
    Navigator.of(tester.element(find.byKey(home))).push(DiziRoute<void>(
      builder: (_) {
        builds++;
        return const Scaffold(key: top);
      },
    ));
    await tester.pumpAndSettle();
    final before = builds;
    final drag = await tester.startGesture(const Offset(80, 300));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    await drag.moveBy(const Offset(100, 0));
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(top)).dx, closeTo(140, .01));
    expect(find.byKey(home), findsOneWidget);
    await drag.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(top)).dx, closeTo(190, .01));
    expect(builds, before);
    await drag.cancel();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(top)).dx, 0);
    expect(find.byKey(home), findsNothing);
  });
}
