import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/app_update.dart';

void main() {
  const base = 'https://example.org/app///';
  final failure = throwsA(isA<UpdateFailure>());

  test('版本逐段比较，缺少构建号按零处理', () {
    expect(compareVersions('1.10.0', '1.9.9+999'), greaterThan(0));
    expect(compareVersions('1.0.5+675', '1.0.5+676'), lessThan(0));
    expect(compareVersions('1.0.6', '1.0.5+675'), greaterThan(0));
    expect(compareVersions('1.0.6', '1.0.6+0'), 0);
    expect(() => compareVersions('1.0.x', '1.0.0'), failure);
  });

  test('基址、根路径和绝对地址', () {
    expect(updateUrl(base, 'win/version.json').path, '/app/win/version.json');
    expect(updateUrl(base, '/win/a.zip').path, '/win/a.zip');
    expect(updateUrl(base, 'http://example.net/a.apk').host, 'example.net');
    expect(() => updateUrl(base, 'file:///a'), failure);
    expect(() => updateUrl('', '/win/a'), failure);
  });

  test('读取指定平台，校验清单和下载大小', () {
    AppRelease parse(String data) => AppRelease.parse(data, base, 'windows');
    final release = parse('{"version":"1.0.6+676","notes":"说明",'
        '"windows":{"url":"win/a.zip","size":123}}');
    expect(release.notes, '说明');
    expect(release.url.path, '/app/win/a.zip');
    expect(release.size, 123);
    expect(parse('{"version":"1.0.6","windows":{"url":"/x"}}').size, isNull);
    expect(() => parse('{'), failure);
    expect(() => parse('{"version":"1.0.6"}'), failure);
    expect(() => parse('{"version":"1.0.6","windows":{"url":"/x","size":0}}'),
        failure);
    verifyUpdateSize(123, release.size);
    expect(() => verifyUpdateSize(122, release.size), failure);
    expect(() => verifyUpdateSize(0, null), failure);
  });
}
