// 第二百三十一批：作者卡「类型分布」与类型筛选菜单必须同源。
//
// 缺口：`lib/basic_lib_page.dart` 的作者卡最底一行 `_kindsLabel` 自己按
// `v:` / `p:` 前缀分档——凡是 `p:` 开头的都记成「图文」。而同一屏的类型
// 筛选菜单走 `typeCountsFromKinds` → `workFilterType`：`p:album`（图片合集）
// 归「合集」、`p:single`（单图）归「图片」。
//
// 于是同一个作者、同一份 `kinds` 在两个位置给出两套数：
//   kinds = {v:single 1, p:album 103, p:single 12}
//   卡片   → 视频 1 · 图文 115          ← 旧实现
//   菜单   → 视频 1 · 图片 12 · 合集 103 ← `typeCountsFromKinds`
// 而且卡片的「图文」数字比菜单大得多，用户会以为丢了作品。
//
// 修法不是给卡片补一条 if，而是把分类收回唯一出口：卡片只排版，
// 顺序/文字/计数全部来自 `workFilterOrder` / `workFilterLabel` /
// `typeCountsFromKinds`。
//
// 只断言源码与纯函数事实（不截图、不启页面、不读媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib_page.dart';
import 'package:shoucangjia/work_forms.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('作者卡类型分布：与类型筛选菜单同源', () {
    final src = codeOf('lib/basic_lib_page.dart');

    test('卡片调用唯一分类出口，不再自己按前缀分档', () {
      final i = src.indexOf('static String _kindsLabel(');
      expect(i, greaterThan(0), reason: '_kindsLabel 不见了，测试需同步更新');
      final body = src.substring(i, (i + 700).clamp(0, src.length));
      expect(body.contains('typeCountsFromKinds([a])'), isTrue,
          reason: '分类必须走 typeCountsFromKinds，别处再写一份就会与菜单分叉');
      // 旧实现的两处特征：前缀分支与三个局部计数变量。
      expect(body.contains("key.startsWith('v:')"), isFalse,
          reason: '不得在本文件再按 kinds 前缀分档');
      expect(body.contains('int v = 0, p = 0, c = 0'), isFalse,
          reason: '旧的三计数分档已被唯一出口取代');
    });

    test('文字与顺序也取同一出口，不手写「视频/图文/合集」', () {
      final i = src.indexOf('static String _kindsLabel(');
      final body = src.substring(i, (i + 700).clamp(0, src.length));
      expect(body.contains('workFilterOrder'), isTrue);
      expect(body.contains('workFilterLabel(t)'), isTrue);
      expect(body.contains("'视频 "), isFalse,
          reason: '类型文字只能来自 workFilterLabel');
    });

    test('p:album 归合集、p:single 归图片——两页判定一致', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': 1, 'p:album': 103, 'p:single': 12, 'p:post': 5},
        },
      ]);
      // 旧卡片写法会把 p:album + p:single + p:post 全算进「图文」= 120。
      expect(c[workFilterPost], 5, reason: '只有 p:post 是图文');
      expect(c[workFilterPicture], 12, reason: 'p:single 是单图');
      expect(c[workFilterCollection], 103, reason: 'p:album 是图片合集');
      expect(c[workFilterVideo], 1);
      expect(c.values.fold<int>(0, (a, b) => a + b), 121);
    });

    test('无 kinds 的作者不产出空标签，也不抛异常', () {
      expect(typeCountsFromKinds([<String, dynamic>{}]).isEmpty, isTrue);
      expect(typeCountsFromKinds([{'kinds': 'x'}]).isEmpty, isTrue);
    });

    test('类型筛选菜单仍用同一出口（没有第二份分档）', () {
      expect(src.contains('typeCountsFromKinds(listOf(j[\'authors\'])'), isTrue);
      // 全文件只允许一处 kinds 分档实现：`typeCountsFromKinds` 自身。
      final hits = RegExp(r"key\.startsWith\('v:'\)").allMatches(src).length;
      expect(hits, 0, reason: '本文件不得再出现针对 kinds 前缀的第二套分档');
    });
  });
}
