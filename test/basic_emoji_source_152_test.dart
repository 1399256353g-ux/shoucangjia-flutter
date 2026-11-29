import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/library_badge.dart';

/// 0.9.410（P1 词条模型收口）· 基础库词条与单元库同一套自定义/分发口径。
///
/// 本轮修的两处真实缺陷（都是「看起来能设、实际不生效」）：
///
///  1. `basicEmojiFor` 不看本库来源：基础库在设置页选了「自动分配」，颜色
///     立刻变成独立自动色，后缀却仍带着所属单元库继承来的那个——同一张词条
///     上两种分发口径，「选了自动分配」只对了一半（`basicColorFor` 早在第一
///     条判定里就返回自动色）。
///  2. 设置页基础库行只给颜色、不给 emoji 入口（`topLevelOnly: true`），
///     列表也从不显示基础库自己的后缀：设完看不到，用户只会以为没保存。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 结构：T1（媒体库根）→ MID → LEAF；b-leaf 挂在 LEAF 下。
  void tree() {
    LibraryBadge.topOfUnit
      ..clear()
      ..addAll({'T1': 'T1', 'T1/MID': 'T1', 'T1/MID/LEAF': 'T1'});
    LibraryBadge.parentOfUnit
      ..clear()
      ..addAll({'T1/MID': 'T1', 'T1/MID/LEAF': 'T1/MID', 'b-leaf': 'T1/MID/LEAF'});
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LibraryBadge.load();
    tree();
  });

  group('basicEmojiFor：自动分配不再继承上级后缀', () {
    test('来源=自动分配且本库没设后缀 → 空串（与 basicColorFor 同口径）', () {
      LibraryBadge.emoji['T1/MID'] = '🔥';
      LibraryBadge.applySourceJson({'b-leaf': 'autoAssign'}, basic: true);

      expect(LibraryBadge.basicEmojiFor('b-leaf', 'T1/MID/LEAF'), '',
          reason: '本层选了自动分配，不应带着上级继承来的后缀');
    });

    test('来源=自动分配但本库自己设过后缀 → 用自己的', () {
      LibraryBadge.emoji['b-leaf'] = '🎯';
      LibraryBadge.emoji['T1/MID'] = '🔥';
      LibraryBadge.applySourceJson({'b-leaf': 'autoAssign'}, basic: true);

      expect(LibraryBadge.basicEmojiFor('b-leaf', 'T1/MID/LEAF'), '🎯',
          reason: '「自动分配」只关继承，不抹掉用户给自己设的后缀');
    });

    test('来源=继承（默认）仍按上行链取上级后缀（行为不变）', () {
      LibraryBadge.emoji['T1/MID'] = '🔥';
      expect(LibraryBadge.basicEmojiFor('b-leaf', 'T1/MID/LEAF'), '🔥');
    });

    test('颜色与后缀对 autoAssign 的回答一致：都不回落到继承链', () {
      LibraryBadge.emoji['T1/MID'] = '🔥';
      LibraryBadge.custom['T1/MID'] = 0xFF123456;
      LibraryBadge.applySourceJson({'b-leaf': 'autoAssign'}, basic: true);

      // 颜色：autoAssign → 自动色（不是 T1/MID 的 0xFF123456）
      expect(LibraryBadge.basicColorFor('b-leaf', 'T1/MID/LEAF'),
          isNot(0xFF123456));
      // 后缀：autoAssign → 空串（不是 T1/MID 的 🔥）
      expect(LibraryBadge.basicEmojiFor('b-leaf', 'T1/MID/LEAF'), '');
    });
  });

  group('设置页：基础库词条可自定义 emoji（不再只有颜色）', () {
    late String src;
    setUpAll(() {
      src = File('lib/main.dart').readAsStringSync();
    });

    test('基础库行的词条弹窗不再传 topLevelOnly: true', () {
      // 「基础库词条改为也可自定义颜色」之后，emoji 入口也随之开放——
      // 只有颜色没有后缀，基础库在这条自定义链上仍是半截。
      final at = src.indexOf('Widget _basicTile');
      expect(at, greaterThan(-1));
      final body = src.substring(at, at + 4000);
      final dialogCall = body.substring(0, body.indexOf('if (chosen == null)'));
      expect(dialogCall.contains('topLevelOnly'), isFalse,
          reason: '基础库词条弹窗必须同时给出 emoji 入口');
    });

    test('基础库行保存时把 emoji 一并写入', () {
      final at = src.indexOf('Widget _basicTile');
      final body = src.substring(at, at + 4000);
      expect(RegExp(r'setEmoji\(\s*b\.id').hasMatch(body), isTrue,
          reason: '基础库行保存必须调用 setEmoji(b.id, …)');
    });

    test('基础库行显示自己的后缀（chip 收到 basicEmojiFor 值）', () {
      final at = src.indexOf('Widget _basicTile');
      final body = src.substring(at, at + 4000);
      expect(body.contains('emoji: LibraryBadge.basicEmojiFor(b.id, unitId)'),
          isTrue,
          reason: '设置页基础库行不显示本库后缀时，用户设完会以为没保存');
    });
  });
}
