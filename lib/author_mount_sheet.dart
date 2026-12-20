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

import 'dart:async';

import 'package:flutter/material.dart';

import 'dizi_route.dart';
import 'mount_revision.dart';
import 'package:http/http.dart' as http;
import 'dart:convert' show jsonEncode;

import 'api_timeout.dart';
import 'api_url.dart' show joinApiUrl;
import 'confirm_dialog.dart';
import 'count_label.dart';
import 'error_text.dart';
import 'http_error_text.dart';
import 'http_json.dart';
import 'json_num.dart';
import 'label_fallback.dart';
import 'loading_view.dart';
import 'main.dart' show cfg;
import 'rel_path.dart' show lastRelName, normalizeRelPath;
import 'status_color.dart';
import 'text_numerals.dart';
import 'text_styles.dart';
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
  /// 作者所在单元库 rel。
  ///
  /// owner 2026-12-04：「合并选项检测陈列的是全媒体库的！一再强调不要跨
  /// 单元库」。服务端 `/api/author/mounts` 此前不问单元库，把整个注册库
  /// 里同名的目录全列出来（实测 TestAuthorA 跨 TestUnitA/B/C 三个单元库
  /// 一起出现），用户看到的就是「候选里混进了别的单元库的库」。
  ///
  /// 传它之后服务端只在该单元库下的基础库里找候选，挂载不可能跨库。
  String unitRel = '',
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
      unitRel: unitRel,
      client: client,
    ),
  );
}

class _AuthorMountSheet extends StatefulWidget {
  const _AuthorMountSheet({
    required this.authorName,
    required this.base,
    required this.headers,
    this.unitRel = '',
    this.client,
  });

  final String authorName;
  final String base;
  final Map<String, String> headers;

  /// 作者所在单元库（服务端据此收敛候选，不跨单元库）。
  final String unitRel;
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

  /// 刷新失败但手里已有挂载结果时的顶部提示（不清空面板）。
  String? warn;

  /// 是否成功读到过一次挂载结果。首屏失败仍走错误页；已经有一份读数时，
  /// 后续刷新失败只挂 [warn]，不把合并卡/勾选草稿整块顶掉。
  bool _hasLoaded = false;

  /// 面板内的操作回执（**不用 SnackBar**）。
  ///
  /// owner 2026-12-02：「提示延迟很大而且放在底下的界面，设置的时候根本看不见」。
  ///
  /// 本面板是 72% 屏高的 modal bottom sheet，SnackBar 由 ScaffoldMessenger
  /// 画在**页面底部**——正好被这块面板盖住，用户勾完什么都看不到，只能靠
  /// 「有没有变化」猜。这里改成面板顶部的一行回执：一定在视野内，
  /// 也不用等 SnackBar 的入场动画。
  String _status = '';
  bool _statusBad = false;

  Timer? _statusTimer;

  /// 尚未保存的勾选草稿：单元库 rel → 勾选的库集合。
  ///
  /// owner 2026-12-02：「还是不行，现在不好选择了」。
  ///
  /// 根因：勾选框**每点一下立刻发请求并整页重载**。重载期间 `busy=true`
  /// 把所有勾选框禁用，重载回来又用服务端的新列表重画出全部行——
  /// 用户想连勾两个库时，第二个点在禁用状态上被吞掉；而且列表位置可能
  /// 变化，手一滑就点到别处。表现就是「不好选择」。
  ///
  /// 现在：勾选只改本地草稿，面板底部出现「保存」；一次提交一整套成员。
  /// 有未保存改动时，切换单元库或关闭面板前会提示。
  final Map<String, Set<String>> _draft = <String, Set<String>>{};

  /// 是否真有「未保存的改动」。
  ///
  /// owner 2026-12-04：「为什么每次改动完都要提示有一个改动未保存，
  /// 不管什么情况都要提示」。根因有两层：
  ///   1. 保存成功后 `_draft` 里那一条从没被清掉，`_draft.isNotEmpty` 永远为真；
  ///   2. 即使清掉了，服务端重载后 `saved` 可能已经与草稿相同（自动合并
  ///      把结果变成一致），此时「有草稿」也不等于「有改动」。
  ///
  /// 所以判定必须**逐条与当前已保存值比对**，而不是看表空不空。
  bool get _hasDraft {
    for (final e in _draft.entries) {
      final saved = <String>{...?cards[e.key]?.libs};
      if (!_setEquals(e.value, saved)) return true;
    }
    return false;
  }

