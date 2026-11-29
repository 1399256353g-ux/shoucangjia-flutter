import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/app_settings.dart';

/// 0.9.399 第一百四十三批 · 项 1：组合键的**修饰键落位**。
///
/// 队列 P0 写着「按键绑定支持组合键（修饰键+主键，冲突检测与单键区分）」。
/// 前几批已经做完「修饰键+主键 的捕获、比较、互换」。剩下的缺口是**同一件事
/// 的另一半**：修饰键本身被当成主键写进绑定表之后，各层给了两个说法——
///
///  * 准入层说「非法」（\`bindComboError\` 拒绝）；
///  * 显示层却说「Ctrl+Ctrl」（\`m=2\` 被 `modsParts` 原样翻成 Ctrl）；
///  * 匹配层则永不命中（真实按键的主键位永远不是修饰键）。
///
/// 本批把「修饰键出现在主键位」收成一次**折算**（[AppSettings.foldModifierAsKey]），
/// 读入 / 匹配 / 显示都只走它，不再各写各的。
void main() {
  setUp(() => AppSettings.resetDefaults());

  group('foldModifierAsKey：修饰键落到主键位就折回掩码位', () {
    test('左右 Ctrl 都折成 Ctrl 位，主键位置空', () {
      for (final k in [
        LogicalKeyboardKey.controlLeft.keyId,
        LogicalKeyboardKey.controlRight.keyId,
        LogicalKeyboardKey.control.keyId,
      ]) {
        final f = AppSettings.foldModifierAsKey(k, 0);
        expect(f.keyId, 0, reason: '键码 $k 必须离开主键位');
        expect(f.mods, KeyCombo.modCtrl);
      }
    });

    test('Shift / Alt / Meta 同理', () {
      expect(AppSettings.foldModifierAsKey(
              LogicalKeyboardKey.shiftLeft.keyId, 0),
          (keyId: 0, mods: KeyCombo.modShift));
      expect(
          AppSettings.foldModifierAsKey(LogicalKeyboardKey.altRight.keyId, 0),
          (keyId: 0, mods: KeyCombo.modAlt));
      expect(
          AppSettings.foldModifierAsKey(LogicalKeyboardKey.metaLeft.keyId, 0),
          (keyId: 0, mods: KeyCombo.modMeta));
    });

    test('已有掩码并入，不是覆盖', () {
      // 「Ctrl + 左Shift」被错写成主键=左Shift、m=Ctrl → 折完是 Shift|Ctrl。
      final f = AppSettings.foldModifierAsKey(
          LogicalKeyboardKey.shiftLeft.keyId, KeyCombo.modCtrl);
      expect(f.keyId, 0);
      expect(f.mods, KeyCombo.modCtrl | KeyCombo.modShift);
    });

    test('普通键原样返回，掩码仍走归一', () {
      final f = AppSettings.foldModifierAsKey(
          LogicalKeyboardKey.keyF.keyId, 16 | KeyCombo.modAlt);
      expect(f.keyId, LogicalKeyboardKey.keyF.keyId);
      expect(f.mods, KeyCombo.modAlt);
    });

    test('两侧集合一致：准入拒绝的主键集合 == 折算认得的集合', () {
      // 这正是本批修的分叉：一个键在一处被拒、在另一处继续占用绑定。
      for (final k in LogicalKeyboardKey.knownLogicalKeys) {
        final rejected = AppSettings.isModifierKeyId(k.keyId);
        final folded = AppSettings.foldModifierAsKey(k.keyId, 0).keyId == 0;
        expect(folded, rejected, reason: '键码 ${k.keyId} 两处判定不一致');
      }
    });
  });

  group('匹配层：修饰键在主键位时不命中任何动作', () {
    test('按下 Ctrl 本身不会命中任何绑定', () {
      // 默认表里没有任何动作把 Ctrl 当主键。
      expect(AppSettings.actionForCombo(LogicalKeyboardKey.controlLeft.keyId, 0),
          isNull);
      expect(
          AppSettings.actionForCombo(
              LogicalKeyboardKey.controlLeft.keyId, KeyCombo.modCtrl),
          isNull);
    });

    test('Ctrl+J 仍只命中 Ctrl+J 上的动作', () {
      AppSettings.bindCombo(PlayerAction.mute, KeyCombo(
          LogicalKeyboardKey.keyJ.keyId, KeyCombo.modCtrl));
      expect(
          AppSettings.actionForCombo(
              LogicalKeyboardKey.keyJ.keyId, KeyCombo.modCtrl),
          PlayerAction.mute);
      expect(AppSettings.actionForCombo(LogicalKeyboardKey.keyJ.keyId, 0),
          PlayerAction.next);
    });
  });

  group('读盘：落盘里主键位是修饰键的旧条目被丢弃，不占绑定', () {
    test('{k:左Ctrl, m:Ctrl} 读入后该动作回到默认，其它动作不受影响', () {
      final ctrl = LogicalKeyboardKey.controlLeft.keyId;
      final j = <String, dynamic>{
        'keys': <String, dynamic>{
          // 用户把「静音」绑成了 Ctrl（历史上可以做到：捕获时修饰键当成主键）。
          PlayerAction.mute.name: <String, dynamic>{
            'k': ctrl,
            'm': KeyCombo.modCtrl
          },
        },
      };
      AppSettings.applyJson(j);
      // 非法条目被丢 → 静音回到默认 M，而不是「显示 Ctrl+Ctrl 永远不触发」。
      expect(AppSettings.keyBindings[PlayerAction.mute],
          KeyCombo(LogicalKeyboardKey.keyM.keyId));
      expect(AppSettings.keyLabel(PlayerAction.mute), 'M');
      // 绑定表仍是一对一，且 Ctrl 没有被任何动作占用。
      expect(AppSettings.keyBindings.values.toSet().length,
          PlayerAction.values.length);
      expect(
          AppSettings.keyBindings.values
              .where((c) => c.keyId == ctrl)
              .length,
          0);
    });

    test('裸修饰键条目 {k:左Shift} 同样被丢弃', () {
      AppSettings.applyJson(<String, dynamic>{
        'keys': <String, dynamic>{
          PlayerAction.next.name:
              <String, dynamic>{'k': LogicalKeyboardKey.shiftRight.keyId},
        },
      });
      expect(AppSettings.keyBindings[PlayerAction.next],
          KeyCombo(LogicalKeyboardKey.keyJ.keyId));
      expect(
          AppSettings.keyBindings.values
              .where((c) => c.keyId == LogicalKeyboardKey.shiftRight.keyId)
              .length,
          0);
    });
  });

  group('验收：组合键与单键在同一个键上互不影响', () {
    test('单键 F 与 Ctrl+F 各自独立、并存、可往返落盘', () {
      final f = LogicalKeyboardKey.keyF.keyId;
      AppSettings.bindCombo(PlayerAction.fullscreen, KeyCombo(f));
      AppSettings.bindCombo(
          PlayerAction.mute, KeyCombo(f, KeyCombo.modCtrl));
      final j = AppSettings.toJson();
      AppSettings.resetDefaults();
      AppSettings.applyJson(j);
      expect(AppSettings.actionForCombo(f, 0), PlayerAction.fullscreen);
      expect(AppSettings.actionForCombo(f, KeyCombo.modCtrl),
          PlayerAction.mute);
      expect(AppSettings.keyLabel(PlayerAction.fullscreen), 'F');
      expect(AppSettings.keyLabel(PlayerAction.mute), 'Ctrl+F');
    });
  });
}
