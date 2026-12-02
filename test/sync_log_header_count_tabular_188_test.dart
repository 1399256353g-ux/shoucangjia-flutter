// 第一百八十八批（L14 补）：同步日志面板的头部摘要与「展开全部」按钮也走等宽数字唯一出口。
//
// 缺口：`lib/sync_log_panel.dart` 里还有两处同级读数没走出口——
// - 头部摘要 `保留 7 天 · 最近 12 次同步（共 137）`：刷新一次就重写，
//   轮次 `9→10`、服务端总数 `99→100` 位数一变，紧跟的「次同步」「（共 …）」
//   起点就横挪；
// - 折叠按钮 `展开全部 N 条（服务端共 M）`：每轮同步后文案换长度，两个计数
//   位数一变，按钮宽度与文字位置一起跳。
// 第 173 批（轮次摘要/失败条/截断条/天数格子）与第 187 批（缓存占用）已在同一
// 文件体系内收口，此两处是同一条规则的漏抄。
//
// 只改样式：摘要 10px + `cs.onSurfaceVariant`、按钮 11.5px 全部原样；
// 三个读数入口与文案一字未动。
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
  group('同步日志头部读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/sync_log_panel.dart');

    test('「保留 N 天 · 最近 N 次同步（共 N）」经过唯一出口', () {
      final hit = src.indexOf("'保留 \${log.keptDays} 天");
      expect(hit, greaterThan(0), reason: '头部摘要文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '头部摘要没走 withTabularNumerals（轮次位数一变整行就挪）');
      expect(around.contains('fontSize: 10'), isTrue,
          reason: '10px 是已认可的现状，不得顺手改');
      expect(around.contains('cs.onSurfaceVariant'), isTrue,
          reason: '颜色是已认可的现状，不得顺手改');
    });

    test('头部三个读数入口原样保留（保留天数 / 本地轮次 / 服务端总数）', () {
      final hit = src.indexOf("'保留 \${log.keptDays} 天");
      final around = window(src, hit);
      expect(around.contains('log.keptDays'), isTrue, reason: '保留天数入口丢了');
      expect(around.contains('log.runs.length'), isTrue, reason: '本地轮次入口丢了');
      expect(around.contains('log.total'), isTrue, reason: '服务端总数入口丢了');
    });

    test('「展开全部 N 条（服务端共 M）」经过唯一出口，11.5px 原样', () {
      final hit = src.indexOf("'展开全部 \$");
      expect(hit, greaterThan(0), reason: '展开按钮文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '展开按钮没走 withTabularNumerals');
      expect(around.contains('fontSize: 11.5'), isTrue,
          reason: '11.5px 是已认可的现状，不得顺手改');
      expect(around.contains('log.runs.length'), isTrue);
      expect(around.contains('log.total'), isTrue);
    });

    test('本文件不再手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse);
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口只加字体特性，不改字号/颜色', () {
      final out = withTabularNumerals(const TextStyle(fontSize: 10));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 10);
      expect(out.color, isNull);
      expect(out.inherit, isTrue);
    });
  });
}
