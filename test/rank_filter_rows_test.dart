import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_rank.dart';

LibraryRankRow row(String id, {String unit = ''}) => LibraryRankRow(
      id: id,
      name: id,
      plays: 0,
      drops: 0,
      online: true,
      isDefault: false,
      rank: 0,
      unitId: unit,
    );

void main() {
  final rows = [row('lib-1', unit: 'u-a'), row('lib-2', unit: 'u-a'), row('lib-3', unit: 'u-b')];

  test('按基础库集合过滤：只留命中的行', () {
    final out = filterRankRows(rows, basics: {'lib-2'});
    expect(out.map((e) => e.id), ['lib-2']);
  });

  test('按单元库集合过滤：命中该单元库下的行', () {
    final out = filterRankRows(rows, units: {'u-b'});
    expect(out.map((e) => e.id), ['lib-3']);
  });

  test('基础库优先于单元库（树里选单元库会带出基础库）', () {
    final out = filterRankRows(rows, basics: {'lib-1'}, units: {'u-b'});
    expect(out.map((e) => e.id), ['lib-1']);
  });

  test('两者都空：原件返回（不改入参）', () {
    final out = filterRankRows(rows);
    expect(out.length, 3);
    expect(identical(out, rows), isFalse);
  });
}
