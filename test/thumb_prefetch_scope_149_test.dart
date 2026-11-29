// 0.9.405 第一百四十九批：预热口径的两处归属缺陷
//
// 1. `basic_lib_page` 的作者「展示名单」有两份缓存（卡片数据 + 名字键），
//    此前只置空前者，名字键要等 getter 被读时才算 —— 预热按上一次的名单/
//    字母条宽度算张数。
// 2. `ThumbPrefetch` 的去重键只有地址，解码宽度不在键里；同一张头像在
//    42dp（排行榜）预热过，会让 58dp（作者网格）那次判成重复跳过。
//
// 这两处都只能从源码结构与纯函数上钉，不涉及任何内容判据。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/avatar_prefetch.dart';
import 'package:shoucangjia/thumb_prefetch.dart';

String _src(String rel) => File(rel).readAsStringSync();

void main() {
  group('prefetchDedupeKey：解码宽度是缓存条目的一部分', () {
    test('同地址不同解码宽度是两个键', () {
      expect(prefetchDedupeKey('http://nas/a.jpg?w=200', 174),
          isNot(prefetchDedupeKey('http://nas/a.jpg?w=200', 126)));
    });

    test('同地址同宽度稳定（同一张图重复出现仍去重）', () {
      expect(prefetchDedupeKey('u', 100), prefetchDedupeKey('u', 100));
    });

    test('宽度非正时只用地址（与不包 ResizeImage 同口径）', () {
      expect(prefetchDedupeKey('u', 0), 'u');
      expect(prefetchDedupeKey('u', -5), 'u');
    });

    test('键里确实出现宽度，而不是别的分隔符', () {
      expect(prefetchDedupeKey('u', 87), contains('87'));
    });
  });

  group('ThumbPrefetch：跨解码宽度的去重', () {
    test('同一地址两种宽度各预取一次，第三次同宽度跳过', () async {
      final p = ThumbPrefetch(maxConcurrent: 2);
      final calls = <String>[];
      Future<bool> fetch(String u) async {
        calls.add(u);
        return true;
      }

      expect(
          await p.runWith(['u'],
              keyOf: (u) => prefetchDedupeKey(u, 126), fetch: fetch),
          1);
      expect(
          await p.runWith(['u'],
              keyOf: (u) => prefetchDedupeKey(u, 174), fetch: fetch),
          1);
      expect(p.stats.skipped, 0);
      // 同宽度再来一次：这次才该算重复。
      expect(
          await p.runWith(['u'],
              keyOf: (u) => prefetchDedupeKey(u, 126), fetch: fetch),
          0);
      expect(p.stats.skipped, 1);
      expect(calls, ['u', 'u']);
    });

    test('不给 keyOf 时行为与旧版一致（只按地址）', () async {
      final p = ThumbPrefetch(maxConcurrent: 2);
      expect(await p.runWith(['u'], fetch: (_) async => true), 1);
      expect(await p.runWith(['u'], fetch: (_) async => true), 0);
      expect(p.stats.skipped, 1);
    });
  });

  group('avatarPrefetchRequests：去重先于截断、键含鉴权头', () {
    final headers = <String, Map<String, String>>{
      'L1': {'Authorization': 'Bearer a'},
      'L2': {'Authorization': 'Bearer b'},
    };

    test('重复项不占 limit 名额', () {
      final out = avatarPrefetchRequests(
        [
          (path: '/m/L1/x.jpg', lib: 'L1'),
          (path: '/m/L1/x.jpg', lib: 'L1'),
          (path: '/m/L1/y.jpg', lib: 'L1'),
        ],
        limit: 2,
        urlOf: (p, _) => 'http://nas$p',
        headersOf: (l) => headers[l] ?? const <String, String>{},
      );
      expect(out.length, 2);
      expect(out[1].url, contains('/y.jpg'));
    });

    test('同路径不同鉴权头是两条请求', () {
      final out = avatarPrefetchRequests(
        [
          (path: '/m/x.jpg', lib: 'L1'),
          (path: '/m/x.jpg', lib: 'L2'),
        ],
        limit: 4,
        urlOf: (p, _) => 'http://nas$p',
        headersOf: (l) => headers[l] ?? const <String, String>{},
      );
      expect(out.length, 2);
      expect(out[0].headers['Authorization'], 'Bearer a');
      expect(out[1].headers['Authorization'], 'Bearer b');
    });

    test('avatarRequestKey 与头的书写顺序无关', () {
      expect(
          avatarRequestKey(url: 'u', headers: {'A': '1', 'B': '2'}),
          avatarRequestKey(url: 'u', headers: {'B': '2', 'A': '1'}));
      expect(avatarRequestKey(url: 'u', headers: const {}), 'u');
    });
  });

  group('源码：两份展示缓存一起失效 / 去重键带宽度', () {
    test('basic_lib_page 不再单独置空 _authorShownCache，一律走同一个失效点', () {
      final s = _src('lib/basic_lib_page.dart');
      expect(s.contains('void _invalidateAuthorShown()'), isTrue);
      expect(s.contains('_authorShownKeys = const <String>[];'), isTrue);
      // 旧的「只清卡片缓存」四处：一个都不许留。
      expect(s.contains('_authorShownCache = null;'), isTrue,
          reason: '失效点内部仍需置空卡片缓存');
      final bare = RegExp(r'_authorShownCache = null;').allMatches(s).length;
      expect(bare, 1, reason: '卡片缓存只在 _invalidateAuthorShown 里置空');
    });

    test('prefetchThumbItems 走带宽度的去重键', () {
      final s = _src('lib/thumb_prefetch.dart');
      expect(s.contains('prefetchDedupeKey(u, decodeWidth)'), isTrue);
      expect(
          RegExp(r'if \(!seen\.add\(u\)\)').hasMatch(s), isFalse,
          reason: '只按地址去重会让 42dp 的预热挡住 58dp 那次');
    });

    test('runWith 的 keyOf 与 _mark 同源', () {
      final s = _src('lib/thumb_prefetch.dart');
      expect(s.contains('String Function(String url)? keyOf,'), isTrue);
      expect(s.contains('_mark(keyOf == null ? u : keyOf(u))'), isTrue);
    });
  });
}