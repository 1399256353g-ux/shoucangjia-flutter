import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_badge.dart';
import 'package:shoucangjia/library_corner_badge.dart';

void main() {
  testWidgets('库词条共用角标图案且各层占位一致，作者等级不加库标', (t) async {
    final sizes = <Size>{};
    for (final kind in LibEntryKind.values) {
      await t.pumpWidget(MaterialApp(home: Center(child: LibBadgeChip(
        label: 'ABC', color: 0xff456789, kind: kind,
      ))));
      sizes.add(t.getSize(find.byType(LibBadgeChip)));
      if (kind == LibEntryKind.author) {
        expect(find.byType(CornerGlyph), findsNothing);
      } else {
        final glyph = find.byType(CornerGlyph);
        expect(t.widget<CornerGlyph>(glyph).kind.name, kind.name);
        expect(t.getRect(glyph).right, lessThanOrEqualTo(t.getRect(find.text('ABC')).left));
      }
    }
    expect(sizes.length, 1);
  });

  test('旧模板、按库覆盖与预览均已移除', () {
    final src = File('lib/main.dart').readAsStringSync() +
        File('lib/library_badge.dart').readAsStringSync();
    for (final old in ['_entryStyleSection', '_showRowStyleDialog',
        'EntryPatternSwatch', 'lib_entry_style_v1', 'lib_entry_row_style_v1']) {
      expect(src, isNot(contains(old)));
    }
  });
}
