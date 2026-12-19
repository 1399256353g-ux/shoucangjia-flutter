import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/unit_author_groups.dart';

void main() {
  const a = AuthorGroupFile(lib: '1', authorDir: 'a');
  const b = AuthorGroupFile(lib: '2', authorDir: 'a');
  test('同名不同来源保留，父子重复卡忽略成员顺序', () {
    const first = UnitAuthorCard(name: 'a', files: [a]);
    const second = UnitAuthorCard(name: 'a', files: [b]);
    expect(first.overviewIdentity('1'), isNot(second.overviewIdentity('2')));
    const parent = UnitAuthorCard(name: 'a', files: [a, b]);
    const child = UnitAuthorCard(name: 'b', files: [b, a]);
    expect(parent.overviewIdentity('1'), child.overviewIdentity('2'));
  });

  test('改名按 uid 归并，显式拆分独立保留', () {
    const first = UnitAuthorCard(name: 'a', uid: '1');
    const renamed = UnitAuthorCard(name: 'b', uid: '1');
    const split = UnitAuthorCard(name: 'a', uid: '1', split: true, groupId: '2');
    expect(first.overviewIdentity('1'), renamed.overviewIdentity('2'));
    expect(first.overviewIdentity('1'), isNot(split.overviewIdentity('1')));
  });
}
