// 0.9.393 第一百三十七批：颜色来源表收成私有 + 一条编解码。
//
// 以前 `colorSource` / `basicSource` 是公开可变 Map，表里存的是 'auto'/'custom'
// 线上写法（不是枚举名），测试与设置页可以绕过写入口直接塞值。本轮三件事：
//  1) 表私有，只能经 setSource 写、sourceFor 读、applySourceJson 读盘；
//  2) 「继承顶级」= 缺省值不写表（旧实现会写 'inherit' 这个读回不认的名字）；
//  3) 未知名字读盘时丢弃，不会变成第三种编码再被写回盘。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/library_badge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LibraryBadge.applySourceJson(const <String, dynamic>{});
    LibraryBadge.applySourceJson(const <String, dynamic>{}, basic: true);
  });

  test('来源表不再对外公开（源码级）', () {
    final file = File('lib/library_badge.dart').readAsStringSync();
    expect(file.contains('static final Map<String, String> _colorSource'), isTrue);
    expect(file.contains('static final Map<String, String> _basicSource'), isTrue);
    expect(
        RegExp(r'static final Map<String, String> colorSource\s*=')
            .hasMatch(file),
        isFalse);
    expect(
        RegExp(r'static final Map<String, String> basicSource\s*=')
            .hasMatch(file),
        isFalse);
  });

  test('继承顶级不写表：表里只有显式设过的条目', () async {
    await LibraryBadge.setSource('u1', BadgeColorSource.autoAssign);
    // 0.9.396：表里存枚举名（与图案表同一套编码）；旧盘 'auto' 仍可读。
    expect(LibraryBadge.sourceSnapshot(), {'u1': 'autoAssign'});
    await LibraryBadge.setSource('u1', BadgeColorSource.inheritTop);
    expect(LibraryBadge.sourceSnapshot(), isEmpty);
    expect(LibraryBadge.sourceFor('u1'), BadgeColorSource.inheritTop);
  });

  test('两张表互不串：单元库设 auto 不影响基础库同名 id', () async {
    await LibraryBadge.setSource('x', BadgeColorSource.autoAssign);
    expect(LibraryBadge.sourceForBasic('x'), BadgeColorSource.inheritTop);
    await LibraryBadge.setSource('x', BadgeColorSource.fixedCustom, basic: true);
    expect(LibraryBadge.sourceForBasic('x'), BadgeColorSource.fixedCustom);
    expect(LibraryBadge.sourceFor('x'), BadgeColorSource.autoAssign);
  });

  test('读盘丢弃未知名字，编码不会写回', () {
    LibraryBadge.applySourceJson({'a': 'auto', 'b': 'who-knows', 'c': 'custom'});
    expect(LibraryBadge.sourceSnapshot(), {'a': 'autoAssign', 'c': 'fixedCustom'});
    expect(jsonDecode(LibraryBadge.encodeSources()),
        {'a': 'autoAssign', 'c': 'fixedCustom'});
  });

  // 0.9.396：两套编码收成一套（枚举名）。旧盘上的 'auto'/'custom' 只读兼容，
  // 下一次落盘自动换成新写法——不丢设置、不需要迁移脚本。
  test('旧盘 auto/custom 读得懂，落盘后自动换成新写法', () {
    LibraryBadge.applySourceJson({'a': 'auto', 'c': 'custom'});
    expect(LibraryBadge.sourceFor('a'), BadgeColorSource.autoAssign);
    expect(LibraryBadge.sourceFor('c'), BadgeColorSource.fixedCustom);
    expect(jsonDecode(LibraryBadge.encodeSources()),
        {'a': 'autoAssign', 'c': 'fixedCustom'});
  });

  test('新写法往返稳定，不会混进旧名字', () {
    LibraryBadge.applySourceJson({'a': 'autoAssign'});
    expect(LibraryBadge.encodeSources(), '{"a":"autoAssign"}');
  });

  test('落盘 → 读盘往返只剩一条编码', () async {
    await LibraryBadge.setSource('u1', BadgeColorSource.fixedCustom);
    await LibraryBadge.setSource('b1', BadgeColorSource.autoAssign, basic: true);
    final sp = await SharedPreferences.getInstance();
    final unitRaw = sp.getString(LibraryBadge.colorSourcePrefsKey);
    final basicRaw = sp.getString(LibraryBadge.basicSourcePrefsKey);
    expect(unitRaw, isNotNull);
    expect(basicRaw, isNotNull);
    LibraryBadge.applySourceJson(const <String, dynamic>{});
    LibraryBadge.applySourceJson(const <String, dynamic>{}, basic: true);
    LibraryBadge.applySourceJson(jsonDecode(unitRaw!));
    LibraryBadge.applySourceJson(jsonDecode(basicRaw!), basic: true);
    expect(LibraryBadge.sourceFor('u1'), BadgeColorSource.fixedCustom);
    expect(LibraryBadge.sourceForBasic('b1'), BadgeColorSource.autoAssign);
  });

  test('坏数据清空表不抛异常', () async {
    await LibraryBadge.setSource('u1', BadgeColorSource.autoAssign);
    LibraryBadge.applySourceJson(null);
    expect(LibraryBadge.sourceSnapshot(), isEmpty);
    LibraryBadge.applySourceJson(const <String>[]);
    expect(LibraryBadge.sourceSnapshot(), isEmpty);
  });

  test('快照不可变，改不动真表', () async {
    await LibraryBadge.setSource('u1', BadgeColorSource.autoAssign);
    final snap = LibraryBadge.sourceSnapshot();
    expect(() => snap['u1'] = 'custom', throwsUnsupportedError);
    expect(LibraryBadge.sourceFor('u1'), BadgeColorSource.autoAssign);
  });
}