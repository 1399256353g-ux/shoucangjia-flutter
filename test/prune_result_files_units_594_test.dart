// 第二百九十四批（L14 补 2）：缩图缓存「清理结果」文件数走计数唯一出口。
//
// 缺口：`lib/resize_cache_api.dart` 的 `pruneResizeCache` 返回给 toast 的两句：
//   `可清理 $deleted 个文件，释放 …` / `已清理 $deleted 个文件，释放 …`
// `deleted` 是服务端按上限一次性清掉的文件数，缓存只增不减，跑久了就是六位
// 以上；同一句里的字节早已走 `bytesText`（`formatBytes`），同一张诊断卡片的
// 「图片缓存 N 张」与 `countersText` 也早已走 `formatCount`。于是弹出来的
// toast 写「已清理 1234567 个文件」，相邻处写「图片缓存 1.2k 张」——同一量纲
// 两种写法。服务端出错把 `deleted` 写成 `-1` 时，旧写法会读成
// 「已清理 -1 个文件」。
//
// 修法：两处 `${deleted}` 改为 `${formatCount(deleted)}`；文案结构、逗号、
// 「释放/现占用」与字节出口一字未动（`count_label.dart` 已 import）。
//
// 只断言源码事实与纯函数结果（不启页面、不截图、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/count_label.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('缩图缓存清理结果：文件数走 formatCount', () {
    final src = codeOf('lib/resize_cache_api.dart');

    test('两处「N 个文件」都已带 formatCount', () {
      final hits = RegExp(r'formatCount\(deleted\)\}\s*个文件').allMatches(src);
      expect(hits.length, 2,
          reason: 'dry-run 与真实清理各一处，必须都走 formatCount');
    });

    test(r'裸插值 $deleted 不得复活', () {
      expect(src.contains(r'$deleted 个文件'), isFalse,
          reason: r'`$deleted 个文件` 裸插值又出现了（六位以上会铺开原文）');
    });

    test('字节出口与文案结构原样保留', () {
      final dry = src.indexOf('可清理 ');
      final done = src.indexOf('已清理 ');
      expect(dry, greaterThan(0), reason: 'dry-run 文案入口变了');
      expect(done, greaterThan(0), reason: '真实清理文案入口变了');
      expect(src.contains(r'，释放 ${ResizeCacheStats.bytesText(freed)}'), isTrue,
          reason: '释放字节的出口被改了');
      expect(src.contains(r'，现占用 ${ResizeCacheStats.bytesText(after)}'), isTrue,
          reason: '清理后占用的出口被改了');
    });

    test('formatCount 对负值与六位数的口径可核（本处依赖它）', () {
      expect(formatCount(-1), '0', reason: '坏值不得读成「-1 个文件」');
      expect(formatCount(1234567), '123.4万');
      expect(formatCount(17), '17');
    });
  });
}
