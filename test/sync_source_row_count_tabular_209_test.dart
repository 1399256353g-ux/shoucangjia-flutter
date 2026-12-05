// 第二百零九批（L14 补）：设置→同步源列表的行副标题走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 同步源设置页的 ListTile 副标题直接写
// `Text(c.subtitle)`。`CollectionSyncInfo.subtitle` 是
// `N 个作品 · 参与同步 / 账号中 · 未下载 …`；勾/取消同步、同步完成、
// 重命名之后条数都会重写：`9 个作品` → `10 个作品`、`999 → 1k` 位数一变，
// 后面「个作品」「参与同步」与分隔符的起点一起横挪；右侧还紧挨着开关与
// 菜单按钮，整行重心跟着跳。同页顶部说明行（第二十八出口）与单元库同步
// 面板（第二十出口）早已走唯一出口，这一行是漏抄。
//
// 只换字体特性：style 由唯一出口传入空 `TextStyle()`，字号/颜色继续从
// ListTile 主题继承；读数入口 `c.subtitle` 与文案一字未动。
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

String window(String src, int from, [int span = 300]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('设置→同步源行副标题：计数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final syncSrc = codeOf('lib/collection_sync.dart');

    test('行副标题的样式经过唯一出口，且不覆盖主题字号/颜色', () {
      final hit = src.indexOf('Text(c.subtitle');
      expect(hit, greaterThan(0), reason: '行副标题写法变了，测试需同步更新');
      final around = window(src, hit, 220);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '作品数会跨档变长，没走 withTabularNumerals 就会横挪');
      expect(around.contains('const TextStyle()'), isTrue,
          reason: 'style 必须留空，字号/颜色仍由 ListTile 主题给');
    });

    test('读数入口与文案未改', () {
      expect(src.contains('Text(c.subtitle'), isTrue,
          reason: '副标题读数入口必须原样');
      expect(syncSrc.contains("'\${formatCount(count)} 个作品'"), isTrue,
          reason: 'CollectionSyncInfo.subtitle 的计数文案必须原样');
    });

    test('文件已 import text_numerals.dart（唯一出口在本文件内可用）', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('这一行不得手写 fontFeatures:', () {
      final hit = src.indexOf('Text(c.subtitle');
      final around = window(src, hit, 220);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });
  });
}
