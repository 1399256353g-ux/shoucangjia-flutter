// 第二百零四批（L14 补）：作者页四排筛选词条的读数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 作者页 `_authorHeader` 下方的筛选条——
// - 媒体库排：`全部媒体库 N` / `<库名> N`
// - 目录排：`全部文件夹 N` / `_dirLabel(...)`
// - 基础库排：`全部库 N` / `<库名> N`
// - 类型排：`全部 N` / `<类型> N`
// 四排读数都直接挂在 `const TextStyle(fontSize: 12)` 上，是比例字形。
// 每换一次筛选、每扫到一位新作者，整条词条与同排相邻词条都会重排：
// `9` → `10`、`999` → `1k` 位数一变，紧跟的中文前缀与数字之间的空隙一起
// 变化，手指下的词条在两帧之间左右跳。
//
// 同页排行榜参与数（第三十出口）、删除监测页同类词条（第十七出口）早已
// 收口到 `text_numerals.dart`，作者页这四排是漏抄。只换字体特性，12px 原样；
// 读数入口（`formatCount` + `works.length` / `o.value` / `typeCounts`）一字未动。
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
  group('作者页筛选词条读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    // 只截作者页那四排词条：`author-top-filter` 起，到类型排结束。
    // 删除监测页也有一处 `全部媒体库` / `<库名> N`，按整文件 indexOf 会命中
    // 那一份，断言就落到别的页面上了。
    final from = src.indexOf("ValueKey('author-top-filter')");
    final to = src.indexOf("'\${formatCount(typeCounts[type] ?? 0)}'");
    final authorChips = (from < 0 || to <= from)
        ? ''
        : src.substring(from, (to + 400).clamp(0, src.length));

    final anchors = <String, String>{
      '媒体库全部': r"'全部媒体库 ${formatCount(works.length)}'",
      '媒体库分项': r"'${_topLabel(o.key)} ${formatCount(o.value)}'",
      '目录全部': r"'全部文件夹 ${formatCount(works.length)}'",
      '基础库全部': r"'全部库 ${formatCount(works.length)}'",
      '基础库分项': r"'${libLabel(o.key)} ${formatCount(o.value)}'",
      '类型全部': r"'全部 ${formatCount(works.length)}'",
      '类型分项': r"'${formatCount(typeCounts[type] ?? 0)}'",
    };

    test('作者页筛选条区块能找到（锚点没被挪走）', () {
      expect(authorChips.isNotEmpty, isTrue,
          reason: '作者页筛选条 key 变了，测试需同步更新');
    });

    for (final entry in anchors.entries) {
      test('${entry.key}词条走 withTabularNumerals', () {
        final hit = authorChips.indexOf(entry.value);
        expect(hit, greaterThan(0), reason: '${entry.key}词条文案变了，测试需同步更新');
        final around = window(authorChips, hit);
        expect(around.contains('withTabularNumerals('), isTrue,
            reason: '${entry.key}词条没走 withTabularNumerals（位数一变同排就挪）');
        expect(around.contains('fontSize: 12'), isTrue,
            reason: '12px 是已认可的现状，不得顺手改');
      });
    }

    test('目录词条 `_dirLabel(...)` 的样式同样走出口', () {
      final hit = authorChips.indexOf('_dirLabel(o.option, o.count');
      expect(hit, greaterThan(0), reason: '目录词条接线变了，测试需同步更新');
      final around = window(authorChips, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '目录词条没走 withTabularNumerals');
      expect(around.contains('fontSize: 12'), isTrue, reason: '12px 必须原样');
    });

    test('读数入口未改：四排仍是 formatCount', () {
      for (final raw in [
        r"'全部媒体库 ${works.length}'",
        r"'全部文件夹 ${works.length}'",
        r"'全部库 ${works.length}'",
        r"'全部 ${works.length}'",
      ]) {
        expect(src.contains(raw), isFalse, reason: '不得绕开 formatCount 直出原始数字');
      }
    });

    test('本文件仍是唯一出口，不手写 fontFeatures 补样式', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
      // 播放页的 `kProgressTimeStyle` 走 `kTabularNumerals` 常量，不在此批范围；
      // 这里只保证筛选词条没有新写的 `fontFeatures: [` 字面量。
      expect(src.contains('fontFeatures: ['), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(const TextStyle(fontSize: 12));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 12);
      expect(base.color, isNull);
    });
  });
}
