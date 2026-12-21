import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_drag.dart';

void main() {
  const stage = ValueKey('stage');
  const page = ValueKey('page');

  Future<BuildContext> mountStage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(key: stage),
    ));
    return tester.element(find.byKey(stage));
  }

  testWidgets('预览连续位移时复用已绘制的页面', (tester) async {
    final context = await mountStage(tester);
    var paints = 0;
    final preview = AuthorDragPreview(
      context,
      CustomPaint(painter: _PaintCounter(() => paints++)),
    );
    preview.drag.progress = .2;
    await tester.pump();
    expect(paints, greaterThan(0));
    final first = paints;
    preview.drag.progress = .6;
    await tester.pump();
    expect(paints, first);
    preview.cancel();
    await tester.pump();
  });

  testWidgets('拖动预览不入栈，回弹后舞台仍是当前路由', (tester) async {
    final context = await mountStage(tester);
    final preview = AuthorDragPreview(context, const Scaffold(key: page));
    preview.drag.progress = .2;
    await tester.pump();
    final width = tester.getSize(find.byKey(stage)).width;
    expect(tester.getTopLeft(find.byKey(page)).dx, closeTo(.8 * width, .01));
    expect(Navigator.canPop(context), isFalse);

    final closing = preview.drag.settleTo(0, opening: false);
    await tester.pumpAndSettle();
    await closing;
    preview.cancel();
    await tester.pump();
    expect(find.byKey(page), findsNothing);
    expect(ModalRoute.of(context)!.isCurrent, isTrue);
  });

  testWidgets('确认后沿用同一页面和位移，边缘连续右拖可收回', (tester) async {
    final context = await mountStage(tester);
    final preview = AuthorDragPreview(context, const Scaffold(key: page));
    preview.drag.progress = .4;
    await tester.pump();
    final target = find.byKey(page);
    final state = tester.state(target);
    final offset = tester.getTopLeft(target);
    final popped = preview.open(context);
    await tester.pump();
    expect(tester.state(target), same(state));
    expect(tester.getTopLeft(target), offset);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(target).dx, 0);
    expect(Navigator.canPop(context), isTrue);

    final width = tester.getSize(target).width;
    final finger = await tester.startGesture(const Offset(8, 200));
    await finger.moveBy(const Offset(40, 0));
    await finger.moveBy(Offset(width * .15, 0));
    await tester.pump();
    final first = tester.getTopLeft(target).dx;
    expect(first, greaterThan(0));
    await finger.moveBy(Offset(width * .25, 0));
    await tester.pump();
    expect(tester.getTopLeft(target).dx, greaterThan(first));
    await finger.up();
    await tester.pumpAndSettle();
    expect(target, findsNothing);
    await popped;
    expect(ModalRoute.of(context)!.isCurrent, isTrue);
  });
}

class _PaintCounter extends CustomPainter {
  _PaintCounter(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_PaintCounter oldDelegate) => false;
}
