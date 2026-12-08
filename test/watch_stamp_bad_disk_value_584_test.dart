// 契约（0.9.579+584）：观看记录的单调写入时间戳必须拒绝不可信的盘上值。
//
// 缺口：`WatchProgressStore.ensureLoaded` 把盘上 `updatedAt`（来自
// `intOf(raw['t'])`，不设区间）原样接成 `_lastStamp`，随后 `_nextStamp()`
// 走 `_lastStamp + 1` 分支——int64 上再加 1 会**静默回绕成负数**。
// `record()` 紧接着执行 `pruneWatchProgress`，按 `updatedAt` 降序淘汰，
// 于是刚记录的那条进度被当成「最旧」当场丢掉（表现为「刚看过却没有记忆」）。
//
// 修法：`nextStampOf(wall, last)` 是唯一判定口，`last` 必须落在项目既有的
// 时间可信区间（`time_labels.isValidEpochMs`，±8640000000000000）才参与比较。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/time_labels.dart';
import 'package:shoucangjia/watch_progress.dart';

void main() {
  group('nextStampOf：单调递增但不接受坏值', () {
    const wall = 1700000000000; // 2023-11 左右，可信区间内

    test('盘上是 int 上限 → 直接取墙钟（不 +1、不回绕成负数）', () {
      final s = nextStampOf(wall, 9223372036854775807);
      expect(s, wall);
      expect(s > 0, isTrue);
      expect(isValidEpochMs(s), isTrue);
    });

    test('盘上是 int 下限 / 0 → 同样按墙钟走', () {
      expect(nextStampOf(wall, -9223372036854775808), wall);
      expect(nextStampOf(wall, 0), wall);
    });

    test('上一次可信且更小 → 前进到墙钟', () {
      expect(nextStampOf(wall, wall - 1), wall);
      expect(nextStampOf(wall, 1600000000000), wall);
    });

    test('同一毫秒连续写入 → 仍严格 +1ms', () {
      expect(nextStampOf(wall, wall), wall + 1);
      expect(nextStampOf(wall, wall + 5), wall + 6);
    });

    test('时钟回拨（墙钟落后于上次）→ 上次 +1，不退回旧值', () {
      expect(nextStampOf(wall - 1000, wall), wall + 1);
    });

    test('上次已在区间上限 → 退回墙钟，绝不越界', () {
      final s = nextStampOf(wall, kMaxEpochMs);
      expect(s, wall);
      expect(s <= kMaxEpochMs, isTrue);
    });
  });

  test('源码：播种与发号都必须经过同一个可信区间判定', () {
    final src = File('lib/watch_progress.dart').readAsStringSync();
    // 发号只有一个出口
    expect(src.contains('nextStampOf('), isTrue);
    // 旧写法（裸 +1）不得复活
    expect(src.contains('_lastStamp + 1'), isFalse);
    // 播种循环必须带区间判定，不能再无条件采纳盘上的值
    expect(src.contains('isValidEpochMs(p.updatedAt)'), isTrue);
    // 旧的无条件播种写法不得复活
    expect(
      RegExp(r'if \(p\.updatedAt > _lastStamp\) _lastStamp = p\.updatedAt;')
          .hasMatch(src),
      isFalse,
    );
  });
}
