// 第一百八十五批（L14 补）：爬虫设置页**分节**副标题也必须走等宽数字唯一出口。
//
// 缺口：页头那行 `N 个库 · M 个单元库 · K 个有爬虫脚本` 已在第一百八十四批
// 走 `withTabularNumerals`，但同页每个媒体库分节标题下的副标题
//   `N 个库 · M 个单元库 · K 个有脚本`
// 由 `_crawlerSectionHeader` 自己渲染，仍是比例字形。同一屏里页头数字
// 等宽、分节数字跳动，是同一条规则的两份抄写，其中一份漏了。
//
// 分节副标题比页头更容易被看见重复：一页里有几个媒体库就有几行，折叠/展开
// 时整块重排；`9→10` 位数一变，两个分隔点「·」与后面计数一起横挪。
//
// 只换字体特性：11px / grey 是已认可现状，出口不动它们；文案与三个计数
// 入口一字未改。断言源码事实（不截图、不启页面）。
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

/// 取 `_crawlerSectionHeader` 的函数体（从签名到 `_libTile` 之前）。
/// 不在顶层断言：group 体里不允许 expect。找不到就返回空串，由用例断言。
String sectionHeaderBody(String src) {
  final start = src.indexOf('Widget _crawlerSectionHeader(');
  if (start < 0) return '';
  final end = src.indexOf('Widget _libTile(', start);
  if (end < 0) return '';
  return src.substring(start, end);
}

void main() {
  group('爬虫设置分节副标题：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final body = sectionHeaderBody(src);

    test('副标题的样式经过 withTabularNumerals', () {
      expect(body, isNotEmpty, reason: '分节标题组件不见了，测试需同步更新');
      expect(body.contains('Text(subtitle'), isTrue,
          reason: '副标题入口变了，测试需同步更新');
      final hit = body.indexOf('Text(subtitle');
      final around = body.substring(hit, (hit + 400).clamp(0, body.length));
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '分节副标题没走 withTabularNumerals（位数一变就横挪）');
    });

    test('11px / grey 是已认可现状，不得顺手改', () {
      final hit = body.indexOf('Text(subtitle');
      final around = body.substring(hit, (hit + 400).clamp(0, body.length));
      expect(around.contains('fontSize: 11'), isTrue);
      expect(around.contains('Colors.grey'), isTrue);
    });

    test('副标题仍是同一份文案（单元库 / 有脚本两个计数由调用方传入；库计数已删）', () {
      // 文案在调用点拼装：单元库 / 有脚本；owner 要求去掉「0 个库」。
      final hit = src.indexOf('_crawlerSectionHeader(');
      expect(hit, greaterThan(0));
      final call = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(call.contains('个库'), isFalse);
      expect(call.contains('个单元库'), isTrue);
      expect(call.contains('个有脚本'), isTrue);
    });

    test('该出口不得自带 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(body.contains('fontFeatures:'), isFalse);
    });

    test('出口本身不改字号/颜色', () {
      const base = TextStyle(fontSize: 11, color: Colors.grey);
      final out = withTabularNumerals(base);
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, base.fontSize);
      expect(out.color, base.color);
    });
  });
}
