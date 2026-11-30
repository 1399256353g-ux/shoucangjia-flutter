import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/app_settings.dart';
import 'package:shoucangjia/main.dart';

import 'source_lf_normalize_helper.dart';

void main() {
  setUp(() => AppSettings.resetDefaults());

  final fId = LogicalKeyboardKey.keyF.keyId;

  testWidgets('按到被占用的组合：弹窗不关闭，显示占用方，绑定不变', (tester) async {
    AppSettings.bindCombo(PlayerAction.fullscreen, KeyCombo(fId));
    final before = Map<PlayerAction, KeyCombo>.of(AppSettings.keyBindings);

    await tester.pumpWidget(const MaterialApp(home: KeyBindingsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text(actionLabels[PlayerAction.mute]!));
    await tester.pumpAndSettle();
    expect(find.textContaining('请按下要绑定的按键'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();

    expect(find.textContaining('已占用此键'), findsOneWidget);
    expect(
        AppSettings.keyBindings[PlayerAction.mute], before[PlayerAction.mute]);
    expect(AppSettings.keyBindings[PlayerAction.fullscreen], KeyCombo(fId));
    expect(AppSettings.keyBindings.values.toSet().length,
        PlayerAction.values.length);
  });

  testWidgets('确认替换：走同一条写路径，互换后仍一一对应', (tester) async {
    AppSettings.bindCombo(PlayerAction.fullscreen, KeyCombo(fId));
    final muteOld = AppSettings.keyBindings[PlayerAction.mute];

    await tester.pumpWidget(const MaterialApp(home: KeyBindingsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text(actionLabels[PlayerAction.mute]!));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('替换「'));
    await tester.pumpAndSettle();

    expect(AppSettings.keyBindings[PlayerAction.mute], KeyCombo(fId));
    expect(AppSettings.actionForCombo(fId, 0), PlayerAction.mute);
    if (muteOld != null && muteOld.isBound) {
      expect(AppSettings.keyBindings[PlayerAction.fullscreen], muteOld);
    }
    expect(AppSettings.keyBindings.values.toSet().length,
        PlayerAction.values.length);
    expect(find.textContaining('已占用此键'), findsNothing);
  });

  testWidgets('没冲突的组合：照旧直接关闭并绑定', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: KeyBindingsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text(actionLabels[PlayerAction.mute]!));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.textContaining('请按下要绑定的按键'), findsNothing);
    expect(find.textContaining('已占用此键'), findsNothing);
    expect(AppSettings.keyBindings[PlayerAction.mute],
        KeyCombo(fId, KeyCombo.modCtrl));
  });

  testWidgets('换一个不冲突的键后，之前的冲突提示被清掉', (tester) async {
    AppSettings.bindCombo(PlayerAction.fullscreen, KeyCombo(fId));

    await tester.pumpWidget(const MaterialApp(home: KeyBindingsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text(actionLabels[PlayerAction.mute]!));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    expect(find.textContaining('已占用此键'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
    await tester.pumpAndSettle();

    expect(find.textContaining('已占用此键'), findsNothing);
    expect(find.textContaining('请按下要绑定的按键'), findsNothing);
    expect(AppSettings.keyBindings[PlayerAction.mute]!.keyId,
        LogicalKeyboardKey.keyG.keyId);
  });

  test('源码契约：冲突判定只有 conflictOwner 一处，弹窗不自己改绑定表', () {
    final src = readSourceLF('lib/main.dart');
    final start = src.indexOf('class _KeyCaptureDialogState');
    expect(start, greaterThan(0));
    final body = src.substring(start);
    final end = body.indexOf('\nclass ');
    final cls = end > 0 ? body.substring(0, end) : body;

    expect(cls.contains('AppSettings.conflictOwner('), isTrue);
    expect(cls.contains('AppSettings.bindCombo('), isFalse);
    expect(cls.contains('keyBindings['), isFalse);
    expect(cls.contains('pop(_pendingConflictCombo)'), isTrue);
    expect(cls.contains('conflictOwner(widget.action, combo)'), isTrue);
  });
}
