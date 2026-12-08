/// 契约：同步日志的「保留天数」读取侧与写入侧同一条区间（1..90）。
///
/// 缺口原状：`parseSyncLog` 直接 `intOf(raw['keptDays'], 7)`，不设区间；
/// 而写设置的 `parseKeepDays` 明确 `clamp(1, 90)`。同一个字段两条口径，
/// 服务端下发 365 / 0 / int 上限时：
///  - 页头写「保留 365 天」（服务端根本不支持这个值）；
///  - `sync_log_panel._editKeepDays` 把它当 `Slider(value: days, min: 1,
///    max: 90)` 的 value → `Slider` 断言失败，点「设置保留天数」崩在 build。
///
/// 本测试只断言「读日志得到的 keptDays 一定落在 1..90」，不涉及任何 UI。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/sync_ledger.dart';

void main() {
  SyncLog parse(Map<String, dynamic> extra) => parseSyncLog(<String, dynamic>{
        'runs': <dynamic>[],
        ...extra,
      });

  test('服务端保留天数超出上限时夹到 90（Slider 的 max）', () {
    expect(parse({'keptDays': 365}).keptDays, 90);
  });

  test('坏值 int 上限不会原样穿透', () {
    final log = parse({'keptDays': 9223372036854775807});
    expect(log.keptDays, 90);
    expect(log.keptDays, lessThanOrEqualTo(90));
  });

  test('0 / 负数夹到下界 1，不写出「保留 0 天」', () {
    expect(parse({'keptDays': 0}).keptDays, 1);
    expect(parse({'keptDays': -7}).keptDays, 1);
  });

  test('区间内原值保留（7 / 1 / 90）', () {
    expect(parse({'keptDays': 7}).keptDays, 7);
    expect(parse({'keptDays': 1}).keptDays, 1);
    expect(parse({'keptDays': 90}).keptDays, 90);
  });

  test('缺字段回落 7，与 parseKeepDays 的默认值一致', () {
    expect(parse(const {}).keptDays, 7);
    expect(parse({'keptDays': null}).keptDays, 7);
    expect(parse({'keptDays': 'abc'}).keptDays, 7);
  });

  test('数字字符串照常解析（服务端偶尔发字符串）', () {
    expect(parse({'keptDays': '30'}).keptDays, 30);
  });

  test('读日志与读设置两条路对同一份配置给出同一个答案', () {
    for (final v in <dynamic>[0, 1, 7, 90, 365, 100000, -3]) {
      final fromLog = parse({'keptDays': v}).keptDays;
      final fromSettings =
          parseKeepDays(<String, dynamic>{'keepDays': v});
      expect(fromLog, fromSettings, reason: 'keptDays=$v 两处口径不一致');
    }
  });
}
