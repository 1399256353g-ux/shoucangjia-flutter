// 第二百四十七批（L14 补）：作者主页「来自 N 个库 · 同 UID 作者已合并」走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 作者主页头像右侧那行合并提示以 `来自 N 个库` 开头，
// N 是该 UID 在几个基础库里有目录——挂一个基础库就 `9 → 10`。比例字形下
// 这行自己变宽，紧跟其后的「 · 同 UID 作者已合并 · 可按基础库分类显示作品」
// 整段起点就横挪；同一列的词条行与 UID 行早已走唯一出口，这一行是漏抄。
//
// 只换字体特性：11px / `Colors.grey`、文案与读数入口（`authorSourceSummary`）
// 一字未动。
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

/// 从 [from] 处的匹配开始，取其后 [span] 个字符（样式与文本在同一条语句里）。
String window(String src, int from, [int span = 600]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('作者主页合并提示：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('合并提示行仍在且经过唯一出口', () {
      final hit = src.indexOf("key: const ValueKey('author-merge-hint')");
      expect(hit, greaterThan(0), reason: '合并提示行结构变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '合并提示没走 withTabularNumerals（位数一变整行就横挪）');
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '不得在 main.dart 里手写 fontFeatures，只允许经过唯一出口');
    });

    test('文案与读数入口一字未动', () {
      expect(src.contains("'\${authorSourceSummary(_libs)}'"), isTrue,
          reason: '「来自 N 个库」的读数入口变了');
      expect(
          src.contains("' · 同 UID 作者已合并 · 可按基础库分类显示作品'"), isTrue,
          reason: '合并提示的后半句变了');
      expect(src.contains('if (authorSourceSummary(_libs).isNotEmpty)'), isTrue,
          reason: '单库时不提示的判据变了');
    });

    test('11px / 灰色原样传入（不改字号颜色）', () {
      final hit = src.indexOf("key: const ValueKey('author-merge-hint')");
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue, reason: '该行应保持 11px');
      expect(around.contains('Colors.grey'), isTrue, reason: '该行应保持灰色');
    });

    test('唯一出口只补字体特性', () {
      final out = withTabularNumerals(
          const TextStyle(fontSize: 11, color: Colors.grey));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
      expect(out.color, Colors.grey);
      expect(out.fontWeight, isNull);
    });
  });
}
