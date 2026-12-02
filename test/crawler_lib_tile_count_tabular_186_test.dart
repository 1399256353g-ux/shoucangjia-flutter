// 第一百八十六批（L14 补）：爬虫设置页**注册库条目**首行计数也走等宽数字唯一出口。
//
// 缺口：同一页的页头摘要（第一百八十四批）、分节副标题（第一百八十五批）
// 都已改走 `withTabularNumerals`，但每一条注册库卡片自己那一行
//   `lib-1 · N 条 / M 个同步源`
// 仍是比例字形。这一行是**每张卡**都有，页面里注册库越多重复次数越多：
// 同步一次导致 `cols` 从 9 变 10、作品数从 999 变 1000，位数一变，
// 「条」「个同步源」两个后缀与中间的分隔符一起横挪。
//
// 只换字体特性：12px 是已认可现状，出口不动它；文案、两个计数入口
// （`l['count']` / `l['cols']`）一字未改。断言源码事实（不截图、不启页面）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

/// 取 `_libTile` 的函数体（签名到 `_switchTo(l);` 收尾的那一段）。
/// 不在顶层断言：group 体里不允许 expect。找不到就返回空串，由用例断言。
String libTileBody(String src) {
  const marker = 'Widget _libTile(Map<String, dynamic> l) {';
  final start = src.indexOf(marker);
  if (start < 0) return '';
  final end = src.indexOf('Widget _crawlerSectionHeader(', start);
  if (end < 0) return '';
  return src.substring(start, end);
}

void main() {
  group('爬虫设置注册库条目：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final body = libTileBody(src);

    test('首行计数的样式经过 withTabularNumerals', () {
      expect(body, isNotEmpty, reason: '注册库卡片不见了，测试需同步更新');
      final hit = body.indexOf('个同步源');
      expect(hit, greaterThan(0), reason: '首行计数的文案入口变了，测试需同步更新');
      // 从文案往前取到该 Text 的样式：同一 Text 的 style 必须带出口。
      final from = (hit - 200).clamp(0, body.length);
      final around = body.substring(from, (hit + 200).clamp(0, body.length));
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '注册库首行计数没走 withTabularNumerals（位数一变就横挪）');
    });

    test('12px 是已认可现状，不得顺手改', () {
      final hit = body.indexOf('个同步源');
      final from = (hit - 200).clamp(0, body.length);
      final around = body.substring(from, (hit + 200).clamp(0, body.length));
      expect(around.contains('fontSize: 12'), isTrue);
    });

    test('两个计数入口原样保留（作品条数 / 同步源个数）', () {
      expect(body.contains("l['count']"), isTrue,
          reason: '作品条数入口丢了');
      expect(body.contains("l['cols']"), isTrue, reason: '同步源个数入口丢了');
      expect(body.contains(' 条 / '), isTrue, reason: '分隔符被改动了');
    });

    test('该出口不得自带 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(body.contains('fontFeatures:'), isFalse);
    });

    test('出口本身不改字号/颜色', () {
      const base = TextStyle(fontSize: 12);
      final out = withTabularNumerals(base);
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, base.fontSize);
      expect(out.color, base.color);
    });
  });
}
