import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shoucangjia/cover_upload.dart';

void main() {
  CoverUploadResult parse(String body) =>
      parseCoverUpload(http.Response(body, 200), unit: true);

  test('上传同时验证业务状态和封面指针', () {
    const path = '/media/1/_cover/2.png';
    expect(parse('{"u":"$path"}').url, path);
    expect(parse('{"ok":true,"cover":{"u":"$path"}}').url, path);
    expect(parse('{"ok":false,"u":"$path"}').ok, isFalse);
    expect(parse('{"ok":true}').ok, isFalse);
    expect(parse('bad').ok, isFalse);
  });
}
