// 第一百九十二批（L14 补）：各库排行页「N 个库参与」读数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `LibraryRankPage` 顶部一行写着
// `N 个库参与[ · 已跳过 M 个离线库] · 统计来自服务端 · <周期>（当前为服务端全量口径）`
// —— 每次拉榜、库上线/离线都会重写。比例字形下 1 比 0 窄，`9→10` 个库、
// `9→10` 个离线库位数一变，紧跟的中文起点就横挪；「已跳过 M 个离线库」
// 整段出现/消失时，后面两段还会再挪一次。同页作者排行读数（第十六出口）
// 已走唯一出口，这一行是同一条规则的漏抄。
//
// 只改样式：11px / `Colors.grey` 原样传入，文案与两个读数入口一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 900]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('各库排行「N 个库参与」：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    // owner 2026-12-08 加了层级筛选：读数要与下面实际列出的行一致，
    // 入口从「全部行」改成本页的 `shown`（= 筛选后的行）。
    final hit = src.indexOf("'\${shown.length} 个库参与'");

    test('「N 个库参与」经过唯一出口', () {
      expect(hit, greaterThan(0), reason: '排行参与读数文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '排行参与读数没走 withTabularNumerals（位数一变整行就横挪）');
    });

    test('两个读数入口原样保留（参与库数 / 跳过库数）', () {
      final around = window(src, hit);
      expect(around.contains('\${shown.length}'), isTrue, reason: '参与库数入口丢了');
      // 第二百四十九批：跳过库数改成与 `shown` 同口径的 `skippedShown`
      // （层级筛选后重新计数），入口名变了，语义仍是「当前视图的跳过库数」。
      expect(around.contains('\$skippedShown'), isTrue, reason: '跳过库数入口丢了');
    });

    test('11px / 灰色原样传入（不改字号颜色）', () {
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue, reason: '该行应保持 11px');
      expect(around.contains('Colors.grey'), isTrue, reason: '该行应保持灰色');
      final out = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Colors.grey));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
      expect(out.color, Colors.grey);
    });

    test('文案一字未动', () {
      final around = window(src, hit);
      expect(around.contains('个库参与'), isTrue);
      expect(around.contains('已跳过 \$skippedShown 个离线库'), isTrue);
      expect(around.contains('统计来自服务端'), isTrue);
      expect(around.contains('（当前为服务端全量口径）'), isTrue,
          reason: '文案被改动了，本批只允许改字体特性');
    });

    test('本行不得再手写 fontFeatures（只走唯一出口）', () {
      final around = window(src, hit);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '该行出现了手写 fontFeatures（应经 text_numerals 出口）');
    });
  });
}
