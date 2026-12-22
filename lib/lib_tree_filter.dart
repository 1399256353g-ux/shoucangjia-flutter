// 目录树筛选：媒体库 → 单元库 → 基础库。
//
// owner 2026-12-10：「筛选做成目录树样式的」「作者筛选也用目录树，因为同名
// 文件夹太多了，摊在一起不好找」。
//
// 三方共用同一套 UI：作者筛选面板、库排行筛选、推荐页（后者走作者筛选面板）。
// 选择语义：勾一个单元库 = 选中它整棵子树（它自己 + 下属基础库），
// 这样上层节点能直接筛到下级条目，而不必让每个调用方自己展开祖先。
library;

import 'package:flutter/material.dart';

import 'lib_names.dart' show libEntryTitle;
import 'text_styles.dart';
import 'library_badge.dart';
import 'color_codec.dart';
import 'unit_library.dart';

/// 由服务端结构树（`/api/nodes` → `UnitLibrary`）递归生成筛选树。
///
/// owner 2026-12-10：「目录树不符合文件结构里的设置」——筛选树必须和
/// 文件结构设置里那棵树同源，而不是按 tops/units/basics 三张平表重新猜层级。
/// `UnitLibrary.basics` 是该层直接挂的基础库，`children` 是下级单元库，
/// 顺序与结构页一致。
LibTreeEntry libTreeFromUnit(UnitLibrary u) {
  final kids = <LibTreeEntry>[
    for (final c in u.children) libTreeFromUnit(c),
    for (final b in u.basics)
      LibTreeEntry(id: b.id, name: b.name, isBasic: true, parentBadgeId: u.badgeId),
  ];
  return LibTreeEntry(
    id: u.id,
    badgeId: u.badgeId,
    name: u.name,
    children: sortedLibEntries(kids),
  );
}

/// 同一连接可能有多个注册库共享根。只合并同一父级下的同类同 id 节点。
List<LibTreeEntry> mergeLibTreeSiblings(Iterable<LibTreeEntry> entries) {
  final groups = <(bool, String), List<LibTreeEntry>>{};
  for (final entry in entries) {
    groups.putIfAbsent((entry.isBasic, entry.id), () => []).add(entry);
  }
  return sortedLibEntries([
    for (final group in groups.values)
      if (group.first.isBasic || group.length == 1)
        group.first
      else
        LibTreeEntry(
          id: group.first.id,
          badgeId: group.first.badgeId,
          name: group.first.name,
          children: mergeLibTreeSiblings(group.expand((e) => e.children)),
        ),
  ]);
}

