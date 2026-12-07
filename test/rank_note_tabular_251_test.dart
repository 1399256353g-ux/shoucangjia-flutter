// 第二百五十一批（L14 补）：排行榜分数格子里的「最近访问」日期读数走等宽数字唯一出口。
//
// 缺口：`rank_metric.dart` 的 `RankScoreCell` 里，上方的类型行与下方的数值行
// 都已走 `withTabularNumerals`，中间那行 `note`（「最近访问」档的 `11-28`）
// 仍是比例字形。同一列里 `9-5` 与 `12-28` 的每位数宽不同，右对齐后逐行参差；
// 切换排序键时它还会与下面的数字一起重排，整格文字重心左右抖。
//
// 只换字体特性：9px / `height: 1.1` / `onSurfaceVariant`、读数入口与文案
// 一字未动。断言源码事实（不截图、不启页面、不碰媒体）。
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

String window(String src, int from, [int span = 700]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('排行榜分数格子 note 行：等宽数字', () {
    final metric = codeOf('lib/rank_metric.dart');

    test('note 行存在且经过唯一出口', () {
      final hit = metric.indexOf('note!.trim()');
      expect(hit, greaterThan(0), reason: 'note 行不见了：格子已换写法');
      final around = window(metric, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: 'note 行没走 withTabularNumerals（位数一变整格就蹭）');
    });

    test('note 行不得另写底层 fontFeatures', () {
      final hit = metric.indexOf('note!.trim()');
      final around = window(metric, hit, 400);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '只允许经过唯一出口，不得手写 FontFeature');
    });

    test('9px / height 1.1 / onSurfaceVariant 原样', () {
      final hit = metric.indexOf('note!.trim()');
      final around = window(metric, hit, 500);
      expect(around.contains('fontSize: 9'), isTrue);
      expect(around.contains('height: 1.1'), isTrue);
      expect(around.contains('onSurfaceVariant'), isTrue);
    });

    test('格子的类型行与数值行仍各自经过唯一出口（未回退）', () {
      expect(metric.contains("Text(text ?? '\$value'"), isTrue);
      final valueHit = metric.indexOf("Text(text ?? '\$value'");
      expect(valueHit, greaterThan(0));
      expect(window(metric, valueHit, 400).contains('withTabularNumerals('),
          isTrue);
    });

    test('唯一出口只补字体特性', () {
      final out = withTabularNumerals(const TextStyle(fontSize: 9, height: 1.1));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 9);
      expect(out.height, 1.1);
      expect(out.fontWeight, isNull);
    });
  });
}
