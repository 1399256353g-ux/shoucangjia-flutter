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
}
