import 'dart:convert';
import 'dart:io' show Platform;

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/widgets.dart' show State;

import 'cover_admin.dart';
import 'cover_history.dart';
import 'error_text.dart';
import 'toast.dart';
import 'http_json.dart';
import 'lib_cover.dart' show coverUrlOf;
import 'api_timeout.dart';

/// C2：库卡片「本地选图上传封面」的结果。
class CoverUploadResult {
  final bool ok;
  final bool cancelled;
  final String message;

  /// owner 2026-11-23：服务端返回的新封面相对媒体路径
  /// （`/media/<lib>/_cover/<version>.<ext>`）；卡片据此立即换图。
  final String url;

  const CoverUploadResult(this.ok, this.message,
      {this.cancelled = false, this.url = ''});

  const CoverUploadResult.cancelled()
      : ok = false,
        cancelled = true,
        message = '已取消',
        url = '';
}

/// 由宿主页面注入的上传入口：负责拼 URL/鉴权，并在成功后触发封面刷新。
typedef CoverUploader = Future<CoverUploadResult> Function({
  required String libId,
  String unitRel,
});

/// 「选图上传封面 → 弹出结果」的**唯一入口**。
///
/// 第一百二十批（0.9.371）：这个方法在 `unit_library_view.dart` 里逐字写了
/// **三份**（媒体库卡片 / 单元库卡片 / 基础库卡片三个 State 各一份），三份
/// 都只写了 `showToast(this, r.message)`——成功与失败同一个底色，上传失败
/// 用户看到的是一条和「封面已更新」长得一样的灰条。
///
/// 收成一处之后 `ok` 只在这里读一次：失败红底、成功默认色，三个入口同时正确。
/// `coverUploader` 为 null 表示这个页面没有注入上传能力（只读视图），静默返回。
Future<void> pickCoverWithToast(
    State host, CoverUploader? uploader, String libId, String unitRel) async {
  if (uploader == null) return;
  final r = await uploader(libId: libId, unitRel: unitRel);
  if (!host.mounted) return;
  showToast(host, r.message, bad: !r.ok);
}

/// 与服务端 `/api/cover/upload` 保持一致的单图上限。
const int kCoverUploadMaxBytes = 12 * 1024 * 1024;

/// 只放行服务端支持的三种图片魔数（JPG/PNG/WebP）。
bool isSupportedCoverBytes(List<int> b) {
  if (b.length < 12) return false;
  if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return true;
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    return true;
  }
  final riff = String.fromCharCodes(b.sublist(0, 4)) == 'RIFF';
  final webp = String.fromCharCodes(b.sublist(8, 12)) == 'WEBP';
  return riff && webp;
}

/// 选到的图片字节为什么不能用；能用返回 null（**唯一判定口**）。
///
/// 0.9.360：这三条判定（空 / 超 12MB / 不是 JPG-PNG-WebP）此前写了三份——
/// 封面选图、封面直传，外加播放页头像选图那段内联检查。三份的文案逐字
/// 相同，所以改上限（比如 12MB → 20MB）时只会改到其中两处：头像仍然把
/// 8MB 的图拒掉，提示却写着「超过 12MB」，用户看到的数字和实际规则不一致。
///
/// 判定与文案都收到这里；调用方只负责把返回值显示出来。
String? imageBytesError(List<int> bytes) {
  if (bytes.isEmpty) return '图片为空';
  if (bytes.length > kCoverUploadMaxBytes) return '图片超过 12MB，请先压缩';
  if (!isSupportedCoverBytes(bytes)) return '只支持 JPG/PNG/WebP 图片';
  return null;
}

/// 打开选图失败时的可读文案：不把原始异常字符串暴露给用户。
String coverPickErrorText(Object e) {
  final s = '$e'.toLowerCase();
  if (s.contains('cancelled') || s.contains('canceled') || s.contains('cancel')) {
    return '已取消';
  }
  if (s.contains('denied') ||
      s.contains('permission') ||
      s.contains('not authorized')) {
    return '没有照片访问权限：请在系统设置里允许访问照片后重试';
  }
  if (s.contains('notsupported') || s.contains('unsupported')) {
    return '当前系统不支持选择图片';
  }
  return '无法打开图片选择器，请稍后重试';
}

/// 打开本地文件选择器挑一张图片，base64 POST 到 `/api/cover/upload`。
///
/// 只上传图片字节，不改作品原图与已有封面文件；`unitRel` 非空时表示
/// 该单元库的自定义封面（服务端写 unit-covers.json 指针）。
Future<CoverUploadResult> pickAndUploadCover({
  required String url,
  required Map<String, String> headers,
  required String libId,
  String unitRel = '',
}) async {
  return pickCoverBytes((bytes) => uploadCoverBytes(
      bytes: bytes, url: url, headers: headers, libId: libId, unitRel: unitRel));
}

