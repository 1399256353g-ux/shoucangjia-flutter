/// 第 263 批契约：基础库作品分页不能因为 `total` 不可信就停死。
///
/// 旧判据 `works.length >= total`：`total = intOf(j['total'])`，服务端漏给 /
/// 给 0 / 给负数时得到 0，条件恒真 → 第一次滚动就 return，几百上千件的库只剩第一页，
/// 底部读数还写「共 60 件」，静默截断。
///
/// 新判据只有一条路径（[worksPageHasMore]）：
///  - 上一批没装满一页 → 到底了（以实际下发为准，避免空批次无限翻页）；
///  - 装满一页 → 总数未知（<=0）或还没拉够 → 继续。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib_page.dart' show worksPageHasMore;

String _src() => File('lib/basic_lib_page.dart').readAsStringSync();

void main() {
  group('worksPageHasMore：total 不可信时仍能继续翻页', () {
    test('total 缺失（0）+ 装满一页 → 继续', () {
      expect(
          worksPageHasMore(loaded: 60, total: 0, lastBatch: 60, pageSize: 60),
          isTrue);
    });

    test('total 负数 + 装满一页 → 继续', () {
      expect(
          worksPageHasMore(loaded: 120, total: -1, lastBatch: 60, pageSize: 60),
          isTrue);
    });

    test('总数已知且未拉够 → 继续', () {
      expect(
          worksPageHasMore(
              loaded: 120, total: 300, lastBatch: 60, pageSize: 60),
          isTrue);
    });

    test('总数已知且已拉够 → 停', () {
      expect(
          worksPageHasMore(
              loaded: 300, total: 300, lastBatch: 60, pageSize: 60),
          isFalse);
    });

    test('服务端多报总数但上一批已不满一页 → 停（不无限翻空批次）', () {
      expect(
          worksPageHasMore(
              loaded: 120, total: 9999, lastBatch: 37, pageSize: 60),
          isFalse);
    });

    test('还没拉过（lastBatch 0）→ 停', () {
      expect(worksPageHasMore(loaded: 0, total: 0, lastBatch: 0, pageSize: 60),
          isFalse);
    });
  });

  group('调用点：判据只有一处', () {
    test('旧写法 `works.length >= total` 已从代码里消失', () {
      final code = _src()
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('///'))
          .join('\n');
      expect(code.contains('works.length >= total'), isFalse,
          reason: 'total 不可信时该条件恒真，会把几百上千件的库截断在第一页');
    });

    test('翻页守门走 worksPageHasMore，并传入上一批条数', () {
      final s = _src();
      expect(s.contains('worksPageHasMore('), isTrue);
      expect(s.contains('lastBatch: _lastBatch'), isTrue);
      expect(s.contains('_lastBatch = batch.length;'), isTrue,
          reason: '每次响应都要记下本批实际条数');
    });

    test('重置不再在请求前清空上一批条数（改由成功响应整批替换）', () {
      // 第 624 批：`reset` 分支原来先 `works = [] / total = 0 / _lastBatch = 0`
      // 再发请求，失败时整页只剩「读取失败」。现在改为成功后整批替换，
      // `_lastBatch = batch.length` 在成功分支里照旧写回，判定口径不变。
      final s = _src();
      expect(
          s.contains(
              '      works = [];\n      total = 0;\n      _lastBatch = 0;'),
          isFalse,
          reason: '请求前清空会让一次网络抖动把整页读数顶掉');
      expect(s.contains('_lastBatch = batch.length;'), isTrue,
          reason: '重置后仍必须记下本批实际条数，避免带着旧批次长度判断到底');
    });
  });
}
