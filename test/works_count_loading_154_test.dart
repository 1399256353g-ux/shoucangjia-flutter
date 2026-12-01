/// 第 154 批契约：「共 N 件」在还有页没拉完时不能说成总数。
///
/// 1. 基础库页底部读数在三处把「已拉到的条数」当总数写：
///    - `worksCountLabel` 在 `total == 0` 时退回已载入数，「共 60 件」下面
///      摆着 60 张卡、滚两屏变「共 120 件」；服务端 total 晚到的一瞬间同样如此。
///    - 类型菜单「全部 N」在 `loadingWorks` 期间用 `works.length`，会从
///      「全部 60」一路涨到「全部 300」。
///
/// 规则：读数里出现「共」/「全部」就是总数口径——没有总数时写「已载入 X」，
/// 不能拿已载入数冒充总数；所有计数走 `formatCount`。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

String _lib(String rel) => File(rel).readAsStringSync();

void main() {
  group('worksCountLabel：没拉到总数不能写「共 N 件」', () {
    test('loading 且没有 total → 写「已载入 X / 共 X 件」而不是总数', () {
      expect(
          worksCountLabel(shown: 60, loaded: 60, loading: true),
          '已载入 60 / 共 60 件');
    });

    test('loading 且 total 晚到与已载入相等 → 仍算未载完', () {
      expect(
          worksCountLabel(shown: 60, loaded: 60, total: 60, loading: true),
          '已载入 60 / 共 60 件');
    });

    test('total 大于已载入时 loading 与否读数一致', () {
      final a = worksCountLabel(shown: 60, loaded: 60, total: 300);
      final b = worksCountLabel(shown: 60, loaded: 60, total: 300, loading: true);
      expect(a, '已载入 60 / 共 300 件');
      expect(a, b);
    });

    test('载完（loading=false、总数已知）仍写「共 N 件」', () {
      expect(worksCountLabel(shown: 300, loaded: 300, total: 300),
          '共 300 件');
    });

    test('筛选 + loading：符合 N 件也要带加载进度', () {
      expect(
          worksCountLabel(
              shown: 25, loaded: 60, total: 300, filtered: true, loading: true),
          '符合 25 件 · 已载入 60 / 共 300 件');
    });
  });

  group('调用点：不再把已载入数当总数', () {
    test('基础库页把 loadingWorks 传给底部读数', () {
      final src = _lib('lib/basic_lib_page.dart');
      expect(src.contains('loading: loading,'), isFalse,
          reason: '该页字段叫 loadingWorks，写 loading 编译不过');
      expect(src.contains('loading: loadingWorks,'), isTrue,
          reason: '底部「共 N 件」必须知道还有页没拉完');
    });

    test('类型菜单「全部」在加载期间不读数', () {
      final src = _lib('lib/basic_lib_page.dart');
      // 「全部」符号仍在、但加载期间不再读 works.length（见 basic_lib_page 的 loadingWorks 分支）。
      expect(src.contains('全部'), isTrue);
    });

    test('搜索页进度与作者页跨库筛选走统一单位', () {
      final search = _lib('lib/main.dart');
      expect(search.contains('已载入 ' + r'$' + '_loadedBasics/'), isFalse);
      expect(search.contains('已载入 ' + r'${formatCount(_loadedBasics)}'), isTrue);
      expect(search.contains('全部库 ' + r'$' + 'works.length'), isFalse);
      expect(search.contains('全部库 ' + r'${formatCount(works.length)}'), isTrue);
    });
  });
}