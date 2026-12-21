import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/main.dart').readAsStringSync();

  test('播放菜单每帧只更新遮罩和位移，菜单项位于独立绘制子树', () {
    final start = source.indexOf('Widget _stageMenuOverlay()');
    final end = source.indexOf('Widget _commentPanelOverlay(', start);
    final menu = source.substring(start, end);
    final split = menu.indexOf('child: RepaintBoundary(');
    final frame = menu.substring(0, split);
    expect(frame, contains('animation: _menuAnim'));
    expect(frame, contains('Transform.translate('));
    expect(frame, contains('child: panel,'));
    expect(frame, isNot(contains('ListTile(')));
    expect(menu.substring(split), contains('StageMenuAction.values'));
  });

  test('暂停按钮在居中布局内淡入淡出，顶部提示复用过渡函数', () {
    final key = source.indexOf("Key('center-pause')");
    final button = source.substring(source.lastIndexOf('Positioned.fill(', key), key);
    expect(button, matches(RegExp(
      r'Center\(\s*child: AnimatedOpacity\(',
    )));
    expect(source, contains('transitionBuilder: _noticeTransition,'));
    expect(source, contains('static Widget _noticeTransition('));
  });
}
