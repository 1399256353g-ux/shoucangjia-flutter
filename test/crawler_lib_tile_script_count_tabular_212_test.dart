// 第二百一十二批（L14 补）：`/爬虫设置` 库条目副标题也走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` `_MediaCrawlerSettingsPageState._libTile` 的第二行是
//   `id · <频率> · 脚本 N 个`
// 两个会变的读数同在一行：频率（改抓取周期就整段换）与脚本数 `N`
// （服务端在该库根增删模板脚本）。比例字形下 `9 个 → 10 个` 位数一变，
// 后面的「个」与行尾留白就横挪；同一页分节副标题（第二十三出口）、
// 页头聚合读数（第二十九出口）早已走唯一出口，这一行是漏抄。
//
// 只换字体特性：11px 与两种状态色（kStatusWarn / 默认）原样；
// 文案与读数入口（`_libSummary` / `_scriptCount`）一字未动。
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

String window(String src, int from, [int span = 420]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('爬虫设置库条目副标题：脚本数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('副标题的样式经过唯一出口', () {
      final hit = src.indexOf("'\$id · \${_libSummary(sid, id, cfgOfLib)}'");
      expect(hit, greaterThan(0), reason: '库条目副标题文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '脚本数会跨档变长，没走 withTabularNumerals 整行会抖');
    });

    test('11px 与两种状态色原样保留', () {
      final hit = src.indexOf("'\$id · \${_libSummary(sid, id, cfgOfLib)}'");
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue,
          reason: '字号是已认可现状，只换字体特性');
      expect(around.contains('kStatusWarn'), isTrue,
          reason: '读取失败状态色属于已认可现状，不得改动');
      expect(around.contains('style: TextStyle('), isFalse,
          reason: '旧的比例字形写法必须已被替换');
    });

    test('读数入口未改：仍走 _libSummary（频率 + 脚本数）', () {
      final hit = src.indexOf("'\$id · \${_libSummary(sid, id, cfgOfLib)}'");
      final around = window(src, hit);
      expect(around.contains('_libSummary(sid, id, cfgOfLib)'), isTrue,
          reason: '读数口径不得改动');
      final summary = src.indexOf("'\${_freqText(j)} · 脚本 \${_scriptCount(j)} 个'");
      expect(summary, greaterThan(0), reason: '副标题拼装口变了，测试需同步更新');
    });

    test('这一处不得手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      final hit = src.indexOf("'\$id · \${_libSummary(sid, id, cfgOfLib)}'");
      final around = window(src, hit);
      expect(around.contains('fontFeatures:'), isFalse);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(const TextStyle(fontSize: 11));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
    });
  });
}
