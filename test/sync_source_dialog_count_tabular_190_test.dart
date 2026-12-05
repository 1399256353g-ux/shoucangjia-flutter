// 第一百九十批（L14 补）：同步源选择对话框的头部两个计数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的「同步源选择」页头一行写着
// `账号共 N 个同步源 · M 个参与同步。关闭后不参与同步…`
// —— 每勾/取消一个同步源就重写一次（`_toggle`/`_toggleAll` 都会重建
// 这个 Text）。比例字形下 1 比 0 窄，`9→10`、`99→100` 位数一变，紧跟的
// 「个同步源」「个参与同步」起点就横挪，后半句 20 多字的说明整段跟着左右蹭。
// 同页的单元库同步面板（第二十出口）、同步日志头部（第一百八十八批）都已
// 走唯一出口，此处是同一条规则的漏抄。
//
// 只改样式：12px / `Colors.grey` 由 `kHintTextStyle` 原样传入，文案与两个
// 读数入口一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';
import 'package:shoucangjia/text_styles.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 420]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('同步源选择页头部读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('「账号共 N 个同步源 · M 个参与同步」经过唯一出口', () {
      final hit = src.indexOf("'账号共 \$accountCount 个同步源");
      expect(hit, greaterThan(0), reason: '头部摘要文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '同步源计数没走 withTabularNumerals（位数一变整段说明就横挪）');
    });

    test('两个计数入口原样保留（账号总数 / 参与同步数）', () {
      final hit = src.indexOf("'账号共 \$accountCount 个同步源");
      final around = window(src, hit);
      expect(around.contains('\$accountCount'), isTrue, reason: '账号总数入口丢了');
      expect(around.contains('\$enabled'), isTrue, reason: '参与同步数入口丢了');
    });

    test('12px / 灰色由 kHintTextStyle 原样传入（不改字号颜色）', () {
      final hit = src.indexOf("'账号共 \$accountCount 个同步源");
      final around = window(src, hit);
      expect(around.contains('kHintTextStyle'), isTrue,
          reason: '说明文字样式应继续复用唯一出口 kHintTextStyle');
      expect(around.contains('fontSize: 1'), isFalse,
          reason: '不得顺手在调用点另写字号');
      expect(kHintTextStyle.fontSize, 12);
      expect(kHintTextStyle.color, Colors.grey);
    });

    test('说明文案后半句一字未动', () {
      final hit = src.indexOf("'账号共 \$accountCount 个同步源");
      final around = window(src, hit, 520);
      expect(
          around.contains('关闭后不参与同步，也不出现在主页/库选择页；名称与账号一致。'),
          isTrue,
          reason: '文案被改动了，本批只允许改字体特性');
    });

    test('出口只加字体特性，不改字号/颜色', () {
      final out = withTabularNumerals(kHintTextStyle);
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 12);
      expect(out.color, Colors.grey);
      expect(out.inherit, isTrue);
    });
  });
}
