// 第二百零三批（L14 补）：文件结构页目录行副标题「N 位作者」走等宽数字唯一出口。
//
// 缺口：`lib/folder_structure_page.dart` 的 `_buildRow` 里，目录行第二行
// `Text('${formatCount(r.authors)} 位作者', style: const TextStyle(fontSize: 10,
// color: Colors.grey))` 仍是比例字形。重扫目录、改节点、切媒体库都会整行重写；
// `9 位作者` → `10 位作者`、`999 → 1k` 位数一变，后面的「位作者」起点就横挪，
// 而同一行右侧还挂着「基础库」角标 / 节点标记，文字重心一抖就能看出来。
//
// 同页顶部的「已选 N 个节点」「基础库 N 个」（第一百六十九批）早已收口到
// `text_numerals.dart` 唯一出口，本批补的是本页最后一条漏抄。字号 10 / grey 原样，
// 文案与读数入口（`r.authors` → `formatCount`）一字未动。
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
  group('目录行作者数：走等宽数字唯一出口', () {
    final src = codeOf('lib/folder_structure_page.dart');

    test(r'「${formatCount(r.authors)} 位作者」走 withTabularNumerals', () {
      final hit = src.indexOf(r"'${formatCount(r.authors)} 位作者'");
      expect(hit, greaterThan(0), reason: '目录行作者数写法变了，测试需同步更新');
      final around = window(src, hit, 260);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '作者数没走 withTabularNumerals（位数一变「位作者」起点就跳）');
      expect(around.contains('fontSize: 10'), isTrue, reason: '字号必须原样');
      expect(around.contains('color: Colors.grey'), isTrue, reason: '颜色必须原样');
    });

    test('读数入口未改：仍是 r.authors 经 formatCount', () {
      expect(src.contains(r"'${formatCount(r.authors)} 位作者'"), isTrue);
      expect(src.contains(r"'${r.authors} 位作者'"), isFalse,
          reason: '不得绕开 formatCount 直出原始数字');
    });

    test('本文件不得手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 10, color: Colors.grey));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 10);
      expect(base.color, Colors.grey);
    });
  });
}
