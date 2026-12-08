/// 0.9.573 契约：基础库词条按 id 去重（同一 id 只贴一条）。
///
/// 起因：`lib/basic_lib_page.dart` 的 `_basicChipsOf` 造兄弟库词条时写的是
/// `if (id != widget.basic.id) id`，**没有按 id 去重**；而 `_libsOf` 的来源
/// 是合并行自带的 `_libs`（服务端 `/api/unit/authors.json?unit=` 的
/// `files[]`），服务端把同名/同 uid 的多个目录并进一张卡时，`files` 里可以
/// 出现同一 `lib` 两条（不同 `authorDir`）。结果是同一张作者卡上同一个基础库
/// 贴了两条一模一样的词条。
///
/// 对照口径：`main.LibBadges` 自己维护 `seenIds`，同一 id 只出一次。这里原本
/// 是漏抄，不是新规则——所以修法是补上同一口径，而不是另立一套。
///
/// 约束：本页那个库仍然排第一；颜色/层级/后缀/文案四个取值处一律不动。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 去掉整行注释后的源码：注释里出现旧写法不算违规。
String _code(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

/// 按 `_basicChipsOf` 的现行口径取兄弟库顺序（本页库永远第一、去重、去空）。
/// 这是规格镜像，用来把「给重复 id 只出一条」写成可执行断言。
List<String> specOrderedLibs(String ownId, List<String> libs) {
  final seen = <String>{ownId};
  return <String>[
    ownId,
    for (final id in libs)
      if (id.trim().isNotEmpty && seen.add(id.trim())) id.trim(),
  ];
}

void main() {
  group('基础库词条去重（同一 id 只贴一条）', () {
    test('源码里用的是 seen.add 的唯一性判定', () {
      final src = _code('lib/basic_lib_page.dart');
      final start = src.indexOf('List<BadgeChipSpec> _basicChipsOf(');
      expect(start, isNot(-1), reason: '_basicChipsOf 不应被删/改名');
      final end = src.indexOf('Widget _authorAvatar(', start);
      expect(end, greaterThan(start));
      final body = src.substring(start, end);

      expect(body.contains('seen.add('), isTrue,
          reason: '兄弟库 id 必须经 seen.add 去重');
      expect(body.contains('if (id != widget.basic.id) id'), isFalse,
          reason: '旧的「只比本页 id」写法不得复活，那是本次缺口的根因');
    });

    test('重复 id 只出一条，本页库仍排第一', () {
      expect(specOrderedLibs('own', ['a', 'a', 'b']), ['own', 'a', 'b']);
      // 本页库自己在 `_libs` 里重复出现时也不再补一遍
      expect(specOrderedLibs('a', ['a', 'b', 'a']), ['a', 'b']);
      // 空白项不入集
      expect(specOrderedLibs('own', ['  ', '', ' x ']), ['own', 'x']);
      // 顺序保持首次出现的位置
      expect(specOrderedLibs('own', ['b', 'a', 'b', 'a']), ['own', 'b', 'a']);
    });

    test('文案/颜色/层级/后缀四个取值处原样保留', () {
      final src = _code('lib/basic_lib_page.dart');
      final start = src.indexOf('List<BadgeChipSpec> _basicChipsOf(');
      final end = src.indexOf('Widget _authorAvatar(', start);
      final body = src.substring(start, end);

      expect(body.contains('label: libEntryTitle(id, byId[id]?.name)'), isTrue,
          reason: '兄弟库文案只允许 libEntryTitle 一处回落');
      expect(body.contains('color: widget._colorForBasic(id)'), isTrue);
      expect(body.contains('kind: LibEntryKind.basic'), isTrue);
      expect(
          body.contains(
              'emoji: LibraryBadge.basicEmojiFor(id, widget.sourceUnitId)'),
          isTrue);
      expect(body.contains('label: ownLabel'), isTrue);
      expect(body.contains('color: widget.effectiveBasicColor'), isTrue);
    });
  });
}
