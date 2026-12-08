import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_index.dart';
import 'package:shoucangjia/basic_lib_page.dart' show BasicLibPage;

/// 0.9.571（owner 清单 2-8 的收尾）：
///
/// 作者总览的去重键早前已改为 uid + 归一名字（`authorRowAlreadyListed`），
/// 但**基础库页**里还有两处按名字字面量比较的地方，同一个根因：
///
///  1. `_libsOf(name)`：点开作者页时决定带哪几个基础库。合并卡上的 `name`
///     来自 `/api/unit/authors.json`（服务端已去目录前缀），而入参可能是
///     `@张三` / 全角 `＠张三` / 带序号前缀的目录名。字面量比较全部落空 →
///     作者页只带本库，就是 owner 反复说的「没合并」。
///  2. `_authorIdIn(name, index)`：删除合并作者时把名字映射回本库作者 id。
///     单库索引的键常是 `@张三`，合并行是 `张三`，差一个 `@` 就取不到 id，
///     「只删本库」一条也删不掉，而界面已经选中了这个人。
///
/// 两处都必须走唯一出口 [authorMatchKey]（折叠全角 + 剥 `@` + 小写）。
void main() {
  group('authorMatchKey 归一口径', () {
    test('半角/全角 @ 前缀与大小写视为同一人', () {
      expect(authorMatchKey('@张三'), authorMatchKey('张三'));
      expect(authorMatchKey('＠张三'), authorMatchKey('张三'));
      expect(authorMatchKey('@Abc'), authorMatchKey('abc'));
      // 全角字母也折叠（中文输入法下的同一个字母）。
      expect(authorMatchKey('＠ＡＢＣ'), authorMatchKey('abc'));
    });

    test('不同名字不会被归一成同一个键', () {
      expect(authorMatchKey('张三'), isNot(authorMatchKey('张四')));
      expect(authorMatchKey('张三'), isNot(authorMatchKey('')));
    });
  });

  group('基础库页两处名字比较必须同源', () {
    final src = File('lib/basic_lib_page.dart').readAsStringSync();

    String bodyOf(String start, String end) {
      final a = src.indexOf(start);
      final b = src.indexOf(end, a);
      expect(a, greaterThan(0), reason: '找不到起点：$start');
      expect(b, greaterThan(a), reason: '找不到终点：$end');
      return src.substring(a, b);
    }

    test('_libsOf 用 authorMatchKey，不再字面量比较', () {
      final body = bodyOf('List<String> _libsOf(String name) {',
          'List<BadgeChipSpec> _basicChipsOf(');
      expect(body.contains('authorMatchKey('), isTrue,
          reason: '@张三 / ＠张三 与合并行的 张三 必须算同一个人');
      expect(body.contains('n != name'), isFalse,
          reason: '字面量比较会让「点开作者页只带本库」复发');
    });

    test('_authorIdIn 用 authorMatchKey，不再字面量比较', () {
      final body = bodyOf('String _authorIdIn(String name,',
          'Future<List<String>> _workIdsOfAuthor(');
      expect(body.contains('authorMatchKey('), isTrue,
          reason: '索引键 @张三 必须能对上合并行的 张三');
      expect(body.contains('n == name'), isFalse,
          reason: '字面量比较会让「只删本库」一条都删不掉');
    });

    test('页面类仍是同一个（本测试针对的是 BasicLibPage 的实现）', () {
      expect(BasicLibPage, isNotNull);
    });
  });
}
