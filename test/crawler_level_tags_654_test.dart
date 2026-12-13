// 第二百五十四批：爬虫设置页区分层级（媒体库 / 基础库 / 单元库）。
//
// owner 2026-12-13（任务 38）：「爬虫设置里区分」。
// 分节头 = 媒体库、库条目 = 基础库、文件夹条目 = 单元库——此前三者
// 只靠图标与不同文案区分，同一页里看不出某一行属于哪一层。
//
// 现在三处各挂同一枚小标签 `crawlerLevelTag`，文案取
// `level_names.dart` 的 `levelName`（唯一一份中文），本页不再写第三套。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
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

/// 取一个方法的函数体：从签名到下一个指定签名之前。
String bodyOf(String src, String start, String end) {
  final from = src.indexOf(start);
  if (from < 0) return '';
  final to = src.indexOf(end, from + start.length);
  if (to < 0) return '';
  return src.substring(from, to);
}

void main() {
  group('爬虫设置页层级标签', () {
    final src = codeOf('lib/main.dart');

    test('标签只定义一次，文案取 levelName 而非硬编码', () {
      expect(src.contains('Widget crawlerLevelTag(LibEntryKind kind)'), isTrue,
          reason: '层级标签入口不见了，测试需同步更新');
      // `codeOf` 会剥掉整行注释，终点只能用真实代码行。
      final body = bodyOf(
          src, 'Widget crawlerLevelTag(', 'class _CrawlerServerPart');
      expect(body, isNotEmpty);
      expect(body.contains('levelName(kind)'), isTrue,
          reason: '层级中文名必须走 level_names 唯一出口');
      for (final lit in ["'媒体库'", "'基础库'", "'单元库'"]) {
        expect(body.contains(lit), isFalse,
            reason: '层级名不得在本页再写一份：$lit');
      }
    });

    test('分节头（媒体库）挂 top 标签', () {
      final body = bodyOf(src, 'Widget _crawlerSectionHeader(',
          'Widget _libTile(');
      expect(body, isNotEmpty);
      expect(body.contains('crawlerLevelTag(LibEntryKind.top)'), isTrue,
          reason: '分节头是媒体库，需标明层级');
    });

    test('库条目（基础库）挂 basic 标签', () {
      final body = bodyOf(src, 'Widget _libTile(Map<String, dynamic> l)',
          'Widget _unitTile(');
      expect(body, isNotEmpty);
      expect(body.contains('crawlerLevelTag(LibEntryKind.basic)'), isTrue,
          reason: '库条目是基础库，需标明层级');
    });

    test('文件夹条目（单元库）挂 unit 标签', () {
      final body = bodyOf(src, 'Widget _unitTile(UnitLibrary u, String serverId)',
          '@override\n  Widget build(BuildContext context)');
      expect(body, isNotEmpty);
      expect(body.contains('crawlerLevelTag(LibEntryKind.unit)'), isTrue,
          reason: '单元库条目标错层级会与基础库混淆');
    });

    test('标签字号 10px、不改条目原有字号', () {
      final body = bodyOf(
          src, 'Widget crawlerLevelTag(', 'class _CrawlerServerPart');
      expect(body.contains('fontSize: 10'), isTrue);
    });
  });
}
