import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/library_badge.dart';

/// 0.9.642 第 257 批：owner 第 41 条后半「底纹图案无预览」。
///
/// 此前「底纹图案」四个选项只有中文名，选之前完全看不到纹理；改完的
/// 口径是：选项带缩略方块，且缩略图与词条真正使用的图案块**同一处**绘制
/// （不再设置页/卡片各画一套）。
///
/// 隐私：源码文本 + 合成颜色，零媒体内容、零截图。
String _mainSrc() => File('lib/main.dart').readAsStringSync();
String _libSrc() => File('lib/library_badge.dart').readAsStringSync();

void main() {
  group('缩略预览：与词条同一处绘制', () {
    test('patternSwatchDecoration 复用 _patternImage（不另画一套）', () {
      final src = _libSrc();
      final body = _blockAfter(src, 'static BoxDecoration patternSwatchDecoration');
      expect(body, contains('_patternImage('),
          reason: '预览必须走词条同一个图案块');
      expect(body, contains('fillAlpha'));
      expect(body, isNot(contains('CustomPaint')),
          reason: '另起图层会导致预览与卡片对不上（第 135 批教训）');
    });

    test('纯色无图案图块，其余三种有', () {
      expect(LibraryBadge.patternSwatchDecoration(EntryPattern.none).image,
          isNull);
      for (final p in <EntryPattern>[
        EntryPattern.diagonal,
        EntryPattern.lines,
        EntryPattern.dots,
      ]) {
        expect(LibraryBadge.patternSwatchDecoration(p).image, isNotNull,
            reason: '$p 必须有可预览的图案');
      }
    });

    test('两种图案的缩略图不是同一张', () {
      final a = LibraryBadge.patternSwatchDecoration(EntryPattern.diagonal);
      final b = LibraryBadge.patternSwatchDecoration(EntryPattern.lines);
      expect(a.image!.image, isNot(equals(b.image!.image)));
    });
  });

  group('两个词条外观弹层的图案选项都带缩略图', () {
    test('每一处「for e in EntryPattern.values」的 ChoiceChip 都有 avatar', () {
      final src = _mainSrc();
      final re =
          RegExp(r'for \(final e in EntryPattern\.values\)[\s\S]{0,400}?\n\s*\),');
      final hits = re.allMatches(src).toList();
      expect(hits.length, greaterThanOrEqualTo(2),
          reason: '层级外观 + 本库外观两个弹层');
      for (final m in hits) {
        final body = m.group(0)!;
        expect(body, contains('avatar: EntryPatternSwatch(e)'),
            reason: '图案选项必须带缩略预览');
        expect(body, contains('kEntryPatternNames[e]'),
            reason: '中文名保留，预览是补充而非替换');
      }
    });

    test('缩略方块尺寸固定，不参与词条测量', () {
      final src = _libSrc();
      final body = _blockAfter(src, 'class EntryPatternSwatch');
      expect(body, contains('width: 22'));
      expect(body, contains('height: 22'));
      expect(body, contains('LibraryBadge.patternSwatchDecoration(pattern)'));
      // 只读预览：不得写回落盘表（选择仍只在「确定」时落盘）。
      expect(body, isNot(contains('setPattern')));
      expect(body, isNot(contains('setStyle')));
    });
  });
}

/// 从 [marker] 起截到花括号配平为止（粗略但稳定的源码切片）。
String _blockAfter(String src, String marker) {
  final i = src.indexOf(marker);
  expect(i, isNonNegative, reason: '缺少源码锚点：$marker');
  final start = src.indexOf('{', i);
  if (start < 0) return src.substring(i);
  var depth = 0;
  for (var j = start; j < src.length; j++) {
    final c = src[j];
    if (c == '{') depth++;
    if (c == '}') {
      depth--;
      if (depth == 0) return src.substring(i, j + 1);
    }
  }
  return src.substring(i);
}
