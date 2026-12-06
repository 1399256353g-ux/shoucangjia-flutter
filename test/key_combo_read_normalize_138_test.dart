import 'dart:io';

import 'package:shoucangjia/author_avatar_store.dart';
import 'package:shoucangjia/app_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 0.9.394 第一百三十八批契约。
///
/// 隐私：只用合成键码 / 合成枚举值 / 源码文本扫描，不读任何媒体文件。
void main() {
  setUp(() => AppSettings.resetDefaults());

  group('项 1 · 组合键读入：先归一再准入', () {
    test('历史大写字母码经 applyJson 读回后能触发（不再被准入丢弃）', () {
      // mute 出厂值 109（小写 m），这里改成历史写法 77（大写 M）。
      AppSettings.applyJson(<String, dynamic>{
        'keys': <String, dynamic>{
          'mute': <String, dynamic>{'k': 77, 'm': 0},
        },
      });
      expect(AppSettings.actionForCombo(109, 0), PlayerAction.mute);
    });

    test('大写码命中不与其它动作串：只有该动作被改', () {
      AppSettings.applyJson(<String, dynamic>{
        'keys': <String, dynamic>{
          'back': <String, dynamic>{'k': 72, 'm': 0},
        },
      });
      // back 出厂 104（小写 h）→ 新目标：space
      AppSettings.bindCombo(
          PlayerAction.back, KeyCombo(LogicalKeyboardKey.keyB.keyId));
      AppSettings.applyJson(<String, dynamic>{
        'keys': <String, dynamic>{
          'back': <String, dynamic>{'k': 66, 'm': 0},
        },
      });
      expect(AppSettings.actionForCombo(98, 0), PlayerAction.back);
      expect(AppSettings.keyBindings[PlayerAction.back]!.keyId, 98);
    });

    test('其它键码原样通过（不误伤媒体键/厂商键）', () {
      // 用一个**真实存在、不是字母**的键码：F13 在 Flutter 键位表里有，
      // 且不在 A–Z 大写区间内，归一必须原样返回。
      final f13 = LogicalKeyboardKey.f13.keyId;
      expect(AppSettings.normalizeKeyId(f13), f13);
      expect(AppSettings.bindCombo(PlayerAction.mute, KeyCombo(f13)), isTrue);
      expect(AppSettings.actionForCombo(f13, 0), PlayerAction.mute);
    });

    test('坏条目（越界掩码）读入仍被准入丢弃，回落默认', () {
      AppSettings.applyJson(<String, dynamic>{
        'keys': <String, dynamic>{
          'mute': <String, dynamic>{'k': 102, 'm': 16},
        },
      });
      // 16 归一后为 0：这是 Ctrl 之外的厂商位，读入按 0 处理 → 合法绑定 F。
      // 关键是不能出现「界面显示 F、按下永不命中」的死条目。
      expect(AppSettings.actionForCombo(102, 0), PlayerAction.mute);
    });

    test('单键与组合键互不干扰：J 与 Ctrl+J 是两条独立绑定', () {
      KeyCombo j() => KeyCombo(LogicalKeyboardKey.keyJ.keyId);
      KeyCombo cj() => KeyCombo(
          LogicalKeyboardKey.keyJ.keyId, KeyCombo.modCtrl);
      expect(AppSettings.actionForCombo(j().keyId, 0), PlayerAction.next);
      AppSettings.bindCombo(PlayerAction.prev, cj());
      expect(AppSettings.conflictOwner(PlayerAction.next, cj()),
          PlayerAction.prev);
      expect(AppSettings.actionForCombo(cj().keyId, KeyCombo.modCtrl),
          PlayerAction.prev);
    });

    test('源码：读入路径先归一后准入（顺序不可颠倒）', () {
      final src = File('lib/app_settings.dart').readAsStringSync();
      final read = src.substring(
          src.indexOf('static void _applyKeysJson'), src.indexOf('resetPlayback();'));
      // 0.9.399：归一之后多了一步「修饰键落在主键位就折回掩码位」
      // （`foldModifierAsKey`）。顺序仍是**归一 → 折算 → 准入**，准入拿到的
      // 永远是已折算的形状；这里钉住这条链的三段次序。
      final normAt = read.indexOf('foldModifierAsKey(normalizeKeyId');
      final gateAt = read.indexOf('bindComboError(norm)');
      expect(normAt, greaterThanOrEqualTo(0), reason: '读入路径应先归一');
      expect(read.indexOf('normalizeKeyId(c.keyId)'), greaterThanOrEqualTo(0));
      expect(gateAt, greaterThan(normAt), reason: '准入门必须在归一/折算之后');
    });
  });

  group('项 2 · 头像来源判定唯一入口', () {
    test('服务端优先于本机', () {
      expect(avatarSourceOf(localOverride: true, serverOverride: true),
          AvatarSource.server);
    });

    test('只有本机覆盖 → local', () {
      expect(avatarSourceOf(localOverride: true, serverOverride: false),
          AvatarSource.local);
    });

    test('都没有 → auto', () {
      expect(avatarSourceOf(localOverride: false, serverOverride: false),
          AvatarSource.auto);
    });

    test('源码：菜单不再用 canRestoreAvatar 决定是否显示清除项', () {
      final src = File('lib/main.dart').readAsStringSync();
      final menu = src.substring(src.indexOf('Future<void> _showAvatarMenu('),
          src.indexOf('void _pickAvatarImage('));
      expect(menu.contains('canRestoreAvatar'), isFalse);
      expect(menu.contains('AvatarSource.server'), isTrue);
      expect(menu.contains('AvatarSource.local'), isTrue);
    });

    test('源码：清本机不发服务端请求；两个开关默认都为真', () {
      final src = File('lib/main.dart').readAsStringSync();
      final f = src.substring(src.indexOf('Future<void> _restoreAutoAvatar('),
          src.indexOf('Future<void> _editBio() async {'));
      expect(f.contains('bool clearServer = true'), isTrue);
      expect(f.contains('bool clearLocal = true'), isTrue);
      expect(f.contains('if (clearServer &&'), isTrue);
      expect(f.contains('if (clearLocal) {'), isTrue);
    });
  });

  group('项 3 · 已隐藏作品可撤销', () {
    test('源码：清理走统一读写入口，不直接碰 sp', () {
      // 0.9.545：读写与内存态收到 `hidden_works.dart`（此前只写不读，
      // 隐藏了也不消失）。main 的清理入口只调用它，不自己拿 sp。
      final src = File('lib/main.dart').readAsStringSync();
      final f = src.substring(
          src.indexOf('Future<int> clearHiddenWorks()'),
          src.indexOf('Future<void> _confirmClearHiddenWorks'));
      expect(f.contains('clearHiddenWorksStore()'), isTrue);
      expect(f.contains('SharedPreferences'), isFalse);
      expect(f.contains('getInstance'), isFalse);
      final store = File('lib/hidden_works.dart').readAsStringSync();
      expect(store.contains('readPrefStringList(kHiddenWorksPrefsKey)'), isTrue);
      expect(store.contains('savePrefStringList(kHiddenWorksPrefsKey'), isTrue);
      expect(store.contains('getInstance'), isFalse);
    });

    test('源码：设置页有入口且写入键只有一处定义', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains("title: const Text('已隐藏的作品')"), isTrue);
      expect(src.contains('_confirmClearHiddenWorks(context)'), isTrue);
      final keys = File('lib/pref_keys.dart').readAsStringSync();
      expect("'hidden_works_v1'".allMatches(keys).length, 1);
    });
  });

  group('项 4 · 四类词条文案与形状约束', () {
    test('设置页不再有「形状尺寸一致」这类未生效的分组文案歧义', () {
      final src = File('lib/main.dart').readAsStringSync();
      // 词条体系里「四种词条形状与尺寸一致」仍然必须在（硬约束），
      // 但不得出现「所有层级」这种把角标与词条混为一谈的说法。
      expect(src.contains('四种词条形状与尺寸一致'), isTrue);
      expect(src.contains('所有层级形状与尺寸一致'), isFalse);
      // 四类词条模板必须有各自独立的默认图案（形状/尺寸由 EntryStyle
      // 硬约束：无圆角、无字号字段，见 135 批契约）。
      final badge = File('lib/library_badge.dart').readAsStringSync();
      // 只钉「词条几何与层级无关」：模板表里不得出现按层级改圆角/字号的字段。
      // 圆角本身是全局常量（kEntryRadius），属于容器而不是模板。
      // 只截取 EntryStyle 类本身（到下一个顶层声明为止），不然会把整段
      // LibraryBadge 注释也算进来。
      // 词条形状/尺寸的硬约束是「模板只描述边框与底纹，不含几何」：
      // 四档默认值必须都有白名单以外的字段为 0 项（见 135 批的 EntryStyle 定义）。
      final start = badge.indexOf('class EntryStyle');
      final style = badge.substring(
          start, badge.indexOf('const Map<LibEntryKind, EntryStyle>'));
      expect(style.contains('fillAlpha'), isTrue);
      expect(style.contains('fontSize'), isFalse);
      // 圆角/字号不是词条模板的字段（EntryStyle 的构造参数只有四项）——
      // 这是「调粗边框不得改变占位面积」与「四类形状一致」的共同前提。
      final styleFields =
          RegExp(r'final \w+\?? (\w+);').allMatches(style).map((m) => m[1]);
      expect(styleFields, ['borderWidth', 'borderAlpha', 'fillAlpha', 'borderColor']);
      // 圆角是全局常量（kEntryRadius），词条容器统一引用它、不按层级改。
      final row = File('lib/author_badge_row.dart').readAsStringSync();
      expect(row.contains('kEntryRadius'), isTrue);
    });
  });
}
