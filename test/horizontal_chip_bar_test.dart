import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/horizontal_chip_bar.dart';

void main() {
  testWidgets('横向筛选可拖动且没有滚动滑块', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HorizontalChipBar(
          children: List.generate(20, (i) => SizedBox(width: 100, child: Text('$i'))),
        ),
      ),
    ));
    final bar = find.byType(HorizontalChipBar);
    await tester.drag(bar, const Offset(-240, 0));
    await tester.pump();
    expect(find.descendant(of: bar, matching: find.byType(Scrollbar)), findsNothing);
    final scroll = tester.state<ScrollableState>(
        find.descendant(of: bar, matching: find.byType(Scrollable)));
    expect(scroll.position.pixels, greaterThan(0));
    await tester.pumpAndSettle();
  });
}