  /// 关面板前检查未保存的勾选。
  ///
  /// 草稿只在本地，用户点外部区域直接关掉就会默默丢掉改动——
  /// 那正是「改了半天没生效」的另一种成因。有草稿时拦一下。
  Future<bool> _onWillPop() async {
    if (!_hasDraft) return true;
    final ok = await confirmAction(
      context,
      title: '还有未保存的选择',
      message: '你有 ${_draft.length} 个单元库的勾选还没保存，确定放弃吗？',
      confirmLabel: '放弃改动',
      confirmKey: const ValueKey('ams-discard-draft-ok'),
    );
    return ok;
  }

  /// 两个集合内容是否相同（用于判断草稿与已保存值有无差别）。
  static bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.every(b.contains);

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
    _statusTimer?.cancel();
    _ownClient?.close();
    super.dispose();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        // 手里已有读数时不置 loading：保存后的重读只是再取一遍，
        // 不能让整块合并卡先退回骨架（骨架会把勾选草稿的展示位置一起清空）。
        loading = !_hasLoaded;
        err = null;
        warn = null;
      });
    }
    try {
      final r = await _client
          .get(
              Uri.parse(authorMountsUrl(widget.base, widget.authorName,
                  unitRel: widget.unitRel)),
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
        _hasLoaded = true;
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
        loading = false;
        if (_hasLoaded) {
          // 失败时保留上次的合并结果：它是逐单元核对出来的，重新拉一次要
          // 多轮往返，抖一下就让用户重看空页面、丢掉刚勾的成员。
          warn = '${failureLine('刷新', errorText(e))}（显示的是上次结果）';
        } else {
          err = errorText(e);
        }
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
      // 广播：其他页面（基础库页/作者页/作者总览）据此重新取数。
      // 不做增量同步——分组是「谁和谁算一个人」的全局事实，
      // 增量必然漏，重新取一次最省事也最不会错。
      bumpMountRevision();
      if (!mounted) return;
      // 保存成功后必须清掉这一条草稿：否则面板关掉时 `_hasDraft` 仍为真，
      // 每次都弹「还有未保存的选择」——owner 2026-12-04 报的就是这个。
      setState(() => _draft.remove(unit));
      _toast('已保存');
    } catch (e) {
      if (!mounted) return;
      _toast(errorText(e), bad: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// 面板内回执：显示在顶部，3 秒后自动消失。
  ///
  /// 不再用 SnackBar——它画在页面底部，被这块 72% 高的面板整块盖住。
  void _toast(String msg, {bool bad = false}) {
    if (!mounted) return;
    setState(() {
      _status = msg;
      _statusBad = bad;
    });
    _statusTimer?.cancel();
    _statusTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _status = '');
    });
  }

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

  /// 改这一位作者包含哪些基础库（**唯一入口**）。
  ///
  /// owner 2026-12-02：「下面的设置按钮依旧混乱无比，用户根本看不懂」。
  ///
  /// 之前这里有四个按钮：合并 / 拆出 / 解散 / 自定义归属。它们其实在回答
  /// 同一个问题——「这位作者包含哪些基础库的目录」——却给了四种说法：
  ///   「合并这 N 处」是「全选」，「拆出」是「选出一部分」，
  ///   「解散」是「一个都不选」，「自定义归属」又是「随便选」。
  /// 用户要先想清楚自己在做哪种操作，才能选对按钮；而四种操作的边界
  /// （拆两次会怎样、解散后还能不能合并回来）没有任何地方说明。
  ///
  /// 现在只留一个动作：**每个基础库一行勾选框**。
  ///   勾上 = 这个库的目录属于这位作者（作品合并显示）
  ///   取消 = 这个库的目录不属于他（单独成卡）
  /// 勾选结果直接换算成「成员集合」发给服务端，不需要用户理解
  /// merge / split / delete 的区别——那三个协议动作由我们按结果挑选。
  Future<void> _applyMembers(String unit, Set<String> selectedLibs) async {
    // 该作者在**这个单元库里**的全部目录（scope）。
    final scope = <AuthorGroupFile>[
      for (final i in mounts.items)
        if (i.unitRel == unit)
          AuthorGroupFile(lib: i.lib, authorDir: i.authorDir),
    ];
    final files = <AuthorGroupFile>[
      for (final f in scope)
        if (selectedLibs.contains(f.lib)) f,
    ];
    // owner 2026-12-03：「还不允许全部取消挂载」。
    //
    // 空集是合法状态，含义是「这些库都不再归到这张卡」：服务端把
    // scope 内全部目录从各组摘掉即可，它们各自回到同名自动合并。
    // 之前 `if (selectedLibs.isEmpty) return;` 让这一操作静默无效。
    if (scope.isEmpty) return;

    // owner 2026-12-03：「挂载也没做好」。
    //
    // 旧做法按「手上这张卡」选 merge / setFiles：同一个作者可能**同时**
    // 存在手动组与自动合并组（实测 unit 0 有 70 张卡，其中大量 auto=true），
    // 于是只改到其中一张——点没在那张卡里的库，保存后毫无变化。
    //
    // 现在一次请求把 scope 内全部目录重新分配：服务端先把它们从所有组里
    // 摘掉，再按勾选建一张组。勾上的并进来、没勾的自然回到自动合并，
    // 两个方向都由同一个动作完成，不再依赖「他当前在哪张卡里」。
    final req = UnitAuthorRequest(
      unit: unit,
      action: UnitAuthorAction.setMembers,
      name: widget.authorName,
      files: files,
      scopeFiles: scope,
    );
    final bad = req.error;
    if (bad != null) {
      _toast(bad, bad: true);
      return;
    }
    await _send(req, unit);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 有未保存的勾选时拦住「点外部关闭 / 返回」：草稿只在本地，
    // 静默丢弃就是「改了没生效」的另一种成因。
    return PopScope(
      canPop: !_hasDraft,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _onWillPop();
        if (ok && mounted) Navigator.of(context).pop();
      },
      child: SafeArea(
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
          // 操作回执：放在**标题下方**，一定在视野内。
          // 旧实现用 SnackBar，被这块 72% 高的面板整块盖住，用户看不到。
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(children: [
                Icon(
                  _statusBad ? Icons.error_outline : Icons.check_circle_outline,
                  size: 15,
                  color: _statusBad ? cs.error : cs.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _status,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _statusBad ? cs.error : cs.primary,
                    ),
                  ),
                ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              '下面每个基础库一行：勾上＝他在这里的目录算同一位作者'
              '（作品合并显示）；取消＝单独成一张卡。改完立即保存。',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ),
          if (warn != null)
            Container(
              key: const ValueKey('ams-warn'),
              color: statusTint(kStatusWarn),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded,
                    size: 16, color: kStatusWarn),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(warn!,
                        style:
                            const TextStyle(fontSize: 11, color: kStatusWarn))),
              ]),
            ),
          const Divider(height: 1),
          Flexible(child: _body(cs)),
        ]),
      ),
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
            // L14：多库时 `scope` 是 `N 个基础库`（同一份读数在单元库挂载页
            // 已经走唯一出口）。加/拆一个库就重写一次：比例字形下 `9 个` →
            // `10 个` 位数一变，后面紧跟的「· 文件名」或「当前用爬虫/自动结果」
            // 起点就横挪。只换字体特性，10.5px / grey 原样。
            style: withTabularNumerals(
                const TextStyle(fontSize: 10.5, color: Colors.grey)),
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
              // L14 第二百三十八出口：头像卡主按钮上的「N 个可选」是这张
              // 卡片里唯一带数字的文案——从库里登记/注销一张候选图（或换作者、
              // 换库）就整段重写。比例字形下 `9 个可选 → 10 个可选` 位数一变，
              // 按钮宽度跟着跳，紧排在它后面的「恢复自动」一起横挪；同一张卡的
              // 两个计数（上面的「N 个库」、下面的「合计 N 作品」）早已走唯一
              // 出口，这里是同一规则的漏抄。只换字体特性，字号/颜色仍由按钮
              // 主题给，读数入口（`_avatarFiles.length`）与三种文案一字未动。
              label: Text(_avatarFiles.isEmpty
                  ? (_serverAvatarOtherExt
                      ? '库里没有可注册的图（现有头像不在白名单内）'
                      : '库里没有可选头像文件')
                  : '设置头像（${_avatarFiles.length} 个可选）',
                  style: withTabularNumerals(const TextStyle())),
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
    final file = await nav.push<String>(DiziRoute<String>(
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
      DiziRoute<String>(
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
    final unitLabel = unit.isEmpty ? '无归属' : lastRelName(unit);
    // 勾选状态：优先用未保存的草稿，没有草稿才用服务端当前值。
    final saved = <String>{...?card?.libs};
    final member = _draft[unit] ?? saved;
    final dirty = _draft.containsKey(unit) && !_setEquals(member, saved);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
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
          ]),
          const SizedBox(height: 2),
          // 每一行 = 一个基础库 + 一个勾选框。
          //   勾上 = 这个库里的目录算同一位作者（作品合并显示）
          //   取消 = 从他身上拆出去（单独成卡）
          //
          // 勾选**只改本地草稿**，不再每点一下就发请求。原因见 `_draft`：
          // 立即保存会让面板重载、控件短暂禁用，连勾两个库时第二个点会被吞，
          // 用户感受就是「不好选择」。
          for (final lib in libs)
            CheckboxListTile(
              key: ValueKey('ams-member-$unit-$lib'),
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: member.contains(lib),
              title: Text(_libLabelOf(lib),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5)),
              onChanged: (v) {
                      final next = <String>{...member};
                      if (v == true) {
                        next.add(lib);
                      } else {
                        next.remove(lib);
                      }
                      // owner 2026-12-03：「取消挂载自己那个库的文件夹还不允许，
                      // 还不允许全部取消挂载」。
                      //
                      // 这里原本有一条「至少要保留一个基础库」——那是**我加的**，
                      // owner 从没要求过。取消到手上一张都不剩是合法状态：
                      // 它只说明「这个库里他没有独立目录」，不代表数据出错。
                      // 全部取消同样合法：这个人在这几个库里都不再单独成卡，
                      // 各自回到同名自动合并即可。
                      setState(() {
                        if (_setEquals(next, saved)) {
                          _draft.remove(unit);
                        } else {
                          _draft[unit] = next;
                        }
                      });
                    },
            ),
          // 有未保存改动才显示这一行：一个「保存」＋一个「撤销」。
          if (dirty)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Row(children: [
                FilledButton.tonal(
                  key: ValueKey('ams-save-$unit'),
                  onPressed: busy
                      ? null
                      : () => _applyMembers(unit, _draft[unit] ?? saved),
                  child: const Text('保存'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: ValueKey('ams-undo-$unit'),
                  onPressed: busy
                      ? null
                      : () => setState(() => _draft.remove(unit)),
                  child: const Text('撤销'),
                ),
                const SizedBox(width: 8),
                // L14：这一行的库数是**本组勾选状态的即时读数**——勾/取消
                // 任一基础库就重写一次，`1 个库` → `10 个库` 位数一变，
                // 右边紧挨着「保存/撤销」两个按钮，整行会跟着横挪。
                // 走 text_numerals 唯一出口，11px / grey 原样。
                Text(
                  '${member.length} 个库',
                  style: withTabularNumerals(
                      const TextStyle(fontSize: 11, color: Colors.grey)),
                ),
              ]),
            ),
          if (card != null && card.works > 0)
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 8),
              // 同一张卡片的第二个计数（作品总数，`formatCount` 会换单位
              // `999 → 1k`），与上面「N 个库」同配方，只换字体特性。
              child: Text('合计 ${formatCount(card.works)} 作品',
                  style: withTabularNumerals(
                      const TextStyle(fontSize: 10.5, color: Colors.grey))),
            ),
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
