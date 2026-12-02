// 第一百八十一批（L14 补）：单元库爬虫设置里「同步源」区块的摘要必须走
// 等宽数字唯一出口。
//
// 缺口：`lib/collection_sync_panel.dart` 摘要那行是
//   `该单元库对应 N 个同步源 · M 个参与同步`
// N / M 都是比例字形。每勾/取消一个同步源就 setState 重写这一行，
// `9→10`、`99→100` 位数一变，「个同步源 · … 个参与同步」的起点就横挪，
// 同一页面里勾选框还在原处、读数却在左右蹭。
//
// 只换字体特性：11px 与 `cs.onSurfaceVariant` 原样保留；区块里其它文案
// （「未勾选的同步源不参与同步…」）没有计数，不动。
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
  group('单元库同步源摘要：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/collection_sync_panel.dart');

    test('摘要 Text 的样式经过 withTabularNumerals', () {
      final hit = src.indexOf('该单元库对应 ');
      expect(hit, greaterThan(0), reason: '摘要写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '摘要里的计数没走 withTabularNumerals（位数一变就横挪）');
    });

    test('11px 与 onSurfaceVariant 是已认可现状，不得顺手改', () {
      final hit = src.indexOf('该单元库对应 ');
      final tail = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('cs.onSurfaceVariant'), isTrue);
    });

    test('两个计数入口仍在（同步源总数 / 参与同步数）', () {
      expect(src.contains('个同步源'), isTrue);
      expect(src.contains('个参与同步'), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('区块只改这一处：无计数的那行说明保持原样式', () {
      final hit = src.indexOf('未勾选的同步源不参与同步');
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 200).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals'), isFalse,
          reason: '没有计数的文案不该被顺手改掉');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Color(0xFF778899)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.color, const Color(0xFF778899));
    });
  });
}
