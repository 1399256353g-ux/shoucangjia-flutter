// 第一百八十七批（L14 补）：设置 → 缓存页「当前占用」这行读数也走等宽数字唯一出口。
//
// 缺口：`lib/cache_settings.dart` 的「当前占用」副标题写
//   `${usage.human} · ${usage.files} 个文件 · 上限 ${DiziCache.maxMb} MB`
// 原文是裸 `Text(...)`，没有样式，因此是比例字形。这行每次点「重新统计」都重写，
// 也是启动后第一次统计回来时从「统计中…」换成的第一行真实数据：
//   - 文件数 `999 → 1000` 多一位；
//   - 占用 `9.9 MB → 10.0 MB` 整数位从 1 位变 2 位；
// 位数一变，紧跟的「个文件」「上限」与末尾的容量数值一起横挪，整行左右蹭。
// 同一页的清单标题（AppBar）不参与，不受影响。
//
// 与诊断页缩图缓存（第一百七十二批）同一条规则、同一个出口：字号/颜色继续由
// ListTile 主题给（出口只 attach 字体特性，不改字号/颜色）。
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

void main() {
  group('缓存页当前占用：读数走等宽数字唯一出口', () {
    final src = codeOf('lib/cache_settings.dart');

    String aroundUsage() {
      final hit = src.indexOf('个文件');
      expect(hit, greaterThan(0), reason: '「当前占用」的文案入口变了，测试需同步更新');
      final from = (hit - 300).clamp(0, src.length);
      return src.substring(from, (hit + 300).clamp(0, src.length));
    }

    test('这一行的样式经过 withTabularNumerals', () {
      expect(aroundUsage().contains('withTabularNumerals('), isTrue,
          reason: '缓存占用没走 withTabularNumerals（位数一变整行就挪）');
    });

    test('三个读数入口原样保留（占用 / 文件数 / 上限）', () {
      final s = aroundUsage();
      expect(s.contains('usage.human'), isTrue, reason: '占用入口丢了');
      expect(s.contains('usage.files'), isTrue, reason: '文件数入口丢了');
      expect(s.contains('DiziCache.maxMb'), isTrue, reason: '上限入口丢了');
      expect(s.contains(' · '), isTrue, reason: '分隔符被改动了');
    });

    test('本文件不再手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse);
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口只加字体特性，不改字号/颜色（ListTile 主题仍然生效）', () {
      const base = TextStyle();
      final out = withTabularNumerals(base);
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, isNull);
      expect(out.color, isNull);
      expect(out.inherit, isTrue);
    });

    test('加载态与就绪态同一处，仍保留「统计中…」', () {
      expect(src.contains('统计中…'), isTrue);
    });
  });
}
