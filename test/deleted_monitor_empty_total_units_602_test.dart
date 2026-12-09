// 第六百零二批：删除监测页空状态里的「服务端记录总数 N」必须与页头同口径。
//
// 缺口：同一屏页头早已是
//   共 3.2万 条（服务端共 3.2万） · 已删除 … · 只读记录，不删除媒体
// 而列表为空、且服务端确实有记录时，正文写的是
//   服务端记录总数 32000，但未解析到条目
// ——同一份 `report.total`，一屏两种写法。用户看到「3.2万」和「32000」
// 会怀疑这两处数的不是同一份数据，而这句恰恰是用来解释「为什么列表是空的」，
// 数字必须能和页头对上。
//
// 只改这一处读数出口（`formatCount`），不动判断条件（`report.total > 0`
// 仍用原值）、不动文案、不动字号颜色。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 700]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('删除监测页空状态：服务端记录总数走唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('空状态那句用 formatCount(report.total)，不是裸插值', () {
      final hit = src.indexOf('服务端记录总数 ');
      expect(hit, greaterThan(0), reason: '空状态文案变了，测试需同步更新');
      final tail = window(src, hit, 200);
      expect(tail.contains(r'${formatCount(report.total)}'), isTrue,
          reason: '空状态的记录总数没走 formatCount（同屏页头会写 3.2万）');
      expect(tail.contains(r'服务端记录总数 ${report.total}'), isFalse,
          reason: r'裸 ${report.total} 会与页头的 formatCount 两种写法同屏');
    });

    test('页头同一份 total 也是 formatCount（同口径）', () {
      final hit = src.indexOf(r"'共 ${formatCount(scopeItems.length)} 条'");
      expect(hit, greaterThan(0), reason: '页头计数写法变了，测试需同步更新');
      final tail = window(src, hit, 300);
      expect(tail.contains(r'formatCount(report.total)'), isTrue,
          reason: '页头「服务端共 N」必须同样走 formatCount');
    });

    test('展示判断仍用原值：total > 0 不会被换成格式化字符串比较', () {
      final hit = src.indexOf('服务端记录总数 ');
      final head = src.substring((hit - 400).clamp(0, src.length), hit);
      expect(head.contains('report.total > 0'), isTrue,
          reason: '空状态该不该出现仍由 report.total > 0 决定');
    });

    test('formatCount 对万级 total 的实际输出', () {
      expect(formatCount(32000), '3.2万');
      expect(formatCount(1234), '1.2k');
      expect(formatCount(999), '999');
    });
  });
}
