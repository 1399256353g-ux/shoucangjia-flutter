import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('主页隐藏内部统计和返回主页，星标在媒体库标题之前', () {
    final main = File('lib/main.dart').readAsStringSync();
    final view = File('lib/unit_library_view.dart').readAsStringSync();
    expect(main, isNot(contains('同 id 只显示一次')));
    final home = main.substring(main.indexOf('class _HomePageState'), main.indexOf('class RankPage'));
    expect(home, isNot(contains('HomeAction()')));
    final stars = view.indexOf('StarredEntryCard(count:');
    expect(stars, greaterThan(0));
    expect(view.indexOf('Text(levelName(LibEntryKind.top)', stars), greaterThan(stars));
  });
}
