// 阶段 B 契约（0.9.576+581）：类型筛选菜单里「全部 N」与四个类型行必须
// **用同一套计数写法**。
//
// 缺口：同一张菜单里「全部」早走 `formatCount`（`1234 → 1.2k`、`12345 → 1.2万`），
// 而下面四个类型行直接插 `_countOf(type)` 的原始整数。库里作品一过千：
//   · 「全部 1234」旁边写着「视频 1234」→ 同一份数据两种写法；
//   · 类型行那一串原始数字比「全部」宽一截，菜单左边缘看着参差；
//   · 服务端全量 `kinds` 换单位时（`999 → 1k`），两行宽度变化幅度不同。
// 修法只换数字来源（`formatCount` 包一层），标签文字、`_countOf` 口径、
// `_countsReady` 门控（读数未就绪不写数字）一字未动。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String rel) => File(rel).readAsStringSync();

void main() {
  final src = _read('lib/basic_lib_page.dart');

  test('四个类型行的读数走 formatCount，与「全部」同一套单位', () {
    expect(src.contains("'\${_typeLabel(type)} \${formatCount(_countOf(type))}'"),
        isTrue,
        reason: '类型行必须经过 formatCount，不得再输原始整数');
    expect(src.contains("'\${_typeLabel(type)} \${_countOf(type)}'"), isFalse,
        reason: '旧的原始整数写法必须已经消失');
  });

  test('「全部 N」仍是 formatCount，且 total 不可用时退回已载入数', () {
    expect(
        src.contains(
            "'全部 \${formatCount(total > 0 ? total : works.length)}'"),
        isTrue);
  });

  test('读数未就绪时不写数字的门控仍在（不得拿已载入条数冒充总数）', () {
    final i = src.indexOf('formatCount(_countOf(type))');
    expect(i, greaterThan(0));
    final window = src.substring(i - 400, i + 200);
    expect(window.contains('_countsReady'), isTrue);
  });

  test('_countOf 的口径未改：全量 kinds 优先，已载入条数兜底', () {
    expect(
        src.contains(
            '_typeCountsFull.isNotEmpty\n      ? (_typeCountsFull[type] ?? 0)\n      : (_typeCounts[type] ?? 0)'),
        isTrue);
  });
}
