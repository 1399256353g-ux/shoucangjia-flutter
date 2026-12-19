import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/main.dart').readAsStringSync();

  test('旧槽位停靠结束后先确认打开序号，再提交媒体身份', () {
    final park = source.indexOf('await old.player.pause();');
    expect(park, greaterThanOrEqualTo(0));
    final commit = source.indexOf('_mediaToken = my;', park);
    expect(commit, greaterThan(park));
    expect(source.substring(park, commit), contains('if (my != _openToken) return;'));
  });

  test('预载交接只执行仍然有效的一轮', () {
    expect(source, contains('_queuedPreloadGen = _preloadGen;'));
    expect(source, contains('if (queued == _preloadGen) unawaited(_runPreloads());'));
  });

  test('两处视频进度热区取消拖动均不提交 seek', () {
    const cancel = 'onHorizontalDragCancel: () => _scrubEnd(commit: false)';
    expect(cancel.allMatches(source), hasLength(2));
    expect(source, contains('seek: commit && f != null'));
  });

  test('推荐续播从可见列表追加且过期批次不能合并', () {
    final start = source.indexOf('Future<bool> _loadMore({List? target})');
    expect(start, greaterThanOrEqualTo(0));
    final end = source.indexOf('Future<void> _loadMeta()', start);
    final body = source.substring(start, end);
    expect(body, contains('_appendVisible(target, _visibleWorks)'));
    expect(body, contains('await _fillVisibleToCap()'));
    expect(source, contains('List _visibleFor(AuthorFilterState f) => filterWorksHidden('));
    expect(source, contains('works: visible.take(_cap).toList()'));
    expect(body, isNot(contains('target.addAll(appended)')));
    final check = body.indexOf('requestBatch != batch');
    expect(check, greaterThan(body.indexOf('await _fetchPage')));
    expect(check, lessThan(body.indexOf('mergeRecommendPages(')));
  });
}
