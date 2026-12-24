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

  test('未跑 migrateSingleRoot 时，secret 也按现存唯一 media 根取色', () async {
    await LibraryBadge.setSource('media:7', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('media:7', violet);
    // 不调用 migrateSingleRoot（例如多连接配置/未走启动迁移的页面）
    expect(LibraryBadge.colorForUnit('secret'), violet);
    expect(LibraryBadge.sourceFor('secret'), BadgeColorSource.fixedCustom);
  });

  test('色表只有旧根 secret 时，media:<连接> 也读到该色', () async {
    await LibraryBadge.setSource('secret', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('secret', violet);
    expect(LibraryBadge.colorForUnit('media:9'), violet);
    expect(LibraryBadge.sourceFor('media:9'), BadgeColorSource.fixedCustom);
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
