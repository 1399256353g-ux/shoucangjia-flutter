// 第二百三十五批（L14 补）：单元库爬虫页「当前：…」频率汇总走等宽数字唯一出口。
//
// 缺口：`lib/unit_crawler_page.dart` 的「当前：快检每 30 分钟 · 全量每 6 小时 ·
// 冷却 1 小时」是三个计数串成的一行（读数入口
// `UnitCrawlerConfig.intervalLabel`）。上面每点一个间隔 ChoiceChip，
// 这一行就整行重写：比例字形下 `每 9 分钟` → `每 10 分钟`、
// `每 99 小时` → `每 100 小时` 位数一变，后面「分钟 / 小时 · 全量」与
// 「· 冷却」几段中文起点就横挪。同页运行摘要（第二百零七出口，两张卡
// 两行都走了唯一出口）早已等宽，这一行是同一规则在本页的最后一处漏抄。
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

String window(String src, int from, [int span = 320]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('爬虫页「当前：…」频率汇总：走等宽数字唯一出口', () {
    final src = codeOf('lib/unit_crawler_page.dart');

    test('汇总行仍存在且经过唯一出口', () {
      final hit = src.indexOf("'当前：\${config.intervalLabel}'");
      expect(hit, greaterThan(0), reason: '频率汇总行变了，测试需同步更新');
      expect(window(src, hit).contains('withTabularNumerals('), isTrue,
          reason: '三个计数会跨位数，没走 withTabularNumerals 整行就会横挪');
    });

    test('读数入口仍是 intervalLabel（不在页面另拼频率）', () {
      expect(src.contains('\${config.intervalLabel}'), isTrue,
          reason: '频率文案的唯一汇总点在 UnitCrawlerConfig.intervalLabel');
      final hit = src.indexOf("'当前：\${config.intervalLabel}'");
      expect(window(src, hit).contains('everyMinutesLabel('), isFalse,
          reason: '页面不得自己再拼一遍频率文案');
    });

    test('字号/颜色原样保留', () {
      final hit = src.indexOf("'当前：\${config.intervalLabel}'");
      final w = window(src, hit);
      expect(w.contains('fontSize: 11'), isTrue, reason: '11px 是已认可现状');
      expect(w.contains('Colors.grey'), isTrue, reason: 'grey 是已认可现状');
    });

    test('旧的比例字形写法已被替换', () {
      expect(
          src.contains("Text('当前：\${config.intervalLabel}',\n"
              "                        style:\n"
              "                            const TextStyle(fontSize: 11, color: Colors.grey)),"),
          isFalse,
          reason: '裸 TextStyle 会回到比例字形');
    });

    test('这一处不得手写 fontFeatures:', () {
      final hit = src.indexOf("'当前：\${config.intervalLabel}'");
      expect(window(src, hit).contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
