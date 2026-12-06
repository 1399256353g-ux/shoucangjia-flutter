// 第二百一十批（L14 补）：设置→库列表里「爬虫：…」那一行也走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `_libTile` 里，库条目副标题第三行
// `爬虫：已启用 · 04:10 · 脚本 3 个 · 索引正常` 直接拿 `TextStyle(fontSize: 11,
// color: …)` 上屏，是比例字形。这一行内嵌两处会变的数字：
//  - 抓取时刻（改抓取频率就整段重写）；
//  - `脚本 N 个`（服务端在库根生成/删除模板脚本时增删）。
// `9 个` → `10 个`、`04:10` → `23:59` 位数一变，紧跟的「个 · 索引正常/缺失」
// 起点就横挪；同一列上面两行（`id · N 条 / M 个同步源`、单独一行读数）都已
// 走唯一出口，只有这一行在跳，更显眼。
//
// 只换字体特性：11px 与「灰 / kStatusBad」两种状态色一字未改，
// 文案与读数入口（`scripts.length`、`cr['schedule']`）也一字未动。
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

String window(String src, int from, [int span = 600]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('设置→库列表「爬虫：…」行：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('这一行的样式经过唯一出口', () {
      final hit = src.indexOf("'爬虫：\${boolOf(cr['enabled'])");
      expect(hit, greaterThan(0), reason: '爬虫行写法变了，测试需同步更新');
      final around = window(src, hit, 700);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '脚本数/抓取时刻会跨档变长，没走 withTabularNumerals 就会横挪');
    });

    test('11px 与两种状态色原样保留', () {
      final hit = src.indexOf("'爬虫：\${boolOf(cr['enabled'])");
      final around = window(src, hit, 700);
      expect(around.contains('fontSize: 11'), isTrue,
          reason: '字号是已认可现状，只换字体特性');
      expect(around.contains('kStatusBad'), isTrue,
          reason: '索引缺失时的告警色不得被样式替换抹掉');
    });

    test('读数入口与文案未改', () {
      final hit = src.indexOf("'爬虫：\${boolOf(cr['enabled'])");
      final around = window(src, hit, 700);
      expect(around.contains('scripts.length'), isTrue,
          reason: '脚本数是服务端给的读数，必须原样读取');
      expect(around.contains("cr['schedule']"), isTrue,
          reason: '抓取时刻入口必须原样');
    });

    test('这一行不得手写 fontFeatures:', () {
      final hit = src.indexOf("'爬虫：\${boolOf(cr['enabled'])");
      final around = window(src, hit, 700);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在 main.dart 内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
