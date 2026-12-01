// L14 契约（0.9.447）：基础库作品计数必须用等宽数字。
//
// 基础库页底部的计数读数（worksCountLabel → 「共 300 件」/「已载入 60 / 共 300 件」）
// 每次分页/筛选都会变。比例字形下 1 比 0 窄，右对齐的这一行数字会左右跳。
// 进度行、拖动气泡、封面时长角标都已走 text_numerals.dart 出口，这里接上计数。
//
// 断言方式：读 lib 源码，确认该 Text 的 style 经过 withTabularNumerals ——
// 不截图、不启动页面（基础库页需要网络），与设备/字体无关。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('基础库作品计数走 withTabularNumerals', () {
    final src = File('lib/basic_lib_page.dart').readAsStringSync();
    final i = src.indexOf("ValueKey('basic-works-count')");
    expect(i, greaterThan(0), reason: '找不到计数标签');
    final window = src.substring(i, i + 400);
    expect(window.contains('withTabularNumerals'), isTrue,
        reason: '计数标签必须用等宽数字（L14）');
    // 视觉不动：11px 灰。
    expect(window.contains('fontSize: 11'), isTrue);
    expect(window.contains('Colors.grey'), isTrue);
  });
}
