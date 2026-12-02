/// 作者页的「作者挂载」面板：**按基础库**，没有目录树。
///
/// owner 2026-11-28（第三次提同一件事）：
/// > 「差分合并点了没用，分开的还是分开，旧逻辑和新的还是一起混在一起」
///
/// 旧实现有三个致命问题，全在本文件里：
///  1. 渲染的数据是 `/api/author/mounts` 的 `items`——**逐个目录**的平铺列表；
///     合并只会写一个 group 记录，`items` 永远不变，所以「点了没用」。
///  2. 合并 / 拆出 / 编辑成员三套对话框并存，都要用户理解「文件夹」这一层。
///  3. 目录树勾选控件在这里也有第四份拷贝（0.9.374 起整套删除，只剩
///     按基础库勾选）。
///
/// 现在只按**基础库**说话：
///  - 已合并 → 一张卡显示「N 个基础库」，可拆出某几个库；
///  - 未合并 → 列出这些库，点「合并成一个作者」。
///
/// 合并结果从 `/api/unit/authors.json?unit=` 读（那是唯一会变的地方）。
library;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert' show jsonEncode;

import 'api_timeout.dart';
import 'api_url.dart' show joinApiUrl;
import 'count_label.dart';
import 'error_text.dart';
import 'http_error_text.dart';
import 'http_json.dart';
import 'json_num.dart';
import 'label_fallback.dart';
import 'loading_view.dart';
import 'main.dart' show cfg;
import 'rel_path.dart' show lastRelName, normalizeRelPath;
import 'text_numerals.dart';
import 'text_styles.dart';
import 'toast.dart';
import 'ui_copy.dart';
import 'author_avatar_store.dart'
    show
        authorAvatarApiErrorText,
        authorAvatarClearBody,
        authorAvatarSetBody,
        isServerAvatarFileName,
        kAuthorAvatarSetPath,
        serverAvatarFileFromPath;
import 'author_uid_index.dart' show authorNameForms;
import 'confirm_dialog.dart';
import 'split_libs_dialog.dart';
import 'unit_author_groups.dart';
import 'unit_author_post.dart';

/// 一个单元库里「这位作者」的合并卡。
class _UnitCard {
  final String unit;
  final String groupId;
  final String name;
  final List<AuthorGroupFile> files;
  final bool auto;
  final int works;

  const _UnitCard({
    required this.unit,
    required this.groupId,
    required this.name,
    required this.files,
    this.auto = false,
    this.works = 0,
  });

  /// 卡里出现的不同基础库（保持出现顺序）。
  List<String> get libs {
    final seen = <String>{};
    final out = <String>[];
    for (final f in files) {
      if (seen.add(f.lib)) out.add(f.lib);
    }
    return out;
  }
}

/// 打开作者挂载面板。
Future<bool?> showAuthorMountSheet({
  required BuildContext context,
  required String authorName,
  required String base,
  required Map<String, String> headers,
  http.Client? client,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _AuthorMountSheet(
      authorName: authorName,
      base: base,
      headers: headers,
      client: client,
    ),
  );
}

class _AuthorMountSheet extends StatefulWidget {
  const _AuthorMountSheet({
    required this.authorName,
    required this.base,
    required this.headers,
    this.client,
  });

  final String authorName;
  final String base;
  final Map<String, String> headers;
  final http.Client? client;

  @override
  State<_AuthorMountSheet> createState() => _AuthorMountSheetState();
}

class _AuthorMountSheetState extends State<_AuthorMountSheet> {
  AuthorMounts mounts = AuthorMounts.empty;

  /// 单元库 rel → 该作者在那里的合并卡（没有则为 null：说明目录还没归组）。
  Map<String, _UnitCard?> cards = <String, _UnitCard?>{};

  bool loading = true;
  bool busy = false;
  String? err;

  /// 头像设置卡的状态（批 A 客户端接线的唯一入口）。
  ///
  /// 为什么放在这里而不是作者主页：服务端把头像登记在
  /// **基础库**维度（`LIBDIR/manual_avatars.json` 的 `libs[lib][author]`）。
  /// 「这个作者在哪些基础库里」本来就只有这个面板知道，所以「在哪一个库里
  /// 设置头像」也只有这里能选。作者主页那层只会默认用 `primaryLib`——作者
  /// 分布在 A/B 两个库、主页停在 B 时，用户想给 A 设头像就完全没有入口。
  bool _avatarBusy = false;

  /// 当前服务端登记的文件（`v`）；空串＝没有服务端覆盖。
  String _serverAvatarFile = '';

  /// 这个登记**有没有对应的可选文件**（0.9.411）。
  ///
  /// 服务端白名单只吃 jpg/jpeg/png/webp，而 `authors.json` 的 `av` 可以是
  /// 用户直接放进 `<库>/.avatars/` 的 gif/avif 等——登记有效、图也在显示，
  /// 但它不在 [isServerAvatarFileName] 的候选里。此前的读回把这种情况
  /// 留成空串（卡片写「自动」），又把 `_avatarFiles` 留空（按钮写
  /// 「库里没有可选头像文件」）——两句话都是假的：有登记，库里有文件。
  /// 只多一个事实位，不新增判定：「能不能当候选」仍只问 isServerAvatarFileName。
  bool _serverAvatarOtherExt = false;

