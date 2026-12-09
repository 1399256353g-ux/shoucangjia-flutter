// 第二百九十九批：删除监测页头摘要的三个计数走 formatCount 唯一出口。
//
// 缺口：`DeletedStats.label` 是删除监测页头那半句
// `已删除 3 · 抓取失败 1（可重试） · 已落地 2`。删除日志按批次累积，
// 跑几个月就是四位数往上，而**同一行**前半句的 `共 N 条` 早已走
// `formatCount`（`main.dart` 删除监测页头）→ 同一屏出现
// 「共 3.2k 条 · 已删除 3200」两个写法，用户会以为两处不是同一份数据。
//
// 只改文案出口：`if (failed > 0)` / `if (landed > 0)` 的展示判断仍用原值。
// 只断言纯逻辑与源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';
import 'package:shoucangjia/deleted_monitor.dart';

void main() {
  group('页头摘要：万级计数走缩写', () {
    test('12345 条已删除 → `1.2万`，不出现原文', () {
      const st = DeletedStats(deleted: 12345);
      expect(formatCount(st.deleted), '1.2万');
      final label = st.label;
      expect(label, contains('已删除 1.2万'));
      expect(label.contains('12345'), isFalse, reason: '实际：$label');
    });

    test('三处计数同时超万位：每段都是缩写', () {
      const st = DeletedStats(
          deleted: 12345, failed: 23456, landed: 34567);
      final label = st.label;
      expect(label, contains('已删除 1.2万'));
      expect(label, contains('抓取失败 2.3万（可重试）'));
      expect(label, contains('已落地 3.4万'));
      for (final raw in ['12345', '23456', '34567']) {
        expect(label.contains(raw), isFalse,
            reason: '裸计数 $raw 仍在文案里：$label');
      }
    });

    test('小计数模板原样（不到千位不缩写）', () {
      const st = DeletedStats(deleted: 3, failed: 1, landed: 2);
      expect(st.label, '已删除 3 · 抓取失败 1（可重试） · 已落地 2');
    });

    test('0 的两段仍不显示', () {
      const st = DeletedStats(deleted: 7);
      expect(st.label, '已删除 7');
      expect(st.label.contains('抓取失败'), isFalse);
      expect(st.label.contains('已落地'), isFalse);
    });
  });

  group('源码事实：唯一出口不复活裸插值', () {
    String stripComments(String s) => s
        .split('\n')
        .map((l) => l.trimLeft().startsWith('//') ? '' : l)
        .join('\n');

    test('label 三处都是 formatCount，展示判断仍用原值', () {
      final raw = File('lib/deleted_monitor.dart').readAsStringSync();
      final src = stripComments(raw);
      final start = src.indexOf('String get label {');
      expect(start, greaterThan(0));
      final body = src.substring(start, start + 500);
      expect(body.contains(r'已删除 ${formatCount(deleted)}'), isTrue,
          reason: '已删除 段未走 formatCount');
      expect(body.contains(r'抓取失败 ${formatCount(failed)}（可重试）'), isTrue,
          reason: '抓取失败 段未走 formatCount');
      expect(body.contains(r'已落地 ${formatCount(landed)}'), isTrue,
          reason: '已落地 段未走 formatCount');
      expect(body.contains('if (failed > 0)'), isTrue,
          reason: '展示判断不该换成缩写值');
      expect(body.contains('if (landed > 0)'), isTrue);
      // 裸插值不得复活（如 `已删除 $deleted`）。
      expect(body.contains(r'已删除 $deleted'), isFalse);
      expect(body.contains(r'抓取失败 $failed'), isFalse);
      expect(body.contains(r'已落地 $landed'), isFalse);
    });

    test('count_label 已 import', () {
      final src = File('lib/deleted_monitor.dart').readAsStringSync();
      expect(src.contains("import 'count_label.dart';"), isTrue);
    });
  });
}
