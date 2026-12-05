// 第一百九十七批（L14 补）：设置页基础库词条副标题走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 设置页每个基础库词条的副标题是
// `N 作者 · M 作品`，这个基础库下作者/作品一变动就重写一次。比例字形下
// `9→10` 位数一变，紧跟的「作者」「作品」与中间分隔符的起点一起横挪，
// 同一列词条的读数左右对不齐。
// 同页媒体库词条（第三十一/三十二出口）、单元库词条（第三十三出口）
// 都已走唯一出口，这一行是同一条规则的最后一条漏抄。
//
// 只改样式：11px 原样传入，文案与两个读数入口（b.authors / b.works）一字未动。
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

String window(String src, int from, [int span = 700]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('设置页基础库词条副标题「N 作者 · M 作品」：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');
    final hit = src.indexOf(
        "'\${formatCount(b.authors)} 作者 · \${formatCount(b.works)} 作品'");

    test('副标题结构仍在且经过唯一出口', () {
      expect(hit, greaterThan(0), reason: '基础库词条副标题结构变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '副标题没走 withTabularNumerals（位数一变整行就横挪）');
    });

    test('两个读数入口原样保留（作者数 / 作品数）', () {
      expect(hit, greaterThan(0));
      final around = window(src, hit);
      expect(around.contains('\${formatCount(b.authors)} 作者'), isTrue,
          reason: '作者计数入口丢了');
      expect(around.contains('\${formatCount(b.works)} 作品'), isTrue,
          reason: '作品计数入口丢了');
    });

    test('11px 是已认可现状，不得顺手改', () {
      expect(hit, greaterThan(0));
      final around = window(src, hit);
      expect(around.contains('const TextStyle(fontSize: 11)'), isTrue,
          reason: '字号被顺手改了');
    });

    test('本文件已导入唯一出口', () {
      final imports =
          File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');
      expect(
          imports.split('\n').any((l) =>
              l.trimLeft().startsWith('import') &&
              l.contains('text_numerals.dart')),
          isTrue,
          reason: 'main.dart 未导入 text_numerals.dart');
    });

    test('出口函数确实把比例数字转成等宽特性', () {
      final s = withTabularNumerals(const TextStyle(fontSize: 11));
      expect(s.fontFeatures, isNotNull);
      expect(s.fontFeatures!.isNotEmpty, isTrue);
      expect(s.fontSize, 11);
    });
  });
}
