// 0.9.450 契约：基础库「类型筛选」的读数必须是**全量**，不是已载入条数。
//
// 缺口（实测 lib-003）：作品 276 件、每页 60 条时，tab 写「作品 276」，
// 类型菜单写「视频 8 / 图文 0 / 合集 44 / 图片 0」——那是第一页 60 条的构成，
// 往下滚一次读数就变一次。同一个筛选面板上两个自相矛盾的总数。
//
// 修法：`/api/lib/<id>/index.json` 的 `authors[].kinds` 是全库聚合，用它还原
// 四类计数；还原时把 `t:kind` 键喂回 `workFilterType`，不另建第二份类型映射。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib_page.dart';
import 'package:shoucangjia/work_forms.dart';

void main() {
  group('typeCountsFromKinds', () {
    test('kinds 键还原成四类：video / picture / collection / post', () {
      final c = typeCountsFromKinds([
        {
          'name': 'a',
          'kinds': {'v:single': 67, 'v:chapters': 86, 'p:album': 103, 'p:post': 19},
        },
        // 同名作者第二条目录：数字要相加，不是覆盖。
        {
          'name': 'b',
          'kinds': {'v:single': 3, 'p:single': 12},
        },
      ]);
      expect(c[workFilterVideo], 70, reason: 'v:single 67 + 3');
      expect(c[workFilterCollection], 189, reason: 'v:chapters 86 + p:album 103');
      expect(c[workFilterPost], 19);
      expect(c[workFilterPicture], 12);
      expect(c.values.fold<int>(0, (a, b) => a + b), 290, reason: '总数等于作者作品数之和');
    });

    test('没有 kinds 或形状不对时返回空表（调用方回退旧口径）', () {
      expect(typeCountsFromKinds([]), isEmpty);
      expect(typeCountsFromKinds([{'name': 'a'}]), isEmpty);
      expect(typeCountsFromKinds([{'name': 'a', 'kinds': 'x'}]), isEmpty);
      expect(typeCountsFromKinds([{'kinds': {'v:single': 0}}]), isEmpty,
          reason: '全是 0 等于没读到，不能让菜单显示四个 0');
    });

    test('坏数据（负数 / 非数字）不计入，也不会把整表弄成空', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': -5, 'p:post': 'abc', 'p:single': 4},
        },
      ]);
      expect(c[workFilterPicture], 4);
      expect(c[workFilterVideo], 0);
      expect(c[workFilterPost], 0);
    });

    test('未知形态键落 other，不混进四类', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'x:weird': 7, 'v:single': 2},
        },
      ]);
      expect(c[workFilterVideo], 2);
      expect(c[workFilterPicture], 0);
      expect(c[workFilterCollection], 0);
      expect(c[workFilterPost], 0);
      expect(c['other'], 7);
    });

    test('四类键齐全（含 0），与 workTypeCounts 同形', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': 1},
        },
      ]);
      for (final t in workFilterOrder) {
        expect(c.containsKey(t), isTrue, reason: '$t 必须存在');
      }
    });
  });

  group('页面接线（读源码，不启页面）', () {
    late String src;

    setUpAll(() {
      src = File('lib/basic_lib_page.dart').readAsStringSync();
    });

    test('全量计数在换成合并作者行之前取', () {
      final i = src.indexOf("typeCountsFromKinds(listOf(j['authors'])");
      expect(i, greaterThan(0), reason: '必须以单库索引的 authors[].kinds 为源');
      final merged = src.indexOf('_mergedAuthorsInLib(ur.bodyBytes');
      expect(i, lessThan(merged),
          reason: '合并行没有 kinds，先换行再取就永远是空表');
    });

    test('类型菜单读数走 _countOf，且读数未就绪时不写数字', () {
      final i = src.indexOf(
          "'\${_typeLabel(type)} \${formatCount(_countOf(type))}'");
      expect(i, greaterThan(0), reason: '类型菜单文案必须是「标签 + _countOf」');
      final window = src.substring(i - 400, i + 200);
      expect(window.contains('_countsReady'), isTrue,
          reason: '还没读到全量时不能拿已载入条数冒充总数');
    });

    test('已载入条数的口径仍保留为兜底', () {
      expect(src.contains('_typeCounts = workTypeCounts(works)'), isTrue);
      expect(src.contains('_typeCountsFull.isNotEmpty'), isTrue);
    });
  });
}