  /// 读回失败时不阻断合并面板：只把原因写在这一张卡上。
  String? _avatarErr;

  /// `<库>/.avatars/` 下可注册的图片文件名（服务端白名单内）。
  List<String> _avatarFiles = const <String>[];

  /// 候选文件名 → 它所在的库。`.avatars` 目录按库扫描，同一个文件名可能在
  /// 多个库里都有；选头像前要按**选中的那个库**拼预览地址与鉴权头，否则跨库
  /// 预览会 401（与 `author_avatar_view` 的路由规则同一条）。
  Map<String, String> _avatarFileLib = const <String, String>{};

  /// 基础库 → 该作者在 `authors.json` 里登记的裸名。
  ///
  /// 服务端的键有 `张三` 与 `@张三` 两种（见 [authorNameForms]），注册表按
  /// 调用方传进来的原样存。用**页面上的名字**去写，会在键为 `@张三` 的库里
  /// 多出一条 `张三` 记录——两条并存、`manualAvatarUrl` 取哪条取决于库里
  /// 的名字，看上去就是「设置成功但头像没变」。这里按库取真实键再写。
  final Map<String, String> _avatarAuthorByLib = <String, String>{};

  http.Client? _ownClient;
  http.Client get _client => widget.client ?? (_ownClient ??= http.Client());

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _ownClient?.close();
    super.dispose();
  }

  Future<void> load() async {
    if (mounted) setState(() => loading = true);
    try {
      final r = await _client
          .get(Uri.parse(authorMountsUrl(widget.base, widget.authorName)),
              headers: widget.headers)
          .timeout(kTimeoutRead);
      throwIfHttpFailed(r.statusCode);
      final m = AuthorMounts.fromJson(jsonOf(r));
      // 合并结果只体现在 `/api/unit/authors.json`：逐单元取一次。
      final found = <String, _UnitCard?>{};
      for (final unit in m.units) {
        found[unit] = await _cardOf(unit, m);
      }
      if (!mounted) return;
      setState(() {
        mounts = m;
        cards = found;
        err = null;
        loading = false;
      });
      // 头像状态是**同一份 `mounts` 的派生**（哪个库、哪个真实作者键），
      // 所以跟在主加载之后读一次；失败只影响这一张卡。
      // 头像卡读的是**同一份挂载结果**派生出来的库列表与真实作者键；
      // 先落一次（即便后面读回失败，写路径也已经有正确的键可用）。
      _fillAvatarAuthors();
      await _loadAvatarState();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        err = errorText(e);
        loading = false;
      });
    }
  }

  /// 从单元库的合并卡里找出「这位作者」的那一张。
  ///
  /// 判定用 `lib|authorDir` 集合相交：作者改名后目录名可能和显示名不同，
  /// 名字比对会漏；目录身份才是稳定的。
  Future<_UnitCard?> _cardOf(String unit, AuthorMounts m) async {
    final mine = <String>{
      for (final i in m.items)
        if (i.unitRel == unit) '${i.lib}|${i.authorDir}',
    };
    if (mine.isEmpty) return null;
    try {
      final ur = await _client
          .get(Uri.parse(unitAuthorsUrl(widget.base, unit)),
              headers: widget.headers)
          .timeout(kTimeoutRead);
      if (ur.statusCode != 200) return null;
      final raw = jsonOf(ur);
      if (raw is! Map) return null;
      final list = raw['cards'];
      if (list is! List) return null;
      for (final c in list) {
        if (c is! Map) continue;
        final fs = c['files'];
        if (fs is! List) continue;
        final files = <AuthorGroupFile>[];
        var hit = false;
        for (final f in fs) {
          final g = AuthorGroupFile.fromJson(f);
          if (g == null) continue;
          files.add(g);
          if (mine.contains(g.key)) hit = true;
        }
        if (!hit) continue;
        return _UnitCard(
          unit: unit,
          groupId: '${c['groupId'] ?? ''}'.trim(),
          name: '${c['name'] ?? ''}'.trim(),
          files: files,
          auto: boolOf(c['auto']),
          works: intOf(c['works']),
        );
      }
    } catch (_) {}
    return null;
  }

  String _libLabelOf(String lib) {
    for (final i in mounts.items) {
      if (i.lib == lib) return libLabelOf(i.lib, i.libName);
    }
    return lib;
  }

  Future<void> _send(UnitAuthorRequest req, String unit) async {
    setState(() => busy = true);
    try {
      await postUnitAuthorRequest(
        _client,
        base: widget.base,
        unit: unit,
        headers: widget.headers,
        req: req,
      );
      await load();
      if (!mounted) return;
      _toast('已保存');
    } catch (e) {
      if (!mounted) return;
      _toast(errorText(e), bad: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _toast(String msg, {bool bad = false}) =>
      showToast(this, msg, bad: bad);

  // ── 批 A：服务端头像 set / clear（唯一一处写 `manual_avatars.json` 的客户端入口）

  /// 面板里出现的基础库（按出现顺序）。
  ///
  /// 从 `mounts.items` 取而不是 `cards`：`cards` 只有「已归组」的单元库才有
  /// 条目，未归组的作者会在这里读到空表——头像卡会整块消失，用户看不到
  /// 任何入口也不知道为什么。
  List<String> get _libs {
    final seen = <String>{};
    final out = <String>[];
    for (final i in mounts.items) {
      if (seen.add(i.lib)) out.add(i.lib);
    }
    return out;
  }

  /// 先把「库 → 该作者在该库里的真实键」铺好（不依赖任何网络请求）。
  ///
  /// 服务端的作者键存在 `张三` / `@张三` 两种写法，注册表按传进来的原样存；
  /// 用页面上的名字去写，会在键为 `@张三` 的库里多出一条同义记录——看上去
  /// 就是「设置成功但头像没变」。挂载结果里本来就有作者目录名，用它拼出
  /// 两种候选写法，读回成功后再用索引里的**确切键**覆盖。
  void _fillAvatarAuthors() {
    final page = widget.authorName.trim();
    // 默认先用**裸名**：作者目录名常带分组前缀（如 `A`+作者名），拿它去写
    // 会在注册表里多出一条读不回来的记录。读回成功后由索引里的确切键覆盖。
    final fallback = page.replaceFirst(RegExp(r'^@+'), '').trim();
    for (final lib in _libs) {
      if (fallback.isEmpty) continue;
      _avatarAuthorByLib[lib] = fallback;
    }
  }

  /// 读回：该作者在各库的**注册表条目**与 `<库>/.avatars/` 的文件清单。
  ///
  /// 数据全部来自已有的只读接口，不新增服务端接口：
  ///  - 注册项：`/api/authors.json?lib=` 的 `av` 字段，形如
  ///    `/media/<lib>/.avatars/<file>`（服务端 `manualAvatarUrl` 的输出）；
  ///  - 文件清单：`/api/folders?lib=` 里 `rel` 以 `.avatars` 结尾那一项的
  ///    `dirs`（失败就只显示「没有可选文件」，不阻断合并）。
  Future<void> _loadAvatarState() async {
    final libs = _libs;
    if (libs.isEmpty) {
      if (mounted) setState(() => _avatarErr = null);
      return;
    }
    String? firstErr;
    var file = '';
    final files = <String>[];
    final fileLib = <String, String>{};
    final authors = <String, String>{};
    for (final lib in libs) {
      try {
        // 作者索引与其它页面同一档（`/api/authors.json` 是重读取：
        // 作者多的库索引 12s 读不完、20s 读得出，两档会给出「这里读不到、
        // 别处读得到」的两种结局）。
        final r = await _client
            .get(Uri.parse(joinApiUrl(widget.base, '/api/authors.json',
                query: {'lib': lib})),
                headers: widget.headers)
            .timeout(kTimeoutReadHeavy);
        if (r.statusCode != 200) {
          firstErr ??= authorAvatarApiErrorText(r.statusCode);
          continue;
        }
        final idx = jsonObjectOrEmpty(r);
        // 服务端有 /api/authors.json 两种形状：顶层就是「作者名 → 条目」，
        // 或包一层 {authors:{…}}（新版本）。只认一种会让另一版整块读不到。
        final table = idx['authors'] is Map
            ? Map<String, dynamic>.from(idx['authors'] as Map)
            : idx;
        // 匹配用**归一后的裸名**：索引里的键可能是 `张三`、`@张三`，也可能带
        // 分组前缀（`A` + 作者名）。只按页面名字精确查，后两种一个都查不到，
        // 头像卡永远显示「自动」而注册表里明明有记录（实测）。挑中的那个键
        // 才是写注册表时要用的名字。
        final forms = authorNameForms(widget.authorName);
        String? realKey;
        Map? info;
        Map? pageHit;
        for (final f in forms) {
          final hit = table[f];
          if (hit is Map && pageHit == null) pageHit = hit;
        }
        if (pageHit != null) {
          for (final f in forms) {
            if (table[f] is Map) {
              realKey = f;
              info = pageHit;
              break;
            }
          }
        } else {
          final wanted = <String>{
            for (final f in forms) f.replaceFirst(RegExp(r'^@+'), '').trim(),
          }..remove('');
          for (final e in table.entries) {
            final k = '${e.key}'.trim();
            final bare = k.replaceFirst(RegExp(r'^@+'), '').trim();
            // `A张三` / `张三`：结尾相同就算同一个人（前缀是目录分组）。
            final match = wanted.any((w) => bare == w || bare.endsWith(w));
            if (match && e.value is Map) {
              realKey = k;
              info = e.value as Map;
              break;
            }
          }
        }
        if (realKey == null || info == null) continue;
        authors[lib] = realKey;
        // 只认本面板真正能写的那一处：`<库>/.avatars/<file>`。
        // `@manual-avatar/<作者>/_avatar/<file>` 是旧上传链路（裁切上传）的
        // 登记，属于作者主页那一层；把它的文件名显示成这里「已手动」会让
        // 「恢复自动」清错对象——旧的裁切头像还在，画面一点没变。
        // 0.9.411：命中条件不再要求 `hit.file` 在候选白名单里。
        // [serverAvatarFileFromPath] 只按**路径形状**切三段，不看扩展名；
        // 扩展名白名单是「能不能作为候选」的另一条规则。旧写法把两条
        // 混在一起，于是用户放进 `.avatars` 的 gif 在服务端登记成功、
        // 卡片却永远显示「自动」。
        final av = '${info['av'] ?? ''}';
        final hit = serverAvatarFileFromPath(av);
        if (file.isEmpty && hit != null && hit.lib == lib) {
          file = hit.file;
        }
      } catch (e) {
        firstErr ??= errorText(e);
      }
    }
    // 文件清单来自 `/api/folders` 的 `folders[].dirs`（已有只读接口，
    // 不新增服务端接口）：`dirs` 是子项名，`<库>/.avatars` 下的图片即候选。
    // 只取**第一个**有文件的库：头像注册是「库内文件 → 作者」的映射，跨库
    // 列表会把 A 库的文件名拿给 B 库用，服务端会 404。
    for (final lib in libs) {
      try {
        final r = await _client
            .get(Uri.parse(joinApiUrl(widget.base, '/api/folders',
                query: {'lib': lib})),
                headers: widget.headers)
            .timeout(kTimeoutRead);
        if (r.statusCode != 200) continue;
        final j = jsonObjectOrEmpty(r);
        final list = listOf(j['folders']);
        for (final e in list) {
          if (e is! Map) continue;
          // 路径归一只有一处实现（`rel_path.normalizeRelPath`）。
          final rel = normalizeRelPath('${e['rel'] ?? ''}'.trim());
          if (!rel.endsWith('.avatars') && !rel.endsWith('/.avatars')) continue;
          final dirs = listOf(e['dirs']);
          for (final d in dirs) {
            final name = '${d is Map ? (d['name'] ?? d['n'] ?? '') : d}'.trim();
            if (name.isEmpty || !isServerAvatarFileName(name)) continue;
            if (!files.contains(name)) files.add(name);
            // 首个登记到这个名字的库胜出：候选按 `_libs` 顺序扫，与「同名文件
            // 多库都有」时用户看到的第一处一致。
            fileLib.putIfAbsent(name, () => lib);
          }
        }
        if (files.isNotEmpty) break;
      } catch (e) {
        firstErr ??= errorText(e);
      }
    }
    if (!mounted) return;
    // 有登记、但文件名不在候选白名单里：登记本身仍然有效（服务端照常
    // 下发这张图），只是它不能作为「从这里重选」的候选。保留原值，交给
    // 卡片说清楚，而不是把它抹成「自动」。
    final otherExt = file.isNotEmpty && !files.contains(file);
    setState(() {
      _serverAvatarFile = file;
      _serverAvatarOtherExt = otherExt;
      _avatarFiles = files;
      _avatarFileLib = fileLib;
      _avatarAuthorByLib
        ..clear()
        ..addAll(authors);
      _avatarErr = firstErr;
    });
  }

  /// 写入注册项（`POST /api/avatar/set {lib, author, file}`）。
  ///
  /// 名字用**该库索引里的真实键**（`_avatarAuthorByLib`）；拿不到就退回页面
  /// 上的名字——这时服务端会新建一条同义记录，功能不坏，只是需要一次重新读回
  /// 才看得到。
  Future<void> _setAvatar(String file) async {
    final lib = await _pickAvatarLib();
    if (lib == null || !mounted) return;
    final author = _avatarAuthorByLib[lib] ?? widget.authorName.trim();
    await _postAvatar(authorAvatarSetBody(
        lib: lib, author: author, file: file));
  }

  /// 清除注册项（`{lib, author, clear:true}`），文件保留可回滚。
  Future<void> _clearAvatar() async {
    final lib = await _pickAvatarLib();
    if (lib == null || !mounted) return;
    final author = _avatarAuthorByLib[lib] ?? widget.authorName.trim();
    await _postAvatar(
        authorAvatarClearBody(lib: lib, author: author),
        cleared: true);
  }

  Future<void> _postAvatar(Map<String, dynamic> body,
      {bool cleared = false}) async {
    final lib = '${body['lib']}';
    setState(() => _avatarBusy = true);
    try {
      final r = await _client
          .post(
            Uri.parse(joinApiUrl(widget.base, kAuthorAvatarSetPath,
                query: {'lib': lib})),
            headers: {...widget.headers, 'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(kTimeoutWrite);
      final j = jsonObjectOrEmpty(r);
      final bad = apiFailureText(r.statusCode, j,
          statusText: authorAvatarApiErrorText);
      if (bad != null) {
        if (mounted) {
          setState(() => _avatarBusy = false);
          _toast(bad, bad: true);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _avatarBusy = false;
        _avatarErr = null;
        _serverAvatarFile =
            cleared ? '' : '${j['v'] ?? body['file'] ?? ''}'.trim();
      });
      _toast(cleared ? '已恢复自动头像（跨设备生效）' : '已设为该作者头像');
    } catch (e) {
      if (!mounted) return;
      setState(() => _avatarBusy = false);
      _toast(errorText(e), bad: true);
    }
  }

  /// 把该单元库里的这几处合并成一位作者。
  ///
  /// 服务端 `merge` 需要一个**落盘的组**；合并后 `/api/unit/authors.json`
  /// 才会显示成一张卡——所以这里合并完必须重新 load。
  Future<void> _mergeUnit(String unit) async {
    final files = <AuthorGroupFile>[
      for (final i in mounts.items)
        if (i.unitRel == unit) AuthorGroupFile(lib: i.lib, authorDir: i.authorDir),
    ];
    if (files.length < 2) return;
    final req = UnitAuthorRequest(
      unit: unit,
      action: UnitAuthorAction.merge,
      name: widget.authorName,
      files: files,
    );
    final bad = req.error;
    if (bad != null) {
      _toast(bad, bad: true);
      return;
    }
    await _send(req, unit);
  }

  /// 自由选择归属：勾选哪些基础库属于这位作者。
  ///
  /// owner 2026-12-01：「挂载还是不能自由选择拆分合并」。
  ///
  /// 此前只有两个死板的动作：「拆出」（只能把组一分为二）与「合并全部」
  /// （把该单元库里该名字的所有目录合成一团）。服务端其实早就有第三个动作
  /// `setFiles`（直接指定组成员），客户端从来没调过——于是用户没法表达
  /// 「这几个归他、那几个不归他」。
  ///
  /// 这里用同一个对话框（勾选列表）收集目标成员，再发 `setFiles`：
  ///  - 只有一组时等价于「改这一组的成员」；
  ///  - 还没落盘（自动合并）时先 merge 出一个真组再用它的 id。
  Future<void> _pickMembers(String unit) async {
    // 该单元库里该作者的全部目录（含已归组与未归组的）。
    final all = <AuthorGroupFile>[
      for (final i in mounts.items)
        if (i.unitRel == unit)
          AuthorGroupFile(lib: i.lib, authorDir: i.authorDir),
    ];
    if (all.length < 2) {
      _toast('这个作者只有一个基础库，无需选择归并', bad: true);
      return;
    }
    final libs = <String>[];
    for (final f in all) {
      if (!libs.contains(f.lib)) libs.add(f.lib);
    }

    final card = cards[unit];
    // 当前已归入这一组的库＝预勾选；没有组时默认全选（保持现状）。
    final current = card == null
        ? <String>{...libs}
        : <String>{for (final f in card.files) f.lib};

    final picked = await pickLibsToSplit(
      context,
      libs: libs,
      labelOf: _libLabelOf,
      keyPrefix: 'ams-members',
      initial: current,
      title: '选择属于这位作者的基础库',
      hint: '勾选这个作者包含哪些库的目录；没勾的库里他的目录会被当独立作者。'
          '只改分组，不动任何目录与作品文件。',
      confirmLabel: '保存',
    );
    if (picked == null || picked.isEmpty || !mounted) return;

    final files = <AuthorGroupFile>[
      for (final f in all)
        if (picked.contains(f.lib)) f,
    ];

    // 还没有落盘组：先 merge 出一个，再 setFiles 精确指定成员。
    String gid = card?.groupId ?? '';
    if (gid.isEmpty || (card?.auto ?? false)) {
      await _send(
        UnitAuthorRequest(
          unit: unit,
          action: UnitAuthorAction.merge,
          name: widget.authorName,
          files: files,
        ),
        unit,
      );
      if (!mounted) return;
      final fresh = cards[unit];
      gid = fresh?.groupId ?? '';
      if (gid.isEmpty) {
        _toast('保存后没有拿到组标识，请重新打开面板再看', bad: true);
        return;
      }
      // merge 已按所选成员建组，不必再发一次 setFiles。
      return;
    }

    final req = UnitAuthorRequest(
      unit: unit,
      action: UnitAuthorAction.setFiles,
      groupId: gid,
      name: widget.authorName,
      files: files,
    );
    final bad = req.error;
    if (bad != null) {
      _toast(bad, bad: true);
      return;
    }
    await _send(req, unit);
  }

  /// 拆出：选出要**分出去**的基础库。
  ///
  /// 一个作者在一个基础库里只有一个目录，所以按基础库勾与按目录勾等价。
  /// 自动合并的卡没有落盘组，先 `merge` 固定成组再 `split`。
  Future<void> _splitCard(_UnitCard c) async {
    final libs = c.libs;
    if (libs.length < 2) {
      _toast('这个作者只有一个基础库，无需拆分', bad: true);
      return;
    }
    final picked = await pickLibsToSplit(
      context,
      libs: libs,
      labelOf: _libLabelOf,
      keyPrefix: 'ams',
    );
    if (picked == null || !mounted) return;

    // 服务端 split 的语义：`files` 是要搬进新组的那一份，原组留其余。
    final moveOut = <AuthorGroupFile>[
      for (final f in c.files)
        if (picked.contains(f.lib)) f,
    ];
    final keep = <AuthorGroupFile>[
      for (final f in c.files)
        if (!picked.contains(f.lib)) f,
    ];
    if (moveOut.isEmpty || keep.isEmpty) return;

    // 还没落盘的手动组（自动合并 / 无 groupId）：先 merge 出一个真组。
    if (c.groupId.isEmpty || c.auto) {
      final before = c.groupId;
      await _send(
        UnitAuthorRequest(
          unit: c.unit,
          action: UnitAuthorAction.merge,
          name: c.name.isEmpty ? widget.authorName : c.name,
          files: c.files,
        ),
        c.unit,
      );
      if (!mounted) return;
      // merge 建的是新组：重新读一次拿到它的 id，再拆分。
      final fresh = cards[c.unit];
      final gid = (fresh != null && fresh.groupId.isNotEmpty)
          ? fresh.groupId
          : before;
      if (gid.isEmpty) {
        _toast('合并后没有拿到组标识，请重新打开面板再拆', bad: true);
        return;
      }
      // 用新组成员重新拆：搬走 moveOut，其余留原组。
      await _send(
        UnitAuthorRequest(
          unit: c.unit,
          action: UnitAuthorAction.split,
          groupId: gid,
          name: widget.authorName,
          files: moveOut,
          groupFiles: c.files,
        ),
        c.unit,
      );
      return;
    }

    final req = UnitAuthorRequest(
      unit: c.unit,
      action: UnitAuthorAction.split,
      groupId: c.groupId,
      name: widget.authorName,
      files: moveOut,
      groupFiles: c.files,
    );
    final bad = req.error;
    if (bad != null) {
      _toast(bad, bad: true);
      return;
    }
    await _send(req, c.unit);
  }

  Future<void> _dissolve(_UnitCard c) async {
    if (c.groupId.isEmpty) {
      _toast('这个作者还没合并成分组，无需解散', bad: true);
      return;
    }
    // 纯文本确认框走 `confirmAction`（唯一实现）：这个文件此前自己拼了一份，
    // 与另外十几处只差按钮颜色与「取消在左」的约定靠手抄。
    final ok = await confirmAction(
      context,
      title: '解散合并',
      message: '把「${c.name.isEmpty ? widget.authorName : c.name}」'
          '在 ${c.libs.length} 个基础库的目录拆回各自独立？'
          '只删分组记录，不动任何作者目录与作品文件。',
      confirmLabel: '解散',
      confirmKey: const ValueKey('ams-dissolve-ok'),
    );
    if (!ok) return;
    await _send(
      UnitAuthorRequest(
        unit: c.unit,
        action: UnitAuthorAction.delete,
        groupId: c.groupId,
      ),
      c.unit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(children: [
              const Icon(Icons.folder_shared_outlined, size: 18),
              const SizedBox(width: 8),
              const Text(kAuthorMountTitle,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (busy)
                const SizedBox(width: 16, height: 16, child: InlineSpinner()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              '同一单元库里同名的作者目录默认就是同一位作者。这里按基础库列出他的分布：'
              '要分开某几个库，点「拆出」；要合回去，点「合并」。',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ),
          const Divider(height: 1),
          Flexible(child: _body(cs)),
        ]),
      ),
    );
  }

  Widget _body(ColorScheme cs) {
    if (loading) {
      return const Padding(padding: EdgeInsets.all(28), child: LoadingView());
    }
    if (err != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(err!, textAlign: TextAlign.center, style: kHintTextStyle),
          const SizedBox(height: 12),
          FilledButton(onPressed: load, child: const Text('重试')),
        ]),
      );
    }
    if (mounts.items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('没有找到这个作者的目录',
            textAlign: TextAlign.center, style: kHintTextStyle),
      );
    }

    final units = mounts.units;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            '共 ${mounts.libCount} 个基础库 · ${mounts.dirCount} 个文件夹'
            '${mounts.sameUnitOnly ? ' · 同一单元库内' : ' · 跨 ${units.length} 个单元库'}',
            // L14：三个计数都会随作者目录变化，比例字形下 9→10、999→1000
            // 位数一变，后面的「个基础库/个文件夹」起点就横挪。走唯一出口，
            // 11.5px / grey 原样保留。
            style: withTabularNumerals(
                const TextStyle(fontSize: 11.5, color: Colors.grey)),
          ),
        ),
        for (final u in units) _unitSection(u, cs),
        // 头像卡放**最末**：它是「这位作者在哪些库里」的延伸动作（按库登记），
        // 主内容是合并卡；放在顶部会把合并入口挤下去。
        if (_libs.isNotEmpty) _avatarCard(cs),
      ],
    );
  }

  /// 服务端头像卡：【设置头像】从 `<库>/.avatars/` 里选一个文件、【恢复自动】清登记。
  ///
  /// 服务端 `POST /api/avatar/set` 两头都走这一个接口（`{lib,author,file}` /
  /// `{lib,author,clear:true}`），客户端不另写一套。写成功即跨设备生效
  /// （服务端写 `manual_avatars.json` 并清 `manualAvatarsCache`）。
  Widget _avatarCard(ColorScheme cs) {

    final libCount = _libs.length;
    final scope = libCount == 1 ? _libLabelOf(_libs.first) : '$libCount 个基础库';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.account_circle_outlined, size: 15, color: cs.primary),
            const SizedBox(width: 6),
            // 当前头像的**同一张图**：卡上只说「已手动 / 自动」时，用户没法判断
            // 目标库里那张到底是什么样子。预览与选图列表共用 `_avatarPreviewUrl`，
            // 库按登记路由——多库同名文件不会在这里显示成别人的图。
            if (_serverAvatarFile.isNotEmpty) ...[
              SizedBox(
                width: 22,
                height: 22,
                child: ClipOval(
                  child: Image.network(
                    _avatarPreviewUrl(_serverAvatarFile),
                    headers: widget.headers,
                    width: 22,
                    height: 22,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.person_outline, size: 14),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text('头像（服务端，跨设备）',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (_serverAvatarFile.isEmpty ? Colors.grey : cs.primary)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                  _avatarBusy
                      ? '写入中…'
                      : (_serverAvatarFile.isEmpty ? '自动' : '已手动'),
                  style: TextStyle(
                      fontSize: 10,
                      color: _serverAvatarFile.isEmpty
                          ? Colors.grey
                          : cs.primary)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            _serverAvatarFile.isEmpty
                ? '当前用爬虫/自动结果 · 目标：$scope'
                : '$scope · $_serverAvatarFile',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: Colors.grey),
          ),
          if (_avatarErr != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_avatarErr!,
                  style: TextStyle(fontSize: 10.5, color: cs.error)),
            ),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, children: [
            FilledButton.tonalIcon(
              key: const ValueKey('ams-avatar-set'),
              onPressed: (_avatarBusy || _avatarFiles.isEmpty)
                  ? null
                  : _pickAvatarFile,
              icon: const Icon(Icons.photo_library_outlined, size: 16),
              label: Text(_avatarFiles.isEmpty
                  ? (_serverAvatarOtherExt
                      ? '库里没有可注册的图（现有头像不在白名单内）'
                      : '库里没有可选头像文件')
                  : '设置头像（${_avatarFiles.length} 个可选）'),
            ),
            if (_serverAvatarFile.isNotEmpty)
              TextButton.icon(
                key: const ValueKey('ams-avatar-clear'),
                onPressed: _avatarBusy ? null : _clearAvatar,
                icon: const Icon(Icons.restart_alt, size: 16),
                label: const Text('恢复自动'),
              ),
          ]),
        ]),
      ),
    );
  }

  /// 候选头像的预览地址：`<选中库>/.avatars/<文件名>`。
  ///
  /// 库取自文件登记表而不是「当前库」：同一个文件名在多个库里都存在时，
  /// 用错的库会让预览 401，而用户会把「看不到图」当成「这张图坏了」。
  /// 拼地址走与播放页封面同一条链（`cfg.mediaUrl` → `media` →
  /// `libMediaPrefix` → `baseFor` → `encodeMediaPath`），不在这里另写一份
  /// `/api/media?...`：两份拼法只差转义与按库路由时，带 `#` / 空格的文件名
  /// 就会一条能显示、一条 404。
  String _avatarPreviewUrl(String name) {
    // 登记表缺项（理论上不会）时退回首个库：宁可预览可能 401，也不让
    // 列表整块变成占位图。
    final lib = _avatarFileLib[name] ?? _libs.firstOrNull ?? '';
    return cfg.mediaUrl('.avatars/$name', lib: lib);
  }

  /// 从 `<库>/.avatars/` 的文件里选一个注册；选中即刻写服务端。
  Future<void> _pickAvatarFile() async {
    final nav = Navigator.of(context, rootNavigator: true);
    final file = await nav.push<String>(MaterialPageRoute<String>(
      builder: (_) => _AvatarFilePickPage(
        files: _avatarFiles,
        urlOf: _avatarPreviewUrl,
        headersOf: widget.headers,
      ),
    ));
    if (file == null || !mounted) return;
    await _setAvatar(file);
  }

  /// 设置头像的**目标库**：只有一个库时就是它；多个库时由用户选。
  ///
  /// 不默认"主库"：头像登记是库维度的，猜错库的后果是「设置成功但画面没变」，
  /// 用户还得再猜一次是哪个库错了。
  ///
  /// 选库走**页面**而不是再开一张 modal：本面板自己就是一张
  /// `showModalBottomSheet`（挂在根导航器上），在它里面再开一张 modal 会
  /// 叠成同高的第二张——两张 72% 屏高的面板互相盖住，用户只看到「按了没反应」。
  /// 实测确认：按下后 BottomSheet 计数从 1 变 2，但可见高度没变。
  Future<String?> _pickAvatarLib() async {
    final libs = _libs;

    if (libs.isEmpty) return null;
    if (libs.length == 1) return libs.first;
    return Navigator.of(context, rootNavigator: true).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => _AvatarLibPickPage(
          title: '为哪一个基础库设置头像',
          libs: libs,
          labelOf: _libLabelOf,
        ),
      ),
    );
  }

  Widget _unitSection(String unit, ColorScheme cs) {
    final items = [for (final i in mounts.items) if (i.unitRel == unit) i];
    final libs = <String>[];
    for (final i in items) {
      if (!libs.contains(i.lib)) libs.add(i.lib);
    }
    final card = cards[unit];
    // 「已合并」= 这张卡里包含 ≥2 个基础库。单库没有可合并的东西。
    final merged = card != null && card.libs.length >= 2;
    // 未合并但分布在多个基础库：可以合并。
    final splittable = libs.length >= 2;
    final unitLabel = unit.isEmpty ? '无归属' : lastRelName(unit);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.layers_outlined, size: 15, color: cs.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(unitLabel.isEmpty ? unit : unitLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (merged ? cs.primary : Colors.grey).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(merged ? '已合并' : '分开 ${libs.length} 处',
                  style: TextStyle(
                      fontSize: 10,
                      color: merged ? cs.primary : Colors.grey)),
            ),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (final lib in (merged ? card.libs : libs))
              Chip(
                label: Text(_libLabelOf(lib),
                    style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ]),
          if (card != null && card.files.length > (merged ? 0 : 1))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${card.files.length} 个目录 · '
                '${card.name.isEmpty ? widget.authorName : card.name}'
                '${card.works > 0 ? ' · ${formatCount(card.works)} 作品' : ''}',
                style: const TextStyle(fontSize: 10.5, color: Colors.grey),
              ),
            ),
          if (splittable) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 4, children: [
              if (!merged)
                FilledButton.tonalIcon(
                  key: ValueKey('ams-merge-$unit'),
                  onPressed: busy ? null : () => _mergeUnit(unit),
                  icon: const Icon(Icons.merge_type, size: 16),
                  label: Text('合并这 ${libs.length} 处'),
                )
              else ...[
                TextButton.icon(
                  key: ValueKey('ams-split-$unit'),
                  onPressed: busy ? null : () => _splitCard(card),
                  icon: const Icon(Icons.call_split, size: 16),
                  label: const Text('拆出'),
                ),
                TextButton.icon(
                  key: ValueKey('ams-dissolve-$unit'),
                  onPressed: busy ? null : () => _dissolve(card),
                  icon: const Icon(Icons.link_off, size: 16),
                  label: const Text('解散'),
                ),
              ],
              // owner 2026-12-01：「挂载还是不能自由选择拆分合并」。
              // 「拆出」只能一分为二、「合并」只能全合，两种都不够用。
              // 这个入口直接勾「哪些库属于这位作者」，一个动作覆盖两种需求。
              TextButton.icon(
                key: ValueKey('ams-members-$unit'),
                onPressed: busy ? null : () => _pickMembers(unit),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('自定义归属'),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// 选基础库（设置/清除服务端头像时的目标库）。
///
/// 独立成页面而不是第二张 modal：面板本身是一张 72% 屏高的
/// `showModalBottomSheet`，再开一张同规格的 modal 会完全盖住它，
/// 看起来就是「点了没反应」。
class _AvatarLibPickPage extends StatelessWidget {
  const _AvatarLibPickPage({
    required this.title,
    required this.libs,
    required this.labelOf,
  });

  final String title;
  final List<String> libs;
  final String Function(String lib) labelOf;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        children: [
          for (final lib in libs)
            ListTile(
              key: ValueKey('ams-avatar-lib-$lib'),
              leading: const Icon(Icons.folder_outlined),
              title: Text(labelOf(lib)),
              onTap: () => Navigator.of(context).pop(lib),
            ),
        ],
      ),
    );
  }
}

