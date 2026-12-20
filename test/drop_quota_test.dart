import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/drop_quota.dart';

void main() {
  test('单作品达到上限仍保留服务端余额和全站额度', () {
    final q = DropQuota.fromJson({'remaining': 2, 'dayLeft': 0, 'gWeekLeft': 6});
    expect(q.suffix, ' · 剩余 2 · 全站本周剩余 6 · 该作品今日剩余 0');
  });
  test('缺字段不猜额度，嵌套剩余数优先', () {
    expect(DropQuota.fromJson({}).suffix, isEmpty);
    expect(DropQuota.fromJson({'remaining': {'week': '2'}, 'weekLeft': 0}).week, 2);
  });
}
