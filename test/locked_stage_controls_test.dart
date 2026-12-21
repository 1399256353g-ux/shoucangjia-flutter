import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/player_controls.dart';

void main() {
  testWidgets('锁定后单击切换，拖动不透传，解锁键独立命中', (tester) async {
    var visible = false;
    var stageEvents = 0;
    var unlocks = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, update) {
          return Stack(fit: StackFit.expand, children: [
            Listener(onPointerDown: (_) => stageEvents++),
            LockedStageControls(
              visible: visible,
              onTap: () => update(() => visible = !visible),
              onUnlock: () => unlocks++,
            ),
          ]);
        }),
      ),
    ));

    final button = find.byKey(const ValueKey('taskbar-lock'));
    expect(button, findsNothing);
    await tester.dragFrom(const Offset(100, 580), const Offset(300, 0));
    await tester.dragFrom(const Offset(400, 300), const Offset(0, -150));
    await tester.pump();
    expect(button, findsNothing);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(tester.getSize(button), const Size(46, kStageToolbarRowHeight));
    expect(tester.getBottomLeft(button), const Offset(12, 594));
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(button, findsNothing);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(unlocks, 1);
    expect(visible, isTrue);
    expect(stageEvents, 0);
  });
}
