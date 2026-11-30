// 第一百五十九批契约（owner 2026-11-27）：
//
// 「各库排行榜页显示的当前媒体库要更新修正措辞了吧，各个地方都要适应
//  多媒体库管理的啊」——「排行榜」入口下的两页（作者榜 / 各库排行）是
// 同一件事的两个维度，控件也必须是同一套。
//
// 此前：作者榜有一排周期 chip（周/月/年/总），点进「各库排行」后整排消失，
// 同一场景两套控件；而各库榜的脚注既没有周期、也没说清统计口径。
//
// 现在：周期文字只在 kRankPeriods 一处定义；两页都挂 RankPeriodBar；
// 各库榜换周期必须重新取数（换指标只重排、不重取）；脚注显式写出当前口径。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path).readAsStringSync();

void main() {
  group('周期文字只有一份', () {
    final main = codeOf('lib/main.dart');

    test('kRankPeriods 是唯一周期表，作者榜不再自带 _periods 副本', () {
      expect(main.contains('const Map<String, String> kRankPeriods'), isTrue);
      expect(main.contains('static const _periods'), isFalse,
          reason: '周期文字重复定义，两页迟早会分叉');
      expect(RegExp(r'_periods\b').hasMatch(main), isFalse);
    });

    test('四档齐全且顺序为 周/月/年/总', () {
      final start = main.indexOf('const Map<String, String> kRankPeriods');
      final body = main.substring(start, start + 400);
      final iWeek = body.indexOf("'week': '周榜'");
      final iMonth = body.indexOf("'month': '月榜'");
      final iYear = body.indexOf("'year': '年榜'");
      final iAll = body.indexOf("'all': '总榜'");
      expect([iWeek, iMonth, iYear, iAll].every((i) => i > 0), isTrue);
      expect(iWeek < iMonth && iMonth < iYear && iYear < iAll, isTrue);
    });
  });

  group('两个榜单都挂周期条', () {
    final main = codeOf('lib/main.dart');

    test('RankPeriodBar 只从 kRankPeriods 出 chip', () {
      final start = main.indexOf('class RankPeriodBar');
      expect(start, greaterThan(0));
      final end = main.indexOf('class _RankPageState');
      final body = main.substring(start, end);
      expect(body.contains('kRankPeriods.entries'), isTrue);
      expect(body.contains("'周榜'"), isFalse, reason: '控件里不得再写死文字');
    });

    test('各库排行页挂 RankPeriodBar，且换周期走 _setPeriod 重新取数', () {
      final start = main.indexOf('class _LibraryRankPageState');
      expect(start, greaterThan(0));
      final end = main.indexOf('class ', start + 30);
      final body = main.substring(start, end);
      expect(body.contains('RankPeriodBar(period: period, onChanged: _setPeriod)'),
          isTrue);
      expect(body.contains('String period = '), isTrue);
      final setStart = body.indexOf('void _setPeriod(');
      expect(setStart, greaterThan(0));
      final setBody = body.substring(setStart, setStart + 260);
      expect(setBody.contains('loading = true'), isTrue);
      expect(setBody.contains('load()'), isTrue,
          reason: '周期变了行数据必须重取，不能只重排');
    });

    test('各库排行页脚注写明周期与服务端全量口径', () {
      final main = codeOf('lib/main.dart');
      expect(main.contains('（当前为服务端全量口径）'), isTrue);
      final start = main.indexOf('class _LibraryRankPageState');
      final end = main.indexOf('class ', start + 30);
      expect(main.substring(start, end).contains('kRankPeriods[period]'), isTrue);
    });
  });
}
