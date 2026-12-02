// 第一百八十批（L14 补）：建作者目录页的四处计数读数必须走等宽数字唯一出口。
//
// 缺口：`lib/unit_author_mount_page.dart` 里都是「勾选一变就重写」的读数——
// - 对话框里 `将在选中的 N 个基础库下建 @作者 目录`（每勾一个库重写一次）；
// - FAB `建作者目录（N）`（同上，按钮宽度随 N 变）；
// - 分组标题 `跨基础库合并 N` / `同名自动合并 N`（拆出、钉住都会改 N）；
// - 自动合并行副标题 `N 个基础库 · 同名自动合并`。
// 比例字形下 `9→10` 位数一变，后面固定文案的起点就横挪，FAB 正中文字跟着左右蹭。
//
// 四处都在 `lib/unit_author_mount_page.dart`，必须共用 `text_numerals.dart` 出口；
// 字号/字重/颜色原样保留（对话框提示沿用 kHintTextStyle 12px/grey、
// 分组标题 12px w600、副标题 11px、FAB 沿用按钮主题默认）。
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

void main() {
  group('建作者目录页读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/unit_author_mount_page.dart');

    test('对话框提示经过唯一出口，kHintTextStyle 原样', () {
      final hit = src.indexOf('将在选中的 \${_pickedBasics.length} 个基础库下建');
      expect(hit, greaterThan(0), reason: '提示文案变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 300).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals(kHintTextStyle)'), isTrue,
          reason: '对话框里的计数没走 withTabularNumerals（位数一变就横挪）');
    });

    test('FAB「建作者目录（N）」经过唯一出口', () {
      final hit = src.indexOf("label: Text('建作者目录（\${_pickedBasics.length}）'");
      expect(hit, greaterThan(0), reason: 'FAB 文案变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 260).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue);
    });

    test('分组标题（_sectionTitle）经过唯一出口，12px/w600 原样', () {
      final hit = src.indexOf('Widget _sectionTitle(String text)');
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue);
      expect(tail.contains('fontSize: 12'), isTrue);
      expect(tail.contains('FontWeight.w600'), isTrue);
    });

    test('自动合并行副标题经过唯一出口，11px 原样', () {
      final hit = src.indexOf("个基础库 · 同名自动合并");
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue);
      expect(tail.contains('fontSize: 11'), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('四个计数入口仍在', () {
      expect(src.contains('跨基础库合并 \${multiLib.length}'), isTrue);
      expect(src.contains('同名自动合并 \${auto.length}'), isTrue);
      expect(src.contains('\${_libsOf(g).length} 个基础库'), isTrue);
    });

    test('出口本身不改字号/字重/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w600));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.fontWeight, FontWeight.w600);
    });
  });
}
