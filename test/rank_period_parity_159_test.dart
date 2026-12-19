// 只有作者排行接口支持按周期统计，库排行返回累计值。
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

  test('作者榜按周期请求，累计库榜不展示无效周期', () {
    final main = codeOf('lib/main.dart');
    final start = main.indexOf('class _LibraryRankPageState');
    final authors = main.substring(main.indexOf('class _RankPageState'), start);
    final libraries = main.substring(start, main.indexOf('class AuthorGridCard'));
    expect(authors, contains('kRankPeriods.entries'));
    expect(authors, contains('/api/rank?period='));
    expect(libraries, isNot(contains('RankPeriodBar(')));
    expect(libraries, isNot(contains('_setPeriod(')));
    expect(libraries, contains('服务端累计统计'));
  });
}
