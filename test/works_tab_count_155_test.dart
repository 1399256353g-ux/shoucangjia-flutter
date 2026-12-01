/// 第 155 批契约：作品 tab 上的「作品 N」也不能拿已载入数冒充总数。
///
/// 第 154 批修掉的是底部行（`worksCountLabel`）；同一屏顶部的 tab 仍在写
/// `total > 0 ? total : works.length`——总数没到时 tab 显示「作品 60」（第一页），
/// 翻两屏变「作品 180」，而底部行此刻正写着「已载入 180 / 共 300 件」。
/// 同一块屏幕，两个口径。
///
/// 规则：tab 计数走 `worksCountTabLabel`——总数已知写总数，加载中写「已载入 X」，
/// 加载完没有 total 时才退回已载入数（此时它就是全量）。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

void main() {
  group('worksCountTabLabel', () {
    test('总数已知：不论载入多少都写总数', () {
      expect(
          worksCountTabLabel(total: 300, fallback: 60, loading: true), '300');
      expect(
          worksCountTabLabel(total: 300, fallback: 300, loading: false), '300');
    });

    test('总数未到且仍在加载：写「已载入 X」而不是已载入数', () {
      expect(
          worksCountTabLabel(total: 0, fallback: 60, loading: true), '已载入 60');
      expect(worksCountTabLabel(total: 0, fallback: 180, loading: true),
          '已载入 180');
    });

    test('加载完没有 total：已载入就是全量', () {
      expect(worksCountTabLabel(total: 0, fallback: 60, loading: false), '60');
    });

    test('total 比已载入数小（服务端坏数据）：取大的那个', () {
      expect(worksCountTabLabel(total: 20, fallback: 60, loading: false), '60');
    });

    test('合计与 formatCount 同口径', () {
      expect(worksCountTabLabel(total: 12345, fallback: 60, loading: false),
          formatCount(12345));
      expect(worksCountTabLabel(total: 0, fallback: 12345, loading: true),
          '已载入 ${formatCount(12345)}');
    });

    test('首次进入（尚未拉到任何一页）不写出「已载入 0」', () {
      expect(worksCountTabLabel(total: 0, fallback: 0, loading: true), '0');
    });
  });

  group('基础库页调用点', () {
    final src = File('lib/basic_lib_page.dart').readAsStringSync();

    test('作品 tab 不再自己拼 total/works.length', () {
      expect(src.contains('formatCount(total > 0 ? total : b.works)'), isFalse);
      expect(src.contains('worksCountTabLabel('), isTrue);
    });
  });
}
