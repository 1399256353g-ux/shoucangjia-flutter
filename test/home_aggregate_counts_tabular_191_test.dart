// 第一百九十一批（L14 补）：主页/媒体库页顶部的聚合读数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `_body()` 顶部一行写着
// `聚合 N 条连接[ · 已断连 M 条] · K 个已注册库（同 id 只显示一次）`
// —— 每次刷新、重连、增删连接或库都会重写。比例字形下 1 比 0 窄，
// `9→10` 条连接、`99→100` 个库位数一变，紧跟的「条连接」「个已注册库」
// 起点就横挪；「已断连 M 条」这一段出现/消失时，后面两段还会再挪一次。
// 同页分节副标题（第二十三出口）、页头摘要（第二十二出口）都已走唯一
// 出口，这一行是同一条规则的漏抄。
//
// 只改样式：11px / `Colors.grey` 原样传入，文案与三个读数入口一字未动。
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

String window(String src, int from, [int span = 460]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('主页聚合读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final hit = src.indexOf("'聚合 \${servers.length} 条连接'");

    test('「聚合 N 条连接 · K 个已注册库」经过唯一出口', () {
      expect(hit, greaterThan(0), reason: '聚合读数文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '聚合读数没走 withTabularNumerals（位数一变整行就横挪）');
    });

    test('三个计数入口原样保留（连接数 / 断连数 / 已注册库数）', () {
      final around = window(src, hit);
      expect(around.contains('\${servers.length}'), isTrue, reason: '连接数入口丢了');
      expect(around.contains('\$disconnected'), isTrue, reason: '断连数入口丢了');
      expect(around.contains('\${libs.length}'), isTrue, reason: '已注册库数入口丢了');
    });

    test('11px / 灰色原样传入（不改字号颜色）', () {
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue,
          reason: '聚合读数应保持 11px');
      expect(around.contains('Colors.grey'), isTrue,
          reason: '聚合读数应保持灰色');
      final out = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Colors.grey));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
      expect(out.color, Colors.grey);
    });

    test('文案一字未动', () {
      final around = window(src, hit, 520);
      expect(around.contains('条连接'), isTrue);
      expect(around.contains('已断连 \$disconnected 条'), isTrue);
      expect(around.contains('个已注册库（同 id 只显示一次）'), isTrue,
          reason: '文案被改动了，本批只允许改字体特性');
    });

    test('出口只加字体特性，不改字号/颜色', () {
      final out = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Colors.grey));
      expect(out.inherit, isTrue);
    });
  });
}
