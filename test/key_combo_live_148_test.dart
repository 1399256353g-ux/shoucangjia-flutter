import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/app_settings.dart';

/// 第一百四十八批：组合键的**归属只有一条**——修饰键只改掩码，不单独算一次按键；
/// 固定键位只认裸键；准入只看「掩码 + 主键」，两者必须是同一把尺子。
///
/// 本文件钉的是「按下 → 命中 / 不命中」的可观测结果（纯函数层，不建 widget）：
/// 同一只手按下的组合，在准入、绑定、匹配三处只能得到一个答案。
void main() {
  setUp(() => AppSettings.resetDefaults());

  group('修饰键 + 主键：准入只看整体', () {
    test('单键与同主键的组合键互不等价（双向）', () {
      final space = LogicalKeyboardKey.space.keyId;
      // 默认 playPause = 空格。
      expect(AppSettings.actionForCombo(space, 0), PlayerAction.playPause);
      for (final m in [
        KeyCombo.modCtrl,
        KeyCombo.modShift,
        KeyCombo.modAlt,
        KeyCombo.modMeta,
        KeyCombo.modCtrl | KeyCombo.modShift,
      ]) {
        expect(AppSettings.actionForCombo(space, m), isNull, reason: 'm=$m');
      }
    });

    test('四个修饰位各自可区分，多键组合也精确匹配', () {
      final f = LogicalKeyboardKey.keyF.keyId;
      final combo = KeyCombo(f, KeyCombo.modCtrl | KeyCombo.modShift);
      expect(AppSettings.bindCombo(PlayerAction.mute, combo), isTrue);
      expect(AppSettings.actionForCombo(f, KeyCombo.modCtrl | KeyCombo.modShift),
          PlayerAction.mute);
      // 少一个修饰键 / 换一个修饰键都不命中。
      expect(AppSettings.actionForCombo(f, KeyCombo.modCtrl), isNull);
      expect(AppSettings.actionForCombo(f, KeyCombo.modShift), isNull);
      expect(AppSettings.actionForCombo(f, KeyCombo.modAlt), isNull);
      // 裸 F 仍是全屏（默认键），不被这条组合键影响。
      expect(AppSettings.actionForCombo(f, 0), PlayerAction.fullscreen);
    });

    test('组合键与原默认键互不干扰：静音 Ctrl+M 之后裸 M 仍可用', () {
      final m = LogicalKeyboardKey.keyM.keyId;
      final before = AppSettings.keyBindings[PlayerAction.mute]!;
      expect(AppSettings.bindCombo(PlayerAction.mute,
          KeyCombo(LogicalKeyboardKey.keyQ.keyId, KeyCombo.modCtrl)), isTrue);
      // 原 M 让位给静音的「旧键」互换规则只在同组合冲突时生效；
      // Ctrl+Q 与 M 不是同一组合，所以 M 不归任何动作（不是静音）。
      expect(AppSettings.actionForCombo(m, 0), isNot(PlayerAction.mute));
      expect(AppSettings.actionForCombo(LogicalKeyboardKey.keyQ.keyId, KeyCombo.modCtrl),
          PlayerAction.mute);
      expect(before.keyId, m);
    });
  });

  group('固定键位只认裸键', () {
    test('裸方向键 / Esc 仍被准入拒绝，且给出的原因指向「加修饰键」', () {
      for (final k in [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.escape,
      ]) {
        final bad = AppSettings.bindComboError(KeyCombo(k.keyId));
        expect(bad, isNotNull, reason: '$k');
        expect(bad, contains('修饰键'), reason: '$k');
      }
    });

    test('同一主键加了修饰键就能绑，且不与裸键互相命中', () {
      final left = LogicalKeyboardKey.arrowLeft.keyId;
      expect(AppSettings.bindCombo(PlayerAction.back, KeyCombo(left, KeyCombo.modAlt)),
          isTrue);
      expect(AppSettings.actionForCombo(left, KeyCombo.modAlt), PlayerAction.back);
      expect(AppSettings.actionForCombo(left, 0), isNull);
    });

    test('保留判定本身不看掩码（调用方负责只在裸键时使用）', () {
      // isReservedKeyId 回答的是「这个键码是固定键位的键」；
      // 「裸键才保留」这条规则在 bindComboError 里，两者不是重复判定。
      expect(AppSettings.isReservedKeyId(LogicalKeyboardKey.arrowUp.keyId), isTrue);
      expect(AppSettings.bindComboError(
              KeyCombo(LogicalKeyboardKey.arrowUp.keyId, KeyCombo.modShift)),
          isNull);
    });
  });

  group('读入：旧的坏条目不占绑定', () {
    test('落盘里裸方向键绑定被丢弃，同主键的组合键绑定正常恢复', () {
      AppSettings.applyJson({
        'keys': {
          'fullscreen': KeyCombo(LogicalKeyboardKey.escape.keyId).toJson(),
          'mute': KeyCombo(LogicalKeyboardKey.arrowDown.keyId, KeyCombo.modAlt)
              .toJson(),
        },
      });
      expect(AppSettings.keyBindings[PlayerAction.fullscreen]!.keyId,
          LogicalKeyboardKey.keyF.keyId);
      expect(
          AppSettings.actionForCombo(
              LogicalKeyboardKey.arrowDown.keyId, KeyCombo.modAlt),
          PlayerAction.mute);
    });

    test('writePath: 传入合成组合时也走同一准入（不会被绕过写进表）', () {
      final esc = LogicalKeyboardKey.escape.keyId;
      expect(AppSettings.bindCombo(PlayerAction.mute, KeyCombo(esc)), isFalse);
      expect(
          AppSettings.bindCombo(
              PlayerAction.mute, KeyCombo(esc, KeyCombo.modCtrl)),
          isTrue);
      expect(AppSettings.actionForCombo(esc, KeyCombo.modCtrl), PlayerAction.mute);
    });
  });

  group('源码：固定键位分支需要掩码 0', () {
    test('播放页 onKey 的两个固定分支都带 bareMods 条件', () {
      final src = _readLib('main.dart');
      // 只看播放页 onKey 这一段：捕获弹窗里的 `Esc=取消` 是另一条路径（弹窗
      // 内不存在「固定键位」，它自己就不绑 Esc），不应该被这条断言管到。
      final player = _playerOnKeyBody(src);
      expect(player.contains('final bareMods = AppSettings.currentMods() == 0;'),
          isTrue);
      expect(RegExp(r'final navKey = bareMods &&').hasMatch(player), isTrue);
      expect(RegExp(r'if \(bareMods && k == LogicalKeyboardKey\.escape\)')
          .hasMatch(player), isTrue);
      // 旧的裸判定（不看掩码）不得残留：`if (k == ...escape)` 这种没有
      // bareMods 前置的写法一处都不许有（注释里的不算）。
      final bare = RegExp(r'^\s*if \(k == LogicalKeyboardKey\.escape\)',
          multiLine: true);
      expect(bare.hasMatch(player), isFalse);
    });

    test('准入的保留判定带着掩码条件', () {
      final src = _readLib('app_settings.dart');
      expect(src.contains('if (combo.mods == 0 && isReservedKeyId(combo.keyId))'),
          isTrue);
      // 不带掩码的裸调用只应出现在注释里。
      final bareCalls = RegExp(r'^\s*if \(isReservedKeyId\(', multiLine: true)
          .allMatches(src)
          .length;
      expect(bareCalls, 0);
    });
  });
}

/// 取出播放页 `KeyEventResult onKey(FocusNode node, KeyEvent e)` 的整个函数体
/// （按大括号配平），避免把别的 Esc/方向键处理算进来。
String _playerOnKeyBody(String src) {
  final start = src.indexOf('KeyEventResult onKey(FocusNode node, KeyEvent e)');
  if (start < 0) return '';
  final open = src.indexOf('{', start);
  var depth = 0;
  for (var i = open; i < src.length; i++) {
    final c = src[i];
    if (c == '{') depth++;
    if (c == '}') {
      depth--;
      if (depth == 0) return src.substring(start, i + 1);
    }
  }
  return '';
}

String _readLib(String name) {
  final f = File('lib/$name');
  return f.readAsStringSync();
}
