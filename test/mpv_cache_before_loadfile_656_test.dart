/// 契约（0.9.656）：mpv 磁盘缓存属性必须在 `loadfile` 之前落定。
///
/// owner 2026-12-14：「有的视频有些时候会卡」。
/// 0.9.655 把缓存落到 E 盘后，槽位构造里仍是
/// `unawaited(_setupMpvDiskCache(player))`——`cache` / `cache-on-disk` /
/// `demuxer-cache-dir` 是异步 setProperty，而 `open()` 在另一条链路不等待它。
/// mpv 只在实际打开文件时读取这些属性，于是「先起播的那条媒体」拿不到磁盘缓存
/// （机械盘随机读 → 起始段卡），后起的预载条反而正常。
///
/// 修法不是重试或补偿定时器，而是把顺序固定下来：槽位暴露同一个 future，
/// 所有 open 路径先 await 再 loadfile。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 去掉整行注释，避免注释里提到旧写法时把契约判成通过/失败。
String _code(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  final main = _code('lib/main.dart');

  test('槽位把磁盘缓存配置暴露为可等待的 future，不再 fire-and-forget', () {
    expect(main.contains('unawaited(_setupMpvDiskCache('), isFalse,
        reason: 'open 与 setProperty 不能竞速：缓存配置必须可等待');
    expect(main.contains('mpvCacheReady = _setupMpvDiskCache(player)'), isTrue,
        reason: '槽位构造里应把配置 future 存进 mpvCacheReady');
    expect(main.contains('late final Future<void> mpvCacheReady;'), isTrue,
        reason: 'mpvCacheReady 必须是槽位的字段，open 路径才拿得到');
  });

  test('预载路径先等缓存配置再 loadfile', () {
    final preload = main.indexOf('Future<bool> _preloadInto(');
    final openCall = main.indexOf('await slot.player.open(', preload);
    final wait = main.indexOf('await slot.mpvCacheReady;', preload);
    expect(preload, greaterThan(-1));
    expect(wait, greaterThan(preload), reason: '_preloadInto 里要 await slot.mpvCacheReady');
    expect(openCall, greaterThan(wait),
        reason: 'await 必须在 slot.player.open 之前（顺序即契约）');
  });

  test('兜底 open 路径也先等缓存配置再 loadfile', () {
    final fn = main.indexOf('Future<void> open(int i');
    expect(fn, greaterThan(-1));
    final wait = main.indexOf('await _active.mpvCacheReady;', fn);
    final openCall = main.indexOf('await player.open(', fn);
    expect(wait, greaterThan(fn), reason: 'open() 里要 await _active.mpvCacheReady');
    expect(openCall, greaterThan(wait),
        reason: 'await 必须在 player.open 之前（顺序即契约）');
  });
}
