import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/prefs_json.dart';

/// 0.9.391 第一百三十五批：P1「四种词条差异化」与「按库自定义外观」。
///
/// 1. 四种词条此前只靠边框粗细/深浅/底纹浓度区分，图案没有任何层；
///    owner 要的是「边框+底纹」都能区分，形状尺寸仍一致。
/// 2. 外观一直是**按层级**一张表：同一个媒体库与它的下级只能长得一样，
///    可颜色早已按库存——「基础库词条也可自定义」此前只覆盖了颜色。
///
/// 隐私：合成 id / 合成颜色 / 源码文本扫描，零媒体内容、零截图。
String _src() => File('lib/library_badge.dart').readAsStringSync();

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await LibraryBadge.load();
    for (final k in LibEntryKind.values) {
      await LibraryBadge.resetStyle(k);
      await LibraryBadge.resetPattern(k);
    }
    await LibraryBadge.resetRow('u-1');
    await LibraryBadge.resetRow('u-2');
    await LibraryBadge.resetRow('b-1');
    await LibraryBadge.resetRow('r-1');
  });

  group('图案：层级默认四档各不相同', () {
    test('四种词条必须靠图案也能分开', () {
      final set = <EntryPattern>{};
      for (final k in LibEntryKind.values) {
        expect(kDefaultEntryPattern[k], isNotNull, reason: '$k 必须有默认图案');
        set.add(kDefaultEntryPattern[k]!);
      }
      expect(set.length, LibEntryKind.values.length);
    });

    test('读默认值 / 写后即读 / 只影响本档', () async {
      for (final k in LibEntryKind.values) {
        expect(LibraryBadge.patternFor(k), kDefaultEntryPattern[k]);
      }
      await LibraryBadge.setPattern(LibEntryKind.basic, EntryPattern.dots);
      expect(LibraryBadge.patternFor(LibEntryKind.basic), EntryPattern.dots);
      expect(LibraryBadge.patternFor(LibEntryKind.unit),
          kDefaultEntryPattern[LibEntryKind.unit]);
    });

    test('写入口：真空操作不通知，变更只通知一次', () async {
      var n = 0;
      void onRev() => n++;
      LibraryBadge.revision.addListener(onRev);
      addTearDown(() => LibraryBadge.revision.removeListener(onRev));
      await LibraryBadge.setPattern(
          LibEntryKind.unit, kDefaultEntryPattern[LibEntryKind.unit]!);
      expect(n, 0, reason: '与当前生效值相同不得通知');
      await LibraryBadge.setPattern(LibEntryKind.unit, EntryPattern.dots);
      expect(n, 1);
      await LibraryBadge.resetPattern(LibEntryKind.unit);
      expect(n, 2);
      expect(LibraryBadge.patternFor(LibEntryKind.unit),
          kDefaultEntryPattern[LibEntryKind.unit]);
    });

    test('isStyleCustom 同时看外观与图案：只改图案也算自定义', () async {
      expect(LibraryBadge.isStyleCustom(LibEntryKind.author), isFalse);
      await LibraryBadge.setPattern(LibEntryKind.author, EntryPattern.none);
      expect(LibraryBadge.isStyleCustom(LibEntryKind.author), isTrue);
      await LibraryBadge.resetPattern(LibEntryKind.author);
      expect(LibraryBadge.isStyleCustom(LibEntryKind.author), isFalse);
    });

    test('坏数据 / 未知图案名回落默认，不抛', () {
      LibraryBadge.applyStyleJson('not a map');
      LibraryBadge.applyStyleJson(<String, dynamic>{
        'pattern': <String, dynamic>{'unit': 'no-such-pattern', 'top': 42},
      });
      for (final k in LibEntryKind.values) {
        expect(LibraryBadge.patternFor(k), kDefaultEntryPattern[k]);
      }
    });
  });

  group('按库外观覆盖：查到用自己，查不到回落层级', () {
    test('默认：按库值 == 层级值，且没有覆盖标记', () {
      for (final k in LibEntryKind.values) {
        expect(LibraryBadge.styleForId(k, 'u-1'), LibraryBadge.styleFor(k));
        expect(LibraryBadge.patternForId(k, 'u-1'), LibraryBadge.patternFor(k));
      }
      expect(LibraryBadge.hasRowStyle('u-1'), isFalse);
    });

    test('设一个库的外观：只影响这个库（node: 前缀归一）', () async {
      final custom = LibraryBadge.styleFor(LibEntryKind.unit)
          .copyWith(borderWidth: 2.7);
      await LibraryBadge.setRowStyle(LibEntryKind.unit, 'u-1', custom);
      expect(LibraryBadge.styleForId(LibEntryKind.unit, 'u-1').borderWidth, 2.7);
      expect(LibraryBadge.styleForId(LibEntryKind.unit, 'u-2'),
          LibraryBadge.styleFor(LibEntryKind.unit));
      expect(LibraryBadge.hasRowStyle('u-1'), isTrue);
      expect(
          LibraryBadge.styleForId(LibEntryKind.unit, 'node:u-1').borderWidth,
          2.7);
      expect(LibraryBadge.styleForId(LibEntryKind.top, 'u-1'),
          LibraryBadge.styleFor(LibEntryKind.top));
    });

    test('图案也可按库覆盖', () async {
      await LibraryBadge.setRowPattern(
          LibEntryKind.basic, 'b-1', EntryPattern.none);
      expect(LibraryBadge.patternForId(LibEntryKind.basic, 'b-1'),
          EntryPattern.none);
      expect(LibraryBadge.patternForId(LibEntryKind.basic, 'b-2'),
          kDefaultEntryPattern[LibEntryKind.basic]);
    });

    test('只覆盖一档时，清另一档不会把这一档一起清掉', () async {
      await LibraryBadge.setRowStyle(LibEntryKind.unit, 'u-1',
          LibraryBadge.styleFor(LibEntryKind.unit).copyWith(borderWidth: 2.7));
      await LibraryBadge.setRowPattern(
          LibEntryKind.unit, 'u-1', EntryPattern.dots);
      await LibraryBadge.setRowStyle(LibEntryKind.unit, 'u-1', null);
      expect(LibraryBadge.hasRowStyle('u-1'), isTrue, reason: '图案覆盖还在');
      expect(LibraryBadge.patternForId(LibEntryKind.unit, 'u-1'),
          EntryPattern.dots);
      expect(LibraryBadge.styleForId(LibEntryKind.unit, 'u-1'),
          LibraryBadge.styleFor(LibEntryKind.unit));
    });

    test('resetRow 清掉全部覆盖，回到层级值', () async {
      await LibraryBadge.setRowStyle(LibEntryKind.unit, 'u-1',
          LibraryBadge.styleFor(LibEntryKind.unit).copyWith(borderWidth: 2.7));
      await LibraryBadge.setRowPattern(
          LibEntryKind.unit, 'u-1', EntryPattern.dots);
      await LibraryBadge.resetRow('u-1');
      expect(LibraryBadge.hasRowStyle('u-1'), isFalse);
      expect(LibraryBadge.styleForId(LibEntryKind.unit, 'u-1'),
          LibraryBadge.styleFor(LibEntryKind.unit));
    });

    test('写入口通知：无变化不通知，变化通知一次', () async {
      var n = 0;
      void onRev() => n++;
      LibraryBadge.revision.addListener(onRev);
      addTearDown(() => LibraryBadge.revision.removeListener(onRev));
      await LibraryBadge.setRowStyle(LibEntryKind.unit, 'u-1', null);
      expect(n, 0);
      await LibraryBadge.setRowPattern(LibEntryKind.unit, 'u-1',
          kDefaultEntryPattern[LibEntryKind.unit]);
      expect(n, 1);
      await LibraryBadge.setRowPattern(LibEntryKind.unit, 'u-1',
          kDefaultEntryPattern[LibEntryKind.unit]);
      expect(n, 1, reason: '同一值重复写不得通知');
    });

    test('空 id 不写表（避免一张「空库」覆盖）', () async {
      await LibraryBadge.setRowPattern(
          LibEntryKind.unit, '', EntryPattern.dots);
      expect(LibraryBadge.hasRowStyle(''), isFalse);
    });
  });

  group('落盘：按库覆盖与层级模板分两个键，旧格式可读', () {
    test('图案与外观一起存，读回一致', () async {
      await LibraryBadge.setPattern(LibEntryKind.top, EntryPattern.lines);
      await LibraryBadge.setStyle(LibEntryKind.top,
          LibraryBadge.styleFor(LibEntryKind.top).copyWith(borderWidth: 2.5));
      final raw = await readPrefString(LibraryBadge.stylePrefsKey);
      expect(raw, isNotNull);
      SharedPreferences.setMockInitialValues(<String, Object>{
        LibraryBadge.stylePrefsKey: raw!,
      });
      LibraryBadge.applyStyleJson(null);
      expect(LibraryBadge.styleFor(LibEntryKind.top),
          kDefaultEntryStyle[LibEntryKind.top]);
      await LibraryBadge.load();
      expect(LibraryBadge.patternFor(LibEntryKind.top), EntryPattern.lines);
      expect(LibraryBadge.styleFor(LibEntryKind.top).borderWidth, 2.5);
    });

    test('旧格式（层级平铺 Map）仍能读，图案全默认', () {
      final legacy = jsonEncode(<String, dynamic>{
        'unit': <String, dynamic>{'w': 2.0, 'ba': 0.5, 'fa': 0.7},
      });
      LibraryBadge.applyStyleJson(jsonDecode(legacy));
      expect(LibraryBadge.styleFor(LibEntryKind.unit).borderWidth, 2.0);
      for (final k in LibEntryKind.values) {
        expect(LibraryBadge.patternFor(k), kDefaultEntryPattern[k]);
      }
    });

    test('按库覆盖单独落盘，读回不污染层级模板', () async {
      await LibraryBadge.setRowPattern(
          LibEntryKind.author, 'r-1', EntryPattern.lines);
      await LibraryBadge.setRowStyle(LibEntryKind.author, 'r-1',
          LibraryBadge.styleFor(LibEntryKind.author)
              .copyWith(borderAlpha: 0.9));
      final raw = await readPrefString(LibraryBadge.rowStylePrefsKey);
      expect(raw, isNotNull);
      SharedPreferences.setMockInitialValues(<String, Object>{
        LibraryBadge.rowStylePrefsKey: raw!,
      });
      await LibraryBadge.load();
      expect(LibraryBadge.patternForId(LibEntryKind.author, 'r-1'),
          EntryPattern.lines);
      expect(LibraryBadge.styleForId(LibEntryKind.author, 'r-1').borderAlpha,
          closeTo(0.9, 1e-9));
      expect(LibraryBadge.styleFor(LibEntryKind.author),
          kDefaultEntryStyle[LibEntryKind.author]);
    });

    test('按库表坏数据只清它自己', () async {
      LibraryBadge.applyStyleJson(<String, dynamic>{
        'style': <String, dynamic>{
          'basic': <String, dynamic>{'w': 1.9, 'ba': 0.4, 'fa': 0.8},
        },
      });
      SharedPreferences.setMockInitialValues(<String, Object>{
        LibraryBadge.rowStylePrefsKey: '{"style": 7, "pattern": []}',
      });
      // 只把**按库键**写成坏数据：层级模板键要留给 `load()` 自己读。
      // 若这里连 stylePrefsKey 一起清掉，读回的是默认值——测的就不是
      // 「坏数据不越界」而是「没写盘」。
      await LibraryBadge.saveStyle();
      final styleRaw = await readPrefString(LibraryBadge.stylePrefsKey);
      SharedPreferences.setMockInitialValues(<String, Object>{
        LibraryBadge.stylePrefsKey: styleRaw!,
        LibraryBadge.rowStylePrefsKey: '{"style": 7, "pattern": []}',
      });
      await LibraryBadge.load();
      expect(LibraryBadge.styleFor(LibEntryKind.basic).borderWidth, 1.9);
      expect(LibraryBadge.styleForId(LibEntryKind.basic, 'x'),
          LibraryBadge.styleFor(LibEntryKind.basic));
    });
  });

  group('占位不变：图案在底纹里，边框仍在前景层', () {
    test('chip 走按库的两层装饰（并传预览候选值）', () {
      final text = _src();
      // chip 底层调用仍按库、且新增 override 两个可选参（预览用）。
      expect(text.contains('fillDecorationForLib(kind, unitId, color,'),
          isTrue);
      expect(text.contains('overrideStyle: styleOverride'), isTrue);
      expect(text.contains('overridePattern: patternOverride'), isTrue);
      expect(text.contains('borderDecorationForLib(kind, unitId,'), isTrue);
      // 0.9.424：图案块自带底色，调用多传一个 fillAlpha（否则
      // BoxDecoration.image 会把同级 color 盖掉，底纹与底色一起看不见）。
      expect(text.contains('_patternImage(pat, argb'), isTrue);
      expect(text.contains('foregroundDecoration:'), isTrue);
    });

    test('override 参透传到两层装饰：候选值优先于落盘表', () {
      const cand = EntryStyle(
          borderWidth: 2.5, borderAlpha: 0.4, fillAlpha: 0.1, borderColor: 0xFFFF0000);
      final fill = LibraryBadge.fillDecorationForLib(
          LibEntryKind.unit, 'rel-x', 0xFF00FF00,
          overrideStyle: cand, overridePattern: EntryPattern.dots);
      // 有图案时底色画在图案块里（BoxDecoration.image 会盖住同级 color），
      // 所以这里断言的「浓度」由 decoration 的 image 承担。
      expect(fill.image, isNotNull); // dots = 非 none，必有图案
      final border = LibraryBadge.borderDecorationForLib(
          LibEntryKind.unit, 'rel-x', overrideStyle: cand);
      final b = (border.border as dynamic).top as dynamic;
      expect(b.width, closeTo(2.5, 1e-6));
    });

    test('不传 override 时仍读落盘表（真实上屏路径不变）', () {
      final plain = LibraryBadge.fillDecorationForLib(
          LibEntryKind.unit, 'rel-y', 0xFF223344);
      // unit 档默认 diagonal（非 none），底色进图案块，color 为 null。
      final st = LibraryBadge.styleForId(LibEntryKind.unit, 'rel-y');
      expect(st.fillAlpha, greaterThan(0));
      expect(plain.image, isNotNull);
    });

    test('图案颜色只由底色决定，且可见', () {
      expect(LibraryBadge.patternColorOn(0xFF2563EB),
          LibraryBadge.patternColorOn(0xFF2563EB));
      expect(LibraryBadge.patternColorOn(0xFF2563EB) & 0xFF000000, isNot(0),
          reason: '图案必须有可见的不透明度');
    });

    test('EntryStyle 没有圆角/字号入口（形状一致是硬约束）', () {
      final text = _src();
      final i = text.indexOf('class EntryStyle {');
      final j = text.indexOf('/// 三层级默认外观');
      final body = text.substring(i, j);
      expect(body.contains('radius'), isFalse);
      expect(body.contains('fontSize'), isFalse);
      expect(text.contains('const double kEntryRadius'), isTrue);
    });
  });
}
