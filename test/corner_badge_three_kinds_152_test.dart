import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/app_settings.dart';
import 'package:shoucangjia/library_corner_badge.dart';

/// 0.9.409 第一百四十八批：P4 库角标的「三档一眼可区分」与「设置对卡片生效」。
///
/// 只做结构/数值断言：图案 id、源码文本、绑定表内容。
/// 零媒体内容、零目录名、零截图（红线）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LibraryCornerBadge.resetDefaults();
  });

  group('三档默认图案在小尺寸下剪影可区分', () {
    test('基础库默认不再是书页(2)，改成实心轮廓菱形(3)', () {
      expect(kDefaultCornerPattern[LibBadgeKind.basic], 3);
      final p = {for (final k in LibBadgeKind.values) k: kDefaultCornerPattern[k]};
      expect(p.values.toSet().length, LibBadgeKind.values.length);
    });

    test('图案 id 都落在候选清单范围内', () {
      for (final v in kDefaultCornerPattern.values) {
        expect(v >= 0 && v < kCornerPatternNames.length, isTrue);
      }
    });

    test('用户自选过的图案仍优先于新默认值（落盘回读不受影响）', () async {
      await LibraryCornerBadge.setPattern(LibBadgeKind.basic, 2);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic), 2);
      LibraryCornerBadge.resetDefaults();
      await LibraryCornerBadge.load();
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic), 2);
    });
  });

  group('种类判定只有一个事实来源', () {
    test('kindOf 只看 isTop：库根 top，其余 unit', () {
      expect(LibraryCornerBadge.kindOf(isTop: true), LibBadgeKind.top);
      expect(LibraryCornerBadge.kindOf(isTop: false), LibBadgeKind.unit);
    });

    test('源码：kindOf 没有 isUnit 第二参数（声明了却不改结果的开关已删）', () {
      final s = LibraryCornerBadge.kindOf.toString();
      expect(s.contains('isUnit'), isFalse);
    });
  });

  group('卡片角标与设置同源（设置动，卡片跟着动）', () {
    test('源码：基础库卡片不写死 basic 档，但必须把「这是基础库」这个事实传进去',
        () {
      final src = File('lib/unit_library_view.dart').readAsStringSync();
      expect(src.contains('LibCornerBadge(kind: LibBadgeKind.basic)'), isFalse);
      // 0.9.411：0.9.409 的替代写法 kindOf() 不带事实，恒返回 unit——
      // 基础库卡片画的是中间层图案。判据从「调用了 kindOf」加严为
      // 「调用 kindOf 且声明 isBasic」。
      expect(
          src.contains(
              'LibCornerBadge(kind: LibraryCornerBadge.kindOf(isBasic: true))'),
          isTrue);
      expect(src.contains('LibCornerBadge(kind: LibraryCornerBadge.kindOf())'),
          isFalse);
    });

    test('kindOf 的三档与设置页三行一一对应', () {
      expect(LibraryCornerBadge.kindOf(isTop: true), LibBadgeKind.top);
      expect(LibraryCornerBadge.kindOf(isBasic: true), LibBadgeKind.basic);
      expect(LibraryCornerBadge.kindOf(), LibBadgeKind.unit);
      // isTop 优先：库根永远不是基础库，即使两个事实同时被误传。
      expect(LibraryCornerBadge.kindOf(isTop: true, isBasic: true),
          LibBadgeKind.top);
    });

    test('三档在设置页都有自己的一行中文名（不缺档）', () {
      final src = File('lib/main.dart').readAsStringSync();
      for (final k in LibBadgeKind.values) {
        expect(src.contains('LibBadgeKind.' + k.name + ': LibEntryKind.' + k.name),
            isTrue,
            reason: '角标设置页缺 ' + k.name + ' 这一档');
      }
    });
  });

  group('键位：组合键与单键是两个不同的绑定', () {
    test('Ctrl+J 与裸 J 不冲突，可同时存在', () {
      AppSettings.resetDefaults();
      final j = LogicalKeyboardKey.keyJ.keyId;
      // 裸 J 的归属（默认就是 next；绑完 Ctrl+J 之后必须原样不变）。
      final bareOwnerBefore = AppSettings.actionForCombo(j, 0);
      expect(bareOwnerBefore, isNotNull);
      expect(AppSettings.bindComboError(KeyCombo(j, KeyCombo.modCtrl)), isNull);
      final owner = AppSettings.conflictOwner(PlayerAction.next, KeyCombo(j));
      expect(owner, isNull);
      AppSettings.bindCombo(PlayerAction.mute, KeyCombo(j, KeyCombo.modCtrl));
      expect(AppSettings.actionForCombo(j, KeyCombo.modCtrl), PlayerAction.mute);
      expect(AppSettings.actionForCombo(j, 0), bareOwnerBefore);
    });

    test('修饰键单独按不能成为绑定（准入层唯一判定）', () {
      expect(
          AppSettings.bindComboError(
              KeyCombo(LogicalKeyboardKey.controlLeft.keyId)),
          isNotNull);
    });
  });
}
