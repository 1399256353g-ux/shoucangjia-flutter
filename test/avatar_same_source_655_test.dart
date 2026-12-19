// 第 655 批：作者头像「卡片 / 放大 / 各基础库」必须同一条解析链。
//
// owner 2026-12-13：
//  1. 点开放大查看和直接看到的不一样；
//  2. 同一个作者在有的基础库直接就没有头像。
// 两处都是「同一件事写了两份」：放大只读 effectiveAv（手动 → 页面 av），
// 漏了作者级索引；基础库页只读本库 authors.json，没吃跨库索引。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String p) =>
    File(p).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  final main = _code('lib/main.dart');

  test('头像放大与卡片同一条解析链（含作者级索引）', () {
    final start = main.indexOf('void _showAvatar(BuildContext context)');
    expect(start, greaterThan(0));
    final body = main.substring(start, start + 1200);
    expect(body.contains('resolveAvatarSource('), isTrue);
    expect(body.contains('authorAvatarPathFor(widget.name, workAv: displayAv)'), isTrue);
    expect(body.contains('kAvatarImageWidth'), isTrue);
    expect(body.contains('final src = effectiveAv;'), isFalse,
        reason: '只读 effectiveAv 会漏掉作者级索引，放大看到旧图');
  });

  test('基础库页用跨库作者索引兜底（本库两档为空时）', () {
    final b = _code('lib/basic_lib_page.dart');
    expect(b.contains('widget.avatarRevision'), isTrue);
    expect(b.contains('manualCleared: manualRaw'), isFalse);
    expect(b.contains('widget.avatarIndexOf?.call(name)'), isTrue);
    // 注入点必须在 main 的两个 BasicLibPage 构造处都接上。
    expect(
        main
            .split('avatarIndexOf: authorAvatarPathFor,')
            .length -
            1,
        2);
  });
}
