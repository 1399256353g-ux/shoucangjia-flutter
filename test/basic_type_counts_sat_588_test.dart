// 第二百八十八批：基础库类型计数累加走饱和加法（不回绕）。
//
// 缺口：`typeCountsFromKinds` 会把所有作者的 `kinds` 逐项相加：
//
//   out[f] = (out[f] ?? 0) + n;
//
// `kinds` 是服务端按全库聚合的普通 JSON 数字。某个作者的计数被写成
// int 上限（本项目反复遇到的坏数据/占位值形态）时，再叠加第二个作者
// 的那几件，int64 上是**静默回绕**：`9223372036854775807 + 3` 实测得
// -9223372036854775806。菜单于是显示「视频 0」，而同一屏的 tab 写着
// 「作品 276」——用户看到的是「这个库没有视频」，而其实是数据没算错、
// 只是读数变负后被 `formatCount` 按 0 处理。
//
// 同族的加法出口早已收口到 `json_num.addSat`（`libraryTotals`、
// `unit_library.works`、`AuthorGrade.score`、`deleted_monitor.total`）。
// 这里漏抄，属于同一条规则的第二份实现。
//
// 只断言纯逻辑与源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib_page.dart';
import 'package:shoucangjia/count_label.dart';
import 'package:shoucangjia/work_forms.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  const maxInt = 9223372036854775807;

  group('typeCountsFromKinds：累加不回绕', () {
    test('单条 int 上限原样保留，不变负', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': maxInt},
        },
      ]);
      expect(c[workFilterVideo], maxInt);
      expect(c[workFilterVideo]! > 0, isTrue);
    });

    test('上限 + 正常计数 → 停在上限（不是负数）', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': maxInt},
        },
        {
          'kinds': {'v:single': 3, 'p:post': 2},
        },
      ]);
      expect(c[workFilterVideo], maxInt, reason: '饱和加法停在 int 上限');
      expect(c[workFilterVideo]! > 0, isTrue);
      expect(c[workFilterPost], 2, reason: '别的类目不受影响');
    });

    test('两个 int 上限相加仍为正（旧写法得到 -2）', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'p:album': maxInt},
        },
        {
          'kinds': {'p:album': maxInt},
        },
      ]);
      expect(c[workFilterCollection]! > 0, isTrue);
      expect(c[workFilterCollection], maxInt);
    });

    test('坏值不参与，正常累加结果与饱和一致', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': 10, 'p:post': -5, 'p:single': 'abc'},
        },
        {
          'kinds': {'v:single': 7, 'p:single': 4},
        },
      ]);
      expect(c[workFilterVideo], 17);
      expect(c[workFilterPicture], 4);
      expect(c[workFilterPost], 0);
    });

    test('回绕后的读数在界面上不变负（formatCount 口径）', () {
      final c = typeCountsFromKinds([
        {
          'kinds': {'v:single': maxInt},
        },
        {
          'kinds': {'v:single': 9},
        },
      ]);
      expect(c[workFilterVideo]! >= 0, isTrue);
      expect(formatCount(c[workFilterVideo]!), isNot(contains('-')));
    });

    test('源码只用 addSat，旧的非饱和写法不得复活', () {
      final src = codeOf('lib/basic_lib_page.dart');
      expect(src.contains('addSat(out[f] ?? 0, n)'), isTrue,
          reason: '累加必须走饱和加法');
      expect(src.contains('(out[f] ?? 0) + n'), isFalse,
          reason: '旧的裸加法会让 int 上限回绕成负数');
    });
  });
}
