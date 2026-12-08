/// 第二百二十九出口：观看记录的写入时间戳必须**单调递增**。
///
/// 缺口（0.9.543 之前）：`record` / `markDone` 直接取
/// `DateTime.now().millisecondsSinceEpoch`。批量写入（同步清理、连续起播、
/// 一帧内连写几条）经常落在同一毫秒，`pruneWatchProgress` 只能退到按 key
/// 排序——于是**最后写进去的那条**可能因为键名靠前被当成最旧淘汰，比它更早
/// 写的反而留下。用户看到「刚看过的作品没有记忆」；CI 上表现为
/// `watch_progress_store_lifecycle_test` 的「超过上限被淘汰的那条，其通知器
/// 也一起消失」偶发失败（同 head 本地连跑通过，CI 侧同毫秒写入）。
///
/// 修法：写入点统一走 `_nextStamp()`——后一次不早于前一次 +1ms；
/// `ensureLoaded` 用盘上最大值接上，重启后也不回退；`resetForTest` 清零。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/watch_progress.dart';

void main() {
  setUp(() => WatchProgressStore.resetForTest());
  tearDown(() => WatchProgressStore.resetForTest());

  test('同一毫秒内的连续写入不再淘汰最后一条（键名靠前也不被误删）', () {
    // 先写一条键名最小的，随后写满上限——旧实现在同一毫秒里按 key 排序，
    // 会保留最早写的 `aaa`，把最后写的 `zzz799` 淘汰掉。
    WatchProgressStore.record(
        lib: 'L', id: 'aaa', positionMs: 1000, durationMs: 60000, force: true);
    for (var i = 0; i < kWatchStoreLimit; i++) {
      WatchProgressStore.record(
          lib: 'L',
          id: 'zzz${i.toString().padLeft(3, '0')}',
          positionMs: 5000,
          durationMs: 60000,
          force: true);
    }
    final items = WatchProgressStore.items;
    expect(items.length, kWatchStoreLimit);
    expect(items.containsKey('L/aaa'), isFalse,
        reason: '最早写入的那条必须先淘汰');
    expect(items.containsKey('L/zzz799'), isTrue,
        reason: '最后写入的那条必须保留');
  });

  test('连续写入的 updatedAt 严格递增（与毫秒精度无关）', () {
    final stamps = <int>[];
    for (var i = 0; i < 20; i++) {
      WatchProgressStore.record(
          lib: 'L',
          id: 's${i.toString().padLeft(2, '0')}',
          positionMs: 1000,
          durationMs: 60000,
          force: true);
      stamps.add(WatchProgressStore.of('L', 's${i.toString().padLeft(2, '0')}')!
          .updatedAt);
    }
    for (var i = 1; i < stamps.length; i++) {
      expect(stamps[i], greaterThan(stamps[i - 1]),
          reason: '第 $i 次写入的时间戳不得与上一次相同或更小');
    }
  });

  test('标记看完同样走单调戳，不被同毫秒的写入越过', () {
    WatchProgressStore.record(
        lib: 'L', id: 'a', positionMs: 1000, durationMs: 60000, force: true);
    final before = WatchProgressStore.of('L', 'a')!.updatedAt;
    WatchProgressStore.markDone(lib: 'L', id: 'a');
    final after = WatchProgressStore.of('L', 'a')!.updatedAt;
    expect(after, greaterThan(before));
  });

  group('契约扫描：写入时间戳只有一个来源', () {
    // 注释里会把旧写法作为反例写出来，扫描时剔掉注释行。
    String src() => File('lib/watch_progress.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n')
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');

    test('系统时钟只在 _nextStamp 里取一次，record / markDone 不各自取', () {
      final s = src();
      expect('DateTime.now().millisecondsSinceEpoch'.allMatches(s).length, 1,
          reason: '时间戳必须只剩 _nextStamp() 一个来源，否则同毫秒写入次序不确定');
      final idx = s.indexOf('DateTime.now().millisecondsSinceEpoch');
      final before = s.substring(0, idx);
      expect(before.lastIndexOf('static int _nextStamp()'),
          greaterThan(before.lastIndexOf('static void record(')),
          reason: '唯一一处系统时钟必须在 _nextStamp() 内');
      expect('_nextStamp()'.allMatches(s).length, greaterThanOrEqualTo(2),
          reason: 'record 与 markDone 都要走同一个出口');
    });

    test('单调戳保留「至少 +1ms」与读盘接续，不退回旧值', () {
      final s = src();
      // 0.9.579：判定收进纯函数 `nextStampOf`（`last + 1` 的加数受可信区间
      // 约束，不再直接写在 `_nextStamp` 里），规则本身不变：同一毫秒仍 +1ms。
      expect(s.contains('return last + 1;'), isTrue,
          reason: '同一毫秒连续写入仍必须严格 +1ms');
      expect(s.contains('isValidEpochMs(p.updatedAt)'), isTrue,
          reason: '重启后新写入的时间戳必须接在盘上最大值之后，但坏值不参与');
    });

    test('测试复位清零单调戳，避免跨用例污染', () {
      final s = src();
      final tail = s.substring(s.indexOf('void resetForTest'));
      expect(tail.contains('_lastStamp = 0;'), isTrue);
    });
  });
}
