// 第六百零六批：删除监测页「分组条数」与「再显示 N 条」也必须与页头同口径。
//
// 缺口：同一屏上页头早已是
//   共 1.2万 条（服务端共 1.2万） · 已删除 … · 只读记录，不删除媒体
// 而下面的分组标题与分页按钮还是裸插值
//   本次同步 · 12-08 04:10 · 12345 条
//   再显示 12325 条（已显示 20/12345）
// 删除日志按批次累积，跑几个月单个分组就是五位数：同一屏一处写「1.2万」、
// 一处写「12345」，用户会以为两个数不是同一份数据；位数变化时分组标题
// 后面那句固定文案的起点也会横挪。
//
// 只换读数出口（`formatCount`），不动分组逻辑、不动分页步长
// （`kDeletedPageSize` 仍是原值）、不动字号字重颜色、「已显示 a/b」仍用原值。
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
  group('删除监测页分组/分页条数：走 formatCount 唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('分组标题「本次同步 · … · N 条」走 formatCount', () {
      final hit = src.indexOf("'本次同步 · \${g.label.isEmpty ? '时间未知' : g.label}'");
      expect(hit, greaterThan(0), reason: '分组标题写法变了，测试需同步更新');
      final tail = window(src, hit, 200);
      expect(tail.contains(r'${formatCount(g.items.length)} 条'), isTrue,
          reason: '分组条数没走 formatCount（同屏页头会写 1.2万）');
      expect(tail.contains(r'${g.items.length} 条'), isFalse,
          reason: r'裸 ${g.items.length} 会与页头的 formatCount 两种写法同屏');
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '分组标题的等宽字体特性不得被这次改动带走');
    });

    test('「再显示 N 条」的剩余条数走 formatCount', () {
      final hit = src.indexOf('再显示 ');
      expect(hit, greaterThan(0), reason: '分页按钮写法变了，测试需同步更新');
      final tail = window(src, hit, 260);
      expect(
          tail.contains(
              r'再显示 ${formatCount(g.items.length - (_shownPerGroup[g.key] ?? kDeletedPageSize))} 条'),
          isTrue,
          reason: '剩余条数没走 formatCount');
    });

    test('「已显示 a/b」仍是原值，不被一起格式化', () {
      final hit = src.indexOf('已显示 ');
      expect(hit, greaterThan(0));
      final tail = window(src, hit, 120);
      expect(tail.contains(r'${_shownPerGroup[g.key] ?? kDeletedPageSize}/${g.items.length}'),
          isTrue,
          reason: 'a/b 是分页进度比例，保持原值');
      expect(tail.contains('formatCount'), isFalse,
          reason: '比例里的两个数不得被格式化，否则 a/b 会变成 1.2万/1.2万');
    });

    test('分页步长仍是原值 20', () {
      final hit = src.indexOf('static const int kDeletedPageSize');
      expect(hit, greaterThan(0));
      expect(src.substring(hit, hit + 60).contains('= 20'), isTrue,
          reason: 'kDeletedPageSize 是已认可现状，不得顺手改');
    });

    test('formatCount 对五位数分组的实际输出', () {
      expect(formatCount(12345), '1.2万');
      expect(formatCount(20), '20');
      expect(formatCount(12325), '1.2万');
    });
  });
}
