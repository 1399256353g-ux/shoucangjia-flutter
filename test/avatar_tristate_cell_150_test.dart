import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shoucangjia/author_avatar_store.dart';
import 'package:shoucangjia/author_grid.dart';
import 'package:shoucangjia/author_avatar_view.dart';
import 'package:shoucangjia/connection_status.dart';
import 'package:shoucangjia/library_rank.dart';
import 'package:shoucangjia/media_priority.dart';
import 'package:shoucangjia/multi_server.dart';
import 'package:shoucangjia/rank_metric.dart';
import 'package:flutter/material.dart';

/// 0.9.406 · 第一百五十批
///
/// 四处收口：
///   1. 本机覆盖三态（生效 / 显式清掉 / 没有）——「恢复自动」不再被旧图盖回；
///   2. 作者级索引档在作品自带 av 时也要读（两档同进优先级链）；
///   3. 作者总览右侧格子与排序键同源（切到作品数不再显示播放量）；
///   4. 左上角图标判定与断连计数同源（图形/文案/分档可单测）。

String _src(String f) => File('lib/$f').readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthorAvatarStore.instance.debugSeed({});
  });

  group('0.9.406 · 本机覆盖三态', () {
    test('没有记录是 none，不是 cleared', () {
      expect(AuthorAvatarStore.instance.overrideFor('谁'), AvatarOverride.none);
      expect(AuthorAvatarStore.instance.isCleared('谁'), isFalse);
    });

    test('设过是 active', () async {
      await AuthorAvatarStore.instance
          .setPath('谁', '/media/L1/.avatars/a.jpg');
      expect(AuthorAvatarStore.instance.overrideFor('谁'), AvatarOverride.active);
    });

    test('clearToAuto 写空串记号，读回仍是 cleared（不被当成坏值丢弃）', () async {
      await AuthorAvatarStore.instance
          .setPath('谁', '/media/L1/.avatars/a.jpg');
      await AuthorAvatarStore.instance.clearToAuto('谁');
      expect(AuthorAvatarStore.instance.overrideFor('谁'), AvatarOverride.cleared);
      expect(AuthorAvatarStore.instance.isCleared('谁'), isTrue);
      expect(AuthorAvatarStore.instance.pathFor('谁'), '');
      // 序列化必须原样保留空串：丢掉它等于用户点的按钮没生效。
      final enc = encodeAuthorAvatarOverrides({'谁': ''});
      expect(parseAuthorAvatarOverrides(enc)['谁'], '');
    });

    test('forget 之后回到 none（这个档不再参与竞争）', () async {
      await AuthorAvatarStore.instance.clearToAuto('谁');
      await AuthorAvatarStore.instance.forget('谁');
      expect(AuthorAvatarStore.instance.overrideFor('谁'), AvatarOverride.none);
    });

    test('清掉只清自己：另一个作者不受影响', () async {
      await AuthorAvatarStore.instance
          .setPath('甲', '/media/L1/.avatars/a.jpg');
      await AuthorAvatarStore.instance
          .setPath('乙', '/media/L1/.avatars/b.jpg');
      await AuthorAvatarStore.instance.clearToAuto('甲');
      expect(AuthorAvatarStore.instance.overrideFor('甲'), AvatarOverride.cleared);
      expect(AuthorAvatarStore.instance.overrideFor('乙'), AvatarOverride.active);
    });

    test('源码：三个清头像入口没有一个还在用删键的 clear', () {
      final m = _src('main.dart');
      expect(m.contains('AuthorAvatarStore.instance.clear('), isFalse,
          reason: '删键会让「恢复自动」与「从没设过」同权');
      expect(m.contains('.clearToAuto('), isTrue);
      expect(m.contains('.forget('), isTrue);
    });
  });

  group('0.9.406 · 头像层序', () {
    test('作品自带 av 与作者级索引 av 都在链里：作品先', () {
      expect(
        pickAuthorAvatarPath(
          own: '/media/L1/works/1/a.jpg',
          crawler: '/media/L1/.avatars/b.jpg',
        ),
        '/media/L1/works/1/a.jpg',
      );
    });

    test('作品没 av 时用作者级索引（以前这时才读它）', () {
      expect(
        pickAuthorAvatarPath(crawler: '/media/L1/.avatars/b.jpg'),
        '/media/L1/.avatars/b.jpg',
      );
    });

    test('作品 av 为空串时索引档照样生效（两档各自竞争）', () {
      expect(
        pickAuthorAvatarPath(own: '', crawler: '/media/L1/.avatars/b.jpg'),
        '/media/L1/.avatars/b.jpg',
      );
    });

    test('手动压过两档', () {
      expect(
        pickAuthorAvatarPath(
          manual: '/media/L2/.avatars/m.jpg',
          own: '/media/L1/works/1/a.jpg',
          crawler: '/media/L1/.avatars/b.jpg',
        ),
        '/media/L2/.avatars/m.jpg',
      );
    });

    test('全空 → 空串（占位由视图层画）', () {
      expect(pickAuthorAvatarPath(), '');
    });

    test('resolveAuthorAvatarPath 只给 crawled 时与旧实现同结果', () {
      expect(
        resolveAuthorAvatarPath(
            crawled: '/_avatar/b.jpg', fallback: '/thumb.jpg'),
        '/_avatar/b.jpg',
      );
      expect(resolveAuthorAvatarPath(fallback: '/thumb.jpg'), '/thumb.jpg');
    });

    test('源码：AuthorAvatar 无条件读作者级索引', () {
      final m = _src('main.dart');
      expect(
        m.contains('override.isEmpty && mediaPath.isEmpty'),
        isFalse,
        reason: '作品自带 av 把索引整段挡掉正是本轮修的缺陷',
      );
      // 0.9.663：三处头像来源收成 `authorAvatarPathFor`（手动 → 作者级索引
      // → 行/作品 av）。AuthorAvatar 必须走它，不能再自己拼一套顺序。
      expect(m.contains('authorAvatarPathFor(name, workAv: mediaPath)'), isTrue);
      expect(m.contains('String authorAvatarPathFor('), isTrue);
    });

    test('resolveAvatarSource：清掉时本档为空路径，不立刻回落旧图', () {
      final r = resolveAvatarSource(
          manual: '', fallback: '/media/L1/works/1/a.jpg', manualCleared: true);
      expect(r.path, '');
      // 没有清掉时仍是老行为
      final o = resolveAvatarSource(
          manual: '', fallback: '/media/L1/works/1/a.jpg');
      expect(o.path, '/media/L1/works/1/a.jpg');
    });
  });

  group('0.9.406 · 作者格子与排序键同源', () {
    test('作品数档：格子写作品数，不是播放量', () {
      final c = authorCellText(
          sort: 'works', plays: 2000, drops: 4, works: 120, visits: 9);
      expect(c.label, '作品数');
      expect(c.text, '120');
    });

    test('播放量档（默认）：播放量', () {
      final c = authorCellText(
          sort: 'plays', plays: 2000, drops: 4, works: 120, visits: 9);
      expect(c.label, '播放量');
      expect(c.text, '2000');
    });

    test('小水滴档', () {
      final c = authorCellText(
          sort: 'drops', plays: 2000, drops: 4, works: 120, visits: 9);
      expect(c.label, '小水滴');
      expect(c.text, '4');
    });

    test('访问次数档', () {
      final c = authorCellText(
          sort: 'visits', plays: 2000, drops: 4, works: 120, visits: 9);
      expect(c.label, '访问次数');
      expect(c.text, '9');
    });

    test('最近访问档：正文空、日期进 note', () {
      final c = authorCellText(
          sort: 'visited',
          plays: 1,
          drops: 1,
          works: 1,
          visits: 1,
          visitedText: '11-28');
      expect(c.label, '最近访问');
      expect(c.text, '');
      expect(c.note, '11-28');
    });

    test('作品数用 compact（1.2万 之类），播放量保持精确数字', () {
      final w = authorCellText(
          sort: 'works',
          plays: 1,
          drops: 0,
          works: 23400,
          visits: 0,
          compact: (n) => '${(n / 10000).toStringAsFixed(1)}万');
      expect(w.text, '2.3万');
      final p = authorCellText(
          sort: 'plays',
          plays: 23400,
          drops: 0,
          works: 0,
          visits: 0,
          compact: (n) => 'X');
      expect(p.text, '23400');
    });

    test('源码：找不到第二个写死播放量的格子标签', () {
      final m = _src('main.dart');
      // 排名行与作者卡都必须从 cell 取 label，不许再直接读 metric 当作格子类型
      // 排行榜页一处（它自己唯一的 metric）+ 排名行的回落 getter 一处，
      // 两处都只给「没传 cell 的旧调用点」用；作者总览必须走 cell。
      expect(RegExp(r'label: rankMetricLabel\(metric\)').allMatches(m).length,
          lessThanOrEqualTo(2));
      expect(m.contains('cell: _cell(e)'), isTrue);
      expect(m.contains('label: cellLabel'), isTrue);
    });

    test('RankScoreCell 默认仍显示数字（排行榜两档行为不变）', () {
      const cell = RankScoreCell(label: '播放量', value: 7, color: Colors.blue);
      expect(cell.text, isNull);
      expect(cell.value, 7);
    });
  });

  group('0.9.406 · 左上角图标与断连计数同源', () {
    // owner 2026-12-04：「网络连接第一个断了，其他连着，主页左上角就是叉号」。
    // 旧规则「任一条断连就叉号」把「某条连接被关」当成「整体不可用」；
    // 多条连接是聚合关系，只要还有一条在线就不该报错。
    test('全部连上=云对钩；全部断开=叉号', () {
      expect(
          connectionIconDown(const ConnectionHealth(down: 0, total: 2)),
          isFalse);
      expect(connectionIconData(const ConnectionHealth(down: 0, total: 2)),
          Icons.cloud_done_outlined);
      expect(connectionIconDown(const ConnectionHealth(down: 2, total: 2)),
          isTrue);
      expect(connectionIconData(const ConnectionHealth(down: 2, total: 2)),
          Icons.close_rounded);
    });

    test('只断了一条、其余在线：不显示叉号（本次修复的正是这一条）', () {
      const partial = ConnectionHealth(down: 1, total: 2);
      expect(connectionIconDown(partial), isFalse);
      expect(connectionIconData(partial), Icons.cloud_done_outlined);
      // 一条都没配：不算故障。
      expect(connectionIconDown(ConnectionHealth.empty), isFalse);
    });

    test('文案随分档变化，且不再散在 build 里', () {
      expect(connectionIconTooltip(const ConnectionHealth(total: 1)),
          contains('连接正常'));
      expect(connectionIconTooltip(const ConnectionHealth(down: 1, total: 1)),
          contains('1'));
      // 部分断连时仍报「连接正常」，但提示里给出断连条数。
      expect(connectionIconTooltip(const ConnectionHealth(down: 1, total: 3)),
          contains('连接正常'));
      final src = _src('connection_status.dart');
      expect(RegExp(r'final off = +down +> +0;').hasMatch(src), isFalse,
          reason: 'build 里不再自己比 down > 0');
      expect(src.contains('final off = connectionIconDown(health);'), isTrue);
    });

    test('库离线 = 库自己的三态字段为假，与「连接被关」分开', () {
      expect(libraryOfflineForBadge({'baseOk': false}), isTrue);
      expect(libraryOfflineForBadge({'indexOk': 0}), isTrue);
      expect(libraryOfflineForBadge({'baseOk': 1, 'indexOk': 'yes'}), isFalse);
      expect(libraryOfflineForBadge({}), isFalse);
      expect(libraryOnline({'baseOk': 'no'}), isFalse);
    });

    test('断连连接计数口径：enabled=false 的条数', () async {
      SharedPreferences.setMockInitialValues({
        'servers_v1':
            '[{"id":"a","base":"http://nas:8090","enabled":true},'
                '{"id":"b","base":"http://nas2:8090","enabled":false,"pass":""}]',
      });
      final list = await loadServersFromPrefs();
      expect(disconnectedCount(list), 1);
      // 两条连接里断一条：聚合仍可用，图标不报叉号（owner 2026-12-04）。
      final h = connectionHealthOf(list);
      expect(h.down, 1);
      expect(h.total, 2);
      expect(connectionIconData(h), Icons.cloud_done_outlined);
    });
  });
}
