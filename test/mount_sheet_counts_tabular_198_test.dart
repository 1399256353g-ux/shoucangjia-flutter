// 第一百九十八批（L14 补）：作者挂载面板里两处计数读数也走等宽数字唯一出口。
//
// 缺口：`lib/author_mount_sheet.dart` 的单元库卡片里还有两处同级读数没走出口——
// - 未保存态那行 `N 个库`：每勾/取消一个基础库就重写一次，`1 个库` → `10 个库`
//   位数一变，右边紧挨着的「保存 / 撤销」按钮整行跟着横挪；
// - 卡片底部 `合计 N 作品`：`formatCount` 会换单位（`999 → 1k`、`9999 → 9999` 之前
//   还会切「万」），读数一变宽度就跳。
// 同一面板头部（`共 N 个基础库 · M 个文件夹`）已在早前出口收口，这两处是同一
// 规则的漏抄。
//
// 只改样式：11px / grey、10.5px / grey 全部原样；读数入口与文案一字未动。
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

String window(String src, int from, [int span = 320]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('作者挂载面板计数：走等宽数字唯一出口', () {
    final src = codeOf('lib/author_mount_sheet.dart');

    test('「N 个库」经过唯一出口，11px / grey 原样', () {
      final hit = src.indexOf("'\${member.length} 个库'");
      expect(hit, greaterThan(0), reason: '「N 个库」文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '「N 个库」没走 withTabularNumerals（勾一个库整行就挪）');
      expect(around.contains('fontSize: 11'), isTrue,
          reason: '11px 是已认可的现状，不得顺手改');
      expect(around.contains('Colors.grey'), isTrue,
          reason: '颜色是已认可的现状，不得顺手改');
      expect(around.contains('member.length'), isTrue,
          reason: '读数入口变了');
    });

    test('「合计 N 作品」经过唯一出口，10.5px / grey 原样', () {
      final hit = src.indexOf("'合计 \${formatCount(card.works)} 作品'");
      expect(hit, greaterThan(0), reason: '「合计 N 作品」文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '「合计 N 作品」没走 withTabularNumerals');
      expect(around.contains('fontSize: 10.5'), isTrue,
          reason: '10.5px 是已认可的现状，不得顺手改');
      expect(around.contains('Colors.grey'), isTrue,
          reason: '颜色是已认可的现状，不得顺手改');
      expect(around.contains('formatCount(card.works)'), isTrue,
          reason: '读数入口变了（仍须走 formatCount）');
    });

    test('勾选草稿的三个分支仍在（勾上 / 取消 / 与已保存一致时清草稿）', () {
      // 本次只动样式：这三个分支是「先选后保存」的全部逻辑，不能被顺手改掉。
      expect(src.contains('next.add(lib);'), isTrue);
      expect(src.contains('next.remove(lib);'), isTrue);
      expect(src.contains('_draft.remove(unit);'), isTrue);
    });

    test('本文件不手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse);
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口只加字体特性，不改字号/颜色', () {
      final out = withTabularNumerals(const TextStyle(fontSize: 10.5));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 10.5);
      expect(out.color, isNull);
      expect(out.inherit, isTrue);
    });
  });
}
