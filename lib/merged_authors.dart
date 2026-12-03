/// 作者合并数据的**唯一来源**。
///
/// owner 2026-12-03：「根本就不是合成一个作者数据，各处只调用这一个数据」。
///
/// 之前的做法是每个页面各拉各的：
///   - 基础库页：`/api/lib/<id>/index.json` + `/api/unit/authors.json` 再自己筛
///   - 作者总览：`/api/authors.json?lib=all` 再自己合并
///   - 作者主页：逐库 `/api/authors.json?lib=X` 再自己并
///   - 搜索/推荐：又是另一份
/// 四份「合并」逻辑各写一遍，结果必然对不上——用户看到的就是
/// 「基础库各自为营，各显示各的」「感觉根本没合并」。
///
/// 现在统一：**服务端 `/api/unit/authors.json?unit=` 返回的 cards 就是唯一真相**，
/// 它已经按落盘的组（含 setMembers 重建结果）算好了「谁和谁是一张卡」。
/// 客户端只做一件事：按需要的范围过滤这些 card，不再自己拼。
library;

import 'json_num.dart';

/// 一张合并后的作者卡（服务端 `/api/unit/authors.json` 的 `cards[]`）。
class MergedAuthor {
  /// 组 id；自动合并卡为空串。
  final String groupId;

  /// 显示名。
  final String name;

  /// 成员：[lib, authorDir] 对。一个成员 = 该作者在一个基础库里的一个目录。
  final List<({String lib, String authorDir})> files;

  /// 合计作品数（服务端相加）。
  final int works;

  /// 头像（服务端已按「手动 > 爬虫，同级比时间」选优）。
  final String av;

  /// 简介（同样按优先级选优）。
  final String bio;

  /// 是否自动合并（未落盘的手动组）。
  final bool auto;

  /// 是否被拆过。
  final bool split;

  const MergedAuthor({
    this.groupId = '',
    required this.name,
    this.files = const [],
    this.works = 0,
    this.av = '',
    this.bio = '',
    this.auto = false,
    this.split = false,
  });

  /// 这张卡包含哪些基础库。
  Set<String> get libs => {for (final f in files) f.lib};

  /// 这张卡是否包含指定基础库。
  bool hasLib(String lib) => files.any((f) => f.lib == lib);

  /// 这张卡在指定基础库里的目录名（没有则为空串）。
  String dirIn(String lib) {
    for (final f in files) {
      if (f.lib == lib) return f.authorDir;
    }
    return '';
  }

  /// 成员数。
  int get fileCount => files.length;

  static MergedAuthor? fromJson(Object? v) {
    if (v is! Map) return null;
    final name = '${v['name'] ?? ''}'.trim();
    final raw = v['files'];
    final files = <({String lib, String authorDir})>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is! Map) continue;
        final lib = '${e['lib'] ?? ''}'.trim();
        final dir = '${e['authorDir'] ?? ''}'.trim();
        if (lib.isEmpty || dir.isEmpty) continue;
        files.add((lib: lib, authorDir: dir));
      }
    }
    if (name.isEmpty && files.isEmpty) return null;
    return MergedAuthor(
      groupId: '${v['groupId'] ?? ''}'.trim(),
      name: name,
      files: files,
      works: intOf(v['works']),
      av: '${v['av'] ?? ''}'.trim(),
      bio: '${v['bio'] ?? ''}'.trim(),
      // 布尔判定只能走 `json_num.boolOf`：`== true` 会把 `1` / `"true"`
      // 当成假，而服务端两种都可能发。
      auto: boolOf(v['auto']),
      split: boolOf(v['split']),
    );
  }
}

/// 解析 `/api/unit/authors.json` 的响应为卡片列表（**唯一解析点**）。
List<MergedAuthor> mergedAuthorsFromJson(Object? raw) {
  if (raw is! Map) return const [];
  final cards = raw['cards'];
  if (cards is! List) return const [];
  final out = <MergedAuthor>[];
  for (final c in cards) {
    final m = MergedAuthor.fromJson(c);
    if (m != null) out.add(m);
  }
  return out;
}

/// 按基础库范围过滤卡片：只保留在 [lib] 里有目录的卡。
///
/// 基础库页要显示的是「这个库里的作者」，但每张卡的内容（作品数、头像）
/// 是**全组合计**——这才是「合并」，而不是「把别的库的东西拿来显示」。
List<MergedAuthor> cardsInLib(List<MergedAuthor> all, String lib) {
  final want = lib.trim();
  if (want.isEmpty) return all;
  return [
    for (final a in all)
      if (a.hasLib(want)) a
  ];
}

/// 按作者名找卡（合并后应当只有一张）。
MergedAuthor? cardOfName(List<MergedAuthor> all, String name) {
  final want = name.trim();
  if (want.isEmpty) return null;
  for (final a in all) {
    if (a.name == want) return a;
  }
  return null;
}
