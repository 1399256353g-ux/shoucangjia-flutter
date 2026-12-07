// 第二百五十二批：基础库页合并作者卡的「本页这个库」词条也要走名字回落唯一出口。
//
// 缺口：`lib/basic_lib_page.dart` 的 `_basicChipsOf` 里，本页那个库的词条是
// `if (widget.basic.name.trim().isNotEmpty)` + 裸 `label: widget.basic.name`，
// 而同一排的兄弟库走 `libEntryTitle(id, name)`。两套回落口径：
// 服务端把名字下发成空串（或纯空格）时，合并卡上**本页这个库**那条词条
// 直接消失，同一位作者在播放页/作者总览卡（`LibBadges` → `libEntryTitle`）
// 却仍有这一条——同一个库一张卡上有、一张卡没有，看起来像「少挂了一个库」。
//
// 只改这一处口径：颜色取值（`effectiveBasicColor`）、层级（basic）、
// 去重与排序（本页第一、兄弟库按 `_libs`）一字未动。
//
// 只断言源码与纯函数事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/lib_names.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final src = codeOf('lib/basic_lib_page.dart');
  final start = src.indexOf('List<BadgeChipSpec> _basicChipsOf(');
  final block = start < 0 ? '' : src.substring(start, start + 2200);

  group('合并卡基础库词条：名字回落只有 libEntryTitle 一处', () {
    test('_basicChipsOf 仍在（结构变了测试需同步）', () {
      expect(start, greaterThan(0));
    });

    test('本页那条不再用空的 trim 判定代替回落', () {
      expect(block.contains("widget.basic.name.trim().isNotEmpty"), isFalse,
          reason: '名字纯空格时本页词条会整条消失');
    });

    test('本页与兄弟库都走 libEntryTitle', () {
      expect(block.contains('libEntryTitle(widget.basic.id, widget.basic.name)'),
          isTrue,
          reason: '本页词条没走唯一回落出口');
      expect(block.contains('libEntryTitle(id, byId[id]?.name)'), isTrue,
          reason: '兄弟库词条没走唯一回落出口');
    });

    test('不再自己判名字是否为空（第三份回落抄写）', () {
      expect(block.contains('byId[id]?.name.trim().isNotEmpty'), isFalse,
          reason: '回落判定又写了一份');
    });

    test('颜色与层级原样（本次只改文案来源）', () {
      expect(block.contains('color: widget.effectiveBasicColor'), isTrue);
      expect(block.contains('color: widget._colorForBasic(id)'), isTrue);
      expect('kind: LibEntryKind.basic'.allMatches(block).length, 2);
    });
  });

  group('libEntryTitle 的回落口径（这次改动的依据）', () {
    test('名字空 → 回落 id', () {
      expect(libEntryTitle('lib-007', ''), 'lib-007');
      expect(libEntryTitle('lib-007', '   '), 'lib-007');
      expect(libEntryTitle('lib-007', null), 'lib-007');
    });

    test('正常名字原样保留', () {
      expect(libEntryTitle('lib-007', 'AV'), 'AV');
    });
  });
}
