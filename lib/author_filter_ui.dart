/// J10：作者筛选工具的统一底部面板。
///
/// 供作者总览与排行榜复用：多选媒体库/单元库/基础库、等级、作品类型，
/// 实时显示命中数量，并支持一键清空。
library;

import 'package:flutter/material.dart';

import 'author_filter.dart';
import 'count_label.dart';
import 'text_numerals.dart';
import 'work_forms.dart';

/// 打开筛选面板；返回 null 表示取消（保持原筛选）。
Future<AuthorFilterState?> showAuthorFilterSheet({
  required BuildContext context,
  required AuthorFilterState initial,
  required List<AuthorLibNode> basics,
  required List<AuthorBigNode> bigs,
  List<AuthorLibNode> units = const [],
  List<AuthorLibNode> tops = const [],
  Map<String, String> unitTopOf = const {},
  Map<String, String> basicUnitOf = const {},
  required List<String> grades,
  /// 是否显示「作品类型」分节。owner 2026-12-08：「作者排行榜筛选里就不该有
  /// 作品筛选」——排行榜每行是作者，没有作品类型，勾了只会把整张榜筛空。
  bool showWorkTypes = true,
  required int Function(AuthorFilterState) count,
}) {
  return showModalBottomSheet<AuthorFilterState>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AuthorFilterSheet(
      // 媒体库总筛选词条已移除（owner 2026-12-08「点上去没有任何作用」）；
      // 旧版本可能把它落盘过，清掉以免变成看不见却仍生效的条件。
      initial: initial.copy()..tops.clear(),
      basics: basics,
      bigs: bigs,
      units: units,
      tops: tops,
      unitTopOf: unitTopOf,
      basicUnitOf: basicUnitOf,
      grades: grades,
      showWorkTypes: showWorkTypes,
      count: count,
    ),
  );
}

class _AuthorFilterSheet extends StatefulWidget {
  final AuthorFilterState initial;
  final List<AuthorLibNode> basics;
  final List<AuthorBigNode> bigs;
  final List<AuthorLibNode> units;

  /// P3：顶级节点（＝媒体库根）选项；作为一级筛选维度。
  final List<AuthorLibNode> tops;

  /// 单元库 id → 媒体库 id（顶级节点 id）。
  /// 面板按媒体库分组时靠它把单元库归到对应媒体库下；
  /// 查不到的归「未归属媒体库」，不丢项。
  final Map<String, String> unitTopOf;

  /// 基础库 id → 所属单元库 id（“基础库→单元库”归属链）。
  ///
  /// 0.9.487：分组此前用 `AuthorLibNode.bigId`（旧分组 `big_id`），而新服务端
  /// 已不再下发这个字段——于是每个基础库都落进「未归属媒体库」，按媒体库
  /// 分组等于没做。现在优先走这条链；链上没有时再回落旧 `big_id`。
  final Map<String, String> basicUnitOf;
  final List<String> grades;
  final bool showWorkTypes;
  final int Function(AuthorFilterState) count;

  const _AuthorFilterSheet({
    required this.initial,
    required this.basics,
    required this.bigs,
    required this.units,
    this.tops = const [],
    this.unitTopOf = const {},
    this.basicUnitOf = const {},
    required this.grades,
    this.showWorkTypes = true,
    required this.count,
  });

  @override
  State<_AuthorFilterSheet> createState() => _AuthorFilterSheetState();
}

class _AuthorFilterSheetState extends State<_AuthorFilterSheet> {
  /// 已被「单元库」维度接管的旧分组 id 集合。
  ///
  /// 0.9.348：同一句「这个 `big_id` 已经被单元库维度接管」此前在这个文件里
  /// 写了两遍——[_migrateLegacyBigs] 里算一份 `knownUnits`，`build` 里又在每个 chip 的
  /// `if` 条件里内联重建一次 `{for (final u in widget.units) u.id}`。两处只要
  /// 有一处漏掉某个单元库 id，同一个节点就会同时出现在「单元库」与「其他历史
  /// 筛选」两段（选了一段、另一段看起来仍是未选）；第二处还在循环条件里建
  /// 集合，O(n²)。
  ///
  /// 不能写成 `late final`：面板开着时 `widget.units` 仍会变（跨连接聚合
  /// 逐个到达），那时必须重算——见 [didUpdateWidget]。
  Set<String> _takenOver = const <String>{};

