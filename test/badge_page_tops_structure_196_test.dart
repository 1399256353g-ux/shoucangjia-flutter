// 第一百九十六批：库词条配色页的「媒体库」分组必须与首页/筛选面板同源。
//
// 缺口：本页 `_loadLibs()` 曾经自己写 `root.children` 当媒体库。
// 单连接时树根自己就是媒体库，children 是单元库 —— 于是设置页把每个
// 单元库都写成「媒体库 · X」（owner 2026-12-05：「库词条设置还没改过来」），
// 真正的媒体库反而不在列表里。0.9.486 首页修过同一个 bug，但只修了首页
// 与筛选面板。这一批把本页收口到 `LibMeta.tops` 同一出口。
//
// 只断言源码事实 + 现有结构判定的行为（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/main.dart';
import 'package:shoucangjia/unit_library.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('库词条配色页：媒体库分组走 LibMeta.tops 唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('页内不再自己按 root.children 取媒体库', () {
      // 页面类体窗（从 _loadLibs 起到其它方法前）内不得出现 `root.children`。
      final from = src.indexOf('class _LibraryBadgeColorsPageState');
      expect(from, greaterThan(0), reason: '配色页类名变了，测试需同步更新');
      final rest = src.substring(from);
      final nextClass = rest.indexOf('\nclass ', 1);
      final pageBody = nextClass > 0 ? rest.substring(0, nextClass) : rest;
      expect(pageBody.contains('root.children'), isFalse,
          reason: '配色页又开始自己按 children 判媒体库了（单连接时那是单元库）');
    });

    test('媒体库列表由 m.tops 填充', () {
      final from = src.indexOf('class _LibraryBadgeColorsPageState');
      final pageBody = src.substring(from);
      expect(pageBody.contains('for (final u in m.tops)'), isTrue,
          reason: '媒体库分组没走 LibMeta.tops');
    });

    test('空壳媒体库不进分组（isEmpty 过滤仍在）', () {
      final from = src.indexOf('class _LibraryBadgeColorsPageState');
      final pageBody = src.substring(from);
      expect(pageBody.contains('if (!u.isEmpty) u'), isTrue,
          reason: '空壳分组过滤丢了');
    });
  });

  group('结构事实：单连接树根就是媒体库', () {
    UnitLibrary leaf() => UnitLibrary(
          node: const LibNode(id: 'T1/MID/LEAF', rel: 'T1/MID/LEAF', name: 'LEAF'),
          basics: const [],
          children: const [],
        );
    UnitLibrary tree() => UnitLibrary(
          node: const LibNode(id: 'secret', rel: '', name: 'SECRET'),
          basics: const [],
          children: [
            UnitLibrary(
              node: const LibNode(id: 'T1', rel: 'T1', name: 'T1'),
              basics: const [],
              children: [
                UnitLibrary(
                  node: const LibNode(id: 'T1/MID', rel: 'T1/MID', name: 'MID'),
                  basics: const [],
                  children: [leaf()],
                ),
              ],
            ),
          ],
        );

    test('tops 只返回树根，children 是单元库', () {
      final t = tree();
      final meta = LibMeta(
        basics: const [],
        stats: const {},
        unitTree: t,
        units: flattenUnits(t),
        basicToUnit: unitOfBasics(t),
      );
      expect(meta.tops.map((u) => u.id).toList(), ['secret']);
      expect(meta.tops.single.children.map((u) => u.id).toList(), ['T1']);
    });

    test('树根没有单元库时不返回空壳分组', () {
      final empty = UnitLibrary(
        node: const LibNode(id: 'secret', rel: '', name: 'SECRET'),
        basics: const [],
        children: const [],
      );
      final meta = LibMeta(
        basics: const [],
        stats: const {},
        unitTree: empty,
        units: flattenUnits(empty),
        basicToUnit: unitOfBasics(empty),
      );
      expect(meta.tops, isEmpty);
    });
  });
}
