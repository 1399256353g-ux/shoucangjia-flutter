// 第二百二十二批（L14 补）：作品卡选中角标只在「作品」维度出现。
//
// 缺口：基础库页进入管理态后，作品卡角标判据只有 `if (managing)`。
// 管理条把维度切到「作者」时会 `selectedIds.clear()`，点作者卡也只改
// `selectedAuthors`；此时若用户手动点回「作品」标签页，每张作品卡仍然顶着
// 一个「未选中」空心圈——看着像能点选，点下去却是播放，且不管点几次
// 角标都不变。作者卡那边早就是 `managing && manageAuthors` 才画角标，
// 两种维度行为不一致。
//
// 本批只改这一个判据为 `managing && !manageAuthors`：与 `picked` 同一个
// 条件、与作者卡对称；不改点击行为、不改清理逻辑、不新增样式。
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
  group('基础库作品卡角标：只按作品维度显示', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('作品网格的角标判据带上维度', () {
      final anchor = src.indexOf("ValueKey('basic-work-");
      expect(anchor, greaterThan(0), reason: '作品卡不见了，测试需同步更新');
      final around = window(src, anchor, 2200);
      expect(
          around.contains('if (managing && !manageAuthors)'),
          isTrue,
          reason: '作者维度下不得再画作品卡的选中角标');
    });

    test('与作者卡角标对称：作者维度判 manageAuthors', () {
      // 作者卡的角标条件：存在且只用于「作者维度」。
      expect(src.contains('if (managing && manageAuthors)'), isTrue,
          reason: '作者卡角标必须仍按作者维度画，两种维度互为镜像');
    });

    test('维度切换仍清空另一维度的选中集合', () {
      final dimAuthors = src.indexOf("ValueKey('basic-manage-dim-authors')");
      expect(dimAuthors, greaterThan(0));
      final body = window(src, dimAuthors, 700);
      expect(body.contains('selectedIds.clear()'), isTrue,
          reason: '切到作者维度必须清掉作品选中集合，否则删除会串维度');
    });
  });
}