  late AuthorFilterState f = _migrateLegacyBigs(widget.initial);

  @override
  void initState() {
    super.initState();
    _takenOver = _unitIds();
  }

  Set<String> _unitIds() => {for (final u in widget.units) u.id};

  /// 面板开着时 `widget.units` 才拿到那些节点：迁移与接管判定都要**跟着重算**。
  ///
  /// 0.9.348：迁移原先只在 `late f = _migrateLegacyBigs(widget.initial)` 那一帧
  /// 跑一次。推荐页/搜索页的面板是等类型索引回来后打开的，但「单元库」列表
  /// 本身可能晚一帧才齐：面板已经开着、`units` 才多了几个 id 时，那几个节点会
  /// 同时出现在「单元库」与「其他历史筛选」两段。迁移是幂等的（搬不动的不动），
  /// 所以这里重跑一次即可。
  @override
  void didUpdateWidget(covariant _AuthorFilterSheet old) {
    super.didUpdateWidget(old);
    // 这里不能再跑 [_migrateLegacyBigs]。
    //
    // owner 2026-11-29：「筛选功能坏掉了」。原因就是这一行：情形在
    // 用户每点一个词条。[_toggle] 调 setState → 本类重建 → 框架调 didUpdateWidget，
    // 而参数 widget.initial 始终是打开面板时那份。于是用户刚选的项被
    // “从初始状态重新迁移”覆盖——跟没点一样。
    //
    // 迁移只需要在“接收到一份新初始状态”时做一次：初始状态只在构造时定，
    // 所以只在 initState 做。蠀取派生集合（哪些 big_id 已被单元库接管）可以每次重算，
    // 因为它只影响渲染，不动用户的选择。
    _takenOver = _unitIds();
  }

  /// 把旧的分组（`big_id`）选择并进「单元库」维度（0.9.313）。
  ///
  /// 背景：`bigs` 是单库时代的维度（服务端 `big_id`），而它的 id 就是第一层
  /// 单元库 id——同一个节点在两个下拉里各出现一次，名字还一个叫「媒体库
  /// （旧分组）」、一个叫「单元库」。用户看到两个都能选，选了其中一个另一个
  /// 仍是未选，以为是两件事。
  ///
  /// 现在只有一个维度：面板打开时把仍然有效的旧选择搬进 [units]，
  /// 搬不动的（节点已从树里消失）留在 `bigs` 里照旧生效——不能因为改名
  /// 就让一个看不见的条件继续过滤列表。
  AuthorFilterState _migrateLegacyBigs(AuthorFilterState initial) {
    final state = initial.copy();
    if (state.bigs.isEmpty) return state;
    final moved = <String>[];
    for (final id in state.bigs.toList()) {
      if (!_takenOver.contains(id)) continue;
      moved.add(id);
    }
    for (final id in moved) {
      state.bigs.remove(id);
      state.units.add(id);
    }
    return state;
  }

  void _toggle(void Function() fn) => setState(fn);

  /// 当前展开的媒体库（顶级节点 id）。
  ///
  /// owner 2026-11-29：「媒体库下的细分筛选默认收纳到对应媒体库下面去，要用时展开」。
  /// 已选中的媒体库默认展开——否则选了却看不见。
  /// 显式的展开集合：默认空 = 全部收起。
  /// 只有用户点开、或该媒体库已有选中项时才在这里。
  final Set<String> _expanded = <String>{};

