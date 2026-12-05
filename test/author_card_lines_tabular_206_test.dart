// 第二百零六批（L14 补）：作者卡两行读数走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `AuthorGridCard`（作者总览网格、150dp 卡）里
//   - 明细行 `subtitle`：`播放 2000` / `访问 12 次` / `12 个作品` / `最近 11-28`
//   - 底部格子行 `cellLine ?? '${formatCount(works)} 作品'`
// 都是每条作者卡一张、随同步与排序键整行重写的读数，却仍是比例字形。
// 同一张卡上 9px 与 10px 两行居中显示，`9`→`10`、`999`→`1k` 位数一变，
// 数字宽度就变，整行文字重心左右抖；同页排行榜名次（第六出口）、
// 分数格子（`rank_metric`）早已走唯一出口，卡片自己漏了。
//
// 只换字体特性：10px / 9px 与颜色（`onSurfaceVariant`、alpha 0.7）原样，
// 文案与读数入口（`formatCount(works)`、`subtitle` 拼接处）一字未动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/main.dart';
import 'package:shoucangjia/text_numerals.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('作者卡两行读数：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    // 只截 `AuthorGridCard` 卡片主体：从 class 声明到 `AuthorRankTile` 之前。
    // 文件里其它卡片也有 `fontSize: 10`，整文件搜索会误命中。
    final from = src.indexOf('class AuthorGridCard');
    final to = src.indexOf('class AuthorRankTile');
    final card = (from < 0 || to <= from)
        ? ''
        : src.substring(from, to);

    test('作者卡区块能找到（锚点没被挪走）', () {
      expect(card.isNotEmpty, isTrue,
          reason: 'class AuthorGridCard 区块找不到了，测试需同步更新');
    });

    test('明细行 subtitle 走 withTabularNumerals，10px 原样', () {
      final hit = card.indexOf('child: Text(subtitle,');
      expect(hit, greaterThan(0), reason: '明细行构造变了，测试需同步更新');
      final around = card.substring(hit, (hit + 600).clamp(0, card.length));
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '明细行没走 withTabularNumerals（位数一变整行重心就抖）');
      expect(around.contains('fontSize: 10'), isTrue,
          reason: '10px 是已认可的现状，不得顺手改');
      expect(around.contains('scheme.onSurfaceVariant'), isTrue,
          reason: '颜色是已认可的现状，不得顺手改');
    });

    test('底部格子行走 withTabularNumerals，9px / alpha 原样', () {
      final hit = card.indexOf(r"cellLine ?? '${formatCount(works)} 作品'");
      expect(hit, greaterThan(0), reason: '格子行文案变了，测试需同步更新');
      final around = card.substring(
          (hit - 160).clamp(0, card.length), (hit + 600).clamp(0, card.length));
      expect(around.contains('withTabularNumerals('), isTrue,
          reason: '格子行没走 withTabularNumerals');
      expect(around.contains('fontSize: 9'), isTrue,
          reason: '9px 是已认可的现状，不得顺手改');
      expect(around.contains('withValues(alpha: 0.7)'), isTrue,
          reason: '0.7 透明度是已认可的现状，不得顺手改');
    });

    test('读数入口未改：格子行仍走 formatCount', () {
      expect(card.contains(r"'${formatCount(works)} 作品'"), isTrue);
      expect(card.contains(r"'${works} 作品'"), isFalse,
          reason: '不得绕开 formatCount 直出原始数字');
      // 明细行只做样式处理，不改文案来源（仍由页面按排序键拼好传入）。
      expect(card.contains('rankDetailLine('), isFalse,
          reason: '明细行文案仍由页面传入，不在卡片里另拼一份');
    });
  });

  test('withTabularNumerals 只换字体特性（10px / 颜色原样）', () {
    final out = withTabularNumerals(
        const TextStyle(fontSize: 10, color: Color(0xFF9E9E9E)));
    expect(out.fontSize, 10);
    expect(out.color, const Color(0xFF9E9E9E));
    expect(out.fontFeatures, kTabularNumerals);
  });

  testWidgets('作者卡仍显示名称/明细行/作品数（结构未动）', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: AuthorGridCard(
            name: '作者甲',
            avatar: '',
            lib: 'lib-001',
            meta: null,
            stats: const {'p': 100, 'dr': 0},
            works: 7,
            subtitle: '播放 100',
          ),
        ),
      ),
    ));
    expect(find.text('作者甲'), findsOneWidget);
    expect(find.text('播放 100'), findsOneWidget);
    expect(find.text('7 作品'), findsOneWidget);
  });
}
