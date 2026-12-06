// 第二百一十三批：作者主页「合并作者介绍」文案回到合并的真实依据（UID）。
//
// 缺口：`lib/main.dart` `_AuthorPageState` 信息区在 `authorSourceSummary`
// 非空时画的那一行提示是：
//   `来自 N 个库 · 同名作者已合并 · 可按库里作品分开看`
// 而合并只认 uid（`_libsWithMounts` 的 owner 2026-12-05 批注：
// 「现在按uid自动了」），服务端也按 `uid` 把跨库条目折成同一个人。
// 文案仍说「同名」，与实现是两件事：用户会以为改了名就会拆开，
// 也会以为同名不同 uid 会被并起来。
//
// owner 2026-12-06：
// 「主页词条下面的合并作者介绍改为同uid作者已合并，可按基础库分类显示作品」。
//
// 只改这一行文案：字号 11 / Colors.grey / 条件 `authorSourceSummary` /
// `ValueKey('author-merge-hint')` 原样，读数入口与其它界面一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

/// 以 [hit] 为中心取一段源码（前后各留一点），只用于结构断言。
String around(String src, int hit, {int before = 450, int after = 350}) {
  final from = (hit - before).clamp(0, src.length);
  final to = (hit + after).clamp(0, src.length);
  return src.substring(from, to);
}

void main() {
  group('作者主页合并提示：文案说 UID 与基础库分类', () {
    final src = codeOf('lib/main.dart');
    final hit = src.indexOf("ValueKey('author-merge-hint')");

    test('提示行还在（key 是既有契约）', () {
      expect(hit, greaterThan(0), reason: '合并提示行没了，测试需同步更新');
      expect(around(src, hit).contains('const ValueKey('), isTrue,
          reason: 'key 不得顺手换掉');
    });

    test('提示行改为「同 UID 作者已合并」', () {
      expect(around(src, hit).contains('同 UID 作者已合并'), isTrue,
          reason: '合并只认 uid，文案再写「同名」就是把实现说错');
    });

    test('后半句说明可按基础库分类看作品', () {
      final w = around(src, hit);
      expect(w.contains('可按基础库分类显示作品'), isTrue,
          reason: 'owner 原话是「可按基础库分类显示作品」，术语与全局一致');
      expect(w.contains('可按库里作品分开看'), isFalse,
          reason: '旧文案必须已被替换');
    });

    test('旧说法「同名作者已合并」不再上屏', () {
      expect(src.contains('同名作者已合并'), isFalse,
          reason: '同名不是合并依据');
    });

    test('条件、字号与颜色原样保留', () {
      final w = around(src, hit);
      expect(w.contains('authorSourceSummary(_libs).isNotEmpty'), isTrue,
          reason: '单库作者仍不该出现这行提示');
      expect(w.contains('fontSize: 11'), isTrue,
          reason: '字号属于已认可现状');
      expect(w.contains('Colors.grey'), isTrue,
          reason: '颜色属于已认可现状');
    });

    test('读数入口未改：仍走 authorSourceSummary', () {
      expect(around(src, hit).contains("'\${authorSourceSummary(_libs)}'"),
          isTrue, reason: '「来自 N 个库」的口径不得改动');
    });
  });
}
