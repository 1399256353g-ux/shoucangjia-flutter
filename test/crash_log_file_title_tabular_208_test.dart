// 第二百零八批（L14 补）：诊断页「崩溃日志文件」标题行走等宽数字唯一出口。
//
// 缺口：`lib/crash_reports_page.dart` 的 `_CrashLogFileTile` 标题
// `崩溃日志文件：<formatBytes(bytes)> · 最近写入 MM-dd HH:mm` 直接挂在
// ListTile 主题上，是比例字形。日志每写一条就变长：`999 KB → 1.0 MB`、
// `9.9 MB → 10.0 MB` 位数一变，后面「· 最近写入」与时间起点就横挪；
// 同一张卡下面两行（预热/缩图缓存）早已走唯一出口。
//
// 只换字体特性：style 仍留空（字号/颜色继续从 ListTile 主题继承），
// 读数入口 `crashLogFileInfo()` 与文案一字未动。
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

String window(String src, int from, [int span = 300]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('崩溃日志文件标题：走等宽数字唯一出口', () {
    final src = codeOf('lib/crash_reports_page.dart');

    test('标题样式经过唯一出口，且不覆盖主题字号/颜色', () {
      final hit = src.indexOf("title: Text(hasFile ? '崩溃日志文件：\$_info'");
      expect(hit, greaterThan(0), reason: '标题文案不见了，测试需同步更新');
      final around = window(src, hit, 200);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '字节数与时间都会变长，没走 withTabularNumerals 就会横挪');
      expect(around.contains('const TextStyle()'), isTrue,
          reason: 'style 必须留空，字号/颜色仍由 ListTile 主题给');
    });

    test('读数入口与文案未改', () {
      expect(src.contains("'崩溃日志文件：\$_info'"), isTrue,
          reason: '标题读数入口必须原样');
      expect(src.contains("'崩溃日志文件：暂无'"), isTrue,
          reason: '无日志时的文案必须原样');
      expect(src.contains('crashLogFileInfo()'), isTrue,
          reason: '读数来源必须原样');
    });

    test('文件已 import text_numerals.dart（唯一出口在本文件内可用）', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('出口本身不改字号/颜色', () {
      const base = Color(0xFF112233);
      final styled =
          withTabularNumerals(const TextStyle(fontSize: 11, color: base));
      expect(styled.fontFeatures, same(kTabularNumerals));
      expect(styled.fontSize, 11);
      expect(styled.color, base);
    });
  });
}
