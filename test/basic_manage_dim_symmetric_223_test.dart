// 第二百二十三批（L14 补）：基础库管理条两个维度切换必须对称。
//
// 缺口：点「作者」维度时（`basic-manage-dim-authors`）会把标签页切到
// `_tabs.index = 1`，因为作者卡只在「作者」页上；但点回「作品」维度
// （`basic-manage-dim-works`）只 `manageAuthors = false; selectedAuthors.clear()`
// ——页面仍停在「作者」页。此时管理条写着「已选 0 / 共 N 个 全选 删除」，
// 屏幕上却是作者卡，而作者卡在作品维度下点击是「打开作者主页」、不选中，
// 用户看到的就是「管理条还在，但什么都选不了」。
//
// 本批只补一句 `_tabs.index = 0`：与作者按钮的 `_tabs.index = 1` 互为镜像，
// 不改点击行为、不改选中集合语义、不改删除链、非管理态零像素变化。
//
// 后续（第 224 批）把 `manageAuthors` 收敛为 `_tabs.index == 1` 的只读
// getter：两个按钮不再各写一份维度状态，对称性由此成为结构保证。本测试的
// 断言随之改为「按钮只切页」，「维度 = 标签页」由 224 批的契约覆盖。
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

String window(String src, int from, [int span = 900]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('基础库管理条：维度切换与标签页对称', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('切到作品维度必须回到作品标签页', () {
      final works = src.indexOf("ValueKey('basic-manage-dim-works')");
      expect(works, greaterThan(0), reason: '作品维度按钮不见了，测试需同步更新');
      final body = window(src, works, 700);
      expect(body.contains('manageAuthors ='), isFalse,
          reason: '维度已由标签页推出（第 224 批），按钮不得再另存一份状态');
      expect(body.contains('_tabs.index = 0'), isTrue,
          reason: '切回作品维度必须把页面切回作品页，否则眼前是选不了的作者卡');
    });

    test('切到作者维度仍切到作者标签页（对称）', () {
      final authors = src.indexOf("ValueKey('basic-manage-dim-authors')");
      expect(authors, greaterThan(0));
      final body = window(src, authors, 700);
      expect(body.contains('manageAuthors ='), isFalse,
          reason: '两维对称：都不再写独立状态');
      expect(body.contains('_tabs.index = 1'), isTrue,
          reason: '作者维度的跳页行为不得被本轮改动带偏');
    });

    test('两个维度切换仍各自清空对方集合', () {
      final works = window(
          src, src.indexOf("ValueKey('basic-manage-dim-works')"), 700);
      final authors = window(
          src, src.indexOf("ValueKey('basic-manage-dim-authors')"), 900);
      expect(works.contains('selectedAuthors.clear()'), isTrue);
      expect(authors.contains('selectedIds.clear()'), isTrue);
    });
  });
}
