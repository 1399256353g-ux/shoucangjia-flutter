// 第一百七十八批（L14 补）：筛选条摘要里的命中计数必须走等宽数字唯一出口。
//
// 缺口：`lib/author_filter_bar.dart` 右边那段摘要由三个页面各拼一段传进来——
//   作者总览 `命中 ${_ordered.length}/${authors.length}`
//   推荐页   `命中 ${visible.length}/${works.length}`
//   搜索页   `命中 ${res.length}/${all.length}`（关键词为空时取 `base.length`，
//             见 `test/search_filter_count_583_test.dart`）
// 全是比例字形，`9/300` → `12/300` 位数一变整行右端与清空按钮就横挪；
// 同一条摘要栏三页共用，一处改一处不改更显眼。
//
// 收口放在组件内（`withTabularNumerals`），三个调用点不必各抄一次；
// 11px 与 `scheme.onSurfaceVariant` 原样保留。只断言源码事实（不截图）。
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
  group('筛选条摘要：命中计数走等宽数字唯一出口', () {
    final src = codeOf('lib/author_filter_bar.dart');

    test('摘要 Text 的样式经过 withTabularNumerals', () {
      final hit = src.indexOf('filter.isActive ? (summary ?? filter.summary()) : hint');
      expect(hit, greaterThan(0), reason: '摘要写法变了，测试需同步更新');
      final tail = src.substring(hit, (hit + 600).clamp(0, src.length));
      expect(tail.contains('withTabularNumerals('), isTrue,
          reason: '摘要里的命中计数没走 withTabularNumerals（位数一变就横挪）');
    });

    test('11px 与 onSurfaceVariant 是已认可现状，不得顺手改', () {
      // 第二百一十五批：同一文件里「筛选 N」按钮也走同一出口，它排在本行之前。
      // 这里原本取**文件里第一个** withTabularNumerals，等于把「摘要那一处」
      // 绑在「全文件唯一一处」上；按本条契约的本意改成就近取摘要写法之后那一处。
      final summaryHit = src.indexOf('filter.isActive ? (summary ?? filter.summary()) : hint');
      expect(summaryHit, greaterThan(0), reason: '摘要写法变了，测试需同步更新');
      final hit = src.indexOf('withTabularNumerals(', summaryHit);
      expect(hit, greaterThan(0));
      final tail = src.substring(hit, (hit + 300).clamp(0, src.length));
      expect(tail.contains('fontSize: 11'), isTrue);
      expect(tail.contains('scheme.onSurfaceVariant'), isTrue);
    });

    test('本文件不得手写 fontFeatures:（唯一出口在 text_numerals.dart）', () {
      expect(src.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('三个页面仍各自传「命中 a/b」摘要，入口没被拆掉', () {
      final mainSrc = codeOf('lib/main.dart');
      for (final marker in [
        "· 命中 '",
        "· 命中 \${visible.length}/\${works.length}",
        "\${k.isEmpty ? base.length : res.length}/\${all.length}",
      ]) {
        expect(mainSrc.contains(marker), isTrue,
            reason: '筛选摘要入口应保留在作者总览/推荐/搜索三页：$marker');
      }
    });

    test('出口本身不改字号/颜色', () {
      final base = withTabularNumerals(const TextStyle(
          fontSize: 11, color: Color(0xFF334455)));
      expect(base.fontFeatures, same(kTabularNumerals));
      expect(base.fontSize, 11);
      expect(base.color, const Color(0xFF334455));
    });
  });
}
