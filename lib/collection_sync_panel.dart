import 'dart:convert';
import 'json_num.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'http_json.dart';
import 'http_error_text.dart';

import 'api_url.dart';
import 'collection_sync.dart';
import 'error_text.dart';
import 'toast.dart';
import 'loading_view.dart';
import 'text_numerals.dart';
import 'api_timeout.dart';

/// 单元库爬虫设置里的「同步源」区块（owner 2026-11-21 要求）。
///
/// 旧设置页有一个全局「同步源选择」入口，和具体单元库脱节；现在把
/// 与当前单元库同名的同步源直接放进该单元库的爬虫设置里：
/// - 目录名 `(2) 丝` ↔ 同步源 `丝`；
/// - 顶级单元库（如 `(2) douyin`）显示全部同步源；
/// - 勾选状态仍写回 `/api/settings`，因此主页/库选择页的可见性语义不变。
class CollectionSyncPanel extends StatefulWidget {
  final String base;
  final Map<String, String> headers;

  /// 当前注册库 id（用于 `/api/settings?lib=`）。
  final String libId;
  final String unitName;
  final String unitRel;
  final http.Client? client;
  final VoidCallback? onChanged;

  const CollectionSyncPanel({
    super.key,
    required this.base,
    required this.headers,
    required this.unitName,
    required this.unitRel,
    this.libId = '',
    this.client,
    this.onChanged,
  });

  @override
  State<CollectionSyncPanel> createState() => _CollectionSyncPanelState();
}

class _CollectionSyncPanelState extends State<CollectionSyncPanel> {
  List<CollectionSyncInfo> all = const <CollectionSyncInfo>[];
  int? defaultIdx;
  int accountCount = 0;
  bool loading = true;
  bool saving = false;
  String? err;

  /// 注入的客户端（测试/调用方复用）优先；否则本页自建一个并**在 dispose
  /// 关闭**。
  ///
  /// 此前是 `widget.client ?? http.Client()`：每个请求各建一个客户端、从不
  /// 关闭——保存一次要发 GET + POST，就是两条泄漏的 keep-alive 连接与两组
  /// 连接池；页面反复进出时越积越多。生命周期与页面同长才合理。
  http.Client? _ownClient;
  http.Client get _client => widget.client ?? (_ownClient ??= http.Client());

  Uri get _settingsUri {
    // 拼接走 `api_url.joinApiUrl`：`base` 带查询串 / 带尾斜杠 / 缺协议都已在
    // 那一条链上归一。旧写法 `'$base/api/settings$q'` 直接假设 base 里没有
    // 查询串——`http://nas:8090/?token=x` 会拼成 `...?token=x/api/settings?lib=...`，
    // 路径被塞进查询串，请求打到别处（只显示「加载失败」，看不出原因）。
    return Uri.parse(
        joinApiUrl(widget.base, '/api/settings',
            query: widget.libId.trim().isEmpty
                ? null
                : {'lib': widget.libId.trim()}));
  }

  List<CollectionSyncInfo> get visible => syncCollectionsForUnit(
        all,
        unitName: widget.unitName,
        unitRel: widget.unitRel,
      );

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
    setState(() {
      loading = true;
      err = null;
    });
    if (widget.base.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        loading = false;
        err = '未配置服务器地址';
      });
      return;
    }
    try {
      final r = await _client
          .get(_settingsUri, headers: widget.headers)
          .timeout(kTimeoutRead);
      throwIfHttpFailed(r.statusCode);
      final j = jsonMapOf(r);
      final list = parseCollectionSettings(j);
      if (!mounted) return;
      setState(() {
        all = list;
        defaultIdx = j['default'] == null ? null : intOf(j['default']);
        accountCount = j['accountCount'] == null
            ? list.where((e) => e.account).length
            : intOf(j['accountCount'], list.where((e) => e.account).length);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        err = errorText(e);
        loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      // 超时与 `load()` 同一条口径：断网时这个 POST 永不返回，界面就永远停在
      // 「保存中…」。0.9.324 给页面级请求统一补上限时漏了这一处——它是全仓库
      // 唯一走注入客户端（`_client`）的写请求，而当时的扫描器只认 `http.post`。
      final r = await _client
          .post(_settingsUri,
              headers: {...widget.headers, 'Content-Type': 'application/json'},
              body: jsonEncode({
                'default': defaultIdx,
                'collections': [
                  for (final c in all)
                    {'idx': c.idx, 'name': c.name, 'sync': c.sync}
                ],
              }))
          .timeout(kTimeoutWrite);
      throwIfHttpFailed(r.statusCode);
      final j = jsonMapOf(r);
      final list = parseCollectionSettings(j);
      if (!mounted) return;
      setState(() {
        all = list;
        defaultIdx = j['default'] == null ? null : intOf(j['default']);
        saving = false;
      });
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      failureToast(this, '同步源保存', errorText(e));
    }
  }

  void _toggle(CollectionSyncInfo c, bool value) {
    setState(() {
      final i = all.indexWhere((e) => e.idx == c.idx);
      if (i < 0) return;
      all[i] = CollectionSyncInfo(
        idx: c.idx,
        name: c.name,
        count: c.count,
        sync: value,
        inIndex: c.inIndex,
        account: c.account,
        customName: c.customName,
      );
      if (!value && defaultIdx == c.idx) {
        int? next;
        for (final e in all) {
          if (e.sync) {
            next = e.idx;
            break;
          }
        }
        defaultIdx = next;
      }
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = visible;
    final enabled = rows.where((e) => e.sync).length;
    return Column(
      key: const ValueKey('unit-sync-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.sync_alt, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('同步源',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          if (loading || saving)
            const SizedBox(
                width: 16,
                height: 16,
                child: InlineSpinner()),
        ]),
        const SizedBox(height: 4),
        Text(
          loading
              ? '正在读取账号同步源…'
              : err != null
                  ? failureLine('读取', err!)
                  : rows.isEmpty
                      ? '未找到与「${syncUnitLabel(widget.unitName, widget.unitRel)}」'
                          '同名的同步源'
                      : '该单元库对应 ${rows.length} 个同步源 · $enabled 个参与同步',
          // L14 第二十出口：每勾/取消一个同步源就重写一次，`9→10` 位数一变
          // 后面「个同步源 · … 个参与同步」的起点就横挪。走 text_numerals
          // 唯一出口，11px / onSurfaceVariant 原样保留。
          style: withTabularNumerals(
              TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
        ),
        if (err != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
                onPressed: load, child: const Text('重试读取同步源')),
          ),
        for (final c in rows)
          SwitchListTile(
            key: ValueKey('unit-sync-${c.idx}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            // L14 第二百一十六出口：每行副标题是 `N 个作品 · 参与同步…`，
            // 同步源的作品数随服务端同步进展变化（`999 → 1k`），比例字形下
            // 位数一变，后面「个作品」与「 · 参与同步」的起点就横挪。
            // 同一区块的摘要行（第二十出口）早已走唯一出口，这一行是漏抄。
            // 只换字体特性，字号/颜色仍由 ListTile 主题继承。
            subtitle: Text(
              c.subtitleWith(isDefault: defaultIdx == c.idx),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: withTabularNumerals(const TextStyle()),
            ),
            value: c.sync,
            onChanged: loading || saving ? null : (v) => _toggle(c, v),
          ),
        if (!loading && err == null && rows.isNotEmpty)
          Text(
            '未勾选的同步源不参与同步，也不会出现在主页/库选择页。',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
          ),
      ],
    );
  }
}
