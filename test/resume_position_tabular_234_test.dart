// 第二百三十四批（L14 补）：长按菜单「继续观看」的位置读数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 播放页长按菜单里，「继续观看」这条 ListTile 的副标题是
// `上次看到 12:34`（读数入口 `formatMenuPosition` → `formatClockMs`）。
// 换一条作品、或者同一条作品在不同进度时长按，这个时间就重写一次；
// 比例字形下 `9:59` → `10:12`、`59:59` → `1:00:12` 位数一变，整行文字
// 就在「上次看到」后面左右横挪。同一页的选集弹层（`第几 / 共几集`）、
// 任务栏集数与播放页进度时间早已走 `text_numerals.dart` 唯一出口，
// 这一处是同一规则在播放页里的最后一处漏抄。
//
// 只换字体特性：字号/颜色仍由 ListTile 主题继承（`const TextStyle()` 不指定
// 任何视觉属性），读数入口与文案一字未动。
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

String window(String src, int from, [int span = 320]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('长按菜单「继续观看」位置读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    test('副标题经过唯一出口', () {
      final hit = src.indexOf('上次看到 ');
      expect(hit, greaterThan(0), reason: '「继续观看」文案变了，测试需同步更新');
      expect(window(src, hit).contains('withTabularNumerals('), isTrue,
          reason: '位置读数会跨位数，没走 withTabularNumerals 整行就会横挪');
    });

    test('读数入口仍是 formatMenuPosition', () {
      final hit = src.indexOf('上次看到 ');
      expect(window(src, hit).contains('formatMenuPosition(menu.resumeAtMs)'),
          isTrue,
          reason: '读数来源属于既有契约，不许在文案里另拼时间');
    });

    test('样式不得指定字号/颜色（沿用 ListTile 主题）', () {
      final hit = src.indexOf('上次看到 ');
      final w = window(src, hit);
      expect(w.contains('withTabularNumerals(const TextStyle())'), isTrue,
          reason: '只换字体特性；字号/颜色是已认可现状');
    });

    test('旧的比例字形写法已被替换', () {
      expect(
          src.contains(
              "subtitle: Text('上次看到 \${formatMenuPosition(menu.resumeAtMs)}'),"),
          isFalse,
          reason: '裸 subtitle 会回到比例字形');
    });

    test('这一处不得手写 fontFeatures:', () {
      final hit = src.indexOf('上次看到 ');
      expect(window(src, hit).contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
