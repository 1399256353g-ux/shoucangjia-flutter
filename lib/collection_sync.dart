import 'emoji_text.dart';
import 'http_json.dart';
import 'count_label.dart';
import 'json_num.dart';
import 'index_prefix.dart';
import 'lib_names.dart' show libDisplayName;
import 'rel_path.dart';

/// H11：同步源选择的纯逻辑。
///
/// 名称一律使用账号返回的名称（服务端已按账号名下发），不在客户端追加序号；
/// 未勾选（sync=false）的同步源不参与同步，也不应在主页/库选择页出现。
class CollectionSyncInfo {
  final int idx;
  final String name;
  final int count;
  final bool sync;
  final bool inIndex;
  final bool account;
  final bool customName;

  const CollectionSyncInfo({
    required this.idx,
    required this.name,
    required this.count,
    required this.sync,
    required this.inIndex,
    required this.account,
    required this.customName,
  });

  factory CollectionSyncInfo.fromJson(Map<String, dynamic> j) {
    // 去掉控制字符，并修复不完整的 UTF-16（否则 emoji 名会显示成方框）。
    final rawName = fixEmojiText(
        '${j['name'] ?? ''}'.replaceAll(RegExp(r'[\x00-\x1f]'), ''));
    return CollectionSyncInfo(
      idx: intOf(j['idx']),
      name: rawName.isEmpty ? '同步源' : rawName,
      count: intOf(j['count']),
      // 布尔字段全部走 json_num：服务端同一字段可能发 `true` / `1` / `"true"`。
      // 此前 `sync: j['sync'] != false`（`0` / `"false"` 都算参与同步）
      // 与 `inIndex: j['inIndex'] == true`（`1` / `"true"` 都算无索引）
      // 两种写法并存，同一个同步源在设置页与作品列表里说法不一致。
      sync: boolOf(j['sync'], true),
      inIndex: boolOf(j['inIndex']),
      account: boolOf(j['account']),
      customName: boolOf(j['customName']),
    );
  }

  /// 是否显示在主页/库选择页
  ///
  /// 0.9.228 删除 `bool get visible => sync;`：它只在 `test/` 里被断言，
  /// 产品路径（设置页、单元库面板、主页）全部自己读 `sync` 或走
  /// `syncCollectionsForUnit`。一个「测试专用的同义 getter」会让人以为
  /// 界面按它过滤，改过滤规则时还以为改的是产品行为。

  /// 列表副标题：不含序号，未勾选时明确提示不参与同步。
  ///
  /// [isDefault] 为真时追加「默认同步源」。此前这是两份实现：
  /// 本 getter 说「账号中 · 未下载」，单元库面板却手拼「暂无索引」——
  /// 同一个同步源在设置页与单元库页有两种说法，且面板那版根本没有
  /// `account` 分支。现在两处都走这里。
  String subtitleWith({bool isDefault = false}) {
    final parts = <String>['${formatCount(count)} 个作品'];
    if (!inIndex) parts.add(account ? '账号中 · 未下载' : '暂无索引');
    parts.add(sync ? '参与同步' : '不参与同步 · 主页不显示');
    if (isDefault) parts.add('默认同步源');
    return parts.join(' · ');
  }

  String get subtitle => subtitleWith();
}

/// 解析 /api/settings 返回的 collections：过滤墓碑、按服务端顺序、去重。
List<CollectionSyncInfo> parseCollectionSettings(Map<String, dynamic> j) {
  final raw = listOf(j['collections']);
  final out = <CollectionSyncInfo>[];
  final seen = <int>{};
  for (final e in raw) {
    if (e is! Map) continue;
    final info = CollectionSyncInfo.fromJson(Map<String, dynamic>.from(e));
    if (info.idx <= 0 || info.name.isEmpty || seen.contains(info.idx)) continue;
    if (boolOf(Map<String, dynamic>.from(e)['deleted'])) continue;
    seen.add(info.idx);
    out.add(info);
  }
  return out;
}

