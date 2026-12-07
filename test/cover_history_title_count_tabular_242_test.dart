// L14 第二百四十二出口：过往封面弹层的标题计数必须走等宽数字唯一出口。
//
// 缺口：`CoverMenu` 的版本网格页头 `使用过往封面（N）` 里的 N 是
// `res.versions.length`——换库/换单元库后整段重拉，`9 个版本 → 10 个版本`
// 时比例字形让 1 比 0 窄，标题宽度跟着变；同一弹层里网格左边界、间距与
// 卡片都是固定参照，一处标题在跳更显眼。同一 App 的其余计数
// （作品数、库数、日志条数）早已走 `text_numerals.dart` 唯一出口，这是漏抄。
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

void main() {
  final src = codeOf('lib/cover_menu.dart');

  group('过往封面标题计数：走等宽数字唯一出口', () {
    test(r'标题仍是「使用过往封面（${res.versions.length}）」', () {
      expect(src.contains(r"'使用过往封面（${res.versions.length}）'"), isTrue,
          reason: '读数入口与文案变了，测试需同步更新');
    });

    test('标题样式经过 withTabularNumerals，且字号/字重原样', () {
      final hit = src.indexOf(r"'使用过往封面（${res.versions.length}）'");
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 220).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '标题计数没走唯一出口（位数一变标题宽度就跳）');
      expect(tail.contains('fontSize: 14'), isTrue);
      expect(tail.contains('FontWeight.w600'), isTrue);
    });

    test('本文件不得手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse);
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口本身不改字号/字重，只补字体特性', () {
      final base = withTabularNumerals(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w600));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 14);
      expect(base.fontWeight, FontWeight.w600);
    });
  });
}
