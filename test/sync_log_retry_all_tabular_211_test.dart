// 第二百一十一批（L14 补）：「全部重试（N）」按钮也走等宽数字唯一出口。
//
// 缺口：`lib/sync_log_panel.dart` 轮次卡底部「全部重试（N）」按钮里的失败项
// 读数是**同一组读数里最后一条**没走出口的：
//  - 逐条重试成功一条，「N」就少一（`10 → 9`）；
//  - 服务端补报失败时又会变长（`9 → 10`）。
// 比例字形下 1 与 0 字宽不同，位数一变，按钮里「全部重试（」与右括号
// 一起横移，按钮自身宽度也跟着抖；同组标题行（第 173/188 批）、轮次摘要、
// 「仅显示前 N 条」都已走唯一出口，只有这一处在跳。
//
// 只换字体特性：12px 与按钮主题色原样；读数入口 `r.failedIds.length`
// 与文案一字未动。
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

String window(String src, int from, [int span = 260]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('同步日志「全部重试（N）」按钮：计数走唯一出口', () {
    final src = codeOf('lib/sync_log_panel.dart');

    test('这一行的样式经过唯一出口', () {
      final hit = src.indexOf("'全部重试（\${r.failedIds.length}）'");
      expect(hit, greaterThan(0), reason: '重试按钮文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '失败项数会跨档变长，没走 withTabularNumerals 按钮就会抖');
    });

    test('12px 原样保留，不再单独写 const TextStyle', () {
      final hit = src.indexOf("'全部重试（\${r.failedIds.length}）'");
      final around = window(src, hit);
      expect(around.contains('fontSize: 12'), isTrue,
          reason: '字号是已认可现状，只换字体特性');
      expect(around.contains('style: const TextStyle(fontSize: 12)'), isFalse,
          reason: '旧的比例字形写法必须已被替换');
    });

    test('读数入口与文案未改', () {
      final hit = src.indexOf("'全部重试（\${r.failedIds.length}）'");
      final around = window(src, hit);
      expect(around.contains('r.failedIds.length'), isTrue,
          reason: '读数必须仍来自 failedIds，不得改口径');
    });

    test('这一处不得手写 fontFeatures:', () {
      final hit = src.indexOf("'全部重试（\${r.failedIds.length}）'");
      final around = window(src, hit);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
