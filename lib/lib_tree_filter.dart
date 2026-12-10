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
      LibTreeEntry(id: b.id, name: b.name, isBasic: true),
  ];
  return LibTreeEntry(
    id: u.id,
    name: u.name,
    children: sortedLibEntries(kids),
  );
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
  final List<LibTreeEntry> children;

  const LibTreeEntry({
    required this.id,
    required this.name,
    this.isBasic = false,
    this.children = const <LibTreeEntry>[],
  });
}

/// 选择结果：单元库 id 集合 + 基础库 id 集合（都已展开到子树）。
typedef LibTreeSelection = ({Set<String> units, Set<String> basics});

/// 打开目录树筛选面板；返回 null 表示取消。
Future<LibTreeSelection?> showLibTreeSheet({
  required BuildContext context,
  /// 媒体库（库根）显示名，例如 `Secret`。
  required String mediaName,
  /// 媒体库下面的单元库列表；每项自带基础库子节点。
  required List<LibTreeEntry> roots,
  Set<String> initialUnits = const <String>{},
  Set<String> initialBasics = const <String>{},
  /// 实时命中数（可选）：`count(units, basics)`。
  int Function(Set<String> units, Set<String> basics)? count,
}) {
  return showModalBottomSheet<LibTreeSelection>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LibTreeSheet(
      mediaName: mediaName,
      roots: roots,
      initialUnits: initialUnits,
      initialBasics: initialBasics,
      count: count,
    ),
  );
}

class _LibTreeSheet extends StatefulWidget {
  final String mediaName;
  final List<LibTreeEntry> roots;
  final Set<String> initialUnits;
  final Set<String> initialBasics;
  final int Function(Set<String> units, Set<String> basics)? count;

  const _LibTreeSheet({
    required this.mediaName,
    required this.roots,
    required this.initialUnits,
    required this.initialBasics,
    this.count,
  });

  @override
  State<_LibTreeSheet> createState() => _LibTreeSheetState();
}

class _LibTreeSheetState extends State<_LibTreeSheet> {
  late Set<String> _units = {...widget.initialUnits};
  late Set<String> _basics = {...widget.initialBasics};

