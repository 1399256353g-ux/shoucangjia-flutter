import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/library_badge.dart';

/// 第 41 条前半「词条配色不生效」的单连接根因契约。
///
/// 单连接时 `buildUnitTree` 的树根 id 恒为 `secret`，而它**就是**媒体库
/// （`tops` 返回 `[tree]`）。`colorForUnit('secret')` 只读 `topCustom`，
/// 但 `mediaRootKeyOf('secret')` 此前不认它，`setTopColor` 于是直接返回：
/// 设置页在媒体库那行选的色一个字节都没写，卡片永远灰色。
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LibraryBadge.custom.clear();
    LibraryBadge.topCustom.clear();
    LibraryBadge.basicCustom.clear();
    LibraryBadge.applySourceJson(null);
    LibraryBadge.applySourceJson(null, basic: true);
    await LibraryBadge.load();
  });

  test('单连接媒体库（secret）自定义色能写入并立即生效', () async {
    await LibraryBadge.setTopColor('secret', 0xFF123456);
    expect(LibraryBadge.topColorFor('secret'), 0xFF123456);
    expect(LibraryBadge.colorForUnit('secret'), 0xFF123456);
    expect(LibraryBadge.hasOwnColor('secret'), isTrue);
  });

  test('清除媒体库色后回到灰色', () async {
    await LibraryBadge.setTopColor('secret', 0xFF123456);
    await LibraryBadge.setTopColor('secret', null);
    expect(LibraryBadge.colorForUnit('secret'), LibraryBadge.gray);
  });

  test('来源=自动分配时媒体库行给调色板色，不再永远灰', () async {
    await LibraryBadge.setSource('secret', BadgeColorSource.autoAssign);
    final c = LibraryBadge.colorForUnit('secret');
    expect(c, isNot(LibraryBadge.gray));
    expect(LibraryBadge.palette.contains(c), isTrue);
    await LibraryBadge.setSource('secret', BadgeColorSource.inheritTop);
    expect(LibraryBadge.colorForUnit('secret'), LibraryBadge.gray);
  });

  test('媒体库新配色覆盖旧表残留，重载与恢复默认一致', () async {
    const id = 'media:1';
    LibraryBadge.custom[id] = 0xFF112233;
    await LibraryBadge.setTopColor(id, 0xFF445566);
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit(id), 0xFF445566);
    await LibraryBadge.setSource(id, BadgeColorSource.inheritTop);
    await LibraryBadge.load();
    expect(LibraryBadge.hasOwnColor(id), isFalse);
  });

  test('非媒体库 id 不写进媒体库色表', () async {
    await LibraryBadge.setTopColor('A', 0xFFABCDEF);
    expect(LibraryBadge.topColorFor('A'), isNull);
    expect(LibraryBadge.colorForUnit('A'), isNot(0xFFABCDEF));
  });
}
