// 第一百五十九批（0.9.424）：手动设置封面在卡片上不生效。
//
// 现象是「上传成功、界面没变」。根因不是上传，是**卡片读的那份数据没作废**：
// 卡片封面 URL 由库树快照里的 coverVersion/coverExt 拼接，上传成功后
// `uploadCoverFromPicker` 只发了一个 revision 计数，首页随即 `load()`，
// 但 `load()` 命中的正是那份过期快照 → URL 一字不变 → 图片缓存原样命中。
//
// 第二层：即便快照重拉了，同名文件 URL 仍然相同，Flutter 图片缓存照样命中。
// 所以封面地址统一过 `withCoverRev`（把 coverRevision 拼成 `cr` 查询串）。
//
// 契约（只管刷新链路，不测网络、不截图）：
//  1. `uploadCoverFromPicker` 成功分支必须同时作废图片缓存与库元数据，
//     不能只 bump revision；
//  2. 作废必须发生在 bump 之前（先让数据变旧，再通知重建）；
//  3. 封面地址必须带 revision 查询串，revision 变化即地址变化；
//  4. `LibMeta.invalidate(lib)` 可调用且不抛。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/cover_revision.dart';
import 'package:shoucangjia/main.dart';

String _readMain() => File('lib/main.dart').readAsStringSync();

/// 取 `uploadCoverFromPicker` 的函数体文本。
///
/// 必须先把换行归一：Windows CI 上检出的是 CRLF，`indexOf('\n}\n')` 找不到
/// 终止行（实际是 `\r\n}\r\n`），截取结果是空串——于是下面每一条
/// `indexOf` 都返回 -1，失败信息看起来像「成功分支没作废缓存」，
/// 与真实代码毫无关系。这类「测试自身平台相关」的失败最费时间。
String _uploadFnBody(String raw) {
  final src = raw.replaceAll('\r\n', '\n');
  final start = src.indexOf('Future<CoverUploadResult> uploadCoverFromPicker(');
  expect(start, greaterThan(0), reason: '找不到 uploadCoverFromPicker');
  final end = src.indexOf('\n}\n', start);
  expect(end, greaterThan(start), reason: '找不到函数结尾');
  return src.substring(start, end);
}

void main() {
  test('契约1+2：上传成功先作废图片缓存与库元数据，再 bump revision', () {
    final body = _uploadFnBody(_readMain());
    final evict = body.indexOf('DiziCache.evictLib(libId)');
    final invalidate = body.indexOf('LibMeta.invalidate(libId)');
    final bump = body.indexOf('coverRevision.value++');
    expect(evict, greaterThan(0), reason: '成功分支没有作废图片缓存');
    expect(invalidate, greaterThan(0), reason: '成功分支没有作废库元数据');
    expect(bump, greaterThan(0));
    expect(evict, lessThan(bump), reason: '先通知重建再作废，重建会读到旧数据');
    expect(invalidate, lessThan(bump), reason: '同上');
  });

  test('契约3：封面地址带 revision 查询串', () {
    final before = coverRevision.value;
    final base = 'http://h/api/media?p=a.jpg';
    // 不假设全局初值：别的用例可能已经把它推高（CI 上实测到过 -1）。
    // 先归零验证「未改过时不加参数」，再设确定正值验证地址确实带 cr。
    coverRevision.value = 0;
    expect(withCoverRev(base), base, reason: 'revision 为 0 时不加参数');
    expect(withCoverRev(''), '');
    coverRevision.value = 7;
    final bumped = withCoverRev(base);
    expect(bumped, isNot(base));
    expect(bumped.contains('cr=7'), isTrue);
    expect(bumped.contains('p=a.jpg'), isTrue, reason: '原有参数不能丢');
    coverRevision.value = before;
  });

  test('契约4：LibMeta.invalidate(lib) 可调用且不抛', () {
    LibMeta.invalidate('lib-cover-refresh-159');
    expect(true, isTrue);
  });
}
