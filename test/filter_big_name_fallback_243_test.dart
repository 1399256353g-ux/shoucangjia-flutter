// 第二百四十三批：筛选面板「旧历史分组」名称回落走 `labelOrId` 唯一出口。
//
// 缺口：`author_filter_options.dart` 的 `authorFilterOptionsFrom` 里，旧分组维度
// 的名称回落手写成 `(n == null || n.isEmpty) ? id : n`——这是
// `label_fallback.dart` 收口时漏下的**最后一份抄写**。它的兄弟处
// （`author_big_nodes.authorBigNodes` 等）走的是 `labelOrId`（去空白后仍空才回落
// id）。服务端把某个分组名下发成纯空格时，两条路给出两个答案：
// 一处回落 id（能看出是哪个分组），这里把一条看不见的空白画进筛选面板。
//
// 修法：回落判定交给 `labelOrId`，名称来源、去重、排序一律不动。
//
// 只断言源码事实 + 纯函数行为（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_filter_options.dart';
import 'package:shoucangjia/basic_lib.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('筛选面板旧分组名回落：走 labelOrId 唯一出口', () {
    final src = codeOf('lib/author_filter_options.dart');

    test('回落判定不再手写 isEmpty', () {
      expect(src.contains('== null || n.isEmpty'), isFalse,
          reason: '手写判空会与 labelOrId 在「纯空格名字」上给出两个答案');
      expect(src.contains('labelOrId(id, bigNames[id])'), isTrue,
          reason: '名称回落只能走 label_fallback 的唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'label_fallback.dart';"), isTrue);
    });

    test('纯空格分组名回落 id，正常名字原样返回', () {
      final o = authorFilterOptionsFrom(
        basics: [_basic('b1', bigId: 'g1'), _basic('b2', bigId: 'g2')],
        bigNames: const {'g1': '   ', 'g2': '已知分组'},
      );
      expect(o.bigNames['g1'], 'g1', reason: '纯空格名不是名字，回落到 id');
      expect(o.bigNames['g2'], '已知分组');
    });

    test('缺失名字仍回落 id，空 bigId 仍不产生条目', () {
      final o = authorFilterOptionsFrom(
        basics: [_basic('b1', bigId: 'g1'), _basic('b2', bigId: '')],
        bigNames: const {},
      );
      expect(o.bigNames['g1'], 'g1');
      expect(o.bigNames.containsKey(''), isFalse);
      expect(o.bigs.map((e) => e.id), ['g1']);
    });
  });
}

BasicLib _basic(String id, {String bigId = 'g0'}) => BasicLib(
      id: id,
      // 名称取 id：本测试只关心旧分组维度的名字回落，基础库名不参与判定。
      name: id,
      rel: id,
      bigId: bigId,
      authors: 0,
      works: 0,
    );
