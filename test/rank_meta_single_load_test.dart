import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _codeNoComments(String path) => File(path)
    .readAsStringSync().replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String _body(String src, String start, String end) {
  final a = src.indexOf(start);
  final b = a < 0 ? -1 : src.indexOf(end, a);
  if (a <= 0 || b <= a) throw StateError('片段定位失败：$start → $end');
  return src.substring(a, b);
}

void main() {
  final main = _codeNoComments('lib/main.dart');
  final rank = _body(main, 'class _RankPageState extends State<RankPage>',
      'class LibraryRankPage');

  test('排行榜和推荐按同一连接来源装载库，榜单加载与筛选共用元数据', () {
    expect(rank, contains('_metadata ??= _loadMetadata()'));
    expect(rank, contains('await _ensureMetadata()'));
    expect(rank, contains('metas.addAll(loaded)'));
    expect(rank, isNot(contains('LibMeta.load(')));
    expect(rank, contains('selected: sel'));
    expect(rank, contains('_filterMetasFor('));
    expect(main.substring(main.indexOf('class _RecommendPageState')),
        contains('_filterMetasFor(source)'));
  });

  test('按库建树和匹配行归属，结构缺失时读取基础库', () {
    expect(rank, contains('libTreeRootsWithFallback(metas.values)'));
    expect(rank, contains('await _fallbackBasicTree(metas.values)'));
    expect(rank, contains('treeRoots: roots'));
    expect(rank, contains('meta.basicById(b) != null'));
    expect(rank, contains('showWorkTypes: false'));
  });
}
