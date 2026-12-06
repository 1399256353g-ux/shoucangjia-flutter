// 第二百一十五批：作者筛选条左侧按钮的「筛选 N」读数改用等宽数字。
//
// 缺口：`lib/author_filter_bar.dart` 的 `AuthorFilterBar` 左侧按钮
//   `label: Text(filter.isActive ? '筛选 ${filter.activeCount}' : '筛选')`
// 是**比例字形**。`AuthorFilterState.activeCount` 是勾选的筛选项总数，
// 每勾/取消一个基础库、等级或类型就变一次：`筛选 9` → `筛选 10` 位数一变，
// 按钮宽度跟着变，紧跟其后的摘要文字（`scheme.onSurfaceVariant` 那行）
// 与行尾「清空筛选」图标按钮一起横挪。同一行右侧的摘要（第十八出口）
// 早已走 `text_numerals.dart` 唯一出口，这一处是同一规则的漏抄。
//
// 只换字体特性：字号/颜色仍由 OutlinedButton 主题给（style 留空），
// 文案、`activeCount` 读数入口、`onOpen/onClear` 回调一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

/// 以 [hit] 为中心取一段源码（前后各留一点），只用于结构断言。
String around(String src, int hit, {int before = 400, int after = 300}) {
  final from = (hit - before).clamp(0, src.length);
  final to = (hit + after).clamp(0, src.length);
  return src.substring(from, to);
}

void main() {
  group('作者筛选条：按钮计数走等宽数字出口', () {
    final src = codeOf('lib/author_filter_bar.dart');
    final hit = src.indexOf("'筛选 \${filter.activeCount}'");

    test('按钮读数还在（activeCount 是既有契约）', () {
      expect(hit, greaterThan(0),
          reason: '「筛选 N」按钮文案没了，测试需同步更新');
    });

    test('该行 Text 包在 withTabularNumerals 里', () {
      final w = around(src, hit, before: 200, after: 260);
      expect(w.contains('withTabularNumerals'), isTrue,
          reason: '筛选数会变位数，比例字形下按钮宽度会跳');
    });

    test('文案本身未被改写', () {
      final w = around(src, hit, before: 120, after: 120);
      expect(w.contains("filter.isActive ? '筛选 \${filter.activeCount}' : '筛选'"),
          isTrue,
          reason: '只换字体特性，语序与条件不得改动');
    });

    test('字号/颜色仍交给按钮主题（style 留空）', () {
      final w = around(src, hit, before: 100, after: 200);
      expect(w.contains('const TextStyle()'), isTrue,
          reason: '本批只补字体特性，不新写字号/颜色');
    });

    test('清空筛选按钮与 second 回调保持原样', () {
      expect(src.contains('tooltip: \'清空筛选\''), isTrue);
      expect(src.contains('onPressed: onClear'), isTrue);
    });

    test('同文件右侧摘要仍走同一出口', () {
      final s = src.indexOf('summary ?? filter.summary()');
      expect(s, greaterThan(0));
      expect(around(src, s).contains('withTabularNumerals'), isTrue,
          reason: '第十八出口的摘要不能在本批被顺手改掉');
    });
  });
}
