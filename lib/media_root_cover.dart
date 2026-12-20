import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'cover_history.dart';
import 'cover_menu.dart';
import 'cover_upload.dart';
import 'unit_cover_store.dart';

/// 媒体库是合成根。空 unitRel 在服务端代表基础库，不能用于写根封面。
class MediaRootCover {
  MediaRootCover(this.id);
  final String id;

  String get key => UnitCoverStore.mediaKey(id);

  Future<Directory> _directory() async {
    final app = await getApplicationSupportDirectory();
    final segment = base64Url.encode(utf8.encode(id));
    return Directory('${app.path}/media-covers/$segment');
  }

  File _pointer(Directory dir) => File('${dir.path}/current');
  File _image(Directory dir, String version) => File('${dir.path}/$version.img');

  Future<void> load() async {
    if (UnitCoverStore.rawOf(key) != null) return;
    final dir = await _directory();
    final pointer = _pointer(dir);
    if (!await pointer.exists()) return;
    final version = await pointer.readAsString();
    if (int.tryParse(version) == null) return;
    final image = _image(dir, version);
    if (await image.exists() && UnitCoverStore.rawOf(key) == null) {
      UnitCoverStore.set(key, image.path);
    }
  }

  Future<List<String>> _versions(Directory dir) async {
    if (!await dir.exists()) return [];
    final files = await dir.list(followLinks: false).where((f) => f is File).toList();
    final names = files.map((f) => f.uri.pathSegments.last)
        .where((s) => RegExp(r'^\d+\.img$').hasMatch(s))
        .map((s) => s.split('.').first).toList();
    return names..sort((a, b) => b.compareTo(a));
  }

  Future<CoverActionResult> _select(String version, {bool clear = false}) async {
    try {
      final dir = await _directory();
      await dir.create(recursive: true);
      final image = _image(dir, version);
      if (version.isNotEmpty && !await image.exists()) {
        return const CoverActionResult(false, '本机封面已不存在');
      }
      final temp = File('${dir.path}/current.tmp');
      await temp.writeAsString(version, flush: true);
      await temp.rename(_pointer(dir).path);
      final path = version.isEmpty ? '' : image.path;
      UnitCoverStore.set(key, path);
      if (clear) {
        for (final v in await _versions(dir)) {
          await _image(dir, v).delete();
        }
      }
      return CoverActionResult(true, '本机媒体库封面已更新', url: path);
    } on Exception {
      return const CoverActionResult(false, '无法更新本机封面，请检查存储权限和空间');
    }
  }

  Future<CoverUploadResult> _save(List<int> bytes) async {
    try {
      final dir = await _directory();
      await dir.create(recursive: true);
      final v = DateTime.now().microsecondsSinceEpoch.toString();
      await _image(dir, v).writeAsBytes(bytes, flush: true);
      final result = await _select(v);
      if (result.ok) {
        for (final old in (await _versions(dir)).skip(5)) {
          await _image(dir, old).delete();
        }
      }
      return CoverUploadResult(result.ok, result.message, url: result.url);
    } on Exception {
      return const CoverUploadResult(false, '本机封面写入或历史清理失败');
    }
  }

  CoverMenuActions get menu => CoverMenuActions(
    libId: id,
    localRoot: true,
    urlOf: (p) => p,
    pickLocal: () => pickCoverBytes(_save),
    listVersions: () async {
      final dir = await _directory();
      return CoverListResult(true, '', versions: [
        for (final v in await _versions(dir))
          CoverVersion(version: v, ext: 'png', url: _image(dir, v).path,
              current: UnitCoverStore.rawOf(key) == _image(dir, v).path),
      ]);
    },
    restore: (v) => _select(v.version),
    restoreAuto: () => _select(''),
    clearAll: () => _select('', clear: true),
  );
}
