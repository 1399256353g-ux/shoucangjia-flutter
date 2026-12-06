// 第二百一十四批（L14 补）：两个排行榜的明细行也走等宽数字唯一出口。
//
// 缺口：`rank_metric.dart` 已经把「数值类型 + 数值」的**格子**
// （`RankScoreCell`，第三出口）与**语序**（`rankDetailLine`）收口了，但
// 两个榜调用 `rankDetailLine` 的那一行仍是 `TextStyle(fontSize: 10, …)`
// 的比例字形：
//  - 作者榜：`播放 2000 · 水滴 4 · 作品 3`；
//  - 各库榜：`播放 2000 · 水滴 4`。
// 每次统计刷新、切排序键，这两行都整行重写，`999 → 1000`、`9 → 10`
// 位数一变，后面「· 水滴」「· 作品」与 ` · ` 分隔符的起点一起横挪；
// 更刺眼的是同一行右侧的分数格子早已是等宽数字——同一行左边在跳。
//
// 只换字体特性：10px 与 `onSurfaceVariant` 原样；读数入口仍是
// `rankDetailLine(...)`（文案与语序一字未动）。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 420]) =>
    src.substring((from - 120).clamp(0, src.length),
        (from + span).clamp(0, src.length));

void main() {
  group('排行榜明细行：计数走唯一出口', () {
    final main = codeOf('lib/main.dart');

    test('两处明细行都经过 withTabularNumerals', () {
      final hits = <int>[];
      var at = 0;
      while (true) {
        final i = main.indexOf('rankDetailLine(', at);
        if (i < 0) break;
        hits.add(i);
        at = i + 1;
      }
      // 作者榜 + 各库榜 = 两处调用点
      expect(hits.length, 2, reason: '明细行调用点数量变了，测试需同步更新');
      for (final i in hits) {
        final around = window(main, i);
        expect(around.contains('withTabularNumerals('), isTrue,
            reason: '明细行的读数会跨位数变化，没走唯一出口就会整行横挪');
      }
    });

    test('10px 字号仍未改', () {
      var at = 0;
      while (true) {
        final i = main.indexOf('rankDetailLine(', at);
        if (i < 0) break;
        expect(window(main, i).contains('fontSize: 10'), isTrue,
            reason: '10px 是已认可的现状，只换字体特性');
        at = i + 1;
      }
    });

    test('旧的裸 TextStyle 写法已被替换', () {
      expect(
          RegExp(r'style:\s*TextStyle\(\s*\n\s*fontSize: 10,\s*\n\s*color:\s*\n?\s*Theme')
              .hasMatch(main),
          isFalse,
          reason: '旧的比例字形写法必须已被 withTabularNumerals 包住');
    });

    test('读数入口与语序未改：仍由 rankDetailLine 拼', () {
      // 页面里不得自己拼「播放 N · 水滴 M」
      expect(RegExp(r"'播放 \$\{?r\.plays").hasMatch(main), isFalse);
      expect(RegExp(r"\$\{r\.plays\} 播放").hasMatch(main), isFalse);
      // 唯一出口仍在 rank_metric.dart
      final metric = codeOf('lib/rank_metric.dart');
      expect(metric.contains('String rankDetailLine('), isTrue);
    });
  });
}
