import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/unit_library.dart';
import 'package:shoucangjia/unit_library_view.dart';
import 'package:shoucangjia/work_plays.dart';

BasicLib basic(String id, String rel,
        {int authors = 1, int works = 10, String serverBase = ''}) =>
    BasicLib(
      id: id,
      name: rel.split('/').last,
      rel: rel,
      bigId: '',
      authors: authors,
      works: works,
      serverBase: serverBase,
    );

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  final tree = buildUnitTree(
    nodes: const [
      LibNode(id: 'big-01', rel: '(1) A', name: '(1) A'),
      LibNode(id: 'big-02', rel: '(2) B', name: '(2) B'),
    ],
    basics: [
      basic('l1', '(1) A/x', authors: 3, works: 30),
      basic('l2', '(2) B/y', authors: 5, works: 50),
    ],
  )!;

  testWidgets('主页只铺 1 张媒体库卡片 + 星标入口', (t) async {
    var opened = '';
    await t.pumpWidget(host(UnitLibraryHomeView(
      tree: tree,
      stars: const {'big-01'},
      onOpenUnit: (u) => opened = u.id,
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
      onOpenStars: () => opened = 'stars',
    )));

    // owner 2026-12-03：「树根的直接子节点就是单元库好像也没错啊」。
    //
    // 层级是 root（＝媒体库）→ children（＝单元库）。`buildUnitTree` 在
    // 单连接时返回的树，根就是媒体库，`big-01` / `big-02` 是它的单元库。
    // 所以首页铺的是**根这一张**媒体库卡，不再是 2 张单元库卡。
    expect(find.text('媒体库'), findsOneWidget);
    expect(find.byKey(const ValueKey('starred-entry')), findsOneWidget);
    // 「1 个媒体库」——现在确实只有 1 个。
    expect(find.text('1 个媒体库'), findsOneWidget);
    expect(find.textContaining('个基础库'), findsNothing);
    // 单元库卡片**不在**首页顶层出现（点进媒体库才看到）。
    expect(find.byKey(const ValueKey('unit-big-01')), findsNothing);
    expect(find.byKey(const ValueKey('unit-big-02')), findsNothing);
    // 基础库卡片同样不在主页出现（层级递减）。
    expect(find.byKey(const ValueKey('basic-card-l1')), findsNothing);
  });

  testWidgets('主页点媒体库卡进入它（children 是单元库）', (t) async {
    var opened = '';
    await t.pumpWidget(host(UnitLibraryHomeView(
      tree: tree,
      stars: const {},
      onOpenUnit: (u) => opened = u.id,
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
      onOpenStars: () {},
    )));
    // 首页现在只有一张卡：树根（媒体库）。
    final cards = find.byWidgetPredicate(
        (w) => w is UnitLibraryCard && w.unit.children.isNotEmpty);
    expect(cards, findsWidgets);
    await t.tap(cards.first);
    await t.pump();
    // 点它进入的就是树根自己（它的 children 是那 2 个单元库）。
    expect(opened, tree.id);
  });

  testWidgets('单元库页显示基础库卡片与词条，基础库不再有星标', (t) async {
    await t.pumpWidget(host(UnitLibraryPage(
      unit: tree.children.first,
      stars: const {},
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
    )));

    expect(find.text('基础库'), findsOneWidget);
    expect(find.byKey(const ValueKey('basic-card-l1')), findsOneWidget);
    expect(find.byKey(const ValueKey('star-card-l1')), findsNothing);
    // 词条文本去掉「(序号) 」前缀
    expect(BasicLibCard.badgeText('l1', '(8) 🦶'), '🦶');
    // 名字空/纯空格 → 回落传进来的那一层 id，不再画一条空白词条。
    expect(BasicLibCard.badgeText('l1', ''), 'l1');
    expect(BasicLibCard.badgeText('l1', '   '), 'l1');
  });

  testWidgets('基础库卡片封面铺满整卡（非缩略图）', (t) async {
    await t.pumpWidget(host(UnitLibraryPage(
      unit: tree.children.first,
      stars: const {},
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
    )));

    final card = find.byKey(const ValueKey('basic-card-l1'));
    final cover = find.byKey(const ValueKey('basic-cover-l1'));
    expect(card, findsOneWidget);
    expect(cover, findsOneWidget);
    final cardSize = t.getSize(card);
    final coverSize = t.getSize(cover);
    // 封面与整卡同尺寸：铺满，不再是小缩略图。
    expect(coverSize.width, cardSize.width);
    expect(coverSize.height, cardSize.height);
    expect(coverSize.width, greaterThan(100));
  });

  testWidgets('下级单元库卡片可星标', (t) async {
    // 造一个带下级单元库的层级
    final nested = buildUnitTree(
      nodes: const [
        LibNode(id: 'big-01', rel: '(1) A', name: '(1) A'),
        LibNode(id: 'big-01-sub', rel: '(1) A/sub', name: 'sub'),
      ],
      basics: [basic('l1', '(1) A/sub/x')],
    )!;
    String? toggled;
    await t.pumpWidget(host(UnitLibraryPage(
      unit: nested.children.first,
      stars: const {},
      onOpenUnit: (_) {},
      onToggleUnitStar: (u) => toggled = u.id,
      onTapBasic: (_) {},
    )));
    final btn = find.byKey(const ValueKey('unit-star-big-01-sub'));
    expect(btn, findsOneWidget);
    await t.tap(btn);
    expect(toggled, isNotNull);
  });

  testWidgets('非顶级单元库显示爬虫配置入口并可打开', (t) async {
    String? opened;
    await t.pumpWidget(host(UnitLibraryPage(
      unit: tree.children.first,
      stars: const {},
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
      onConfigureUnit: (u) => opened = u.id,
    )));
    final btn = find.byKey(const ValueKey('unit-crawler-big-01'));
    expect(btn, findsOneWidget);
    await t.tap(btn);
    expect(opened, 'big-01');
  });

  testWidgets('顶级单元库不显示爬虫配置入口', (t) async {
    await t.pumpWidget(host(UnitLibraryPage(
      unit: tree,
      stars: const {},
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
      onConfigureUnit: (_) {},
    )));
    expect(find.byKey(const ValueKey('unit-crawler-secret')), findsNothing);
  });

  testWidgets('星标页空态有引导文案', (t) async {
    await t.pumpWidget(host(StarredUnitsPage(
      units: const [],
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
    )));
    expect(find.textContaining('还没有星标的内容'), findsOneWidget);
  });

  testWidgets('星标页列出星标单元库并支持取消', (t) async {
    String? toggled;
    await t.pumpWidget(host(StarredUnitsPage(
      units: [tree.children.first],
      onOpenUnit: (_) {},
      onToggleUnitStar: (u) => toggled = u.id,
    )));
    expect(find.byKey(const ValueKey('unit-big-01')), findsOneWidget);
    expect(find.text('单元库'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('unit-star-big-01')));
    expect(toggled, 'big-01');
  });

  testWidgets('星标页的顶级媒体库卡与主页走同一条封面链', (t) async {
    // 第 28 条：媒体库卡在主页用 topCoverOf（手动指针/自定义 `_cover/`），
    // 进星标页后若回落到通用自动封面，同一张卡两处图不一致。
    await t.pumpWidget(host(StarredUnitsPage(
      units: [tree],
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      unitCoverOf: (_) => 'http://nas/auto-cover.jpg',
      topCoverOf: (_) => 'http://nas/top-cover.jpg',
    )));
    final card = t.widget<UnitLibraryCard>(find.byType(UnitLibraryCard));
    expect(card.unit.rel, isEmpty);
    expect(card.topCard, isTrue);
    expect(card.coverUrl, 'http://nas/top-cover.jpg');
  });

  group('单元库封面解析', () {
    tearDown(() => WorkPlaysStore.resetForTest(items: const {}));

    final playTree = buildUnitTree(
      nodes: const [
        LibNode(id: 'big-01', rel: '(1) A', name: '(1) A'),
        LibNode(id: 'big-01-sub', rel: '(1) A/sub', name: 'sub'),
      ],
      basics: [
        basic('l1', '(1) A/x', serverBase: 'http://nas:8090'),
        basic('l2', '(1) A/sub/y', serverBase: 'http://nas:8090'),
      ],
    )!;

    test('自定义封面优先于播放量', () {
      WorkPlaysStore.resetForTest(items: {
        'l1/w1': const WorkPlay(count: 9, thumb: '/media/l1/x/th.jpg'),
      });
      expect(
          unitCoverUrl(playTree,
              customUrl: 'http://nas:8090/media/l1/x/_cover/v1.jpg'),
          'http://nas:8090/media/l1/x/_cover/v1.jpg');
    });

    test('无自定义时取整棵子树内播放量最高的作品封面', () {
      WorkPlaysStore.resetForTest(items: {
        'l1/w1': const WorkPlay(count: 2, thumb: '/media/l1/x/a.jpg'),
        'l2/w2': const WorkPlay(count: 7, thumb: '/media/l2/y/b.jpg'),
      });
      final top = topPlayedInUnit(playTree);
      expect(top?.basic.id, 'l2');
      expect(top?.thumb, '/media/l2/y/b.jpg');
      expect(unitCoverUrl(playTree), 'http://nas:8090/media/l2/y/b.jpg');
    });

    test('相对缩略图按基础库前缀补齐', () {
      WorkPlaysStore.resetForTest(items: {
        'l1/w1': const WorkPlay(count: 4, thumb: 'x/th.jpg'),
      });
      expect(unitCoverUrl(playTree),
          'http://nas:8090/media/l1/x/th.jpg');
    });

    test('播放记录只有空缩略图时回退默认图', () {
      WorkPlaysStore.resetForTest(items: {
        'l1/w1': const WorkPlay(count: 6, thumb: ''),
      });
      expect(topPlayedInUnit(playTree), isNull);
      expect(unitCoverUrl(playTree), '');
    });

    test('thumbUrlOf 可替换 URL 拼装（交给 cfg 处理鉴权/路由）', () {
      WorkPlaysStore.resetForTest(items: {
        'l1/w1': const WorkPlay(count: 4, thumb: '/media/l1/x/th.jpg'),
      });
      expect(
          unitCoverUrl(playTree,
              thumbUrlOf: (b, th) => 'custom:$th@${b.id}'),
          'custom:/media/l1/x/th.jpg@l1');
    });

    test('单元库卡片鉴权头取子树第一个基础库的连接', () {
      expect(unitHeadersOf(playTree, null), isEmpty);
      expect(
          unitHeadersOf(playTree, ([lib]) => {'Authorization': 'Basic $lib'}),
          {'Authorization': 'Basic l1'});
    });
  });
  testWidgets('库卡片封面必须带鉴权头（服务端要求 Basic，否则 401 永远空白）', (t) async {
    final headers = {'Authorization': 'Basic test'};
    await t.pumpWidget(host(UnitLibraryHomeView(
      tree: tree,
      stars: const {},
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
      onOpenStars: () {},
      topCoverOf: (u) => 'http://10.0.0.2:8090/media/l1/a.jpg',
      headersOf: ([lib]) => headers,
    )));
    final imgs =
        t.widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(imgs, isNotEmpty);
    for (final w in imgs) {
      expect(w.httpHeaders, headers);
    }
  });


  testWidgets('星标页可列出星标的基础库并取消', (t) async {
    BasicLib? toggled;
    final b = basic('l1', '(1) A/x', authors: 2, works: 3);
    await t.pumpWidget(host(StarredUnitsPage(
      units: const [],
      basics: [b],
      onOpenUnit: (_) {},
      onToggleUnitStar: (_) {},
      onTapBasic: (_) {},
      onToggleBasicStar: (x) => toggled = x,
    )));
    expect(find.byKey(const ValueKey('basic-card-l1')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('basic-star-l1')));
    expect(toggled?.id, 'l1');
  });
}
