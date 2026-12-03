import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/author_avatar_store.dart';
import 'package:shoucangjia/library_corner_badge.dart';

/// 0.9.411 第一百五十四批：三处「说一半」的收口。
///
///  1. 基础库卡片角标恒为「单元库」档（kindOf 没有 basic 分支）；
///  2. `.avatars` 里非白名单扩展名的登记在头像卡上被抹成「自动」；
///  3. 设置页单元库行同时写着「可分发给下级」与「无词条」。
///
/// 只做结构/数值/源码文本断言：合成 id、合成文件名。
/// 零媒体内容、零目录名、零截图（红线）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LibraryCornerBadge.resetDefaults();
  });

  group('1. 角标三档：基础库有自己的档', () {
    test('枚举仍只有 top / unit / basic 三档（没冒出新档）', () {
      expect(LibBadgeKind.values.length, 3);
      expect(LibBadgeKind.values.toSet(),
          {LibBadgeKind.top, LibBadgeKind.unit, LibBadgeKind.basic});
    });

    test('kindOf 的三条分支各给一个档，且 isTop 优先', () {
      expect(LibraryCornerBadge.kindOf(isTop: true), LibBadgeKind.top);
      expect(LibraryCornerBadge.kindOf(isBasic: true), LibBadgeKind.basic);
      expect(LibraryCornerBadge.kindOf(), LibBadgeKind.unit);
      expect(LibraryCornerBadge.kindOf(isTop: true, isBasic: true),
          LibBadgeKind.top);
      expect(LibraryCornerBadge.kindOf(isTop: false, isBasic: false),
          LibBadgeKind.unit);
    });

    test('isBasic 是真开关：同一 isTop 下两种取值结果不同', () {
      // 0.9.409 删掉 isUnit 的理由是「改不了结果」；isBasic 必须能改结果，
      // 否则它会是同一个错误的复刻。
      expect(LibraryCornerBadge.kindOf(isBasic: true),
          isNot(LibraryCornerBadge.kindOf(isBasic: false)));
    });

    test('三档各有独立图案与独立颜色（能按档改）', () {
      final patterns = <int>{};
      final colors = <int>{};
      for (final k in LibBadgeKind.values) {
        patterns.add(LibraryCornerBadge.patternFor(k));
        colors.add(LibraryCornerBadge.colorFor(k));
      }
      expect(patterns.length, 3);
      expect(colors.length, 3);
    });

    test('改基础库档只动基础库档', () async {
      final unitBefore = LibraryCornerBadge.patternFor(LibBadgeKind.unit);
      await LibraryCornerBadge.setPattern(LibBadgeKind.basic, 5);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic), 5);
      expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit), unitBefore);
    });

    test('源码：基础库卡片把「这是基础库」作为事实传进 kindOf', () {
      final src = File('lib/unit_library_view.dart').readAsStringSync();
      expect(
          src.contains(
              'LibCornerBadge(kind: LibraryCornerBadge.kindOf(isBasic: true))'),
          isTrue);
      // 不带事实的调用会把基础库画成单元库档。
      expect(
          src.contains('LibraryCornerBadge.kindOf()'),
          isFalse,
          reason: '基础库/单元库卡片必须显式给出事实');
    });

    test('源码：kindOf 内按事实分支，没有别的档位推断', () {
      final s = LibraryCornerBadge.kindOf.toString();
      expect(s.contains('isBasic'), isTrue);
      expect(s.contains('isTop'), isTrue);
      // 不看名字/路径文本（隐私 + 单一判定）。
      expect(s.contains('name'), isFalse);
      expect(s.contains('container'), isFalse);
    });
  });

  group('2. .avatars 里非白名单扩展名：登记有效，不被抹成自动', () {
    test('同一条 `.avatars` 路径：路径形状认它，扩展名规则另有答案', () {
      // 路径形状不看扩展名——服务端登记的就是这张图，它在显示链上是合法路径。
      final png = serverAvatarFileFromPath('/media/lib-001/.avatars/a.webp');
      expect(png, isNotNull);
      expect(png!.lib, 'lib-001');
      expect(png.file, 'a.webp');
      // 扩展名白名单是「能不能作为**候选**重选」的另一条规则：
      // 不在 kCoverExts 里的图片，路径仍成立，但不会进候选列表。
      expect(isServerAvatarFileName('a.webp'), isTrue);
      expect(isServerAvatarFileName('a.gif'), isFalse);
      expect(isServerAvatarFileName('a.avif'), isFalse);
      expect(isServerAvatarDirPath('/media/lib-001/.avatars/a.gif'), isTrue,
          reason: '「在 .avatars 里」这条提示与扩展名无关');
    });

    test('注册表只认本库 .avatars（不把旧 @manual-avatar 链当服务端登记）', () {
      expect(
          serverAvatarFileFromPath('/media/lib-001/@manual-avatar/a/_avatar/b.jpg'),
          isNull);
      expect(serverAvatarFileFromPath('/media/lib-001/other/a.jpg'), isNull);
    });

    test('源码：读回命中不再要求文件在候选白名单里', () {
      final src = File('lib/author_mount_sheet.dart').readAsStringSync();
      // 命中块必须只判「同库」，不能再叠一个「在候选里」。
      final idx = src.indexOf('final hit = serverAvatarFileFromPath(av);');
      expect(idx, greaterThan(0));
      final block = src.substring(idx, idx + 220);
      expect(block.contains('hit.lib == lib'), isTrue);
      expect(block.contains('_avatarFiles'), isFalse);
      expect(block.contains('contains(hit.file)'), isFalse);
    });

    test('源码：非候选登记留在状态里并说明，不被清成空串', () {
      final src = File('lib/author_mount_sheet.dart').readAsStringSync();
      expect(src.contains('_serverAvatarOtherExt'), isTrue);
      expect(src.contains('现有头像不在白名单内'), isTrue);
      // 旧的「整块覆盖成空串」写法不得复活。
      expect(src.contains('if (file.isEmpty && hit != null && hit.lib == lib) {}'),
          isFalse);
    });

    test('设置请求体与清除请求体互不混用（一个带 file、一个带 clear）', () {
      final set = authorAvatarSetBody(lib: 'l1', author: 'a1', file: 'x.png');
      expect(set['file'], 'x.png');
      expect(set.containsKey('clear'), isFalse);
      final clear = authorAvatarClearBody(lib: 'l1', author: 'a1');
      expect(clear['clear'], isTrue);
      expect(clear.containsKey('file'), isFalse);
    });

    test('三处路径函数互逆：文件名 → 媒体路径 → 文件名', () {
      for (final f in ['a.png', '100%成品.jpg', 'b.webp']) {
        final p = serverAvatarMediaPath(lib: 'lib-001', file: f);
        final back = serverAvatarFileFromPath(p);
        expect(back, isNotNull, reason: f);
        expect(back!.lib, 'lib-001', reason: f);
        expect(back.file, f, reason: f);
      }
    });
  });

  group('3. 设置页单元库行：分发与词条不再互相打脸', () {
    test('源码：分发说明由结构表分档，不再是一刀切', () {
      final src = File('lib/main.dart').readAsStringSync();
      final idx = src.indexOf('final distributeNote = rowKind');
      expect(idx, greaterThan(0));
      final block = src.substring(idx, idx + 320);
      expect(block.contains('leafUnit'), isTrue,
          reason: '分发说明必须与末级判定同一个事实位');
      expect(block.contains('末级'), isTrue);
      expect(block.contains('非末级'), isTrue);
      // 旧的第二处同类声明（只有「可分发给下级」一条）不得复活。
      expect(
          RegExp(r"rowKind == LibEntryKind\.top \? '向下继承' : '可分发给下级';")
              .hasMatch(src),
          isFalse);
    });

    test('源码：同一行不再同时说「可分发」与「无词条」', () {
      final src = File('lib/main.dart').readAsStringSync();
      final idx = src.indexOf('个基础库 · \$distributeNote');
      expect(idx, greaterThan(0));
      final block = src.substring(idx, idx + 260);
      expect(block.contains('无单元库词条'), isFalse);
      expect(block.contains('非末级'), isFalse,
          reason: '该结论已经并进 distributeNote 一处分档');
    });

    test('末级判定本身：连接根与 secret 不是末级（结构未加载时不误报）', () {
      final src = File('lib/library_badge.dart').readAsStringSync();
      final idx = src.indexOf('static bool isLeafUnitFor');
      expect(idx, greaterThan(0));
      final block = src.substring(idx, idx + 1400);
      expect(block.contains("unitId == 'secret'"), isTrue);
      expect(block.contains('rel.isEmpty'), isTrue);
    });

    test('源码：设置页那一行只问 settingsRowKind 一次（没有第二条层级推断）', () {
      final src = File('lib/main.dart').readAsStringSync();
      // 0.9.485：判定函数多了一个结构参数 `isTop`（单连接时树根 id 是
      // `secret`，只靠 `media:` 前缀认不出媒体库）。调用点仍然只有一处，
      // 层级推理也仍然只在 `settingsRowKind` 内部——契约不变。
      final pattern =
          RegExp(r'final rowKind = LibraryBadge\.settingsRowKind\(id[^)]*\);');
      expect(pattern.allMatches(src).length, 1);
      // 调用点不得自行再写一条 `isTop ? top : unit`。
      expect(src.contains('isTop ? LibEntryKind.top'), isFalse);
    });
  });
}