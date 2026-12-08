// L14 契约（0.9.533）：基础库「类型筛选」菜单里的读数必须用等宽数字。
//
// 基础库页 `_worksTopBar` 的类型菜单有三处会变的读数：
//   「全部 N」           —— N 是该库作品总数（total 未到时退回已载入数）
//   「视频 N / 图文 N …」—— 四类计数，筛选/同步后整项重写
//   按钮上的「类型 N」   —— N 是勾选的类型数
// 比例字形下 1 比 0 窄，999→1k、9→10 位数一变，右侧文字与行尾留白就横挪；
// 同一行右侧的作品计数（`basic-works-count`）早已走 text_numerals 唯一出口。
//
// 断言方式：读 lib 源码，确认这三处的 style 经过 withTabularNumerals ——
// 不截图、不启动页面（基础库页需要网络），与设备/字体无关。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String src;

  setUpAll(() {
    src = File('lib/basic_lib_page.dart').readAsStringSync();
  });

  /// 从锚点开始截一段窗口，确认其中出现 [needle]。
  void expectNear(String anchor, String needle, {int span = 1200}) {
    final i = src.indexOf(anchor);
    expect(i, greaterThan(0), reason: '找不到锚点 $anchor');
    final window = src.substring(i, i + span);
    expect(window.contains(needle), isTrue, reason: '$anchor 附近应包含 $needle');
  }

  test('类型菜单「全部 N」走 withTabularNumerals，12px 不变', () {
    expectNear("ValueKey('basic-type-all')", 'withTabularNumerals');
    expectNear("ValueKey('basic-type-all')", 'const TextStyle(fontSize: 12)');
  });

  test('类型菜单四类计数走 withTabularNumerals，12px 不变', () {
    expectNear("ValueKey('basic-type-\$type')", 'withTabularNumerals');
    expectNear("ValueKey('basic-type-\$type')", 'const TextStyle(fontSize: 12)');
  });

  test('类型按钮「类型 N」走 withTabularNumerals，12px 不变', () {
    expectNear("ValueKey('basic-type-menu')", 'withTabularNumerals');
    expectNear("ValueKey('basic-type-menu')", 'const TextStyle(fontSize: 12)');
  });

  test('读数入口与文案未被改动', () {
    // 计数来源仍是 total/works.length/formatCount 与 _countOf(type)；
    // 本轮只换字体特性，不得顺手改口径或文案。
    expect(
        src.contains("'全部 \${formatCount(total > 0 ? total : works.length)}'"),
        isTrue);
    expect(
        src.contains(
            "'\${_typeLabel(type)} \${formatCount(_countOf(type))}'"),
        isTrue);
    expect(
        src.contains(
            "_typeFilter.isEmpty ? '类型筛选' : '类型 \${_typeFilter.length}'"),
        isTrue);
  });
}
