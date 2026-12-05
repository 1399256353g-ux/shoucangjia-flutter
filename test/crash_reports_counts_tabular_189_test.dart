// 第一百八十九批（L14 补）：诊断页「最近错误」列表的两处读数也走等宽数字唯一出口。
//
// 缺口：`lib/crash_reports_page.dart` 里还有两处数字没走出口——
// - 列表头 `最近 N 条错误`：每来一条新错误就重写，`9→10`、`99→100`
//   位数一变，紧跟的「条错误」起点横挪，与下一行「只在内存里保留…」左边界
//   对不齐；
// - 每条错误的副标题 `<时间> · <类型>[ · ×N]`：重复命中时尾部 `×2 → ×10`
//   位数一变，前面的时间/类型整体位移；时间本身也是会变的数字。
// 同页预热行（第九出口）、缩图缓存行（第十二出口）已走唯一出口，
// 这两处是同一条规则的漏抄。
//
// 只改样式：列表头 style 留空（继承 ListTile 主题），副标题 11px + grey 原样；
// 读数入口与文案一字未动。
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

String window(String src, int from, [int span = 420]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('诊断页错误列表：走等宽数字唯一出口', () {
    final src = codeOf('lib/crash_reports_page.dart');

    test('「最近 N 条错误」经过唯一出口', () {
      final hit = src.indexOf("'最近 \${entries.length} 条错误'");
      expect(hit, greaterThan(0), reason: '列表头文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '列表头没走 withTabularNumerals（条数位数一变整行就挪）');
    });

    test('列表头三个分支原样保留（空态 / 条数 / 副标题说明）', () {
      final hit = src.indexOf("'最近 \${entries.length} 条错误'");
      final around = window(src, hit);
      // 空态分支在条数分支之前（三元表达式的前半），取 hit 前后整段窗口。
      final span = src.substring((hit - 200).clamp(0, src.length), hit + 200);
      expect(span.contains("'最近没有错误'"), isTrue, reason: '空态文案丢了');
      expect(around.contains('entries.length'), isTrue, reason: '条数入口丢了');
      expect(around.contains("'只在内存里保留最近 50 条，重启后清空'"), isTrue,
          reason: '副标题说明被动了');
    });

    test('错误条目副标题经过唯一出口，11px / grey 原样', () {
      final hit = src.indexOf("'\${e.timeText} · \${e.kindLabel}'");
      expect(hit, greaterThan(0), reason: '条目副标题文案变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '条目副标题没走 withTabularNumerals（×N 位数一变就位移）');
      expect(around.contains('fontSize: 11'), isTrue,
          reason: '11px 是已认可的现状，不得顺手改');
      expect(around.contains('Colors.grey'), isTrue,
          reason: 'grey 是已认可的现状，不得顺手改');
      expect(around.contains('e.timeText'), isTrue, reason: '时间入口丢了');
      expect(around.contains('e.hits'), isTrue, reason: '命中次数入口丢了');
    });

    test('本文件不再手写 fontFeatures（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse);
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口只加字体特性，不改字号/颜色', () {
      final out = withTabularNumerals(const TextStyle(fontSize: 11));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
      expect(out.color, isNull);
      expect(out.inherit, isTrue);
    });
  });
}
