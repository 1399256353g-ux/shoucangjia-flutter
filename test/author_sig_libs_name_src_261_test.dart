import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.574：作者总览「返回后静默刷新」的签名仍然漏字段。
///
/// 背景（0.9.572 修过同一条链的一半）：`load(quiet: true)` 只在签名变了时才
/// `setState`。0.9.572 把统计的取值从行键改成作者名，修好了「播放量不涨」。
///
/// 剩下的缺口：签名只覆盖 `av` / `n` / `bio` + 四项统计，而卡片实际渲染的还有
///   - 显示名 `_name`（改名后行键仍是 单元库+uid，签名不变 → 卡片不改名）；
///   - 身份来源 `_uidSrc`（本地 uid 升成平台 uid 时名字要换色）；
///   - 来源基础库 `rowLibs`（在作者页把作者改挂到同一单元库下的另一个基础库，
///     行键与统计**都不变**，只有这一项变 → 卡片继续贴旧基础库词条）。
///
/// 这一条尤其重要：挂载改动的「最小差量」恰好就是 `libs`，所以它必须进签名，
/// 否则 `mountRevision` 触发的静默刷新在本页等于空转。
void main() {
  final src = File('lib/main.dart').readAsStringSync();

  /// 去掉整行注释与行尾注释：本函数的注释里特意写了旧写法作说明。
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

  group('_dataSignature 必须覆盖卡片渲染的每一项', () {
    test('签名接收来源基础库表并写进签名', () {
      final body = signatureBody();
      expect(body.contains('Map<String, List<String>> rowLibs'), isTrue,
          reason: '签名需要来源基础库，否则挂载改动判定为「没变」');
      expect(body.contains('rowLibs[e.key]'), isTrue,
          reason: '来源基础库必须按行键取值写进签名');
    });

    test('显示名与身份来源也在签名里', () {
      final body = signatureBody();
      expect(body.contains("e.value['_name']"), isTrue,
          reason: '改名后行键不变，只有 _name 变——不进签名就不刷新');
      expect(body.contains("e.value['_uidSrc']"), isTrue,
          reason: '本地 uid 升平台 uid 会改名色，属于可视变化');
    });

    test('调用点把当批构建的 rowLibs 传进去（不用旧表）', () {
      final code = codeOnly(src);
      expect(
          code.contains('_dataSignature(entries, stMap, rowLibs)'), isTrue,
          reason: '必须传本批刚构建的 rowLibs；传 authorLibs 会读到上一批');
    });

    test('0.9.572 的统计按名字取值没有被回退', () {
      final body = signatureBody();
      expect(body.contains('stMap[e.key]'), isFalse,
          reason: '行键是 scopedKey(单元库, …)，统计表按名字下发，两键空间不相交');
      expect(body.contains("stMap['\${e.value['_name'] ?? e.key}']"), isTrue);
    });

    test('原有四类字段仍在（没把签名简化成只剩 libs）', () {
      final body = signatureBody();
      for (final k in ["e.value['av']", "e.value['n']", "e.value['bio']"]) {
        expect(body.contains(k), isTrue, reason: '签名丢了 $k');
      }
      for (final k in ["s['p']", "s['v']", "s['dr']", "s['lv']"]) {
        expect(body.contains(k), isTrue, reason: '统计读数丢了 $k');
      }
    });
  });
}
