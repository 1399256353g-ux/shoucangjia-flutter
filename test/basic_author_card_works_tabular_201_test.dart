// 第二百零一批（L14 补）：基础库页作者卡底部「N 作品」走等宽数字唯一出口。
//
// 缺口：`lib/basic_lib_page.dart` 的作者卡（基础库页「作者」页签里那一排卡片）
// 最后一行 `'${formatCount(intOf(a['works']))} 作品'` 此前用比例字形。作品数
// 每增删一条、每次同步清理孤儿后这段读数就重写一次：`9 作品` → `10 作品`、
// `999 作品` → `1k 作品` 位数一变，数字宽度就变。卡片内这段文字居中，且比
// 上面的作者名窄，宽度一变右端与「作品」二字一起横挪，整张卡的文字重心抖。
//
// 同一页的作品计数条（`basic-works-count`）、作者开头的单元库/等级词条早已
// 走唯一出口；这一行是同一规则的漏抄。只换字体特性：9.5px / grey 原样；
// 读数入口（`formatCount(intOf(a['works']))`）一字未动。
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
  group('基础库作者卡作品数：走等宽数字唯一出口', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('作品数文本经过唯一出口，9.5px / grey 原样', () {
      final hit = src.indexOf(r"Text('${formatCount(intOf(a['works']))} 作品',");
      expect(hit, greaterThan(0), reason: '作者卡作品数渲染点不见了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '作品数没走 withTabularNumerals（位数一变整行就横挪）');
      expect(around.contains('fontSize: 9.5'), isTrue, reason: '字号必须原样');
      expect(around.contains('color: Colors.grey'), isTrue, reason: '颜色必须原样');
    });

    test('读数入口未改：仍是 formatCount(intOf(a[works]))', () {
      expect(src.contains(r"${formatCount(intOf(a['works']))} 作品"), isTrue);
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

    test('同页其它计数出口未被改坏（作品计数条仍在）', () {
      expect(src.contains("key: const ValueKey('basic-works-count')"), isTrue);
      expect(src.contains('withTabularNumerals('), isTrue);
    });
  });
}
