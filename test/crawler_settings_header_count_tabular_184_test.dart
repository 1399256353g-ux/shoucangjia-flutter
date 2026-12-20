// 第一百八十四批（L14 补）：爬虫设置页顶部摘要必须走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `/爬虫设置` 页头是
//   `N 个库 · M 个单元库 · K 个有爬虫脚本`
// 三个计数同屏并列，加载完成或切换连接后整行重写。比例字形下
// `9→10`、`99→100` 位数一变，后面「个单元库」「个有爬虫脚本」的
// 起点就横挪；一行里三个数字各自跳动，读起来像在抖。
//
// 只换字体特性：12px / grey 全在 `kHintTextStyle` 里，出口不动它们；
// 文案、布局、三个计数入口一律原样。
// 只断言源码事实（不截图、不启页面）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';
import 'package:shoucangjia/text_styles.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('爬虫设置页头摘要：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('页头摘要的样式经过 withTabularNumerals', () {
      final hit = src.indexOf('个有爬虫脚本');
      expect(hit, greaterThan(0), reason: '页头文案变了，测试需同步更新');
      final head = src.substring((hit - 500).clamp(0, src.length), hit + 200);
      expect(head.contains('withTabularNumerals('), isTrue,
          reason: '页头三个计数没走 withTabularNumerals（位数一变就横挪）');
    });

    test('12px / grey 是已认可现状，不得顺手改', () {
      final hit = src.indexOf('个有爬虫脚本');
      final head = src.substring((hit - 500).clamp(0, src.length), hit + 200);
      // 样式仍复用 kHintTextStyle（12px + Colors.grey），不另写字号/颜色。
      expect(head.contains('kHintTextStyle'), isTrue);
    });

    test('两个计数入口仍在（单元库 / 有脚本的单元库；库计数已按 owner 要求删除）', () {
      final hit = src.indexOf('个有爬虫脚本');
      final head = src.substring((hit - 500).clamp(0, src.length), hit + 200);
      expect(head.contains('个库'), isFalse);
      expect(head.contains('个单元库'), isTrue);
      expect(head.contains('个有爬虫脚本'), isTrue);
    });

    test('该出口不得自带 fontFeatures（唯一出口在 text_numerals.dart）', () {
      final hit = src.indexOf('个有爬虫脚本');
      final head = src.substring((hit - 500).clamp(0, src.length), hit + 200);
      expect(head.contains('fontFeatures:'), isFalse);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(kHintTextStyle);
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, kHintTextStyle.fontSize);
      expect(base.color, kHintTextStyle.color);
    });
  });
}
