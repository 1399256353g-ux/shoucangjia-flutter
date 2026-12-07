import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L14 第二百四十九出口：作者挂载面板「头像卡」里的目标范围读数。
///
/// 多库时 `scope` 是 `N 个基础库`——加/拆一个基础库它就重写一次。同一份读数
/// 在单元库挂载页（`unit_author_mount_page`）已经走等宽出口，本面板这一行
/// 还是比例字形：`9 个` → `10 个` 位数一变，后面紧跟的 `· 文件名` 或
/// 「当前用爬虫/自动结果」起点就横挪。
///
/// 这组用例只锁契约，不重复断言别的行：
///  1. 这一行（scope 文案）走 `withTabularNumerals`；
///  2. 字号 10.5 / 灰色 / 2 行省略原样，不是顺手改版式；
///  3. 文案本身（两种分支）一字未动。
void main() {
  String code(String path) =>
      File(path).readAsStringSync().replaceAll('\r\n', '\n');

  test('头像卡的目标范围读数走等宽数字出口', () {
    final src = code('lib/author_mount_sheet.dart');
    final i = src.indexOf("'当前用爬虫/自动结果 · 目标：\$scope'");
    expect(i, isNot(-1), reason: '这一行的文案必须还在（只换字体特性）');
    // 只切这一行所在的那一段（到下一个兄弟控件为止），
    // 避免把后面别的 Text 的样式误当成本行的。
    final end = src.indexOf('if (_avatarErr != null)', i);
    expect(end, isNot(-1));
    final around = src.substring(i, end);
    expect(around.contains('withTabularNumerals'), isTrue,
        reason: 'scope 读数是会变的计数，必须走 text_numerals 唯一出口');
    expect(around.contains('fontSize: 10.5'), isTrue, reason: '字号不得改动');
    expect(around.contains('Colors.grey'), isTrue, reason: '颜色不得改动');
    expect(around.contains('maxLines: 2'), isTrue, reason: '换行策略不得改动');
    expect(around.contains("'\$scope · \$_serverAvatarFile'"), isTrue,
        reason: '另一分支的文案也必须原样保留');
  });

  test('本文件不自己手写字体特性（只走唯一出口）', () {
    final src = code('lib/author_mount_sheet.dart');
    expect(src.contains('FontFeature.tabularFigures()'), isFalse);
    expect(src.contains('fontFeatures:'), isFalse);
  });
}
