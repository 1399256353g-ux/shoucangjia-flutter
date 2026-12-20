import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/unit_cover_store.dart';

void main() {
  final main = File('lib/main.dart').readAsStringSync();
  test('移动端失焦先静音，暂停后释放，恢复时重开当前条', () {
    final start = main.indexOf('void didChangeAppLifecycleState', main.indexOf('class _PlayerPageState'));
    final body = main.substring(start, main.indexOf('void _pauseForBackground', start));
    expect(body.indexOf('_silence();'), greaterThan(0));
    expect(body.indexOf('_pauseForBackground('), greaterThan(body.indexOf('_silence();')));
    expect(body.indexOf('_releasePlayerPool();'), greaterThan(body.indexOf('AppLifecycleState.paused')));
    expect(body, contains('open(cur, saveProgress: false)'));
    expect(main, contains('if (taskbar.showRotate) TaskbarSlot.rotate'));
  });

  test('首层和下级目录都用同一行，展开与开关分开', () {
    final page = File('lib/folder_structure_page.dart').readAsStringSync();
    expect(page, contains('for (final r in rows) _buildRow(r)'));
    expect(page, contains('onTap: hasKids ? () => _toggleExpand(r.rel) : null'));
    expect(page, contains('onChanged: isBasic ? null : (_) => _toggleNode(r.rel)'));
  });

  test('手动指针未随响应返回时释放旧意见，显式清除才记自动', () {
    final key = UnitCoverStore.unitKey('node:a/b', serverId: '1');
    expect(key, UnitCoverStore.unitKey('a/b', serverId: '1'));
    expect(key, isNot(UnitCoverStore.unitKey('a/b', serverId: '2')));
    UnitCoverStore.set(key, 'old');
    UnitCoverStore.applyResult(key, auto: false, url: '');
    expect(UnitCoverStore.rawOf(key), isNull);
    UnitCoverStore.applyResult(key, auto: true, url: '');
    expect(UnitCoverStore.isAuto(key), isTrue);
    UnitCoverStore.forget(key);
  });
}
