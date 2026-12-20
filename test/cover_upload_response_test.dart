import 'dart:convert';

import 'package:http/testing.dart';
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

  test('上传版本尚未生效时按所属单元库切换并回读当前指针', () async {
    const path = '/media/1/_cover/v2.png';
    var selected = false;
    var reads = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        reads++;
        expect(request.url.path, '/api/cover/versions');
        expect(request.url.queryParameters['unitRel'], '2');
        return http.Response(jsonEncode({'versions': [
          {'v': 'v1', 'u': '/media/1/_cover/v1.jpg', 'current': !selected},
          {'v': 'v2', 'u': path, 'e': 'png', 'current': selected},
        ]}), 200);
      }
      expect(request.url.path, '/api/cover/restore');
      expect(jsonDecode(request.body), {
        'lib': '1', 'unitRel': '2', 'v': 'v2', 'e': 'png',
      });
      selected = true;
      return http.Response('{"ok":true}', 200);
    });
    final result = await confirmUploadedCover(
        const CoverUploadResult(true, '', url: path),
        upload: Uri.parse('https://example.invalid/api/cover/upload?lib=1'),
        headers: const {}, libId: '1', unitRel: '2', client: client);
    expect(result.ok, isTrue);
    expect(selected, isTrue);
    expect(reads, 2);
  });
}
