// 第二百四十八批（owner 2026-12-07 需求 2-5）：缓存设置页去掉「固定 E 盘」文案。
//
// 缺口：`lib/cache_settings.dart` 页头说明写的是
//   「…Windows 固定落 E 盘，不会写 C 盘。」
// 缓存位置真正的来源是 `DiziCache.rootDir`（`cover_cache.dart` 里 Windows 走
// `kWindowsCacheDir`，其它平台临时目录），而同一份需求清单的 2-6 就是「缓存
// 目录支持自定义位置」。说明文案一旦写死盘符，用户改过目录后这句话立刻变成
// 错的——页面在替实现做一个它并不保证的承诺。
//
// 修法：文案改指页面内已有的事实来源（下方「缓存目录」那一行显示
// `DiziCache.rootDir` 的实际值），不再提任何具体盘符。
//
// 只断言源码事实（不截图、不启页面）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('缓存页说明：不写死盘符，指向真实缓存目录', () {
    final src = codeOf('lib/cache_settings.dart');

    String hintBlock() {
      final hit = src.indexOf('封面与缩略图缓存');
      expect(hit, greaterThan(0), reason: '缓存页说明文案入口变了，测试需同步更新');
      return src.substring((hit - 400).clamp(0, src.length),
          (hit + 400).clamp(0, src.length));
    }

    test('不再出现「固定落 E 盘 / 不会写 C 盘」这类写死盘符的承诺', () {
      final s = hintBlock();
      expect(s.contains('E 盘'), isFalse, reason: '「固定落 E 盘」文案还在');
      expect(s.contains('C 盘'), isFalse, reason: '「不会写 C 盘」文案还在');
    });

    test('说明仍指向缓存目录那一行的实际值', () {
      final s = hintBlock();
      expect(s.contains('「缓存目录」'), isTrue,
          reason: '说明没有指向页面上的缓存目录一行，读者无从核对');
      // 下方那一行必须仍是 rootDir 的实际值，否则说明指向了一个空壳。
      expect(src.contains('DiziCache.rootDir'), isTrue,
          reason: '「缓存目录」不再显示 DiziCache.rootDir');
    });

    test('说明的样式与位置原样（kHintTextStyle，页头第一段）', () {
      final s = hintBlock();
      expect(s.contains('kHintTextStyle'), isTrue, reason: '说明字号/颜色被改动');
    });
  });
}
