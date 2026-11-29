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
    test('源码：基础库卡片不再写死 basic 档，统一走 kindOf', () {
      final src = File('lib/unit_library_view.dart').readAsStringSync();
      expect(src.contains('LibCornerBadge(kind: LibBadgeKind.basic)'), isFalse);
      expect(
          src.contains('LibCornerBadge(kind: LibraryCornerBadge.kindOf())'),
          isTrue);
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
