import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/star_store.dart';

void main() {
  const orange = 0xfff59e0b;
  const violet = 0xff7439a5;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LibraryBadge.load();
    StarStore.instance.debugReset();
    await StarStore.instance.load();
  });

  test('词条配色六张表导出后导入到另一台设备结果一致', () async {
    await LibraryBadge.setSource('media:1', BadgeColorSource.fixedCustom);
    await LibraryBadge.setTopColor('media:1', orange);
    await LibraryBadge.setColor('node:u', violet);
    await LibraryBadge.setEmoji('media:1', '🔥');
    final exported = LibraryBadge.exportPrefs();
    expect(exported.keys.toSet(), LibraryBadge.syncPrefKeys.toSet());

    // 模拟另一台空白设备：清空本地六张表后导入服务端值。
    SharedPreferences.setMockInitialValues({});
    await LibraryBadge.load();
    expect(LibraryBadge.colorForUnit('media:1'), isNot(orange));
    await LibraryBadge.importPrefs(Map<String, dynamic>.from(exported));
    expect(LibraryBadge.colorForUnit('media:1'), orange);
    expect(LibraryBadge.colorForUnit('node:u'), violet);
    expect(LibraryBadge.emojiFor('media:1'), '🔥');
  });

  test('星标 applyRemote 覆盖本机并落盘', () async {
    await StarStore.instance.applyRemote(['media:1', 'basic:lib-1']);
    expect(StarStore.instance.ordered, ['media:1', 'basic:lib-1']);
    final sp = await SharedPreferences.getInstance();
    expect(sp.getStringList(StarStore.prefKey), ['media:1', 'basic:lib-1']);
  });
}
