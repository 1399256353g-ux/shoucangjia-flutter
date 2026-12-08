import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.572：作者总览「返回后静默刷新」的变更签名读错了键空间。
///
/// 背景：行键自 0.9.505 起是 `scopedKey(单元库id, uid | name:名字)`
/// （`lib/node_key.dart`），而 `/api/author_stats.json` 的 `authors` 是以
/// **作者名**为键下发的（见 `lib/library_rank.dart` 的 `statsAuthors` 注释：
/// 「从一份 author_stats 响应中取出 authors 映射」）。
///
/// 缺陷：`_dataSignature` 里取统计用的是 `stMap[e.key]`——拿带单元库后缀的
/// 行键去查按名字下发的表，**永远查不到**。后果不是「少一段签名」，而是
/// 签名对统计完全不敏感：从作者页看完（播放/水滴涨了）返回，`load(quiet:true)`
/// 算出与上次一模一样的签名 → 判定「数据没变」直接 return，卡片上的播放数
/// 与等级词条保持旧值。用户看到的是「播放了但总览的数字不动」。
///
/// 正确口径：签名里取统计必须与渲染用的 `_s(name)` 同一条（`stats[名字]`），
/// 名字走行自带的 `_name`（本批刚构建的值，不能用 `_rowNames`——那要等
/// `setState` 才换新）。
void main() {
  group('_dataSignature 的统计取值必须按作者名', () {
    final src = File('lib/main.dart').readAsStringSync();

    /// 去掉 `//` 注释行与行尾注释：本函数的注释里**特意写了**旧写法
    /// `stMap[e.key]` 作说明，按纯文本 contains 会把注释当代码。
    String codeOnly(String text) => text
        .split('\n')
        .map((l) {
          final i = l.indexOf('//');
          return i < 0 ? l : l.substring(0, i);
        })
        .join('\n');

    String signatureBody() {
      const start = 'String _dataSignature(';
      final a = src.indexOf(start);
      expect(a, greaterThan(0), reason: '找不到 _dataSignature');
      final b = src.indexOf('\n  }', a);
      expect(b, greaterThan(a), reason: '_dataSignature 函数体结尾没找到');
      return codeOnly(src.substring(a, b));
    }

    test('不再拿带单元库后缀的行键直接查统计表', () {
      final body = signatureBody();
      expect(body.contains('stMap[e.key]'), isFalse,
          reason: '行键是 scopedKey(单元库, …)，统计表按名字下发——两个键空间不相交，'
              '这行恒为 null，静默刷新永远判「没变」');
    });

    test('统计按行自带的作者名取值', () {
      final body = signatureBody();
      expect(body.contains("stMap['\${e.value['_name'] ?? e.key}']"), isTrue,
          reason: '签名里的名字必须与本批构建行时写入的 `_name` 同源');
      expect(body.contains('stMap[_nameOf(e)]'), isFalse,
          reason: '_rowNames 在 setState 里才换新；签名在 setState 之前算，'
              '用它会读到上一批的名字');
    });

    test('四项统计读数仍在（p / v / dr / lv），签名没被简化掉', () {
      final body = signatureBody();
      for (final k in ['p', 'v', 'dr', 'lv']) {
        expect(body.contains("s['$k']"), isTrue, reason: '统计字段 $k 不能漏');
      }
    });

    test('渲染侧 _s 仍按名字查同一张表（两侧口径一致的前提）', () {
      final a = src.indexOf('Map<String, dynamic> _s(String name) =>');
      expect(a, greaterThan(0), reason: '找不到 _s');
      // 函数体跨两行（`=>` 换行接 `mapOrNull(stats[名字])`），取到语句结尾。
      final body = codeOnly(src.substring(a, src.indexOf(';', a)));
      expect(body.contains('stats[name]'), isTrue,
          reason: '签名与渲染必须查同一个键，否则「签名说没变」与「卡片显示什么」'
              '来自两份不同的数据');
    });
  });
}
