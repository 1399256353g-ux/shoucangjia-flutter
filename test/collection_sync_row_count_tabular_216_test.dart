// 第二百一十六批（L14 补）：单元库爬虫设置里「同步源」每一行的副标题
// 也走等宽数字唯一出口。
//
// 缺口：`lib/collection_sync_panel.dart` 的 `SwitchListTile.subtitle` 是
//   `N 个作品 · 参与同步 / 不参与同步… [ · 默认同步源]`
// 作品数随服务端同步进展变化（`999 → 1k`），比例字形下位数一变，
// 后面「个作品」与「 · 参与同步」起点就横挪；同一区块的摘要行
// （第二十出口，`该单元库对应 N 个同步源 · M 个参与同步`）早已走唯一出口，
// 这一行是同一规则的漏抄。
//
// 只换字体特性：字号/颜色仍由 ListTile 主题继承（与摘要行不同，这里原本
// 没有显式 TextStyle）；文案与读数入口（`subtitleWith`）一字未动。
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
  group('单元库同步源行副标题：作品数走等宽数字唯一出口', () {
    final src = codeOf('lib/collection_sync_panel.dart');

    test('副标题的样式经过唯一出口', () {
      final hit = src.indexOf('subtitleWith(isDefault: defaultIdx == c.idx)');
      expect(hit, greaterThan(0), reason: '同步源行副标题写法变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '作品数会跨档变长，没走 withTabularNumerals 整行会抖');
    });

    test('读数入口与省略设置原样保留', () {
      expect(src.contains('subtitleWith(isDefault: defaultIdx == c.idx)'), isTrue,
          reason: '副标题读数入口丢了');
      final hit = src.indexOf('subtitleWith(isDefault: defaultIdx == c.idx)');
      final around = window(src, hit);
      expect(around.contains('maxLines: 1'), isTrue);
      expect(around.contains('TextOverflow.ellipsis'), isTrue);
    });

    test('不额外指定字号/颜色（仍由 ListTile 主题继承）', () {
      final hit = src.indexOf('subtitleWith(isDefault: defaultIdx == c.idx)');
      final around = window(src, hit, 300);
      expect(around.contains('fontSize:'), isFalse,
          reason: '这一行原本继承主题，不能顺手改字号');
      expect(around.contains('Colors.'), isFalse,
          reason: '这一行原本继承主题，不能顺手改颜色');
    });

    test('摘要行的第二十出口没被本轮改动影响', () {
      final hit = src.indexOf('该单元库对应 ');
      expect(hit, greaterThan(0));
      final tail = window(src, hit);
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('cs.onSurfaceVariant'), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('FontFeature.tabularFigures'), isFalse);
    });

    test('出口函数只换字体特性，其余属性原样', () {
      final out = withTabularNumerals(
          const TextStyle(fontSize: 12, color: Colors.grey));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 12);
      expect(out.color, Colors.grey);
    });
  });
}