Future<CoverUploadResult> pickCoverBytes(
    Future<CoverUploadResult> Function(List<int>) save) async {
  XFile? picked;
  try {
    // iOS：file_selector 在部分系统上打不开，改用系统照片选择器（image_picker），
    // 需要 Info.plist 的 NSPhotoLibraryUsageDescription（CI 里注入）。
    if (Platform.isIOS) {
      picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 4096,
        imageQuality: 95,
      );
    } else {
      picked = await openFile(acceptedTypeGroups: const [
        XTypeGroup(label: '图片', extensions: ['jpg', 'jpeg', 'png', 'webp']),
      ]);
    }
  } catch (e) {
    return CoverUploadResult(false, coverPickErrorText(e));
  }
  if (picked == null) return const CoverUploadResult.cancelled();

  List<int> bytes;
  try {
    bytes = await picked.readAsBytes();
  } catch (e) {
    return const CoverUploadResult(false, '读取图片失败，请重试');
  }
  final bad = imageBytesError(bytes);
  if (bad != null) return CoverUploadResult(false, bad);

  return save(bytes);
}

/// 直接用已有图片字节上传封面（播放页「设置封面」截帧/取当前图时用）。
Future<CoverUploadResult> uploadCoverBytes({
  required List<int> bytes,
  required String url,
  required Map<String, String> headers,
  required String libId,
  String unitRel = '',
}) async {
  final bad = imageBytesError(bytes);
  if (bad != null) return CoverUploadResult(false, bad);
  http.Response r;
  try {
    r = await http
        .post(
          Uri.parse(url),
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode(coverScopeBody(
            lib: libId,
            unitRel: unitRel,
            extra: <String, dynamic>{'data': base64Encode(bytes)},
          )),
        )
        // 12MB 上限的 base64 请求体：给 60s，超时后界面报「网络异常」
        // 而不是永远停在「上传中…」。
        .timeout(kTimeoutUpload);
  } catch (e) {
    return CoverUploadResult(
        false,
        '${failureLine('上传', kNetworkAbnormalText)}，请检查连接后重试');
  }
  final result = parseCoverUpload(r, unit: unitRel.isNotEmpty);
  if (!result.ok) return result;
  return confirmUploadedCover(result, upload: Uri.parse(url),
      headers: headers, libId: libId, unitRel: unitRel);
}

CoverUploadResult parseCoverUpload(http.Response r, {required bool unit}) {
  final data = jsonObjectOrEmpty(r);
  final error = apiFailureText(r.statusCode, data,
      requireOk: false, statusText: coverErrorText);
  if (error != null) return CoverUploadResult(false, failureLine('上传', error));
  final nested = coverUrlOf(data['cover']);
  final path = nested.isEmpty ? coverUrlOf(data) : nested;
  if (path.isEmpty) {
    return const CoverUploadResult(false, '服务端未返回有效封面地址，无法确认保存');
  }
  return CoverUploadResult(true, unit ? '单元库封面已更新' : '封面已更新',
      url: path);
}

/// 文件上传和当前指针是两种状态。只激活刚上传的版本，绝不猜测首条历史。
Future<CoverUploadResult> confirmUploadedCover(CoverUploadResult result, {
  required Uri upload,
  required Map<String, String> headers,
  required String libId,
  String unitRel = '',
  http.Client? client,
}) async {
  final scope = coverScopeBody(lib: libId, unitRel: unitRel);
  final versions = upload.resolve('versions').replace(queryParameters: {
    ...upload.queryParameters,
    for (final e in scope.entries) e.key: e.value.toString(),
  });
  Future<CoverListResult> read() =>
      fetchCoverVersions(url: versions, headers: headers, client: client);
  final history = await read();
  if (!history.ok) {
    return CoverUploadResult(false, '图片已上传，无法核对当前封面：${history.message}');
  }
  final matches = history.versions.where((v) => v.url == result.url);
  if (matches.isEmpty) {
    return const CoverUploadResult(false, '图片已上传，但该库历史中没有对应封面版本');
  }
  final version = matches.first;
  if (version.current) return result;
  if (history.versions.any((v) => v.current && v.at > version.at)) {
    return const CoverUploadResult(false, '该库已有更新的封面，本次未覆盖');
  }
  final selected = await restoreCoverVersion(
    url: upload.resolve('restore').replace(queryParameters: upload.queryParameters),
    headers: headers, libId: libId, unitRel: unitRel,
    version: version.version, ext: version.ext, client: client,
  );
  if (!selected.ok) return CoverUploadResult(false, selected.message);
  final updated = await read();
  if (!updated.versions.any((v) => v.current && v.url == result.url)) {
    return const CoverUploadResult(false, '已生成封面，但无法确认该库当前封面指针');
  }
  return result;
}
