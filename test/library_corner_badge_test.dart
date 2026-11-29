import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoucangjia/library_corner_badge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LibraryCornerBadge.resetDefaults();
  });

  test('层级判定只认结构事实，不看任何文本', () {
    // 0.9.409：`isUnit` 参数已删（它在唯一调用点固定为 true，从不改变结果）。
    // 单元库卡片只有两种层级：库根 → top，其余 → 中间层 unit。
    expect(LibraryCornerBadge.kindOf(isTop: true), LibBadgeKind.top);
    expect(LibraryCornerBadge.kindOf(isTop: false), LibBadgeKind.unit);
    // 基础库卡片的种类来自同一个判定（不是节点根 → basic 档），
    // 显式钉住「不传 isTop 就是 basic」。
    expect(LibraryCornerBadge.kindOf(), LibBadgeKind.unit);
  });

  test('三种层级默认图案互不相同（可区分）', () {
    final kinds = [LibBadgeKind.top, LibBadgeKind.unit, LibBadgeKind.basic];
    final patterns = kinds.map(LibraryCornerBadge.patternFor).toList();
    expect(patterns.toSet().length, 3);
  });

  test('图案 id 越界回落到该层级默认值', () {
    expect(LibraryCornerBadge.clampPattern(LibBadgeKind.top, 99),
        kDefaultCornerPattern[LibBadgeKind.top]);
    expect(LibraryCornerBadge.clampPattern(LibBadgeKind.top, -1),
        kDefaultCornerPattern[LibBadgeKind.top]);
    expect(LibraryCornerBadge.clampPattern(LibBadgeKind.top, 3), 3);
  });

  test('设置图案/颜色会持久化并可重新读回', () async {
    await LibraryCornerBadge.setPattern(LibBadgeKind.basic, 4);
    await LibraryCornerBadge.setColor(LibBadgeKind.basic, 0xFFAB12CD);
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic), 4);
    expect(LibraryCornerBadge.colorFor(LibBadgeKind.basic), 0xFFAB12CD);

    LibraryCornerBadge.resetDefaults();
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic),
        kDefaultCornerPattern[LibBadgeKind.basic]);

    await LibraryCornerBadge.load();
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.basic), 4);
    expect(LibraryCornerBadge.colorFor(LibBadgeKind.basic), 0xFFAB12CD);
  });

  test('恢复默认只影响指定层级', () async {
    await LibraryCornerBadge.setPattern(LibBadgeKind.top, 7);
    await LibraryCornerBadge.setPattern(LibBadgeKind.unit, 6);
    await LibraryCornerBadge.resetKind(LibBadgeKind.top);
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.top),
        kDefaultCornerPattern[LibBadgeKind.top]);
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit), 6);
  });

  test('序列化容错：非法图案/颜色不炸，越界图案夹回默认', () {
    LibraryCornerBadge.applyJson({
      'pattern': {'top': 42, 'unit': 'oops'},
      'color': {'top': 0xFF00FF00, 'unit': 'zz'},
    });
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.top),
        kDefaultCornerPattern[LibBadgeKind.top]);
    expect(LibraryCornerBadge.patternFor(LibBadgeKind.unit),
        kDefaultCornerPattern[LibBadgeKind.unit]);
    expect(LibraryCornerBadge.colorFor(LibBadgeKind.top), 0xFF00FF00);
  });

  testWidgets('角标三层级形状与尺寸完全一致，只有图案不同', (tester) async {
    final sizes = <String, Size>{};
    for (final kind in LibBadgeKind.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: LibCornerBadge(kind: kind)),
        ),
      );
      final box = tester.getSize(find.byType(LibCornerBadge));
      sizes[kind.name] = box;
    }
    expect(sizes.values.map((s) => s.width).toSet().length, 1);
    expect(sizes.values.map((s) => s.height).toSet().length, 1);
    expect(sizes[LibBadgeKind.top.name], const Size(kCornerBadgeSize, kCornerBadgeSize));
  });

  test('角标只有三种层级（other 已删，设置页不得再出现无含义的第四项）', () {
    expect(LibBadgeKind.values.length, 3);
    expect(LibBadgeKind.values.map((e) => e.name), ['top', 'unit', 'basic']);
  });

  test('改图案/颜色会递增唯一变更信号（已渲染角标靠它重建）', () async {
    final before = LibraryCornerBadge.revision.value;
    await LibraryCornerBadge.setPattern(LibBadgeKind.unit, 5);
    expect(LibraryCornerBadge.revision.value, greaterThan(before));
    final afterPattern = LibraryCornerBadge.revision.value;
    await LibraryCornerBadge.setColor(LibBadgeKind.unit, 0xFF123456);
    expect(LibraryCornerBadge.revision.value, greaterThan(afterPattern));
    final afterColor = LibraryCornerBadge.revision.value;
    await LibraryCornerBadge.resetKind(LibBadgeKind.unit);
    expect(LibraryCornerBadge.revision.value, greaterThan(afterColor));
  });

  test('重复写入同一个值不递增信号（避免无意义重建）', () async {
    await LibraryCornerBadge.setPattern(LibBadgeKind.basic, 3);
    final v = LibraryCornerBadge.revision.value;
    await LibraryCornerBadge.setPattern(LibBadgeKind.basic, 3);
    await LibraryCornerBadge.setColor(
        LibBadgeKind.basic, LibraryCornerBadge.colorFor(LibBadgeKind.basic));
    expect(LibraryCornerBadge.revision.value, v);
  });

  testWidgets('已渲染的角标在设置变更后自行重建（无需页面 setState）', (tester) async {
    // 0.9.395：LibCornerBadge 构造要留一份「调用方是否给了 key」，
    // 因此不再是 const 构造（行为不变，只是不能 const 实例化）。
    await tester.pumpWidget(MaterialApp(
      home: Center(child: LibCornerBadge(kind: LibBadgeKind.top)),
    ));
    int patternOnScreen() {
      final w = tester.widget<LibCornerBadge>(find.byType(LibCornerBadge));
      return LibraryCornerBadge.patternFor(w.kind);
    }

    await LibraryCornerBadge.setPattern(LibBadgeKind.top, 6);
    await tester.pump();
    expect(patternOnScreen(), 6);
    // 设置页自己的 setState 之外，组件必须凭 notifier 重绘。
    expect(find.byKey(const ValueKey('lib-corner-badge-top')), findsOneWidget);
  });
}
