import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/player_controls.dart';

void main() {
  testWidgets('锁定时单击只切换控件且不穿透到舞台', (tester) async {
    var taps = 0;
    var stageEvents = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Listener(onPointerDown: (_) => stageEvents++),
          LockedStageControls(onTap: () => taps++),
        ]),
      ),
    ));

    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(taps, 1);
    expect(stageEvents, 0);

    await tester.dragFrom(const Offset(100, 580), const Offset(300, 0));
    await tester.pump();
    expect(taps, 1);
    expect(stageEvents, 0);
  });
}
