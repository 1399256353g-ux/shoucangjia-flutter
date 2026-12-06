// 第二百二十批（L14 补）：基础库页作者卡在批量管理态必须有选中/未选中标识。
//
// 缺口：`lib/basic_lib_page.dart` 的「作品」网格点选时有角标
// （`_worksGrid` 里 `picked = managing && !manageAuthors &&
// selectedIds.contains(wid)` → `Icons.check_circle` / `radio_button_unchecked`），
// 而「作者」网格的卡点下去只静默改 `selectedAuthors`，卡片本身没有任何变化。
// owner 2026-12-06：「作者卡批量管理选择时没有标识让我知道这张卡已经被选中
// 或是没被选中」。
//
// 本批只补标识：判据仍以集合为准（与删除用的 `selectedAuthors` 同一份数据），
// 角标沿用作品卡同一组图标、同一 20dp、同一两种颜色；文案、卡片布局、
// 头像/词条/名字/作品数/类型分布一个字都没动。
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
  group('基础库作者卡：批量管理选中标识别', () {
    final src = codeOf('lib/basic_lib_page.dart');
    // 作者网格的唯一位置：分页作者列表的 itemBuilder。
    final anchor = src.indexOf("final name = '\${a['name'] ?? a['name_raw'] ?? ''}'.trim();");
    // 作品网格的位置：同样有 picked，但判据是作品 id。
    final worksAnchor = src.indexOf("final wid = w is Map ? '\${w['id'] ?? ''}' : '';");

    test('作者卡有 picked 判据，且以 selectedAuthors 为准', () {
      expect(anchor, greaterThan(0), reason: '作者卡 itemBuilder 不见了，测试需同步更新');
      final around = window(src, anchor, 400);
      expect(around.contains('final picked = managing &&'), isTrue,
          reason: '作者卡没有 picked 判据，点选后看不出状态');
      expect(around.contains('manageAuthors'), isTrue,
          reason: '只有作者维度才该出作者角标');
      expect(around.contains('selectedAuthors.contains(name)'), isTrue,
          reason: '角标必须与删除用的 selectedAuthors 同一份数据');
      expect(around.contains('name.isNotEmpty'), isTrue,
          reason: '空名字不产生可选项，不该画成未选中');
    });

    test('作者卡被 Stack 包住并带角标，图标/尺寸/颜色沿用作品卡', () {
      expect(anchor, greaterThan(0));
      final around = window(src, anchor, 5000);
      expect(around.contains('return Stack(children: ['), isTrue,
          reason: '角标要叠在卡片上（不进布局）');
      final badge = around.indexOf('if (managing && manageAuthors)');
      expect(badge, greaterThan(0), reason: '作者维度管理态没有角标分支');
      final badgeCode = window(around, badge, 700);
      expect(badgeCode.contains('Positioned('), isTrue);
      expect(badgeCode.contains('IgnorePointer('), isTrue,
          reason: '角标不能抢整张卡的点击');
      expect(badgeCode.contains('Icons.check_circle'), isTrue);
      expect(badgeCode.contains('Icons.radio_button_unchecked'), isTrue);
      expect(badgeCode.contains('size: 20'), isTrue,
          reason: '与作品卡角标同一尺寸');
      expect(badgeCode.contains('kStatusOk'), isTrue);
      expect(badgeCode.contains('Colors.white70'), isTrue);
    });

    test('点卡仍切换 selectedAuthors（删除链的数据源未改）', () {
      expect(anchor, greaterThan(0));
      final around = window(src, anchor, 1700);
      expect(around.contains('if (!selectedAuthors.remove(name))'), isTrue);
      expect(around.contains('selectedAuthors.add(name);'), isTrue);
      // 非管理态仍是打开作者主页。
      expect(around.contains('widget.onOpenAuthor(name, _libsOf(name))'), isTrue);
    });

    test('作品网格的角标未被改坏（两条维度各自用各自的集合）', () {
      expect(worksAnchor, greaterThan(0));
      final works = window(src, worksAnchor, 300);
      expect(works.contains('final picked = managing && !manageAuthors && selectedIds.contains(wid);'),
          isTrue,
          reason: '作品角标判据必须仍在，且不能与作者共用集合');
    });

    test('作者卡里既有读数字段都没动（作品数 / 类型分布仍走唯一出口）', () {
      expect(anchor, greaterThan(0));
      final around = window(src, anchor, 5000);
      expect(around.contains(r"Text('${formatCount(intOf(a['works']))} 作品',"), isTrue);
      expect(around.contains('final sub = _kindsLabel(a);'), isTrue);
      expect(around.contains('if (sub.isNotEmpty)'), isTrue);
    });
  });
}
