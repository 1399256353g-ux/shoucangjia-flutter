// 0.9.458 契约：作者页 / 删除监测页的筛选词条读数必须走 formatCount。
//
// 缺口：同一排词条里出现两种数字写法。
//   - 作者页来源筛选写「全部库 1.2万」（formatCount），隔壁「全部媒体库 12345」、
//     「全部 12345」、「@目录 12345」写的是原始数字；
//   - 删除监测页头行「共 3000 条」与上方「全部媒体库 3000」同一屏并列。
// 同一个量在两处显示成两个数，用户会以为统计不一致；上游 `count_label.dart`
// 早已把 formatCount 定为计数文案的唯一出口（`unit_library.dart` re-export），
// 这几处是漏接。
//
// 断言手段：读源码（不启页面，页面要网络），与既有计数契约同一做法。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

String _lib(String rel) => File(rel).readAsStringSync();

void main() {
  group('formatCount 本身仍是唯一单位出口', () {
    test('万/亿档按截断走，且不会溢出', () {
      expect(formatCount(0), '0');
      expect(formatCount(-5), '0');
      expect(formatCount(999), '999');
      expect(formatCount(12345), '1.2万');
      expect(formatCount(999949), '99.9万', reason: '截断，不得跨成 100万');
      expect(formatCount(123456789), '1.2亿');
    });
  });

  group('作者页筛选词条：六处读数全走 formatCount', () {
    late String src;

    setUpAll(() {
      src = _lib('lib/main.dart');
    });

    test('不再出现裸 works.length 词条', () {
      for (final raw in [
        r"'全部媒体库 ${works.length}'",
        r"'全部文件夹 ${works.length}'",
        r"'全部 ${works.length}'",
      ]) {
        expect(src.contains(raw), isFalse,
            reason: '作者页词条必须走 formatCount：$raw');
      }
    });

    test('三处「全部 …」词条都带 formatCount', () {
      for (final ok in [
        r"'全部媒体库 ${formatCount(works.length)}'",
        r"'全部文件夹 ${formatCount(works.length)}'",
        r"'全部 ${formatCount(works.length)}'",
      ]) {
        expect(src.contains(ok), isTrue, reason: '缺少：$ok');
      }
    });

    test('分组词条（媒体库 / 来源库 / 目录）的计数也同单位', () {
      // 顶级单元库与来源库两个 for 循环里的 `${…value}` 计数。
      expect(src.contains(r"'${_topLabel(o.key)} ${formatCount(o.value)}'"),
          isTrue);
      expect(src.contains(r"'${libLabel(o.key)} ${formatCount(o.value)}'"),
          isTrue);
      // 目录词条的唯一出口 `_dirLabel`：两个分档都读同一个 n。
      final i = src.indexOf('String _dirLabel(');
      expect(i, greaterThan(0));
      final window = src.substring(i, i + 420);
      expect(window.contains('formatCount(count)'), isTrue,
          reason: '目录词条读数必须走 formatCount');
      expect(window.contains(r'${o.authorDir} $n'), isTrue);
      expect(window.contains(r'$count'), isFalse,
          reason: '不再把原始 count 直接拼进文案');
    });

    test('类型菜单读数同样走 formatCount', () {
      expect(src.contains(r"'${workFilterLabel(type)} '"), isTrue);
      expect(src.contains(r"'${formatCount(typeCounts[type] ?? 0)}'"), isTrue);
    });

    test('批量操作条的「已选 N / 共 N 个」同单位', () {
      expect(src.contains(r"'已选 ${formatCount(selectedWorks.length)}'"),
          isTrue);
      expect(src.contains(r"'共 ${formatCount(_visibleIds.length)} 个'"),
          isTrue);
      expect(src.contains(r"'已选 ${selectedWorks.length}'"), isFalse);
      expect(src.contains(r"'共 ${_visibleIds.length} 个'"), isFalse);
    });
  });

  group('删除监测页：头行与媒体库词条同一读数', () {
    test('两处都走 formatCount', () {
      final src = _lib('lib/main.dart');
      expect(src.contains(r"'共 ${formatCount(scopeItems.length)} 条'"),
          isTrue);
      expect(src.contains(r"'全部媒体库 ${formatCount(scopeItems.length)}'"),
          isTrue);
      expect(src.contains(r'（服务端共 ${formatCount(report.total)}）'), isTrue);
      expect(src.contains(r"'共 ${scopeItems.length} 条'"), isFalse);
      expect(src.contains(r'（服务端共 ${report.total}）'), isFalse);
    });
  });
}
