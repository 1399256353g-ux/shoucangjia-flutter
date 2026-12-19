// 第二百二十八批：作者总览页加「查找」（owner 清单 2-4）。
//
// 缺口：基础库页作者 tab 早有搜索框，作者总览（`AuthorGridPage`）没有——
// 上千位作者只能靠右侧字母条一页页滚，等于没有入口。owner 2026-12-07：
// 「作者总览页新增查找」「复用基础库页的搜索条」。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）：
//  - 搜索框存在、高度读同一个常量（两页不会一高一矮）；
//  - 匹配复用 `authorMatchesQuery`（全角折叠 / 剥首部 `@` 唯一口径），
//    本页不得再写一套 `contains` 匹配；
//  - 过滤发生在 `_applyOrder` 里，`_ordered` 仍是唯一出口（分页、索引条、
//    预热都读它，不必各改一遍）；
//  - 空结果给出「清除搜索」按钮，且清空逻辑同时清控制器与查询词。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final src = codeOf('lib/main.dart');

  group('作者总览：查找入口', () {
    test('搜索框存在，key 与清除键唯一', () {
      expect(src.contains("ValueKey('author-overview-search')"), isTrue);
      expect(src.contains("ValueKey('author-overview-search-clear')"), isTrue);
      expect(src.contains("'author-overview-empty-clear'"), isTrue,
          reason: '空结果要能一键清搜索');
    });

    test('搜索框高度与基础库页同一常量', () {
      final hit = src.indexOf("ValueKey('author-overview-search')");
      expect(hit, greaterThan(0));
      final head = src.substring(hit - 300, hit);
      expect(head.contains('kBasicAuthorSearchHeight'), isTrue,
          reason: '两页搜索条高度必须同源，写死数值就会一高一矮');
    });

    test('搜索词接入 _applyOrder，_ordered 仍是唯一出口', () {
      final hit = src.indexOf('void _applyOrder(');
      expect(hit, greaterThan(0));
      final body = src.substring(hit, hit + 1600);
      // 搜索条件收在唯一判定 `_matchesAuthor` 里，_applyOrder 只消费它。
      expect(body.contains('_matchesAuthor('), isTrue);
      final mh = src.indexOf('bool _matchesAuthor(');
      expect(mh, greaterThan(0));
      final mb = src.substring(mh, mh + 1200);
      expect(mb.contains('_query'), isTrue);
      expect(mb.contains('authorMatchesQuery('), isTrue,
          reason: '匹配只能走 author_index 的唯一实现');
    });

    test('本页不得再写一套简单匹配（大小写/全角由唯一出口处理）', () {
      final mh = src.indexOf('bool _matchesAuthor(');
      expect(mh, greaterThan(0));
      final body = src.substring(mh, mh + 1200);
      expect(body.contains('toLowerCase()'), isFalse);
      expect(body.contains('.contains('), isFalse,
          reason: '自己 contains 会绕开全角折叠与 @ 剥离');
    });

    test('清空搜索同时清控制器与查询词', () {
      final hit = src.indexOf('void _clearQuery()');
      expect(hit, greaterThan(0));
      final body = src.substring(hit, hit + 220);
      expect(body.contains('_queryCtl.clear()'), isTrue);
      expect(body.contains("_setQuery('')"), isTrue);
    });

    test('控制器随页面销毁', () {
      final hit = src.indexOf('_queryCtl.dispose()');
      expect(hit, greaterThan(0), reason: 'TextEditingController 必须 dispose');
      final near = src.substring(hit - 200, hit + 60);
      expect(near.contains('_scroll.dispose()'), isTrue,
          reason: '要落在作者总览页自己的 dispose 里');
    });
  });
}