/// 选头像文件（`<库>/.avatars/` 下的图片）。
///
/// 与 [_AvatarLibPickPage] 同一个理由：页面而不是叠一张 modal。
class _AvatarFilePickPage extends StatelessWidget {
  const _AvatarFilePickPage({
    required this.files,
    required this.urlOf,
    required this.headersOf,
  });

  final List<String> files;
  final String Function(String name) urlOf;
  final Map<String, String> headersOf;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('选一张作头像（库内 .avatars）')),
      body: files.isEmpty
          ? const Center(child: Text('库里没有可用的头像文件'))
          : ListView(
              children: [
                for (final f in files)
                  ListTile(
                    key: ValueKey('ams-avatar-file-$f'),
                    // owner 2026-11-29：「选头像只有文件名，不知道长什么样」——
                    // 这里只做**清单预览**（缩略图 + 文件名），判定仍由服务端
                    // 白名单与 /api/avatar/set 决定，客户端不另做图片检查。
                    leading: SizedBox(
                      width: 40,
                      height: 40,
                      child: ClipOval(
                        child: Image.network(
                          urlOf(f),
                          headers: headersOf,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.image_outlined, size: 18),
                        ),
                      ),
                    ),
                    title: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.of(context).pop(f),
                  ),
              ],
            ),
    );
  }
}
