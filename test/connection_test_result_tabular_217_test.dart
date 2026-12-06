// 第二百一十七批（L14 补）：设置→网络连接里「测试」的结果行也走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `_card` 中，点「测试」后写进 `testMsg` 的那一行
// 形如 `连接成功 · 3 同步源 · 12 基础库 · 1480ms`。这一行与上面的地址行、
// 账号行同在一张卡里左对齐，三个数字每次测试都会重写（换服务端、库增减、
// 耗时每次都不同）：比例字形下 `9→10`、`999ms→1234ms` 位数一变，紧跟的
// 「个同步源 / 个基础库 / ms」起点就横挪，整行左右蹭。
// 失败那一档（`failureLine`）是同一格里的另一种取值，一并走唯一出口。
//
// 只换字体特性：11px 与两种状态色（kStatusOk / kStatusBad）一字未改；
// 文案与读数入口（`testMsg` 的两处赋值）也一字未动。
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
  group('网络连接「测试」结果行：三个读数走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('结果行的样式经过唯一出口', () {
      final hit = src.indexOf('child: Text(msg,');
      expect(hit, greaterThan(0), reason: '测试结果行写法变了，测试需同步更新');
      final around = window(src, hit);
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '同步源数/基础库数/耗时会跨位数，没走 withTabularNumerals 就会横挪');
    });

    test('11px 与两种状态色原样保留', () {
      final hit = src.indexOf('child: Text(msg,');
      final around = window(src, hit);
      expect(around.contains('fontSize: 11'), isTrue,
          reason: '字号是已认可现状，只换字体特性');
      expect(around.contains('kStatusOk'), isTrue,
          reason: '成功色不得被样式替换抹掉');
      expect(around.contains('kStatusBad'), isTrue,
          reason: '失败色不得被样式替换抹掉');
    });

    test('成功/失败两处读数入口与文案未改', () {
      expect(src.contains('连接成功 · \$cols 同步源 · \$basics 基础库'), isTrue,
          reason: '成功行的读数入口与语序必须原样');
      expect(src.contains("failureLine('连接', errorText(e))"), isTrue,
          reason: '失败行仍走 failureLine 唯一出口');
    });

    test('这一行不得手写 fontFeatures:', () {
      final hit = src.indexOf('child: Text(msg,');
      final around = window(src, hit);
      expect(around.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在 main.dart 内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('出口函数只换字体特性，其余属性原样', () {
      final color = Colors.green;
      final out = withTabularNumerals(TextStyle(fontSize: 11, color: color));
      expect(out.fontFeatures, same(kTabularNumerals));
      expect(out.fontSize, 11);
      expect(out.color, color);
    });
  });
}