  Widget _section(String title, List<Widget> chips) {
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(title,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: chips),
        ],
      ),
    );
  }

  /// 「媒体库 → 展开」式分节：标题行可点展开/收起，标题右侧显示已选计数。
  ///
  /// owner 2026-11-29：「媒体库下的细分筛选默认收纳到对应媒体库下面去，要用时展开」。
  /// 标题行**只负责展开/收起**；选中这个媒体库本身由展开区里第一枚词条完成——
  /// 标题行同时承担「选中」与「展开」两种改状态操作，一次点击就分不清用户想
  /// 要哪一个（同一行两个跳转目标）。
  Widget _groupSection({
    required String title,
    required String groupId,
    required List<Widget> chips,
    required int selected,
  }) {
    // 已选中的媒体库默认展开：否则在下拉里勾了它，它下面的细分仍是收起的，
    // 用户会以为「勾了没生效」。展开状态只增不减（用户手动收起过就尊重收起）。
    if (selected > 0) _expanded.add(groupId);
    final open = _expanded.contains(groupId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: ValueKey('filter-group-$groupId'),
            onTap: () => _toggle(() {
              if (!_expanded.remove(groupId)) _expanded.add(groupId);
            }),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Row(children: [
                Icon(open ? Icons.expand_more : Icons.chevron_right, size: 18),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                if (selected > 0)
                  Text('已选 $selected',
                      style: withTabularNumerals(TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary))),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 4, 0),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              if (open) ...chips,
            ]),
          ),
        ],
      ),
    );
  }
  /// 库维度分节：每个媒体库一块，其下排它的单元库与基础库。
  ///
  /// 挂载不跨库：基础库只归一个单元库、单元库只归一个媒体库。
  /// 归不上去的单独收一档，不丢项、不猜。
  List<Widget> _libSections() {
    final topIds = {for (final t in widget.tops) t.id};
    // 展开区里只放它下面的单元库/基础库；媒体库自身的词条在 _groupSection 里画
    // （否则标题行与词条同名，两个块都不知道哪个是哪个）。
    final byTop = <String, List<Widget>>{
      for (final t in widget.tops) t.id: <Widget>[],
    };
    final selectedOf = <String, int>{};
    final orphan = <Widget>[];

    void put(String? owner, Widget chip, bool sel) {
      if (owner == null || !topIds.contains(owner)) {
        orphan.add(chip);
        return;
      }
      byTop[owner]!.add(chip);
      if (sel) selectedOf[owner] = (selectedOf[owner] ?? 0) + 1;
    }

    for (final u in widget.units) {
      if (topIds.contains(u.id)) continue; // 媒体库自身已在展开区第一行
      final sel = f.units.contains(u.id);
      put(widget.unitTopOf[u.id],
          _chip(u.name, sel, () => f.toggleUnit(u.id)), sel);
    }
    for (final b in widget.basics) {
      // 归属链：基础库 → 单元库 → 媒体库。旧写法只看 `bigId`，而新服务端
      // 不下发 `big_id`，基础库于是全部落到「未归属媒体库」。
      final unitId = widget.basicUnitOf[b.id] ??
          (b.bigId.isNotEmpty ? b.bigId : '');
      final owner = unitId.isEmpty ? null : widget.unitTopOf[unitId];
      final sel = f.basics.contains(b.id);
      put(owner, _chip(b.name, sel, () => f.toggleBasic(b.id)), sel);
    }

    final out = <Widget>[];
    for (final t in widget.tops) {
      // 计数只看展开区里真正可点的细分项（`tops` 词条已移除）。
      final sel = selectedOf[t.id] ?? 0;
      final chips = byTop[t.id]!;
      out.add(_groupSection(
        title: t.name,
        groupId: t.id,
        chips: chips,
        selected: sel,
      ));
    }
    if (orphan.isNotEmpty) {
      out.add(_groupSection(
        title: '未归属媒体库',
        groupId: '__orphan__',
        chips: orphan,
        selected: 0,
      ));
    }
    return out;
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => _toggle(onTap),
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxH = MediaQuery.of(context).size.height * 0.82;
    final matched = widget.count(f);

    // P3：顶级节点作为一级筛选（在单元库之前），点它即收敛整棵子树。
    final bigChips = [
      for (final b in widget.bigs)
        // 已被单元库维度接管的旧分组不再画一次（同一个节点两个词条）。
        if (!_takenOver.contains(b.id))
          _chip(b.name, f.bigs.contains(b.id), () => f.toggleBig(b.id)),
    ];
    final gradeChips = [
      for (final g in widget.grades)
        _chip(g, f.grades.contains(g), () => f.toggleGrade(g)),
    ];
    final typeChips = [
      for (final t in workFilterOrder)
        _chip(workFilterLabel(t), f.types.contains(t), () => f.toggleType(t)),
    ];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(children: [
              const Expanded(
                  child: Text('作者筛选',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold))),
              TextButton.icon(
                onPressed: f.isActive ? () => _toggle(f.clear) : null,
                icon: const Icon(Icons.filter_alt_off, size: 16),
                label: const Text('一键清空'),
              ),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // owner 2026-11-27：「不要使用出现这种不名所以让用户迷惑的
                  // 文字描述」。旧名「顶级节点（媒体库）」与「媒体库（旧分组）」
                  // 说的是同一棵树上的两个不同层级，用户无从分辨：
                  //   一级 = 每个连接的库根 → 「媒体库」
                  //   二级往下 = 节点文件夹   → 「单元库」
                  // owner 2026-12-03：「推荐页的筛选功能页面杂乱无章，
                  // 要按媒体库进行管理分类啊」。
                  //
                  // 杂乱的确切来源：每个基础库**画了两遍**。
                  //   1. `_libSections()` 已按媒体库分组，把单元库与基础库
                  //      收在各组里；
                  //   2. 下面又平铺了一整段「基础库」分节，同一批 chip 再列一次。
                  // 用户看到的就是「一堆重复的基础库，不知道哪个属于哪个库」。
                  //
                  // 现在按媒体库分组是**唯一**的展示方式：基础库只在它所属
                  // 媒体库的展开区里出现一次。只有归不到任何媒体库的
                  // （`_libSections` 里的「未归属」组已经包含）才在那里出现。
                  ..._libSections(),
                  // 旧 `big_id` 分组已并入单元库维度；只有搬不动的历史选择
                  // （节点已不在树里）还会出现在这里，标题写明它是什么。
                  _section(kLegacyFilterLabel, bigChips),
                  _section('作者等级', gradeChips),
                  // owner 2026-12-08：「作者排行榜筛选里就不该有作品筛选……
                  // 其他地方的筛选也按照各自的属性修改」。作者维度的榜单
                  // 没有作品类型数据，由调用方关掉这一节。
                  if (widget.showWorkTypes) _section('作品类型', typeChips),
                  if (widget.basics.isEmpty &&
                      widget.bigs.isEmpty &&
                      widget.units.isEmpty &&
                      widget.tops.isEmpty)
                    Text('暂无可筛选的库信息',
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant)),
                ],
              ),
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
                  // 计数走 formatCount 唯一出口：作者数上千时裸插值会写出
                  // `命中 12345 项`，同屏作者总览页头早已是 `1.2万`；筛选
                  // 面板的读数必须与它同一口径（含服务端 -1 坏数据 → 0）。
                  f.isActive
                      ? '命中 ${formatCount(matched)} 项'
                      : '共 ${formatCount(matched)} 项',
                  style: withTabularNumerals(const TextStyle(fontSize: 13)),
                ),
              ),
              TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  child: const Text('取消')),
              const SizedBox(width: 6),
              FilledButton(
                  onPressed: () => Navigator.of(context).pop(f.copy()),
                  child: const Text('应用')),
            ]),
          ),
        ]),
      ),
    );
  }
}
