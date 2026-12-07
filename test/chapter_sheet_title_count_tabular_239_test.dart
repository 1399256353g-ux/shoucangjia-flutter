// 第二百三十九批：选集弹层标题的「选集（N）」走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 里 `_showChapters()` 弹出的选集面板，标题行是
//   `选集（${chs.length}）`  …… 裸 `Text`，比例字形
//   同一行右侧 `第几 / 共几集` …… 早已走 `text_numerals.dart` 唯一出口
// 两处是同一排读数：章节列表重新拉取、换作品后一起重写。
// `9 集 → 10 集` 位数一变，左侧标题宽度跳一下，`Spacer()` 之后本就右对齐的
// 读数起点跟着挪；同排一处等宽、一处比例字形，看起来像整行在抖。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('选集弹层标题计数：走等宽数字唯一出口', () {
    final src = File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');

    // 去掉整行注释，避免注释里的旧写法被当成代码命中。
    final code = src
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');

    int titleAt() {
      final hit = code.indexOf(r"Text('选集（${chs.length}）'");
      expect(hit, greaterThan(0), reason: '选集标题文案变了，测试需同步更新');
      return hit;
    }

    test('标题文案经过唯一出口', () {
      final seg = code.substring(titleAt(), titleAt() + 400);
      expect(seg.contains('withTabularNumerals'), isTrue,
          reason: '「选集（N）」会跨位数，标题宽度不能跟着跳');
    });

    test('读数入口与文案一字未动', () {
      final seg = code.substring(titleAt(), titleAt() + 400);
      expect(seg.contains(r'选集（${chs.length}）'), isTrue,
          reason: '读数入口仍是 chs.length，文案不得改写');
    });

    test('加粗原样保留，不另给字号/颜色', () {
      // 只取这条 Text 自身的那一小段（同一行右侧读数有自己的 fontSize，
      // 不属本条）。
      final seg = code.substring(titleAt(), titleAt() + 170);
      expect(seg.contains('fontWeight: FontWeight.w600'), isTrue);
      expect(seg.contains('fontSize:'), isFalse,
          reason: '字号属于已认可现状，只换字体特性');
    });

    test('这一处不得手写 fontFeatures:', () {
      final seg = code.substring(titleAt(), titleAt() + 400);
      expect(seg.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(code.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('同排右侧的「第几/共几集」不回归到裸写法', () {
      final right = code.indexOf(r"Text('${_chapter + 1} / ${chs.length}'");
      expect(right, greaterThan(0));
      expect(
          code.substring(right, right + 300).contains('withTabularNumerals'),
          isTrue,
          reason: '同一排两处读数必须同配方');
    });
  });
}