  /// 该节点子树内的全部单元库 id / 基础库 id。
  ({Set<String> units, Set<String> basics}) _subtree(LibTreeEntry e) {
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

  bool _fullySelected(LibTreeEntry e) {
    final s = _subtree(e);
    if (s.basics.isNotEmpty) {
      return s.basics.every(_basics.contains);
    }
    return s.units.every(_units.contains);
  }

  void _toggle(LibTreeEntry e) {
    setState(() {
      final s = _subtree(e);
      if (_fullySelected(e)) {
        _units.removeAll(s.units);
        _basics.removeAll(s.basics);
      } else {
        _units.addAll(s.units);
        _basics.addAll(s.basics);
      }
    });
  }

  void _clearAll() {
    setState(() {
      _units.clear();
      _basics.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final matched = widget.count?.call(_units, _basics);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(children: [
              const Expanded(
                child: Text('筛选 · 目录树',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              TextButton.icon(
                onPressed:
                    (_units.isEmpty && _basics.isEmpty) ? null : _clearAll,
                icon: const Icon(Icons.filter_alt_off, size: 16),
                label: const Text('清空'),
              ),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              children: [
                // 媒体库（库根）：单连接下只有一层，选中＝全部
                ListTile(
                  dense: true,
                  leading: Icon(Icons.folder_special_outlined,
                      size: 20, color: cs.primary),
                  title: Text(widget.mediaName,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('媒体库（库根）'),
                  trailing: (_units.isEmpty && _basics.isEmpty)
                      ? Icon(Icons.check, color: cs.primary)
                      : null,
                  onTap: _clearAll,
                ),
                for (final r in widget.roots) _nodeTile(r, 0),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  matched == null ? '' : '命中 $matched 项',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消')),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: () => Navigator.of(context)
                    .pop((units: {..._units}, basics: {..._basics})),
                child: const Text('应用'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _nodeTile(LibTreeEntry e, int depth) {
    final cs = Theme.of(context).colorScheme;
    final pad = EdgeInsets.only(left: 8.0 + depth * 18.0, right: 8);
    if (e.isBasic) {
      final on = _basics.contains(e.id);
      return Padding(
        padding: pad,
        child: CheckboxListTile(
          dense: true,
          value: on,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(libEntryTitle(e.id, e.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13)),
          subtitle: depth == 0 ? null : null,
          onChanged: (_) => _toggle(e),
        ),
      );
    }
    final on = _fullySelected(e);
    final partial = !on &&
        _subtree(e).basics.any(_basics.contains);
    return Padding(
      padding: pad,
      child: ExpansionTile(
        key: ValueKey('lib-tree-${e.id}'),
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.only(left: 4, right: 8),
        childrenPadding: const EdgeInsets.only(left: 0),
        // 直接放 Checkbox：套 SizedBox+Row 时 36dp 装不下默认尺寸，
        // 窄屏会 RenderFlex overflow（测试里直接报错）。
        leading: Checkbox(
          value: on ? true : (partial ? null : false),
          tristate: true,
          onChanged: (_) => _toggle(e),
        ),
        title: Text(libEntryTitle(e.id, e.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: on ? cs.primary : null)),
        children: [
          for (final c in e.children) _nodeTile(c, depth + 1),
        ],
      ),
    );
  }
}

/// 内联目录树（不再弹第二个面板）：直接嵌在筛选页里。
///
/// owner 2026-12-10：「不要做二级页面，所有筛选操作在一个页面完成」。
class LibTreeView extends StatefulWidget {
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

  @override
  State<LibTreeView> createState() => _LibTreeViewState();
}

class _LibTreeViewState extends State<LibTreeView> {
  late Set<String> _units = {...widget.initialUnits};
  late Set<String> _basics = {...widget.initialBasics};

  ({Set<String> units, Set<String> basics}) _subtree(LibTreeEntry e) {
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

  bool _all(LibTreeEntry e) {
    final s = _subtree(e);
    if (s.basics.isNotEmpty) return s.basics.every(_basics.contains);
    return s.units.every(_units.contains);
  }

  bool _partial(LibTreeEntry e) {
    if (_all(e)) return false;
    final s = _subtree(e);
    return s.basics.any(_basics.contains) || s.units.any(_units.contains);
  }

  void _toggle(LibTreeEntry e) {
    final s = _subtree(e);
    setState(() {
      if (_all(e)) {
        _units.removeAll(s.units);
        _basics.removeAll(s.basics);
      } else {
        _units.addAll(s.units);
        _basics.addAll(s.basics);
      }
    });
    widget.onChanged({..._units}, {..._basics});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.roots.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text('暂无可筛选的库信息', style: kHintTextStyle),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in widget.roots) _tile(r, 0),
        const Divider(height: 20),
      ],
    );
  }

  Widget _tile(LibTreeEntry e, int depth) {
    final cs = Theme.of(context).colorScheme;
    final pad = EdgeInsets.only(left: depth * 16.0);
    if (e.isBasic) {
      return Padding(
        padding: pad,
        child: CheckboxListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 0, right: 0),
          controlAffinity: ListTileControlAffinity.leading,
          value: _basics.contains(e.id),
          title: Text(libEntryTitle(e.id, e.name),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13)),
          onChanged: (_) => _toggle(e),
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
          value: _all(e) ? true : (_partial(e) ? null : false),
          tristate: true,
          onChanged: (_) => _toggle(e),
        ),
        title: Text(libEntryTitle(e.id, e.name),
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _all(e) ? cs.primary : null)),
        children: [for (final c in e.children) _tile(c, depth + 1)],
      ),
    );
  }
}
