import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/count_label.dart';

/// 同步日志面板的服务端总数必须走 formatCount 唯一出口：
/// 头部「（共 N）」、折叠按钮「（服务端共 N）」、明细截断行「（共 N）」。
/// 同屏紧邻的轮次卡已走缩写口径，总数不能铺开原文数字。
void main() {
  test('formatCount 对大数给缩写而非原文', () {
    expect(formatCount(1234567), '123.4万');
    expect(formatCount(1234567).contains('1234567'), isFalse);
  });

  test('面板三处总数插值均已带 formatCount', () {
    final src = File('lib/sync_log_panel.dart').readAsStringSync();
    expect(src.contains("（共 \${formatCount(log.total)}）"), isTrue,
        reason: '头部总数应走 formatCount');
    expect(src.contains("（服务端共 \${formatCount(log.total)}）"), isTrue,
        reason: '折叠按钮总数应走 formatCount');
    expect(src.contains("（共 \${formatCount(r.itemsTotal)}）"), isTrue,
        reason: '明细截断行总数应走 formatCount');
  });

  test('不得复活裸插值', () {
    final src = File('lib/sync_log_panel.dart').readAsStringSync();
    expect(src.contains("（共 \${log.total}）"), isFalse);
    expect(src.contains("（服务端共 \${log.total}）"), isFalse);
    expect(src.contains("（共 \${r.itemsTotal}）"), isFalse);
  });

  test('比较仍用原值而不是缩写串', () {
    final src = File('lib/sync_log_panel.dart').readAsStringSync();
    expect(src.contains('log.total > log.runs.length'), isTrue,
        reason: '比较口径与展示口径分开，不能拿缩写串比大小');
    expect(src.contains("import 'count_label.dart';"), isTrue);
  });
}
