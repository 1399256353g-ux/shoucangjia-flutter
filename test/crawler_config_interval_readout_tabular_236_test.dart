// 第二百三十六批（L14 补）：库根爬虫配置页「当前：…」回显走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `CrawlerConfigPage` 里「当前：每 30 分钟抓取一次」
// （不自动时是「当前：不自动（仍可手动同步）」）是**单个计数 + 紧跟的中文**。
// 每点一次上面那排频率 ChoiceChip 就整行重写：比例字形下
// `每 9 分钟` → `每 10 分钟`、`每 99 小时` → `每 100 小时` 位数一变，
// 「抓取一次」与「（仍可手动同步）」的起点就横挪，整行在 chip 排下方左右蹭。
// 单元库爬虫页的同类回显（第二百三十五出口，`config.intervalLabel`）上一批
// 已走唯一出口，本页这一行是同一规则在库根配置页的漏抄。
//
// 只换字体特性：11px / `Colors.grey` 原样，文案与读数入口一字未动。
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
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('库根爬虫配置页「当前：…」回显：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('回显行仍存在且经过唯一出口', () {
      final hit = src.indexOf("'当前：\${everyMinutesLabel(0)}（仍可手动同步）'");
      expect(hit, greaterThan(0), reason: '「当前：…」回显行变了，测试需同步更新');
      expect(window(src, hit).contains('withTabularNumerals('), isTrue,
          reason: '频率文案会跨位数，没走 withTabularNumerals 整行就会横挪');
    });

    test('两种取值（不自动 / 每 N）仍在同一处，读数入口未换', () {
      final hit = src.indexOf("'当前：\${everyMinutesLabel(0)}（仍可手动同步）'");
      final w = window(src, hit);
      expect(w.contains('\${everyMinutesLabel(intervalMin)}抓取一次'), isTrue,
          reason: '频率文案的唯一出口仍是 everyMinutesLabel');
      // 页面不得自己拼「每 N 分钟」这类文案（只允许用出口的返回值）。
      expect(w.contains("'每 \$"), isFalse,
          reason: '页面不得自己再拼一遍频率文案');
    });

    test('字号/颜色原样保留', () {
      final hit = src.indexOf("'当前：\${everyMinutesLabel(0)}（仍可手动同步）'");
      final w = window(src, hit);
      expect(w.contains('fontSize: 11'), isTrue, reason: '11px 是已认可现状');
      expect(w.contains('Colors.grey'), isTrue, reason: 'grey 是已认可现状');
    });

    test('旧的比例字形写法已被替换', () {
      expect(
          src.contains("'当前：\${everyMinutesLabel(intervalMin)}抓取一次',\n"
              "                      style:\n"
              "                          const TextStyle(fontSize: 11, color: Colors.grey)),"),
          isFalse,
          reason: '裸 TextStyle 会回到比例字形');
    });

    test('这一处不得手写 fontFeatures:', () {
      final hit = src.indexOf("'当前：\${everyMinutesLabel(0)}（仍可手动同步）'");
      expect(window(src, hit).contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
