// 第一百八十三批（L14 补）：搜索页并行拉取进度读数必须走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 搜索页 `loading` 分支里的
//   `已载入 N / 共 M 个基础库`
// 6 路并发每完成一个基础库就 `setState(() => _loadedBasics++)` 重写一次，
// 从 `0/39` 一路涨到 `39/39`，而它正贴在 `LinearProgressIndicator` 下面。
// 比例字形下 `9/39` → `10/39` 位数一变，后面「个基础库」的起点就横挪，
// 进度条不动、读数在蹭。
//
// 同一条读数两处计数都走 `formatCount`（计数文案唯一出口），本轮只补字体
// 特性：11px 与 `Colors.grey` 一字未改，布局不涉及。
// 只断言源码事实（不截图、不启页面）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('搜索页拉取进度：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('「已载入 N / 共 M 个基础库」的样式经过 withTabularNumerals', () {
      final hit = src.indexOf('共 \${formatCount(_totalBasics)} 个基础库');
      expect(hit, greaterThan(0), reason: '进度读数写法变了，测试需同步更新');
      // 从模板字符串往回找同一个 Text 的 style（约 400 字符窗口）。
      final head = src.substring((hit - 400).clamp(0, src.length), hit);
      final tail = src.substring(hit, (hit + 260).clamp(0, src.length));
      final window = head + tail;
      expect(window.contains('withTabularNumerals('), isTrue,
          reason: '进度读数没走 withTabularNumerals（n/39 → 10/39 位数一变就横挪）');
    });

    test('11px 与 grey 是已认可现状，不得顺手改', () {
      final hit = src.indexOf('共 \${formatCount(_totalBasics)} 个基础库');
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 260).clamp(0, src.length));
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('Colors.grey'), isTrue);
    });

    test('两个计数入口都还在，且仍走 formatCount', () {
      expect(src.contains('已载入 \${formatCount(_loadedBasics)}'), isTrue);
      expect(src.contains('共 \${formatCount(_totalBasics)}'), isTrue);
    });

    test('进度读数只在有总数时才出现（没有总数不写假共数）', () {
      final hit = src.indexOf('共 \${formatCount(_totalBasics)} 个基础库');
      expect(hit, greaterThan(0));
      final head = src.substring((hit - 400).clamp(0, src.length), hit);
      expect(head.contains('_totalBasics > 0'), isTrue,
          reason: '没有总数时不能写「共 0 个基础库」，判断条件被删了');
    });

    test('出口本身不改字号/颜色', () {
      final base =
          withTabularNumerals(const TextStyle(fontSize: 11, color: Color(0xFF778899)));
      expect(base.fontSize, 11);
      expect(base.color, const Color(0xFF778899));
      expect(base.fontFeatures, kTabularNumerals);
    });
  });
}
