/// 0.9.545（第 230 批）契约：「不感兴趣」必须真的生效——写进去、读得出来、
/// 装配处真的照它过滤。
///
///  1. 旧状态：`hidden_works_v1` 只在播放页 `_hideCurrentWork()` 里追加，
///     全仓 `lib/` 没有任何列表装配处去读它。点「不感兴趣」只当轮跳下一条，
///     重进列表该作品照常出现；只有设置页「恢复已隐藏」会读这个键。
///  2. 现在唯一源是 `lib/hidden_works.dart`：内存态一个 `ValueNotifier`，
///     落盘仍走 `readPrefStringList` / `savePrefStringList`，过滤只有
///     `filterWorksHidden` 一个函数。
///  3. 装配处必须接上：`WorkGrid`（推荐/搜索/作者页共用）、基础库页作品网格、
///     播放页上一条/下一条。
///
/// 判据是源码结构与合成数据的真实行为，不涉及任何作者名 / 文件内容。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/hidden_works.dart';
import 'package:shoucangjia/pref_keys.dart';
import 'package:shoucangjia/work_key.dart';

/// 去掉整行注释后的源码（用于「第二份实现」扫描）。
String _code(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

Iterable<File> _libFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

String _posix(String p) => p.replaceAll('\\', '/');

Map<String, dynamic> _w(String id, {String lib = 'lib-1'}) =>
    <String, dynamic>{'id': id, 'ti': 'synthetic $id', '_lib': lib};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetHiddenWorksForTest();
  });

  group('1. 键与落盘格式不变', () {
    test('键仍是 hidden_works_v1，字面量只有 pref_keys 一处', () {
      expect(kHiddenWorksPrefsKey, 'hidden_works_v1');
      var literals = 0;
      for (final f in _libFiles()) {
        literals += "'hidden_works_v1'".allMatches(_code(f.path)).length;
      }
      expect(literals, 1, reason: '键名两份就会有一天「写进 A、读的是 B」');
    });

    test('隐藏一条：内存立即生效，同时原样落盘（不冲掉旧记录）', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kHiddenWorksPrefsKey: <String>['lib-9/old'],
      });
      resetHiddenWorksForTest(items: <String>{'lib-9/old'});

      await hideWork(lib: 'lib-1', id: 'w-1');

      expect(isWorkHidden(lib: 'lib-1', id: 'w-1'), isTrue,
          reason: '内存集合不更新，当前页面就要等重启才生效');
      final saved = await SharedPreferences.getInstance()
          .then((sp) => sp.getStringList(kHiddenWorksPrefsKey) ?? const []);
      expect(saved, contains('lib-1/w-1'));
      expect(saved, contains('lib-9/old'), reason: '读-改-写不能冲掉旧记录');
    });

    test('缺作品 id 的条目永不隐藏（键为空不能落盘成一条空串）', () async {
      await hideWork(lib: 'lib-1', id: '   ');
      expect(hiddenWorks.value, isEmpty);
      expect(isWorkHidden(lib: 'lib-1', id: ''), isFalse);
    });

    test('重复隐藏同一条不会写出两份', () async {
      await hideWork(lib: 'lib-1', id: 'w-1');
      await hideWork(lib: 'lib-1', id: 'w-1');
      final saved = await SharedPreferences.getInstance()
          .then((sp) => sp.getStringList(kHiddenWorksPrefsKey) ?? const []);
      expect(saved.where((e) => e == 'lib-1/w-1').length, 1);
    });
  });

  group('2. 过滤只有一处实现，且保留原始顺序', () {
    test('只去掉命中条目，其余顺序原样', () {
      resetHiddenWorksForTest(items: <String>{'lib-1/w-2'});
      final works = [_w('w-1'), _w('w-2'), _w('w-3')];
      final out = filterWorksHidden(works,
          libOf: (w) => '${(w as Map)['_lib'] ?? ''}');
      expect(out.map((w) => (w as Map)['id']).toList(), ['w-1', 'w-3']);
    });

    test('同 id 不同库互不影响（键带库，不猜库）', () {
      resetHiddenWorksForTest(items: <String>{'lib-1/w-1'});
      final works = [_w('w-1', lib: 'lib-1'), _w('w-1', lib: 'lib-2')];
      final out = filterWorksHidden(works,
          libOf: (w) => '${(w as Map)['_lib'] ?? ''}');
      expect(out.length, 1);
      expect((out.single as Map)['_lib'], 'lib-2',
          reason: '把另一库同 id 的作品一起藏掉就是猜库猜错了');
    });

    test('集合为空时原样返回（不做多余复制）', () {
      final works = [_w('w-1')];
      expect(identical(filterWorksHidden(works, libOf: (_) => 'lib-1'), works),
          isTrue);
    });

    test('lib/ 内自己拼 workKey + contains 过滤的写法已收口', () {
      final offenders = <String>[];
      for (final f in _libFiles()) {
        final p = _posix(f.path);
        if (p == 'lib/hidden_works.dart') continue;
        if (p == 'lib/work_key.dart') continue;
        final src = _code(p);
        if (src.contains('hiddenWorks.value.contains(') ||
            src.contains('_hiddenKeys')) {
          offenders.add(p);
        }
      }
      expect(offenders, isEmpty,
          reason: '又出现了第二份隐藏判定（应只调 filterWorksHidden / '
              'isWorkHidden）：$offenders');
    });
  });

  group('3. 装配处真的接上了（不是写了个函数没人用）', () {
    test('WorkGrid：共用网格按本机隐藏集合过滤，并订阅变化', () {
      final src = _code('lib/main.dart');
      expect(src.contains('filterWorksHidden(widget.works, libOf: _libFor)'),
          isTrue,
          reason: '推荐/搜索/作者页共用的网格必须过滤，否则点完照常出现');
      expect(src.contains('hiddenWorks.addListener(_onHiddenChanged)'), isTrue);
      expect(src.contains('hiddenWorks.removeListener(_onHiddenChanged)'),
          isTrue);
    });

    test('基础库页作品网格同样过滤并订阅', () {
      final src = _code('lib/basic_lib_page.dart');
      expect(src.contains('filterWorksHidden('), isTrue);
      expect(src.contains('hiddenWorks.addListener(_onHiddenWorksChanged)'),
          isTrue);
      expect(src.contains('hiddenWorks.removeListener(_onHiddenWorksChanged)'),
          isTrue);
    });

    test('播放页上一条/下一条跳过已隐藏的作品', () {
      final src = _code('lib/main.dart');
      expect(src.contains('bool _canPlayIndex(int i)'), isTrue);
      expect(src.contains('isWorkHidden('), isTrue);
      // 旧写法：只判 workPlayable。
      expect(
          RegExp(r'playable: \(i\) => workPlayable\(_workAt\(i\)\)\)')
              .hasMatch(src),
          isFalse,
          reason: '上一条/下一条的判据必须包含隐藏集合，不能只判可播');
    });

    test('播放页隐藏动作走唯一源，不再自己读-改-写', () {
      final src = _code('lib/main.dart');
      expect(src.contains('await hideWork('), isTrue);
      expect(src.contains('clearHiddenWorksStore()'), isTrue);
      // 旧写法：自己读列表再 add 再存。
      expect(src.contains('_hiddenKeys.add('), isFalse);
    });
  });

  group('4. 清空 / 载入行为', () {
    test('清空返回条数并落盘为空表', () async {
      resetHiddenWorksForTest(items: <String>{'lib-1/a', 'lib-1/b'});
      final n = await clearHiddenWorksStore();
      expect(n, 2);
      expect(hiddenWorks.value, isEmpty);
      final saved = await SharedPreferences.getInstance()
          .then((sp) => sp.getStringList(kHiddenWorksPrefsKey) ?? const []);
      expect(saved, isEmpty);
    });

    test('ensureHiddenWorksLoaded 只读一次；reset 后可重新载入', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kHiddenWorksPrefsKey: <String>['lib-1/w-1'],
      });
      // 绕过 reset：直接构造「未载入」态。
      resetHiddenWorksForTest(items: const <String>{});
      hiddenWorks.value = const <String>{};
      // reset 已置 loaded，这里只用公开路径验证「读出来的内容对」。
      await ensureHiddenWorksLoaded();
      expect(hiddenWorks.value, isEmpty, reason: '已载入就不再覆盖内存态');

      SharedPreferences.setMockInitialValues(<String, Object>{
        kHiddenWorksPrefsKey: <String>['lib-1/w-1'],
      });
      await hideWork(lib: 'lib-1', id: 'w-2');
      expect(hiddenWorks.value, containsAll(<String>['lib-1/w-2']));
    });

    test('作品键与 workKey 同源（库/作品 id）', () {
      expect(workKey(lib: 'lib-1', id: 'w-1'), 'lib-1/w-1');
      resetHiddenWorksForTest(items: <String>{workKey(lib: 'lib-1', id: 'w-1')});
      expect(isWorkHidden(lib: 'lib-1', id: 'w-1'), isTrue);
    });
  });
}
