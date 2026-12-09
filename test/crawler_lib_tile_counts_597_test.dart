// 第二百九十七批（L14 补）：爬虫设置页注册库条目首行**两个计数**的口径。
//
// 缺口：`lib/main.dart` 的 `_libTile` 首行
//   `lib-1 · 12345 条 / 6 个同步源`
// 一个 12px 的 Text，两处裸插值。字形早已走 `withTabularNumerals`（第一百
// 八十六批），但**数值本身没有走 `formatCount`**：作品条数会跟着库长到六位
// 以上，同一行的「个同步源」和同一张卡里的「脚本 N 个」都还是原样数字，
// 而同一屏其它库条目（作者数/作品数）早已是 `1.2万` 这种缩写口径。
// 服务端把计数写成 `-1` 时，此处会直接读成「-1 条」。
//
// 只换计数出口：文案模板、` 条 / ` 分隔符、12px、等宽字形一字未动；
// `l['count']` / `l['cols']` 仍是唯一读数来源（经 `intOf` 解析）。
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

/// `_libTile` 函数体（签名到下一个 section 头部）。
String libTileBody(String src) {
  const start = 'Widget _libTile(Map<String, dynamic> l) {';
  final i = src.indexOf(start);
  if (i < 0) return '';
  final j = src.indexOf('Widget _crawlerSectionHeader(', i);
  if (j < 0) return '';
  return src.substring(i, j);
}

void main() {
  group('爬虫设置注册库条目首行：两个计数走 formatCount', () {
    final src = codeOf('lib/main.dart');
    final body = libTileBody(src);

    test('两个计数都经 formatCount(intOf(...))', () {
      expect(body, isNotEmpty, reason: '注册库卡片不见了，测试需同步更新');
      expect(body.contains("formatCount(intOf(l['count']))"), isTrue,
          reason: '作品条数仍是裸插值：六位数会把「个同步源」挤走');
      expect(body.contains("formatCount(intOf(l['cols']))"), isTrue,
          reason: '同步源个数仍是裸插值');
    });

    test('裸插值不得复活', () {
      expect(body.contains(r"${l['count'] ?? 0}"), isFalse,
          reason: '裸插值会把服务端的 -1 读成「-1 条」');
      expect(body.contains(r"${l['cols'] ?? 0}"), isFalse);
    });

    test('文案模板与分隔符原样', () {
      expect(body.contains('条 / '), isTrue, reason: '分隔符被改动了');
      expect(body.contains('个同步源'), isTrue);
      expect(body.contains(r"'$id · "), isTrue, reason: '库 id 前缀被改动了');
    });

    test('12px 与等宽字形原样', () {
      final hit = body.indexOf('个同步源');
      final around =
          body.substring((hit - 400).clamp(0, body.length), (hit + 120).clamp(0, body.length));
      expect(around.contains('withTabularNumerals('), isTrue);
      expect(around.contains('fontSize: 12'), isTrue,
          reason: '12px 是已认可现状，只换计数出口');
    });

    test('formatCount 的口径可核：大数缩写、负值归零', () {
      expect(formatCount(0), '0');
      expect(formatCount(-1), '0');
      expect(formatCount(999), '999');
      expect(formatCount(12345), '1.2万');
    });
  });
}
