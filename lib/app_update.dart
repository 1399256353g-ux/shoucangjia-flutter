import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_url.dart' show baseForJoin;
import 'http_json.dart' show jsonOfBytes;

class UpdateFailure implements Exception {
  const UpdateFailure(this.message);
  final String message;
}

List<int> _parts(String value) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$').firstMatch(value);
  if (match == null) throw const UpdateFailure('版本号格式不正确');
  return [
    for (var i = 1; i <= 4; i++)
      int.tryParse(match[i] ?? '0') ?? (throw const UpdateFailure('版本号超出范围')),
  ];
}

int compareVersions(String left, String right) {
  final a = _parts(left);
  final b = _parts(right);
  for (var i = 0; i < a.length; i++) {
    final order = a[i].compareTo(b[i]);
    if (order != 0) return order;
  }
  return 0;
}

Uri updateUrl(String base, String url) {
  final root = Uri.tryParse(baseForJoin(base));
  bool valid(Uri uri) =>
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty && uri.userInfo.isEmpty;
  if (root == null || !valid(root) || root.hasQuery || root.hasFragment) {
    throw const UpdateFailure('请先设置有效的服务器地址');
  }
  final ref = Uri.tryParse(url);
  if (ref == null || ref.path.isEmpty || url.trim().isEmpty ||
      (!ref.hasScheme && ref.hasAuthority)) {
    throw const UpdateFailure('更新包地址无效');
  }
  final result = root.replace(path: root.path + '/').resolveUri(ref);
  if (!valid(result)) throw const UpdateFailure('更新包地址无效');
  return result;
}

class AppRelease {
  const AppRelease(this.version, this.notes, this.url, this.size);
  final String version;
  final String notes;
  final Uri url;
  final int? size;

  static AppRelease parse(String source, String base, String platform) {
    final Object? json;
    try {
      json = jsonOfBytes(utf8.encode(source));
    } on FormatException {
      throw const UpdateFailure('更新信息不是有效的 JSON');
    }
    if (json is! Map || json['version'] is! String ||
        (json['notes'] != null && json['notes'] is! String)) {
      throw const UpdateFailure('更新信息格式不正确');
    }
    final version = json['version'] as String;
    _parts(version);
    final item = json[platform];
    if (item is! Map || item['url'] is! String) {
      throw const UpdateFailure('未提供当前平台的更新包');
    }
    final size = item['size'];
    if (size != null && (size is! int || size <= 0)) {
      throw const UpdateFailure('更新包大小无效');
    }
    return AppRelease(version, json['notes'] as String? ?? '',
        updateUrl(base, item['url'] as String), size as int?);
  }
}

typedef UpdateProgress = void Function(int received, int? total);

const _timeout = Duration(seconds: 30);

Future<T> _request<T>(Uri uri, Future<T> Function(http.StreamedResponse) read) async {
  final client = http.Client();
  try {
    final response = await client.send(http.Request('GET', uri)).timeout(_timeout);
    if (response.statusCode != 200) {
      throw UpdateFailure('服务器未提供所需文件（HTTP ' +
          response.statusCode.toString() + '）');
    }
    return await read(response);
  } finally {
    client.close();
  }
}

Future<AppRelease> checkUpdate(String base, String platform) =>
    _request(updateUrl(base, 'win/version.json'), (response) async {
      final source = await response.stream.bytesToString().timeout(_timeout);
      return AppRelease.parse(source, base, platform);
    });

void verifyUpdateSize(int actual, int? expected) {
  if (actual <= 0 || (expected != null && actual != expected)) {
    throw const UpdateFailure('更新包大小不符，请重新下载');
  }
}

Future<void> downloadUpdate(AppRelease release, File file, UpdateProgress progress) =>
    _request(release.url, (response) async {
      final length = response.contentLength;
      if (length != null) verifyUpdateSize(length, release.size);
      final total = release.size ?? length;
      var received = 0;
      final output = file.openWrite();
      try {
        await output.addStream(response.stream.timeout(_timeout).map((chunk) {
          received += chunk.length;
          if (total != null && received > total) {
            throw const UpdateFailure('更新包超过预期大小');
          }
          progress(received, total);
          return chunk;
        }));
      } finally {
        await output.close();
      }
      verifyUpdateSize(await file.length(), total);
    });
