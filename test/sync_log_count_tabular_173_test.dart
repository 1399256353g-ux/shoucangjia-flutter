// 第一百七十三批（L14 补）：同步日志面板的四处读数必须走等宽数字唯一出口。
//
// 缺口：`lib/sync_log_panel.dart` 里都是「每轮同步就重写」的读数——
// - 轮次摘要 `成功 3 · 失败 1 · 删除 2 · 2.4s`（ExpansionTile 标题）；
// - 无逐条明细时的 `本轮失败 N 条`；
// - 明细被截断时的 `仅显示前 20 条（共 137）`；
// - 保留天数对话框右侧的 `$days`（1–90，滑杆拖动时每帧重写，32px 定宽格里
//   比例字形下 `9` 比 `10` 窄，数字会在格子里左右跳）。
// 比例字形下位数一变（9→10、99→100），同行后面的文字起点就横向挪。
//
// 四处都在 `lib/sync_log_panel.dart`，必须共用 `text_numerals.dart` 出口；
// 字号/字重/颜色原样保留（摘要 12px w600、失败条 11px、截断条 10px、
// 天数格子沿用主题默认）。
//
// 只断言源码事实（不截图、不启页面）。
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

String window(String src, int from, [int span = 260]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('同步日志读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/sync_log_panel.dart');

    test('轮次摘要（标题）经过唯一出口，12px/w600 原样', () {
      final hit = src.indexOf('title: Text(r.summary,');
      expect(hit, greaterThan(0), reason: '摘要写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '摘要没走 withTabularNumerals（成功/失败/删除位数一变就整行挪）');
      expect(tail.contains('fontSize: 12'), isTrue,
          reason: '12px 是已认可的现状，不得顺手改');
      expect(tail.contains('FontWeight.w600'), isTrue);
    });

    test('「本轮失败 N 条」经过唯一出口，11px 原样', () {
      final hit = src.indexOf("'本轮失败 \${r.fail} 条（无逐条明细）'");
      expect(hit, greaterThan(0), reason: '文案变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue);
      expect(tail.contains('fontSize: 11'), isTrue);
    });

    test('「仅显示前 N 条（共 M）」经过唯一出口，10px 原样', () {
      final hit = src.indexOf("'仅显示前 \$");
      expect(hit, greaterThan(0), reason: '文案变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue);
      expect(tail.contains('fontSize: 10'), isTrue);
    });

    test('保留天数格子的 \$days 经过唯一出口', () {
      final hit = src.indexOf("Text('\$days',");
      expect(hit, greaterThan(0), reason: '天数格子写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue);
      expect(tail.contains('TextAlign.end'), isTrue,
          reason: '右对齐是已认可的现状，不得顺手改');
    });

    test('本文件不得手写 fontFeatures:', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Color(0xFF334455)));
      expect(base.fontSize, 11);
      expect(base.color, const Color(0xFF334455));
      expect(base.fontFeatures, kTabularNumerals);
    });
  });
}
