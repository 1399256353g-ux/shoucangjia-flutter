// 第二百一十九批（L14 补）：基础库页作者卡最底行的类型分布读数走等宽数字出口。
//
// 缺口：`lib/basic_lib_page.dart` 基础库页「作者」页签的卡片，最底一行是
// `_kindsLabel` 拼出来的类型分布：
//   `视频 12 · 图文 3 · 合集 1`
// 三段计数都跟着这位作者在该库的作品增删、同步清理而重写：`9 → 10`、
// `999 → 1k` 位数一变，后面「· 图文」与「· 合集」的起点就横挪。它紧贴在
// 上一行的作品数（第二百零一出口，已等宽）下面，同一张居中卡片、9.5px /
// grey 完全同规格——一行等宽一行比例，同一列数字就更显歪。
//
// 只换字体特性：9.5px / Colors.grey 原样；文案与读数入口（`_kindsLabel`）
// 一字未动，本文件不手写 `fontFeatures:`（唯一出口在 text_numerals.dart）。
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

String window(String src, int from, [int span = 400]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('基础库作者卡类型分布行：走等宽数字唯一出口', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('类型分布行经过唯一出口，9.5px / grey 原样', () {
      // 锚点是这一行的渲染点：`Text(sub,` 带居中与省略号的写法。
      final hit = src.indexOf('if (sub.isNotEmpty)');
      expect(hit, greaterThan(0), reason: '作者卡类型分布行不见了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '类型分布行没走 withTabularNumerals（位数一变整行就横挪）');
      expect(around.contains('fontSize: 9.5'), isTrue, reason: '字号必须原样');
      expect(around.contains('color: Colors.grey'), isTrue,
          reason: '颜色必须原样');
      expect(around.contains('textAlign: TextAlign.center'), isTrue,
          reason: '居中属于已认可现状');
    });

    test('读数入口未改：仍是 _kindsLabel(a)，格式由唯一出口拼出', () {
      expect(src.contains('final sub = _kindsLabel(a);'), isTrue);
      // 0.9.546：卡片不再自己按 `v:`/`p:` 前缀分档（那会把 `p:album` 算成图文），
      // 分类改由 `typeCountsFromKinds` + `workFilterLabel` 一处产出。
      // 只断言「走的是那一处」与「仍是 ` · ` 连接」，不再断言局部分支变量。
      expect(src.contains('typeCountsFromKinds([a])'), isTrue,
          reason: '类型分类必须与类型筛选菜单同源');
      expect(src.contains("parts.join(' · ')"), isTrue);
    });

    test('上一行作品数出口未被改坏（第二百零一出口仍在）', () {
      expect(
          src.contains(r"Text('${formatCount(intOf(a['works']))} 作品',"), isTrue);
      expect(window(src, src.indexOf(r"Text('${formatCount(intOf(a['works']))} 作品',"))
              .contains('withTabularNumerals('),
          isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 9.5, color: Colors.grey));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 9.5);
      expect(base.color, Colors.grey);
    });
  });
}
