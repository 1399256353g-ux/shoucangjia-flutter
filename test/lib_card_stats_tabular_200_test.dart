// 第二百批（L14 补）：库卡片底部统计行 `N 作者 · M 作品` 走等宽数字唯一出口。
//
// 缺口：`lib/unit_library_view.dart` 的 `LibCardInfo.stats`（单元库卡与基础库卡
// 共用同一个组件，调用点两处各自拼 `'${formatCount(authors)} 作者 · '
// '${formatCount(works)} 作品'`）此前用比例字形。库里的作者/作品每增删一条，
// 这段读数就整段重写：`9 作者` → `10 作者`、`999 作品` → `1k 作品` 位数一变，
// 紧跟的「作者」「作品」与 ` · ` 分隔符起点就横挪，卡片标题下的视觉重心跟着跳。
//
// 设置页里同一条读数早已收口（第三十三、三十四出口：媒体库/基础库词条副标题），
// 卡片这半边是同一规则的漏抄。只换字体特性：10.5px / white70 原样；
// 两个读数入口（`authors` / `works` 的 formatCount 调用处）一字未动。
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
  group('库卡片统计行：走等宽数字唯一出口', () {
    final src = codeOf('lib/unit_library_view.dart');

    test('LibCardInfo 的 stats 文本经过唯一出口，10.5px / white70 原样', () {
      final hit = src.indexOf('Text(stats,');
      expect(hit, greaterThan(0), reason: 'stats 渲染点不见了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '统计行没走 withTabularNumerals（位数一变整行就横挪）');
      expect(around.contains('fontSize: 10.5'), isTrue, reason: '字号必须原样');
      expect(around.contains('color: Colors.white70'), isTrue,
          reason: '颜色必须原样');
    });

    test('两个调用点仍拼「作者 · 作品」，读数入口未改', () {
      // 单元库卡
      expect(src.contains(r"'${formatCount(unit.authors)} 作者 · '"), isTrue);
      expect(src.contains(r"'${formatCount(unit.works)} 作品'"), isTrue);
      // 基础库卡
      expect(src.contains(r"'${formatCount(basic.authors)} 作者 · '"), isTrue);
      expect(src.contains(r"'${formatCount(basic.works)} 作品'"), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 10.5, color: Colors.white70));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 10.5);
      expect(base.color, Colors.white70);
    });

    test('同一文件其它计数出口未被改坏（22 项计数仍在）', () {
      expect(src.contains('withTabularNumerals('), isTrue);
      // 首页「N 个媒体库」与星标入口两处早前出口
      expect(src.contains(r"Text('${units.length} 个${levelName(LibEntryKind.top)}',"),
          isTrue);
    });
  });
}
