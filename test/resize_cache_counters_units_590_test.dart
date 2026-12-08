// 诊断页缩图缓存副标题（`命中 · 未命中 · 生成 · 失败 · 预热队列`）的计数口径。
//
// 缺口：`lib/resize_cache_api.dart` 的 `countersText` 五个计数全是裸插值。
// 这些是**只增不减的累计值**——服务端跑几个月就是七位数，而同一张卡片的
// 上一行「图片缓存 N 张」早已走 `formatCount`，于是同屏出现
// `命中 1234567` 与 `图片缓存 1.2k 张` 两种写法。服务端出错时把计数写成
// `-1`，旧写法直接读成「命中 -1」。
//
// 修法：五个插值全部走 `formatCount`（唯一出口），不新增第二个缩写实现。
// 只断言文案事实，不启页面、不截图。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';
import 'package:shoucangjia/resize_cache_api.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('缩图缓存副标题计数走 formatCount', () {
    final src = codeOf('lib/resize_cache_api.dart');

    ResizeCacheStats stats({
      int hit = 0,
      int miss = 0,
      int gen = 0,
      int fail = 0,
      int queue = 0,
    }) =>
        ResizeCacheStats(
          hit: hit,
          miss: miss,
          gen: gen,
          fail: fail,
          queue: queue,
        );

    test('小计数保持原文，不凭空加单位', () {
      final t = stats(hit: 90, miss: 10, gen: 12, fail: 1).countersText;
      expect(t, contains('命中 90'));
      expect(t, contains('未命中 10'));
      expect(t, contains('生成 12'));
      expect(t, contains('失败 1'));
    });

    test('七位数计数按与其它出口同一套单位缩写', () {
      final t = stats(hit: 1234567).countersText;
      expect(t, contains('命中 ${formatCount(1234567)}'));
      expect(t, isNot(contains('1234567')),
          reason: '原始七位数仍在文案里（同屏两种写法）');
    });

    test('负计数读作 0，不出现「命中 -1」', () {
      final t = stats(hit: -1, miss: -20).countersText;
      expect(t, contains('命中 0'));
      expect(t, contains('未命中 0'));
      expect(t, isNot(contains('-1')));
      expect(t, isNot(contains('-20')));
    });

    test('预热队列为 0 时整段不出现，非 0 时同样走缩写', () {
      expect(stats(queue: 0).countersText.contains('预热队列'), isFalse);
      final t = stats(queue: 12345).countersText;
      expect(t, contains('预热队列 ${formatCount(12345)}'));
    });

    test('源码里五个插值都带 formatCount，且没有复活裸插值', () {
      for (final f in ['hit', 'miss', 'gen', 'fail', 'queue']) {
        expect(src.contains('formatCount($f)'), isTrue,
            reason: '$f 的插值没有走 formatCount');
        expect(src.contains(r'${' + f + '}'), isFalse,
            reason: '$f 的裸插值复活了');
      }
      expect(src.contains("import 'count_label.dart';"), isTrue);
    });
  });
}
