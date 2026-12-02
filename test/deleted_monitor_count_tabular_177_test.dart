// 第一百七十七批（L14 补）：删除监测页的三处计数读数必须走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的删除监测页有三处「随时会变位数」的读数——
//  1. 页头 `共 3200 条 · 服务端共 …… · 只读记录，不删除媒体`；
//  2. 分组标题 `本次同步 · 11-23 17:05 · 3 条`（ExpansionTile 同层）；
//  3. 「再显示 N 条（已显示 60/3200）」按钮。
// 三处全是比例字形：`9→10`、`999→1000` 位数一变，紧跟着的固定文案起点就横挪，
// 点「再显示」时按钮里的字还会左右蹭。同页三处同配方，一处跳一处不跳更显眼。
//
// 只换字体特性：11px / w600 / `cs.primary` / `cs.onSurfaceVariant` 原样保留，
// 「再显示」按钮不指定字号颜色（仍继承按钮主题）。
//
// 只断言源码事实（不截图、不启页面）。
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

String window(String src, int from, [int span = 700]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('删除监测页计数读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('页头「共 N 条」由 withTabularNumerals 给出，11px + onSurfaceVariant 原样',
        () {
      final hit = src.indexOf("'共 \${formatCount(scopeItems.length)} 条'");
      expect(hit, greaterThan(0), reason: '页头计数写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '页头计数没走 withTabularNumerals（位数一变整行就挪）');
      expect(tail.contains('fontSize: 11'), isTrue,
          reason: '11px 是已认可的现状，不得顺手改');
      expect(tail.contains('cs.onSurfaceVariant'), isTrue,
          reason: '颜色是已认可的现状，不得顺手改');
    });

    test('分组标题「本次同步 … N 条」同样经过唯一出口，11px/w600 原样', () {
      final hit = src.indexOf("'本次同步 · \${g.label.isEmpty ? '时间未知' : g.label}'");
      expect(hit, greaterThan(0), reason: '分组标题写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '分组标题的「N 条」没走 withTabularNumerals');
      expect(tail.contains('fontWeight: FontWeight.w600'), isTrue);
      expect(tail.contains('fontSize: 11'), isTrue);
    });

    test('「再显示 N 条（已显示 a/b）」按钮文字同样经过唯一出口', () {
      final hit = src.indexOf('再显示 ');
      expect(hit, greaterThan(0), reason: '分页按钮写法变了，测试需同步更新');
      final tail = window(src, hit);
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '分页按钮里的计数没走 withTabularNumerals');
      expect(tail.contains('已显示 '), isTrue,
          reason: '「已显示 a/b」是同一处读数，不得被拆掉');
    });

    test('删除监测页范围内不得手写 fontFeatures:（唯一出口在 text_numerals.dart）',
        () {
      // main.dart 很大，别处有播放页早期手写的 `fontFeatures:` 属历史现状；
      // 本契约只管已修的删除监测页这一段不得绕过唯一出口。
      final from = src.indexOf('class DeletedMonitorPage');
      final to = src.indexOf('class _StripIndexTile');
      expect(from, greaterThan(0));
      expect(to, greaterThan(from));
      expect(src.substring(from, to).contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/字重/颜色', () {
      final base = withTabularNumerals(const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF334455)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.fontWeight, FontWeight.w600);
      expect(base.color, const Color(0xFF334455));
    });
  });
}
