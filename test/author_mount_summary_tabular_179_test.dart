// 第一百七十九批（L14 补）：作者目录弹层的计数摘要必须走等宽数字唯一出口。
//
// 缺口：`lib/author_mount_sheet.dart` 列表顶部那行摘要是
//   `共 N 个基础库 · M 个文件夹 · 跨 K 个单元库`
// 三个数字全是比例字形：`9→10`、`999→1000` 位数一变，「个基础库/个文件夹」
// 的起点就横挪，同一作者换一次挂载结果整行都会左右蹭。
//
// 只换字体特性：11.5px 与 `Colors.grey` 原样保留。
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
  group('作者目录摘要：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/author_mount_sheet.dart');

    test('摘要 Text 的样式经过 withTabularNumerals', () {
      final hit = src.indexOf('共 \${mounts.libCount} 个基础库');
      expect(hit, greaterThan(0), reason: '摘要写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 600).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '摘要里的计数没走 withTabularNumerals（位数一变就横挪）');
    });

    test('11.5px 与 grey 是已认可现状，不得顺手改', () {
      final hit = src.indexOf('withTabularNumerals(');
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 300).clamp(0, src.length));
      expect(tail.contains('fontSize: 11.5'), isTrue);
      expect(tail.contains('color: Colors.grey'), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('摘要三个计数入口仍在（同库/文件夹/跨单元库）', () {
      expect(src.contains('\${mounts.dirCount} 个文件夹'), isTrue);
      expect(src.contains('跨 \${units.length} 个单元库'), isTrue);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11.5, color: Colors.grey));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11.5);
      expect(base.color, Colors.grey);
    });
  });
}
