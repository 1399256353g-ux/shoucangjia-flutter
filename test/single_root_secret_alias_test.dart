import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/library_badge.dart';

/// 单连接旧树页面用 `secret` 查媒体库根色；设置页在 `media:<连接>` 保存。
/// 2.0.6 的旧根迁移把颜色挪到 `media:` 后，旧树页面不能回到灰色/自动色。
void main() {
  const violet = 0xff7439a5;
  const blue = 0xff124987;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LibraryBadge.migrateSingleRoot('');
    await LibraryBadge.load();
  });

  test('设置页写到 media:<连接> 后，secret 旧根读同一色与来源', () async {
    await LibraryBadge.load();
    await LibraryBadge.setSource('media:1', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('media:1', violet);
    await LibraryBadge.migrateSingleRoot('1');
    expect(LibraryBadge.colorForUnit('secret'), violet);
    expect(LibraryBadge.colorForUnit('media:1'), violet);
    expect(LibraryBadge.sourceFor('secret'), BadgeColorSource.fixedCustom);
    expect(LibraryBadge.colorForUnit('media:2'), isNot(violet));
  });

  test('多连接只有一个已配色的媒体库时，不能推断旧根归属', () async {
    await LibraryBadge.setSource('media:7', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('media:7', violet);
    expect(LibraryBadge.colorForUnit('secret'), LibraryBadge.gray);
    expect(LibraryBadge.sourceFor('secret'), BadgeColorSource.inheritTop);
  });

  test('旧根不能向所有连接广播，确认唯一连接后才共用读写键', () async {
    await LibraryBadge.setSource('secret', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('secret', violet);
    expect(LibraryBadge.colorForUnit('media:9'), isNot(violet));
    await LibraryBadge.migrateSingleRoot('9');
    await LibraryBadge.setTopColor('secret', blue);
    await LibraryBadge.load();
    expect(LibraryBadge.topCustom, {'media:9': blue});
    expect(LibraryBadge.sourceFor('media:9'), BadgeColorSource.fixedCustom);
    await LibraryBadge.setSource('secret', BadgeColorSource.inheritTop);
    await LibraryBadge.load();
    expect(LibraryBadge.hasOwnColor('media:9'), isFalse);
  });
  test('旧根 secret 保存的色经迁移后，secret 仍能读到', () async {
    await LibraryBadge.load();
    await LibraryBadge.setSource('secret', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('secret', blue);
    await LibraryBadge.migrateSingleRoot('1');
    expect(LibraryBadge.colorForUnit('media:1'), blue);
    expect(LibraryBadge.colorForUnit('secret'), blue);
  });
}
