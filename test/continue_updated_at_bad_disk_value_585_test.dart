// 契约（0.9.580+585）：继续观看的 `u`（最近观看时间）必须拒绝不可信的盘上值。
//
// 缺口：`ContinueItem.fromJson` 用 `intOf(raw['u'])` 直接接盘上的数，不设区间。
// 该字段唯一下游是 `upsertContinueItems` 的降序排序 + `kContinueLimit` 截断，
// 于是 int 上限这样的坏值（本项目反复遇到的占位值形态）会让一条早就不看了的
// 幽灵记录**永远钉在继续观看首位**，同时把真实的新记录挤出上限。
//
// 修法：`u` 走过项目既有的时间可信区间（`time_labels.isValidEpochMs`），
// 越界当作「时间未知」（0），按既有规则沉底、由上限自然淘汰。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/continue_watching.dart';
import 'package:shoucangjia/time_labels.dart';

Map<String, dynamic> rawItem({
  String id = '1',
  int pos = 30000,
  int dur = 120000,
  dynamic u = 1700000000000,
}) =>
    {
      'l': 'douyin',
      'i': id,
      'x': 1,
      'c': '收藏夹',
      'ti': '标题',
      'a': '作者',
      'th': '/media/x/1.jpg',
      't': 'v',
      'p': pos,
      'd': dur,
      'u': u,
    };

ContinueItem itemOf(String id, int updated) => ContinueItem(
      lib: 'douyin',
      id: id,
      positionMs: 30000,
      durationMs: 120000,
      updatedAt: updated,
    );

void main() {
  group('fromJson：u 越界按「时间未知」', () {
    test('int 上限 → 0（不是 int 上限，也不是负数）', () {
      final it = ContinueItem.fromJson(rawItem(u: 9223372036854775807));
      expect(it, isNotNull);
      expect(it!.updatedAt, 0);
    });

    test('int 下限 → 0', () {
      final it = ContinueItem.fromJson(rawItem(u: -9223372036854775808));
      expect(it!.updatedAt, 0);
    });

    test('超出 kMaxEpochMs 一毫秒 → 0', () {
      final it = ContinueItem.fromJson(rawItem(u: kMaxEpochMs + 1));
      expect(it!.updatedAt, 0);
    });

    test('可信区间内的真实时间原样保留', () {
      final it = ContinueItem.fromJson(rawItem(u: 1700000000000));
      expect(it!.updatedAt, 1700000000000);
    });

    test('字符串形式的数字与缺省仍按原口径', () {
      expect(ContinueItem.fromJson(rawItem(u: '1700000000000'))!.updatedAt,
          1700000000000);
      expect(ContinueItem.fromJson(rawItem(u: null))!.updatedAt, 0);
    });
  });

  group('排序与截断：幽灵记录不能钉在首位', () {
    test('坏值记录沉到最后，最新真实记录在最前', () {
      final parsed = parseContinueItems(jsonEncode([
        rawItem(id: 'ghost', u: 9223372036854775807),
        rawItem(id: 'fresh', u: 1700000000000),
      ]));
      expect(parsed.length, 2);
      final merged = upsertContinueItems(const [], parsed.first);
      final list = upsertContinueItems(merged, parsed.last);
      expect(list.first.id, 'fresh');
      expect(list.last.id, 'ghost');
    });

    test('上限满时先淘汰的是幽灵记录，真实记录留下', () {
      final items = <ContinueItem>[
        for (var i = 0; i < kContinueLimit; i++)
          itemOf('r$i', 1600000000000 + i),
        itemOf('ghost', 0),
      ];
      // 逐条 upsert，模拟真实写入路径。
      var list = const <ContinueItem>[];
      for (final e in items) {
        list = upsertContinueItems(list, e);
      }
      expect(list.length, kContinueLimit);
      expect(list.any((e) => e.id == 'ghost'), isFalse);
      expect(list.first.id, 'r${kContinueLimit - 1}');
    });
  });
}