/// 全选/全不选：返回新的勾选状态，不修改原名与顺序
List<CollectionSyncInfo> setAllSync(List<CollectionSyncInfo> rows, bool value) {
  return [
    for (final r in rows)
      CollectionSyncInfo(
        idx: r.idx,
        name: r.name,
        count: r.count,
        sync: value,
        inIndex: r.inIndex,
        account: r.account,
        customName: r.customName,
      )
  ];
}

/// 同步源/单元库匹配用的归一化名：去掉序号、`@`、首尾空白与大小写差异。
///
/// 折叠、剥 `@`、剥序号三者交错交给 [bareNameOf]（唯一实现）：任何固定顺序
/// 都有漏项——「先剥 @」漏 `@(1)名字`，「先剥序号」漏 `＠（１）名字`。中文输入法
/// 打出的全角 `＠` 此前完全剥不掉，同步源「＠作者」与目录「@作者」被当成两个
/// 不同名字，表现为「有同步记录但匹配不上」。
String syncUnitKey(String raw) => bareNameOf(raw).toLowerCase();

/// 面板上显示的单元库名（0.9.356）。
///
/// 此前提示文案直接插 `widget.unitName`——那是**目录名原串**，`(2) 丝` 会原样
/// 出现在「未找到与「(2) 丝」同名的同步源」里，而同一页的标题/卡片显示的是
/// 去掉序号的 `丝`。匹配本身一直走 `syncUnitKey`（已归一），只有给人看的这
/// 一句没归一，于是「名字明明对得上，却说找不到」。
///
/// 名字缺失时用 rel 末段（`lastRelName`，与删除监测页同一个取法）。
String syncUnitLabel(String unitName, String unitRel) {
  final n = libDisplayName(unitName);
  if (n.isNotEmpty) return n;
  final seg = libDisplayName(lastRelName(unitRel));
  return seg.isEmpty ? '该单元库' : seg;
}

List<String> _unitKeys(String unitName, String unitRel) {
  final keys = <String>[];
  void add(String s) {
    final k = syncUnitKey(s);
    if (k.isNotEmpty && !keys.contains(k)) keys.add(k);
  }

  add(unitName);
  // 拆分走 `rel_path.dart` 唯一实现：原先这里与 [syncCollectionsForUnit]
  // 各写了一份 `replaceAll('\\','/').split('/')` 链（逐字相同两份）。
  final segs = relSegments(unitRel);
  if (segs.isNotEmpty) add(segs.last);
  // 有些单元库是多级目录（分类/子分类），用全部段做包含匹配。
  for (final s in segs) {
    add(s);
  }
  return keys;
}

/// 单个单元库应该展示/管理的同步源。
///
/// - 目录名与同步源同名（去掉序号后）→ 只显示该同步源；
/// - 媒体库根（rel 为空）及其直接子节点（只有一段 rel）→ 显示全部同步源；
/// - 找不到同名项时退回「包含」匹配；
/// - 仍无线索则返回空列表，页面明确提示「未找到同名同步源」，
///   不把账号全部同步源错误地塞进无关单元库。
List<CollectionSyncInfo> syncCollectionsForUnit(
  List<CollectionSyncInfo> rows, {
  required String unitName,
  required String unitRel,
}) {
  if (rows.isEmpty) return const <CollectionSyncInfo>[];
  final keys = _unitKeys(unitName, unitRel);
  final exact = <CollectionSyncInfo>[
    for (final r in rows)
      if (keys.contains(syncUnitKey(r.name))) r,
  ];
  if (exact.isNotEmpty) return exact;
  final segs = relSegments(unitRel);
  // 媒体库根（rel 为空）与它的直接子节点（只有一段 rel）本身就是同步源
  // 容器，展示全部同步源。
  //
  // owner 2026-12-12：此前这里把「同步源容器」写死成名称 `douyin / 抖音`，
  // 而单连接媒体库根叫 `Secret`，判定永远不成立——「显示所有同步收藏夹」
  // 于是失效。层级只由 rel 的段数判定，不看任何目录名文本。
  if (segs.length <= 1) return rows;
  final fuzzy = <CollectionSyncInfo>[
    for (final r in rows)
      if (keys.any((k) {
        final n = syncUnitKey(r.name);
        return n.isNotEmpty && (n.contains(k) || k.contains(n));
      }))
        r,
  ];
  return fuzzy;
}
