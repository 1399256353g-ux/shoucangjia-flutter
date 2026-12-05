// 第一百九十九批（L14 补）：单元库「作者分组」卡片副标题也走等宽数字唯一出口。
//
// 缺口：`lib/unit_author_mount_page.dart` 的手动组卡片副标题 `g.summary`
// （由 `authorMergeSummary` 拼出 `合并 N 个文件夹 · 含 M 个作者名 · K 作品`）
// 仍用比例字形。拆出、钉住、重新分配都会让这段读数整段重写：
// `9→10` 个文件夹、`9→10` 个作者名位数一变，后面紧跟的「个文件夹」「个作者名」
// 与 ` · ` 分隔符的起点就横挪。
//
// 同一页的建目录提示（180 批）、分组标题、自动合并行都已走唯一出口，
// 这一行是同一规则的漏抄。只换字体特性：11px / grey 原样；读数入口
// （`g.summary`）与文案组装处（`authorMergeSummary`）一字未动。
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

String window(String src, int from, [int span = 360]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('单元库作者分组摘要：走等宽数字唯一出口', () {
    final src = codeOf('lib/unit_author_mount_page.dart');
    final groups = codeOf('lib/unit_author_groups.dart');

    test('分组卡副标题 g.summary 经过唯一出口，11px / grey 原样', () {
      final hit = src.indexOf('Text(g.summary,');
      expect(hit, greaterThan(0), reason: '副标题不再是 `Text(g.summary,`，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '分组摘要没走 withTabularNumerals（位数一变整段就横挪）');
      expect(around.contains('fontSize: 11'), isTrue, reason: '字号必须原样 11px');
      expect(around.contains('color: Colors.grey'), isTrue,
          reason: '颜色必须原样 grey');
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('摘要仍是唯一拼装口 authorMergeSummary，三处计数都在', () {
      expect(groups.contains('String authorMergeSummary('), isTrue);
      expect(groups.contains('个文件夹'), isTrue);
      expect(groups.contains('个作者名'), isTrue);
      expect(groups.contains('作品'), isTrue);
    });

    test('出口本身不改字号/颜色', () {
      final base =
          withTabularNumerals(const TextStyle(fontSize: 11, color: Colors.grey));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.color, Colors.grey);
    });

    test('同一页其它计数出口未被改坏（180 批契约仍在）', () {
      expect(src.contains('withTabularNumerals(kHintTextStyle)'), isTrue);
      expect(src.contains('withTabularNumerals(const TextStyle(fontSize: 11))'),
          isTrue);
    });
  });
}
