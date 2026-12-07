/// 0.9.566（第 254 批）契约：owner 清单 2-7「恢复不感兴趣改为选择界面」。
///
///  1. 旧状态：设置里只有一个「全部恢复」，误点一条也要把所有隐藏一起放开。
///  2. 现在：`HiddenWorksPage` 逐条列举（库分组 + 作品 id），可多选恢复；
///     「全部恢复」仍在，且**复用** `_confirmClearHiddenWorks` 这一条清空链，
///     不新增第二套清空实现。
///  3. 纯逻辑（分组/拆键/全选口径）只有 `hidden_works.dart` 一处；
///     逐条恢复只走 `restoreHiddenWorks`（落盘仍走 `savePrefStringList`）。
///
/// 判据全部是结构与合成数据的行为，不涉及任何真实作品名 / 作者名 / 文件内容。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/hidden_works.dart';
import 'package:shoucangjia/pref_keys.dart';

/// 去掉整行注释后的源码（用于「第二份实现」扫描）。
String _code(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetHiddenWorksForTest();
  });

  group('1. 键拆分与分组', () {
    test('正常键拆成 库 / 作品 id', () {
      final p = splitWorkKey('lib-1/w-9');
      expect(p.lib, 'lib-1');
      expect(p.id, 'w-9');
    });

    test('没有斜杠的旧键：库为空，id 原样（不猜库）', () {
      final p = splitWorkKey('w-9');
      expect(p.lib, '');
      expect(p.id, 'w-9');
    });

    test('空串与纯空白不产生空条目；尾部斜杠的旧键原样保留（不丢数据）', () {
      expect(splitWorkKey('').id, '');
      expect(splitWorkKey('   ').id, '');
      expect(hiddenEntriesOf(<String>['', '  ']), isEmpty);
      final tail = hiddenEntriesOf(<String>['lib-1/']);
      expect(tail.length, 1);
      expect(tail.single.key, 'lib-1/', reason: '键原样带回落盘，不静默改写');
    });

    test('分组按库排序、组内按 id 排序，重复键只留一条', () {
      final rows = hiddenEntriesOf(<String>[
        'lib-2/w-b',
        'lib-1/w-c',
        'lib-2/w-a',
        'lib-2/w-b',
        'lib-1/w-a',
      ]);
      expect(rows.map((r) => r.key).toList(), <String>[
        'lib-1/w-a',
        'lib-1/w-c',
        'lib-2/w-a',
        'lib-2/w-b',
      ]);
      expect(rows.where((r) => r.key == 'lib-2/w-b').length, 1);
    });
  });

  group('2. 全选口径只看可见集合', () {
    test('全选只加可见项，屏幕外的已选条目保留', () {
      final out = toggleAllHidden(<String>{'lib-9/old'}, <String>[
        'lib-1/a',
        'lib-1/b',
      ], select: true);
      expect(out, containsAll(<String>['lib-9/old', 'lib-1/a', 'lib-1/b']));
    });

    test('取消全选只移除可见项，屏幕外已选保留', () {
      final out = toggleAllHidden(
          <String>{'lib-9/old', 'lib-1/a'}, <String>['lib-1/a'],
          select: false);
      expect(out, <String>{'lib-9/old'});
    });

    test('空可见集合不算已全选', () {
      expect(allHiddenSelected(<String>{'x'}, const <String>[]), isFalse);
    });

    test('部分选中不算已全选', () {
      expect(
          allHiddenSelected(<String>{'lib-1/a'}, <String>['lib-1/a', 'lib-1/b']),
          isFalse);
      expect(
          allHiddenSelected(
              <String>{'lib-1/a', 'lib-1/b'}, <String>['lib-1/a', 'lib-1/b']),
          isTrue);
    });
  });

  group('3. 逐条恢复的真实行为', () {
    test('只移除传入键，其余保留并落盘', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kHiddenWorksPrefsKey: <String>['lib-1/a', 'lib-1/b', 'lib-2/c'],
      });
      resetHiddenWorksForTest(items: <String>{'lib-1/a', 'lib-1/b', 'lib-2/c'});

      final n = await restoreHiddenWorks(<String>['lib-1/a']);

      expect(n, 1);
      expect(hiddenWorks.value, <String>{'lib-1/b', 'lib-2/c'});
      final saved = await SharedPreferences.getInstance()
          .then((sp) => sp.getStringList(kHiddenWorksPrefsKey) ?? const []);
      expect(saved, containsAll(<String>['lib-1/b', 'lib-2/c']));
      expect(saved, isNot(contains('lib-1/a')));
    });

    test('不存在的键返回 0，且不写盘覆盖原记录', () async {
      resetHiddenWorksForTest(items: <String>{'lib-1/a'});
      final n = await restoreHiddenWorks(<String>['lib-9/zzz', '   ']);
      expect(n, 0);
      expect(hiddenWorks.value, <String>{'lib-1/a'});
    });

    test('多选一次恢复：条数 = 真正移除的条数（重复键不重复计）', () async {
      resetHiddenWorksForTest(items: <String>{'lib-1/a', 'lib-1/b', 'lib-1/c'});
      final n = await restoreHiddenWorks(
          <String>['lib-1/a', 'lib-1/a', 'lib-1/c', '']);
      expect(n, 2);
      expect(hiddenWorks.value, <String>{'lib-1/b'});
    });
  });

  group('4. 源码结构：唯一实现，不新增第二套清空链', () {
    test('恢复页在 main.dart，逐条恢复只调 restoreHiddenWorks', () {
      final src = _code('lib/main.dart');
      expect(src.contains('class HiddenWorksPage extends StatefulWidget'), isTrue);
      expect(src.contains('await restoreHiddenWorks(want)'), isTrue);
      // 「全部恢复」必须复用现有确认框，不得再写一份对话框文案。
      expect(src.contains('_confirmClearHiddenWorks(context)'), isTrue);
      expect(
          '恢复全部隐藏作品？'.allMatches(src).length,
          0,
          reason: '确认文案只留在 _confirmClearHiddenWorks 一处');
    });

    test('设置入口进选择页，不再直接弹确认框', () {
      final src = _code('lib/main.dart');
      expect(src.contains('const HiddenWorksPage()'), isTrue);
      expect(src.contains("subtitle: const Text('播放页「不感兴趣」存于本机 · 可逐条选择恢复')"),
          isTrue);
    });

    test('hidden_works.dart 里不直接碰 SharedPreferences', () {
      final store = _code('lib/hidden_works.dart');
      expect(store.contains('getInstance'), isFalse);
      expect(store.contains('savePrefStringList(kHiddenWorksPrefsKey'), isTrue);
      expect(store.contains('readPrefStringList(kHiddenWorksPrefsKey)'), isTrue);
    });

    test('键字面量仍只有 pref_keys 一处', () {
      expect("'hidden_works_v1'".allMatches(_code('lib/pref_keys.dart')).length,
          1);
      var n = 0;
      for (final f in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        if (f.path.replaceAll('\\', '/') == 'lib/pref_keys.dart') continue;
        n += "'hidden_works_v1'".allMatches(_code(f.path)).length;
      }
      expect(n, 0);
    });
  });
}
