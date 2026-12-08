// 第五百八十三批：搜索页「命中」在「只勾筛选、不输关键词」时必须按筛选算。
//
// 缺口：搜索页摘要写死 `命中 ${res.length}/${all.length}`，而 `res` 只在
// `kw` 非空时才计算（`k.isEmpty ? const [] : …`）。于是：
//   1. 勾选筛选条件后还没输入关键词 → 工具栏显示「命中 0/300」，
//      而筛选面板里同一次 `count()` 明明算出几百项；
//   2. 先输入关键词再有结果、随后清空关键词 → 命中数又从 N 掉回 0，
//      看起来像「筛选条件失效了」。
//
// 收口：关键词为空时命中口径＝筛选后的可见集合 `base`；有关键词时仍是
// 「筛选 ∩ 关键词」的 `res`。两个分支同一个词「命中」，数的是同一件事
// （当前筛选下你能看到多少条）。只改这一处读数，不改筛选逻辑、不改文案。
//
// 只断言源码事实与纯逻辑等价，不做截图（画面即内容）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('搜索页命中计数：关键词为空时按筛选集合算', () {
    final src = codeOf('lib/main.dart');

    test('摘要里的命中数同时读 base 与 res（三态同一口径）', () {
      final hit = src.indexOf(r"'${authorFilterSummary(authorFilter.value, opts)} · 命中 '");
      expect(hit, greaterThan(0), reason: '搜索页摘要写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 400).clamp(0, src.length));
      expect(tail.contains(r'${k.isEmpty ? base.length : res.length}'), isTrue,
          reason: '命中数必须按「关键词是否为空」分流，不能只报 res.length');
      expect(tail.contains(r'/${all.length}'), isTrue,
          reason: '分母仍是全量 all.length（筛选不改变分母口径）');
    });

    test('裸写 res.length 作为命中数不再单独出现', () {
      // 允许出现在三元表达式里（`k.isEmpty ? base.length : res.length`），
      // 但不能再有「`命中 ${res.length}`」这种无条件写法。
      expect(src.contains(r'命中 ${res.length}'), isFalse,
          reason: '关键词为空时 res 恒为空 → 命中会被显示成 0');
    });

    test('纯逻辑等价：空关键词取筛选集合，有关键词取交集', () {
      List<String> hits(List<String> base, String kw, bool Function(String) match) =>
          kw.isEmpty ? base : base.where(match).toList();
      final base = ['a', 'b', 'c'];
      expect(hits(base, '', (s) => false).length, 3);
      expect(hits(base, 'x', (s) => s == 'b').length, 1);
    });
  });
}
