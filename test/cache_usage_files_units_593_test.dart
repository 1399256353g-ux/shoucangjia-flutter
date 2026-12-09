// 第二百九十三批（L14 补）：设置 → 缓存页「当前占用」的文件数走计数唯一出口。
//
// 缺口：`lib/cache_settings.dart` 的「当前占用」副标题写
//   `${usage.human} · ${usage.files} 个文件 · 上限 ${DiziCache.maxMb} MB`
// 其中 `usage.human` 早已走 `formatBytes`、`DiziCache.maxMb` 是枚举上限，
// 唯独 `usage.files` 仍是裸插值。封面缓存文件数只增不减，跑几个月就是六位以上：
// 同一行里 `9.8 MB · 123456 个文件` 与诊断页缩图缓存（`12.3万 张`，走
// `formatCount`）两种写法，而这一行的文件数与诊断页是同一量纲。
//
// 修法：把 `${usage.files}` 改为 `${formatCount(usage.files)}`，并 import
// `count_label.dart`。分隔符/文案结构/字号/颜色/等宽字形全部不动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('缓存页文件数：走计数唯一出口 formatCount', () {
    final src = codeOf('lib/cache_settings.dart');

    String aroundUsage() {
      final hit = src.indexOf('个文件');
      expect(hit, greaterThan(0), reason: '「当前占用」的文案入口变了，测试需同步更新');
      final from = (hit - 260).clamp(0, src.length);
      return src.substring(from, (hit + 260).clamp(0, src.length));
    }

    test('文件数入口已带 formatCount', () {
      expect(aroundUsage().contains('formatCount(usage.files)'), isTrue,
          reason: '文件数仍裸插值（六位以上会铺开原文，与诊断页两种口径）');
    });

    test('裸插值不得复活', () {
      expect(src.contains(r'${usage.files}'), isFalse,
          reason: '`\${usage.files}` 裸插值又出现了');
    });

    test('占用与上限入口原样保留（只改文件数一处）', () {
      final s = aroundUsage();
      expect(s.contains('usage.human'), isTrue, reason: '占用入口丢了');
      expect(s.contains('DiziCache.maxMb'), isTrue, reason: '上限入口丢了');
      expect(s.contains(' · '), isTrue, reason: '分隔符被改动了');
    });

    test('import 存在，且仍走等宽字形出口', () {
      expect(src.contains("import 'count_label.dart';"), isTrue);
      expect(aroundUsage().contains('withTabularNumerals('), isTrue,
          reason: '该行原有的等宽数字出口被去掉了');
    });

    test('formatCount 对大数会缩写（口径可核）', () {
      expect(formatCount(123456), '12.3万');
      expect(formatCount(999), '999');
      expect(formatCount(-1), '0');
    });
  });
}
