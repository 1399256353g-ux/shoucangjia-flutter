// 第二百六十五批：基础库作者卡的「类型分布」行与上一行「N 作品」同单位。
//
// 缺口：`lib/basic_lib_page.dart` 作者卡最底一行由 `_kindsLabel` 拼出：
//   `视频 12 · 图片 3 · 合集 1`
// 计数此前直接插 `c[t]` 的**原始整数**，而同一张卡上一行是
// `formatCount(intOf(a['works'])) 作品`（`1.2万 作品`）。库内作品一过千，
// 同一张居中卡上出现两套单位：`1.2万 作品` 下面是 `视频 12345`，既像两份
// 数据，原始数字那一段又明显更宽；全量 `kinds` 换档（`999 → 1k`）时两行
// 的宽度变化幅度还不同，整卡文字重心随同步一起抖。
//
// 修法：类型分布行的计数包一层 `formatCount`，与上一行、与类型筛选菜单
// （`formatCount(_countOf(type))`）共用同一套计数单位。分类映射、顺序、
// 文字、连接符、字号、颜色、居中一律不动。
//
// 只断言源码与纯函数事实（不截图、不启页面、不读媒体）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final src = codeOf('lib/basic_lib_page.dart');

  group('作者卡类型分布：计数与作品数同单位', () {
    test('每段计数都经过唯一出口 formatCount', () {
      final i = src.indexOf('static String _kindsLabel(');
      expect(i, greaterThan(0), reason: '_kindsLabel 不见了，测试需同步更新');
      final body = src.substring(i, (i + 900).clamp(0, src.length));
      expect(body.contains('formatCount(c[t] ?? 0)'), isTrue,
          reason: '类型分布的计数必须走 formatCount，否则与上一行两套单位');
      expect(RegExp(r"workFilterLabel\(t\)\} \$\{c\[t\]\}").hasMatch(body),
          isFalse,
          reason: '旧写法（裸插 c[t] 原始整数）不得残留');
    });

    test('分类映射/顺序/文字/连接符未被顺带改动', () {
      final i = src.indexOf('static String _kindsLabel(');
      final body = src.substring(i, (i + 900).clamp(0, src.length));
      expect(body.contains('typeCountsFromKinds([a])'), isTrue,
          reason: '分类仍是唯一出口，不得另写一份');
      expect(body.contains('workFilterOrder'), isTrue);
      expect(body.contains('workFilterLabel(t)'), isTrue);
      expect(body.contains("parts.join(' · ')"), isTrue,
          reason: '连接符属于已认可现状');
    });

    test('读数出口本身不改单位口径（1234 → 1.2k）', () {
      expect(formatCount(1234), '1.2k');
      expect(formatCount(12345), '1.2万');
      expect(formatCount(999), '999');
    });

    test('渲染点仍是 9.5px / grey / 居中 / 等宽数字出口', () {
      final hit = src.indexOf('if (sub.isNotEmpty)');
      expect(hit, greaterThan(0));
      final around = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(around.contains('withTabularNumerals('), isTrue);
      expect(around.contains('fontSize: 9.5'), isTrue);
      expect(around.contains('color: Colors.grey'), isTrue);
      expect(around.contains('textAlign: TextAlign.center'), isTrue);
      expect(withTabularNumerals(const TextStyle()).fontFeatures,
          same(kTabularNumerals));
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse);
    });
  });
}
