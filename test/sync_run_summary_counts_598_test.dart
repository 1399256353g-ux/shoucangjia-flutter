import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/count_label.dart';
import 'package:shoucangjia/sync_ledger.dart';

/// 同步日志每张轮次卡的摘要（`成功 N · 失败 N · 删除 N`）必须走
/// `formatCount` 唯一出口：成功数是只增不减的累计量，一个库一轮全量就到
/// 五六位；同面板页头（0.9.584）已是缩写口径，标题不能还铺原文数字。
void main() {
  group('轮次摘要的三个计数走唯一出口', () {
    test('万级成功数走缩写，不出现原文七位数字', () {
      const r = SyncRun(id: 'a', ok: 1234567, total: 1234567);
      final s = r.summary;
      expect(s.contains('成功 ${formatCount(1234567)}'), isTrue);
      expect(s.contains('成功 123.4万'), isTrue);
      expect(s.contains('1234567'), isFalse,
          reason: '摘要里不得出现未缩写的原始计数');
    });

    test('小计数与模板原样：成功 3 / 失败 1 / 删除 2 的分段都在', () {
      const r = SyncRun(id: 'b', ok: 3, fail: 1, deleted: 2);
      final s = r.summary;
      expect(s.contains('成功 3'), isTrue);
      expect(s.contains('失败 1'), isTrue);
      expect(s.contains('删除 2'), isTrue);
      // 分隔符与顺序不变
      expect(s.contains(' · '), isTrue);
    });

    test('失败/删除为 0 时不显示这两段（既有判断保留）', () {
      const r = SyncRun(id: 'c', ok: 5);
      final s = r.summary;
      expect(s.contains('失败'), isFalse);
      expect(s.contains('删除'), isFalse);
    });

    test('服务端把计数写成 -1 时读成 0，而不是负数字面', () {
      const r = SyncRun(id: 'd', ok: -1, fail: 0);
      final s = r.summary;
      expect(s.contains('成功 0'), isTrue);
      expect(s.contains('成功 -1'), isFalse);
    });

    test('源码事实：三处插值都已带 formatCount，裸插值不得复活', () {
      final src = File('lib/sync_ledger.dart').readAsStringSync();
      expect(src.contains("'成功 \${formatCount(ok)}'"), isTrue);
      expect(src.contains("'失败 \${formatCount(fail)}'"), isTrue);
      expect(src.contains("'删除 \${formatCount(deleted)}'"), isTrue);
      expect(src.contains("'成功 \$ok'"), isFalse);
      expect(src.contains("'失败 \$fail'"), isFalse);
      expect(src.contains("'删除 \$deleted'"), isFalse);
      expect(src.contains("import 'count_label.dart';"), isTrue);
    });

    test('显示口径与比较口径分开：失败/删除仍按原值判断是否展示', () {
      final src = File('lib/sync_ledger.dart').readAsStringSync();
      expect(src.contains('if (fail > 0)'), isTrue);
      expect(src.contains('if (deleted > 0)'), isTrue);
    });
  });
}
