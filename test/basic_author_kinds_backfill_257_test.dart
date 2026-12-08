// 第二百五十七批：基础库页作者卡的「类型分布」行在合并数据下恒为空。
//
// 缺口：作者卡最底一行 `视频 12 · 图片 3 · 合集 1` 由 `_kindsLabel` 拼出，
// 数据源是 `typeCountsFromKinds([a])` → `a['kinds']`。`kinds` 只在**单库**
// 索引 `/api/lib/<id>/index.json` 里有；0.9.370 起作者列表改由
// `/api/unit/authors.json` 的合并卡片构建（`_mergedAuthorsInLib`），那些卡片
// 只有 `name/names/works/av/bio/files`，没有 `kinds`。于是只要 `sourceUnitId`
// 非空（本页正常进入方式），每张卡的类型分布行都恒为空——同一屏上的类型
// 筛选菜单却有真实计数，卡片看起来像「这位作者没有类型信息」。
//
// 同批第二个缺口：`_mergedAuthorsInLib` 返回**空表**时会直接盖掉单库索引，
// 作者页整页空白（连搜索框都一个人搜不到），与紧邻那段 catch 的
// 「宁可少合并，不要空白」相反。
//
// 只断言源码与纯函数事实（不启页面、不碰媒体、不使用真实库名/作者名）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib_page.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

List<int> bytesOf(Object? body) => utf8.encode(jsonEncode(body));

void main() {
  final src = codeOf('lib/basic_lib_page.dart');

  group('类型分布：合并行从单库索引补齐 kinds（唯一补齐口）', () {
    test('单库索引里的 kinds 按目录名搬进合并行', () {
      final merged = <String, dynamic>{
        'authors': [
          {'name': '甲', 'authorDir': '@甲', 'works': 7},
        ],
      };
      final libIndex = <String, dynamic>{
        'authors': [
          {
            'name': '甲',
            'name_raw': '@甲',
            'works': 3,
            'kinds': {'v:single': 2, 'p:album': 1},
          },
        ],
      };
      final out = attachKindsFromLibIndex(merged, libIndex);
      final row = (out['authors'] as List).first as Map;
      expect(row['kinds'], {'v:single': 2, 'p:album': 1});
      // 作品数、名字必须原样（补齐只碰 kinds）。
      expect(row['works'], 7);
      expect(row['name'], '甲');
      expect(row['authorDir'], '@甲');
    });

    test('目录名对不上时按归一名字回落（全角 ＠ / 序号前缀不影响）', () {
      final merged = <String, dynamic>{
        'authors': [
          {'name': '乙', 'authorDir': '@(2) 乙', 'works': 1},
        ],
      };
      final libIndex = <String, dynamic>{
        'authors': [
          {'name': '乙', 'name_raw': '＠乙', 'works': 1, 'kinds': {'t:1': 0, 'v:single': 1}},
        ],
      };
      final out = attachKindsFromLibIndex(merged, libIndex);
      final row = (out['authors'] as List).first as Map;
      expect(row['kinds'], {'t:1': 0, 'v:single': 1});
    });

    test('查不到就保持原样：不编 0、不写空表', () {
      final merged = <String, dynamic>{
        'authors': [
          {'name': '丙', 'authorDir': '@丙', 'works': 2},
        ],
      };
      final out = attachKindsFromLibIndex(merged, {'authors': const []});
      final row = (out['authors'] as List).first as Map;
      expect(row.containsKey('kinds'), isFalse,
          reason: '没有类型信息时不能写一个空表冒充「有数据但都是 0」');
    });

    test('合并行自带的 kinds 不被覆盖', () {
      final merged = <String, dynamic>{
        'authors': [
          {
            'name': '丁',
            'authorDir': '@丁',
            'kinds': {'p:post': 5},
          },
        ],
      };
      final libIndex = <String, dynamic>{
        'authors': [
          {'name': '丁', 'name_raw': '@丁', 'kinds': {'v:single': 99}},
        ],
      };
      final out = attachKindsFromLibIndex(merged, libIndex);
      final row = (out['authors'] as List).first as Map;
      expect(row['kinds'], {'p:post': 5});
    });

    test('坏行被跳过，不抛异常', () {
      final merged = <String, dynamic>{
        'authors': ['不是 map', 42],
      };
      final out = attachKindsFromLibIndex(merged, {'authors': 'not a list'});
      expect((out['authors'] as List), isEmpty);
    });
  });

  group('合并结果为空时不得覆盖单库作者列表', () {
    test('可用性判定：null / 空表都算不可用', () {
      expect(mergedAuthorsUsable(null), isFalse);
      expect(mergedAuthorsUsable({'authors': const []}), isFalse);
      expect(mergedAuthorsUsable({'authors': 'x'}), isFalse);
      expect(mergedAuthorsUsable({'authors': const [{}]}), isTrue);
    });

    test('_loadAuthors 只在可用时才替换', () {
      expect(src.contains('if (mergedAuthorsUsable(merged))'), isTrue,
          reason: '空合并结果仍会盖掉单库索引 → 作者页空白');
      // 替换必须带上补齐，否则又回到「类型分布恒为空」。
      expect(
          src.contains('attachKindsFromLibIndex(merged!, libIndex)'), isTrue,
          reason: '合并行未补齐 kinds，卡片类型分布行会一直空白');
    });

    test('空表语义有单一判定，不在调用点重复写 isEmpty', () {
      expect(
          src.contains(
              "merged != null && listOf(merged['authors']).isNotEmpty"),
          isTrue);
    });
  });

  group('原有解析契约不变', () {
    test('只保留在本库有目录的作者', () {
      final m = mergedAuthorsInLibForTest(
          bytesOf({
            'cards': [
              {
                'name': '戊',
                'works': 2,
                'files': [
                  {'lib': 'lib-A', 'authorDir': '@戊'},
                  {'lib': 'lib-B', 'authorDir': '@戊'},
                ],
              },
              {
                'name': '己',
                'works': 1,
                'files': [
                  {'lib': 'lib-B', 'authorDir': '@己'},
                ],
              },
            ],
          }),
          'lib-A');
      final names = ((m!['authors'] as List).cast<Map>())
          .map((e) => e['name'])
          .toList();
      expect(names, ['戊']);
      expect((m['authors'] as List).first['_libs'], ['lib-A', 'lib-B']);
    });
  });
}
