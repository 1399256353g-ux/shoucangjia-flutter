// 诊断页「缩图缓存」卡片的两个张数读数（592）。
//
// 缺口：`lib/crash_reports_page.dart` 的 `_ResizeCacheTile` 里
//  - 标题 `（${s.files} 张）`
//  - 副标题 `已自动清理 ${s.pruneDeleted} 个`
// 两处仍是裸插值。`files` 是服务端缓存目录的文件数（只增不减的累计量，
// 跑几个月就到七位数），`pruneDeleted` 是累计清理数，同样会涨。
// 而同一张卡片的副标题首行 `countersText`（590 已修）走的是 `formatCount`，
// 于是同屏出现「（1234567 张）」与「命中 1.2k」两种写法；`-1` 之类的
// 坏值则读成「（-1 张）」。
//
// 修法：两处插值改走 `formatCount`（唯一出口），文案结构/字号/颜色不动。
// 只断言源码与纯函数事实，不启页面、不截图。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('诊断页张数读数走 formatCount', () {
    final src = codeOf('lib/crash_reports_page.dart');

    test('formatCount 对累计量给出与其它出口一致的缩写', () {
      expect(formatCount(999), '999', reason: '三位数保持原文');
      expect(formatCount(1234), '1.2k', reason: '四位数按 k 缩写');
      expect(formatCount(12345), '1.2万');
      expect(formatCount(1234567), isNot('1234567'),
          reason: '七位数应缩写，不应铺开原文');
      expect(formatCount(-1), '0', reason: '坏值不应读成负数张');
    });

    test('标题里的文件张数带 formatCount', () {
      expect(src.contains(r'formatCount(s.files)'), isTrue,
          reason: '（N 张）的插值没有走 formatCount');
      expect(src.contains(r'${s.files}'), isFalse,
          reason: 's.files 的裸插值复活了');
    });

    test('副标题里的自动清理数带 formatCount', () {
      expect(src.contains(r'formatCount(s.pruneDeleted)'), isTrue,
          reason: '已自动清理 N 个的插值没有走 formatCount');
      expect(src.contains(r'${s.pruneDeleted}'), isFalse,
          reason: 's.pruneDeleted 的裸插值复活了');
    });

    test('仍以 >0 作为显示条件（0 时不出现「（0 张）」）', () {
      expect(src.contains(r's.files > 0 ?'), isTrue);
      expect(src.contains(r's.pruneDeleted > 0 ?'), isTrue);
    });
  });
}
