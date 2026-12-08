// 第二百五十三批：基础库页合并作者卡的基础库词条也要带后缀（与播放页/作者总览卡同一条链）。
//
// 缺口：`lib/basic_lib_page.dart` 的 `_basicChipsOf` 造 `BadgeChipSpec` 时
// **没传 `emoji`**。`LibBadgeChip._paint` 在 `emoji == null` 时退回
// `LibraryBadge.emojiFor(unitId)`，而这里传的 `unitId` 是**基础库 id**；
// `parentOfUnit` 只登记单元库节点，基础库这一跳永远查不到父级 →
// 所属单元库/媒体库设的后缀在这张卡上从不出现。
// 同一位作者的基础库词条在播放页、作者总览卡、单元库卡片、设置页
// 都走 `basicEmojiFor`（本库 → 所属单元库 → 逐级上行），只有这里光秃秃。
//
// 只改后缀来源：文案（`libEntryTitle`）、颜色（`effectiveBasicColor` /
// `_colorForBasic`）、层级（basic）、去重与排序一字未动。
//
// 只断言源码与纯函数事实（不截图、不启页面、不碰媒体、不涉及真实库名）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final src = codeOf('lib/basic_lib_page.dart');
  final start = src.indexOf('List<BadgeChipSpec> _basicChipsOf(');
  final block = start < 0 ? '' : src.substring(start, start + 2600);

  group('合并卡基础库词条：后缀走 basicEmojiFor 唯一链', () {
    test('_basicChipsOf 仍在（结构变了测试需同步）', () {
      expect(start, greaterThan(0));
    });

    test('本页那条传已解析的后缀（不靠绘制层兜底猜）', () {
      expect(
          block.contains(
              'emoji: LibraryBadge.basicEmojiFor(\n              widget.basic.id, widget.sourceUnitId)'),
          isTrue,
          reason: '本页词条没传后缀 → chip 会拿基础库 id 去查 emojiFor，继承段落空');
    });

    test('兄弟库同样传后缀（同一个直接上级单元库）', () {
      expect(
          block.contains(
              'emoji: LibraryBadge.basicEmojiFor(id, widget.sourceUnitId)'),
          isTrue,
          reason: '兄弟库词条没传后缀，与播放页/总览卡不一致');
    });

    test('两条基础库词条都带 emoji，没有漏掉的那一条', () {
      expect('kind: LibEntryKind.basic'.allMatches(block).length, 2);
      // 每个 `kind: LibEntryKind.basic` 之后必须跟一个 `emoji:`
      final parts = block.split('kind: LibEntryKind.basic');
      for (var i = 1; i < parts.length; i++) {
        final tail = parts[i];
        final close = tail.indexOf(')');
        final window = close < 0 ? tail : tail.substring(0, close);
        expect(window.contains('emoji:'), isTrue,
            reason: '第 $i 条基础库词条缺 emoji');
      }
    });

    test('不得在本页自己拼后缀到文案上（唯一渲染在 chip）', () {
      expect(block.contains('labelWithEmoji'), isFalse,
          reason: 'label 拼后缀会与 chip 的 emoji 参数叠成两份');
    });

    test('颜色与层级原样（本次只改后缀来源）', () {
      expect(block.contains('color: widget.effectiveBasicColor'), isTrue);
      expect(block.contains('color: widget._colorForBasic(id)'), isTrue);
      expect(block.contains('libEntryTitle(widget.basic.id, widget.basic.name)'),
          isTrue);
      expect(block.contains('libEntryTitle(id, byId[id]?.name)'), isTrue);
    });
  });
}