/// 按显示名排序树节点（同名按 id，保证稳定）。
List<LibTreeEntry> sortedLibEntries(List<LibTreeEntry> list,
    {String Function(LibTreeEntry e)? nameOf}) {
  final out = [...list];
  out.sort((a, b) {
    final c = (nameOf?.call(a) ?? a.name).compareTo(nameOf?.call(b) ?? b.name);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  return out;
}

/// 树节点。`isBasic` 为真表示末梢（基础库），没有子节点。
class LibTreeEntry {
  final String id;
  final String name;
  final bool isBasic;
  final String? badgeId;
  final String? parentBadgeId;
  final List<LibTreeEntry> children;

  const LibTreeEntry({
    required this.id,
    required this.name,
    this.isBasic = false,
    this.badgeId,
    this.parentBadgeId,
    this.children = const <LibTreeEntry>[],
  });
}

/// 选择结果：单元库 id 集合 + 基础库 id 集合（都已展开到子树）。
typedef LibTreeSelection = ({Set<String> units, Set<String> basics});

/// 内联目录树（不再弹第二个面板）：直接嵌在筛选页里。
///
/// owner 2026-12-10：「不要做二级页面，所有筛选操作在一个页面完成」。
class LibTreeView extends StatelessWidget {
  final List<LibTreeEntry> roots;
  final Set<String> initialUnits;
  final Set<String> initialBasics;
  final void Function(Set<String> units, Set<String> basics) onChanged;

  const LibTreeView({
    super.key,
    required this.roots,
    this.initialUnits = const <String>{},
    this.initialBasics = const <String>{},
    required this.onChanged,
  });

  LibTreeSelection _subtree(LibTreeEntry e) {
    final u = <String>{};
    final b = <String>{};
    void walk(LibTreeEntry n) {
      if (n.isBasic) {
        b.add(n.id);
      } else {
        u.add(n.id);
        for (final c in n.children) {
          walk(c);
        }
      }
    }

    walk(e);
    return (units: u, basics: b);
  }

  bool _all(LibTreeSelection s) => s.basics.isNotEmpty
      ? s.basics.every(initialBasics.contains)
      : s.units.every(initialUnits.contains);

  void _toggle(LibTreeSelection s, List<String> ancestors) {
    final units = {...initialUnits};
    final basics = {...initialBasics};
    if (_all(s)) {
      // 库维度取并集。取消叶子时必须同时撤销覆盖它的祖先。
      units.removeAll(ancestors);
      units.removeAll(s.units);
      basics.removeAll(s.basics);
    } else {
      units.addAll(s.units);
      basics.addAll(s.basics);
    }
    onChanged(units, basics);
  }

  @override
  Widget build(BuildContext context) {
    if (roots.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text('暂无可筛选的库信息', style: kHintTextStyle),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: LibraryBadge.revision,
      builder: (context, _, __) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in roots) _tile(context, r, const []),
        const Divider(height: 20),
      ],
      ),
    );
  }

  Widget _tile(BuildContext context, LibTreeEntry e, List<String> ancestors) {
    final order = UnitBadgeRegistry.order;
    final tint = colorFromArgb(e.isBasic
        ? LibraryBadge.basicColorFor(e.badgeId ?? e.id,
            e.parentBadgeId ?? (ancestors.isEmpty ? '' : ancestors.last), order: order)
        : LibraryBadge.colorForUnit(e.badgeId ?? e.id, order: order));
    final pad = EdgeInsets.only(left: ancestors.length * 16.0);
    final selection = _subtree(e);
    final all = _all(selection);
    final partial = !all && (selection.basics.any(initialBasics.contains) ||
        selection.units.any(initialUnits.contains));
    if (e.isBasic) {
      return Padding(
        padding: pad,
        child: CheckboxListTile(
          activeColor: Theme.of(context).colorScheme.primary,
          dense: true,
          contentPadding: const EdgeInsets.only(left: 0, right: 0),
          controlAffinity: ListTileControlAffinity.leading,
          value: all,
          title: Text(libEntryTitle(e.id, e.name),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: tint)),
          onChanged: (_) => _toggle(selection, ancestors),
        ),
      );
    }
    return Padding(
      padding: pad,
      child: ExpansionTile(
        key: ValueKey('lib-tree-inline-${e.id}'),
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.only(left: 0, right: 8),
        childrenPadding: EdgeInsets.zero,
        leading: Checkbox(
          activeColor: Theme.of(context).colorScheme.primary,
          value: all ? true : (partial ? null : false),
          tristate: true,
          onChanged: (_) => _toggle(selection, ancestors),
        ),
        title: Text(libEntryTitle(e.id, e.name),
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: tint)),
        children: [for (final c in e.children) _tile(context, c, [...ancestors, e.id])],
      ),
    );
  }
}


class LibraryFilterChip extends StatelessWidget {
  const LibraryFilterChip({
    super.key,
    required this.colorFor,
    required this.label,
    required this.selected,
    required this.onSelected,
    required this.showCheckmark,
  });

  final int Function() colorFor;
  final Widget label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final bool showCheckmark;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: LibraryBadge.revision,
    builder: (context, _, __) {
      final argb = colorFor();
      final foreground = colorFromArgb(LibraryBadge.textColorOn(argb));
      // 选中描边跟随主题主色：此前用词条前景色（深色词条恒为白），
      // 浅色主题下白框和背景融为一体（owner 2026-12-21）。
      final selectedBorder = Theme.of(context).colorScheme.primary;
      return FilterChip(
        label: label,
        selected: selected,
        onSelected: onSelected,
        showCheckmark: showCheckmark,
        backgroundColor: colorFromArgb(argb),
        selectedColor: colorFromArgb(argb),
        labelStyle: TextStyle(color: foreground),
        side: selected
            ? BorderSide(color: selectedBorder, width: 2)
            : BorderSide.none,
      );
    },
  );
}
