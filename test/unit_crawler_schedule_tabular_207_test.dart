// 第二百零七批（L14 补）：单元库爬虫配置页顶部「运行记录」摘要走等宽数字唯一出口。
//
// 缺口：`lib/unit_crawler_page.dart` 的 `_ScheduleSummary` 两行读数——
//   1) `上次运行 MM-dd HH:mm[ · 快检/全量][ · 退出码/已完成]`
//   2) `下次快检 … · 下次全量 … · 本小时已快检 N 次（每小时最多 3 次）`
// ——此前直接挂在 `TextStyle(fontSize: 11, color: onSurfaceVariant)` 上，是比例字形。
// 计划余量每次刷新都会重算、`本小时已快检` 每跑一轮加一：`3→10` 位数一变，
// 后面「次（每小时最多 3 次）」的起点就横挪；同一张卡两行左对齐，行宽一跳
// 整块摘要的文字重心都在动。同页脚本列表 / 同步日志面板早已走唯一出口，
// 这两行是同一规则的漏抄。
//
// 只换字体特性：11px / `onSurfaceVariant` 原样；时间与计数入口
// （`_t(...)` / `intOf(schedule['quickRunsHour'])`）与文案一字未动。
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

String window(String src, int from, [int span = 420]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('爬虫配置页运行记录摘要：走等宽数字唯一出口', () {
    final src = codeOf('lib/unit_crawler_page.dart');

    test('摘要样式经过唯一出口，11px / onSurfaceVariant 原样', () {
      final hit = src.indexOf('final style = ');
      expect(hit, greaterThan(0), reason: '摘要样式定义不见了，测试需同步更新');
      final around = window(src, hit, 260);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '摘要两行都是会变的数字，没走 withTabularNumerals 就会横跳');
      expect(around.contains('fontSize: 11'), isTrue, reason: '字号必须原样');
      expect(around.contains('onSurfaceVariant'), isTrue, reason: '颜色必须原样');
    });

    test('两行文案与读数入口未改', () {
      expect(src.contains("'上次运行 \${_t(schedule['lastRun'])}'"), isTrue,
          reason: '上次运行读数入口必须原样');
      expect(src.contains("'下次快检 \${_t(schedule['nextQuick'])} · "
          "下次全量 \${_t(schedule['nextFull'])}'"), isTrue,
          reason: '下次运行读数入口必须原样');
      expect(src.contains('本小时已快检 \$qh 次（每小时最多 3 次）'), isTrue,
          reason: '快检次数文案必须原样');
      expect(src.contains("intOf(schedule['quickRunsHour'])"), isTrue,
          reason: '快检次数入口必须原样');
    });

    test('文件已 import text_numerals.dart（唯一出口在本文件内可用）', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      const base = Color(0xFF112233);
      final styled = withTabularNumerals(
          const TextStyle(fontSize: 11, color: base));
      expect(styled.fontFeatures, same(kTabularNumerals));
      expect(styled.fontSize, 11);
      expect(styled.color, base);
    });
  });
}
