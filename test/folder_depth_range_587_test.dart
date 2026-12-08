// 第二百八十七批：文件结构页的目录层数只有一个合法区间。
//
// 缺口：`/api/folders` 的 `depth` 是普通 JSON 数字，`_parse` 旧写法
// `raw['depth'] == null ? 1 : intOf(raw['depth'], 1)` 只处理「缺失」，
// 其余原样采纳。它唯一的去处是缩进：
//
//   EdgeInsets.fromLTRB(10.0 + (r.depth - 1) * 18, 6, 8, 6)
//
// 于是 `depth = 0` → 左内边距 **-8**，`EdgeInsets.isNonNegative` 在
// `RenderPadding` 构造时断言失败，而这条在 build 里——整页灰屏，用户看到
// 的只是「设置打不开」。int 上限更隐蔽：`(depth - 1) * 18` 在 int64 上
// 静默回绕成负数，缩进同样为负。
//
// 修法：层数只留一个归一口 `folderDepthOf`（1..kMaxFolderDepth），
// 缺失/坏值一律按顶层（1）算。不改任何字号、颜色、缩进步长与文案。
//
// 只断言纯逻辑与源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/folder_structure_page.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('目录层数：唯一归一口 folderDepthOf', () {
    test('缺失 / 无法解析按顶层 1', () {
      expect(folderDepthOf(null), 1);
      expect(folderDepthOf(''), 1);
      expect(folderDepthOf('abc'), 1);
    });

    test('0 与负数按顶层 1（负内边距会让整页断言失败）', () {
      expect(folderDepthOf(0), 1);
      expect(folderDepthOf(-1), 1);
      expect(folderDepthOf(-999), 1);
      expect(folderDepthOf('-5'), 1);
    });

    test('正常层级原样保留', () {
      expect(folderDepthOf(1), 1);
      expect(folderDepthOf(2), 2);
      expect(folderDepthOf(3), 3);
      expect(folderDepthOf('4'), 4);
      expect(folderDepthOf(64), 64);
    });

    test('int 上限不让缩进回绕（封顶 kMaxFolderDepth）', () {
      expect(folderDepthOf(9223372036854775807), kMaxFolderDepth);
      expect(folderDepthOf(1000000), kMaxFolderDepth);
    });

    test('归一后缩进恒非负且有限', () {
      for (final raw in <dynamic>[
        null,
        0,
        -7,
        1,
        3,
        9223372036854775807,
        'abc',
      ]) {
        final pad = 10.0 + (folderDepthOf(raw) - 1) * 18;
        expect(pad.isFinite, isTrue);
        expect(pad, greaterThanOrEqualTo(0.0));
        expect(EdgeInsets.fromLTRB(pad, 6, 8, 6).isNonNegative, isTrue);
      }
    });

    test('_parse 只经这一处归一，不再自己写深度三元', () {
      final src = codeOf('lib/folder_structure_page.dart');
      expect(src.contains('folderDepthOf(raw['), isTrue,
          reason: '_parse 必须走 folderDepthOf');
      expect(src.contains("raw['depth'] == null ? 1 : intOf(raw['depth'], 1)"),
          isFalse,
          reason: '旧的「只判缺失」写法不得复活');
    });
  });
}
