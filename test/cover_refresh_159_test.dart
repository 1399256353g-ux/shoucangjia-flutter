// 第一百五十九批（0.9.424）：手动设置封面在卡片上不生效。
//
// 现象是「上传成功、界面没变」。根因不是上传，是**卡片读的那份数据没作废**：
// 卡片封面 URL 由库树快照里的 coverVersion/coverExt 拼接，上传成功后
// `uploadCoverFromPicker` 只发了一个 revision 计数，首页随即 `load()`，
// 但 `load()` 命中的正是那份过期快照 → URL 一字不变 → 图片缓存原样命中。
//
// 契约（本条只管刷新链路，不测网络、不截图）：
//  1. `uploadCoverFromPicker` 在 `r.ok` 分支里必须同时作废图片缓存与库元数据，
//     不能只 bump revision；
//  2. 作废动作必须发生在 bump 之前（先让数据变旧，再通知重建）；
//  3. `LibMeta.invalidate(lib)` 对该库调用不抛。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/main.dart';

String _readMain() => File('lib/main.dart').readAsStringSync();

String _uploadFnBody(String src) {
  final start = src.indexOf('Future<CoverUploadResult> uploadCoverFromPicker(');
  expect(start, greaterThan(0), reason: '找不到 uploadCoverFromPicker');
  final end = src.indexOf('\n}\n', start);
  expect(end, greaterThan(start));
  return src.substring(start, end);
}

void main() {
  test('契约1+2：上传成功先作废图片缓存与库元数据，再 bump revision', () {
    final body = _uploadFnBody(_readMain());
    final evict = body.indexOf('DiziCache.evictLib(libId)');
    final invalidate = body.indexOf('LibMeta.invalidate(libId)');
    final bump = body.indexOf('coverRevision.value++');
    expect(evict, greaterThan(0), reason: 'r.ok 分支没有作废图片缓存');
    expect(invalidate, greaterThan(0), reason: 'r.ok 分支没有作废库元数据');
    expect(bump, greaterThan(0));
    expect(evict, lessThan(bump), reason: '先通知重建再作废，重建会读到旧数据');
    expect(invalidate, lessThan(bump), reason: '同上');
  });

  test('契约3：LibMeta.invalidate(lib) 可调用且不抛', () {
    LibMeta.invalidate('lib-cover-refresh-159');
    expect(true, isTrue);
  });
}
