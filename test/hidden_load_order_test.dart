import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/hidden_works.dart';
import 'package:shoucangjia/pref_keys.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('首次读取与隐藏并发时保留旧记录，按库恢复不影响其它库', () async {
    SharedPreferences.setMockInitialValues({
      kHiddenWorksPrefsKey: <String>['1/1'],
    });
    await Future.wait([ensureHiddenWorksLoaded(), hideWork(lib: '2', id: '1')]);
    expect(hiddenWorks.value, {'1/1', '2/1'});
    final selected = toggleAllHidden({}, ['1/1'], select: true);
    expect(await restoreHiddenWorks(selected), 1);
    expect(hiddenWorks.value, {'2/1'});
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(kHiddenWorksPrefsKey), ['2/1']);
  });
}
