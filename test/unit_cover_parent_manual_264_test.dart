// 第 42 条回归：手动封面后上级（单元库）卡片必须立即更新。
//
// 2026-12-08 的修法是在 `unit_library_view.unitCoverUrl` 里先看
// `UnitCoverStore` / 服务端 `_cover`，但卡片把它当 `customUrl` 传了进去，
// 函数第一行就返回旧地址——修好的分支在卡片上从未执行。这里锁两件事：
//  1. 下级卡片的整条自动链不再作为 `customUrl` 抢在手动封面之前；
//  2. 本机意见（刚选完、树快照还没刷新）优先于调用方算出的旧自动封面。

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/basic_lib.dart';
import 'package:shoucangjia/unit_cover_store.dart';
import 'package:shoucangjia/unit_library.dart';
import 'package:shoucangjia/unit_library_view.dart';
import 'package:shoucangjia/work_plays.dart';

const String _auto = 'http://nas:8090/media/l1/x/a.jpg';

BasicLib _basic(String id, String rel, {String coverVersion = ''}) => BasicLib(
      id: id,
      name: rel.split('/').last,
      rel: rel,
      bigId: '',
      authors: 1,
      works: 10,
      serverBase: 'http://nas:8090',
      coverVersion: coverVersion,
    );

UnitLibrary _unit({String coverVersion = ''}) {
  final t = buildUnitTree(
    nodes: const [LibNode(id: 'u1', rel: '(1) A', name: '(1) A')],
    basics: [_basic('l1', '(1) A/x', coverVersion: coverVersion)],
  )!;
  return t.children.first;
}

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

/// 卡片当前请求的封面地址（外层 `withImageWidth` 会追加 `w=`）。
String _imageUrl(WidgetTester t) =>
    t.widget<CachedNetworkImage>(find.byType(CachedNetworkImage)).imageUrl;

void main() {
  setUp(() {
    UnitCoverStore.reset();
    WorkPlaysStore.resetForTest(items: {
      'l1/w1': const WorkPlay(count: 5, thumb: '/media/l1/x/a.jpg'),
    });
  });
  tearDown(() {
    UnitCoverStore.reset();
    WorkPlaysStore.resetForTest(items: const {});
  });

  testWidgets('本机刚设的手动封面优先于调用方算出的旧自动封面', (t) async {
    const local = 'http://nas:8090/media/l1/_cover/local.jpg';
    UnitCoverStore.set(
        UnitCoverStore.basicKey('l1'), local);

    await t.pumpWidget(_host(UnitLibraryCard(
      unit: _unit(),
      onTap: () {},
      // 模拟 `main._unitCoverUrl`：树快照还没刷到新封面，仍算出旧自动图。
      coverUrlOf: (_) => _auto,
    )));
    await t.pump();

    expect(_imageUrl(t), contains('/media/l1/_cover/local.jpg'));
  });

  testWidgets('服务端 _cover 版本同样优先于旧自动封面', (t) async {
    await t.pumpWidget(_host(UnitLibraryCard(
      unit: _unit(coverVersion: 'v2'),
      onTap: () {},
      coverUrlOf: (_) => _auto,
    )));
    await t.pump();

    expect(_imageUrl(t), contains('/media/l1/_cover/v2.jpg'));
  });

  testWidgets('显式「恢复自动」后回到自动链，不复活 _cover 版本', (t) async {
    // 空串＝用户显式恢复自动，服务端 `_cover` 指针不应再被采信。
    UnitCoverStore.set(UnitCoverStore.basicKey('l1'), '');

    await t.pumpWidget(_host(UnitLibraryCard(
      unit: _unit(coverVersion: 'v2'),
      onTap: () {},
      coverUrlOf: (_) => _auto,
    )));
    await t.pump();

    expect(_imageUrl(t), contains('/media/l1/x/a.jpg'));
    expect(_imageUrl(t), isNot(contains('_cover')));
  });
}
