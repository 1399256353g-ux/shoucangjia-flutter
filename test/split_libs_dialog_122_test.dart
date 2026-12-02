/// 0.9.376（第一百二十二批）契约：
///  1. 「拆出基础库」对话框只有一处实现——两个挂载入口此前各写 60 行几乎
///     逐字相同的 `showDialog` + `StatefulBuilder` + `CheckboxListTile`，
///     差别只有 Key 前缀。同一段判定（至少 1 个、不能全选）两份实现意味着
///     将来改一处、另一处会静默放行必然 400 的请求。
///  2. 纯文本确认框（解散合并）不得再手拼——必须走 `confirmAction`。
///
/// 全部判据是源码结构与真实 widget 行为，不涉及任何作者名/目录名。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/split_libs_dialog.dart';

String _code(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('拆出基础库对话框：唯一实现', () {
    test('拆出对话框只有一处实现，且不再被作者页使用', () {
      // owner 2026-12-02：「下面的设置按钮依旧混乱无比，用户根本看不懂」。
      //
      // 作者页面板改成了「每个基础库一行勾选框」，不再弹拆出对话框；
      // 单元库挂载页仍走这个共用对话框。所以这里只断言：
      //   1. 另一个入口仍转发它（没被复制成第二份）；
      //   2. 谁都不许自己写一份「拆出基础库」标题的对话框。
      final page = _code('lib/unit_author_mount_page.dart');
      expect(page.contains('pickLibsToSplit('), isTrue,
          reason: '单元库挂载页仍要走共用对话框');
      expect(page.contains("'拆出基础库'"), isFalse,
          reason: '不得自己写一份拆出对话框');
      expect(page.contains('split_libs_dialog.dart'), isTrue);

      final sheet = _code('lib/author_mount_sheet.dart');
      expect(sheet.contains('pickLibsToSplit('), isFalse,
          reason: '作者页已改成勾选框，不再弹对话框');
      expect(sheet.contains("'拆出基础库'"), isFalse);
    });

    test('共用实现里「不能全选」的禁用条件只有一处', () {
      final dlg = _code('lib/split_libs_dialog.dart');
      // 两个条件必须同时参与：空选与全选都禁用（全选等于解散，是另一个动作）。
      expect(
          RegExp(r'picked\.isEmpty\s*\|\|\s*picked\.length\s*>=\s*libs\.length')
              .hasMatch(dlg),
          isTrue,
          reason: '确认键的禁用条件必须同时挡「一个都没选」与「全选」');
      // Key 由调用方传入，不能写死某一个入口的前缀。
      expect(dlg.contains(r"'$keyPrefix-split-lib-$lib'"), isTrue);
      expect(dlg.contains(r"'$keyPrefix-split-ok'"), isTrue);
    });

    test('作者页不再有「解散」动作（并入勾选框）', () {
      // 0.9.459：解散等于「所有勾选框都取消」，不再是独立按钮，
      // 也就不需要确认框。这里断言它确实消失了，避免旧按钮复活。
      final sheet = _code('lib/author_mount_sheet.dart');
      expect(sheet.contains("const Text('解散合并')"), isFalse);
      expect(sheet.contains("ams-dissolve-ok"), isFalse);
      expect(sheet.contains('UnitAuthorAction.delete'), isFalse,
          reason: '解散＝取消全部勾选，不再单独发 delete');
    });
  });

  group('pickLibsToSplit 的真实交互', () {
    Future<Set<String>?> run(
      WidgetTester t, {
      required List<String> libs,
      required Future<void> Function(WidgetTester) drive,
    }) async {
      Set<String>? out;
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  out = await pickLibsToSplit(ctx,
                      libs: libs, labelOf: (l) => '库$l', keyPrefix: 't');
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.byKey(const ValueKey('open')));
      await t.pumpAndSettle();
      await drive(t);
      await t.pumpAndSettle();
      return out;
    }

    testWidgets('面板按传入顺序列出全部基础库', (t) async {
      await run(t, libs: const ['a', 'b', 'c'], drive: (t) async {
        expect(find.byKey(const ValueKey('t-split-lib-a')), findsOneWidget);
        expect(find.byKey(const ValueKey('t-split-lib-c')), findsOneWidget);
        await t.tap(find.text('取消'));
      });
    });

    testWidgets('一个都没选时确认键禁用', (t) async {
      await run(t, libs: const ['a', 'b'], drive: (t) async {
        final btn = t.widget<FilledButton>(find.byKey(const ValueKey('t-split-ok')));
        expect(btn.onPressed, isNull, reason: '空选必须禁用（否则会发一个必然 400 的请求）');
        await t.tap(find.text('取消'));
      });
    });

    testWidgets('全选时确认键同样禁用（全拆走＝解散，是另一个动作）', (t) async {
      await run(t, libs: const ['a', 'b'], drive: (t) async {
        await t.tap(find.byKey(const ValueKey('t-split-lib-a')));
        await t.tap(find.byKey(const ValueKey('t-split-lib-b')));
        await t.pumpAndSettle();
        final btn = t.widget<FilledButton>(find.byKey(const ValueKey('t-split-ok')));
        expect(btn.onPressed, isNull);
        await t.tap(find.text('取消'));
      });
    });

    testWidgets('只选一部分时返回勾选集合，取消返回 null', (t) async {
      final picked = await run(t, libs: const ['a', 'b', 'c'], drive: (t) async {
        await t.tap(find.byKey(const ValueKey('t-split-lib-b')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('t-split-ok')));
      });
      expect(picked, {'b'});

      final cancelled =
          await run(t, libs: const ['a', 'b', 'c'], drive: (t) async {
        await t.tap(find.byKey(const ValueKey('t-split-lib-b')));
        await t.pumpAndSettle();
        await t.tap(find.text('取消'));
      });
      expect(cancelled, isNull, reason: '取消必须与「没勾」区分开');
    });
  });
}
