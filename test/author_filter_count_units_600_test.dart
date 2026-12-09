// 第 0.9.595 批：作者筛选面板的「命中 N 项 / 共 N 项」必须走 formatCount 唯一出口。
//
// 缺口：作者总览页头早已是 `1.2万 作者 · 3.4万 作品`（formatCount），但同一批
// 作者打开筛选面板时，底部实时读数还是裸插值 `命中 12345 项`。同一个人在同一个
// 屏上看到同一个数量级两种写法，会以为两处不是同一份数据（与 0.9.583 sync_log、
// 0.9.594 deleted_monitor 同一条规则）。
//
// 只断言源码事实与纯函数行为（不截图、不启页面、不读用户数据）。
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
  group('作者筛选面板计数：走 formatCount 唯一出口', () {
    final src = codeOf('lib/author_filter_ui.dart');

    test('面板读数改用 formatCount(matched)', () {
      expect(src.contains('formatCount(matched)'), isTrue,
          reason: '命中/共 N 项没有走 formatCount 唯一出口');
      expect(src.contains(r"'命中 $matched 项'"), isFalse,
          reason: '裸插值写法还在（会写出 5 位以上原始数字）');
      expect(src.contains(r"'共 $matched 项'"), isFalse);
    });

    test('计数出口已 import', () {
      expect(src.contains("import 'count_label.dart';"), isTrue);
    });

    test('readout 仍是一处出口：命中/共 两个分支都带 formatCount', () {
      expect(RegExp(r'命中 \$\{formatCount\(matched\)\} 项').hasMatch(src), isTrue);
      expect(RegExp(r'共 \$\{formatCount\(matched\)\} 项').hasMatch(src), isTrue);
    });
  });

  group('formatCount 行为（面板读数依赖它）', () {
    test('四位数起缩写，与页头口径一致', () {
      expect(formatCount(0), '0');
      expect(formatCount(999), '999');
      expect(formatCount(12345), '1.2万');
      expect(formatCount(120000), '12万');
    });

    test('服务端坏计数 -1 不显示负数', () {
      expect(formatCount(-1), '0');
    });
  });
}
