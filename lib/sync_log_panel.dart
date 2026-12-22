/// 同步日志面板：嵌在单元库「爬虫配置」页里。
///
/// - `GET /api/sync/logs?lib=&limit=`：按轮次展示时间/库/成功/失败/删除/耗时；
/// - `POST /api/sync/retry {runId, ids}`：失败项逐条重试或整轮重试。
///
/// 数据只来自服务端账本（保留 7 天），本页不读任何媒体文件。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'http_error_text.dart';
import 'http_json.dart';
import 'count_label.dart';

import 'sync_ledger.dart';
import 'error_text.dart';
import 'status_color.dart';
import 'text_numerals.dart';
import 'toast.dart';
import 'loading_view.dart';
import 'api_timeout.dart';

class SyncLogPanel extends StatefulWidget {
  final String base;
  final Map<String, String> headers;

  /// 当前注册库 id；空串时不带 lib 参数。
  final String libId;
  final http.Client? client;

  /// 一次拉取的轮次数。
  final int limit;

  const SyncLogPanel({
    super.key,
    required this.base,
    required this.headers,
    this.libId = '',
    this.client,
    this.limit = 20,
  });

  @override
  State<SyncLogPanel> createState() => SyncLogPanelState();
}

class SyncLogPanelState extends State<SyncLogPanel> {
  SyncLog log = SyncLog.empty;
  bool loading = true;
  String? err;
  bool retrying = false;

  /// 是否已经成功读到过一轮日志。
  ///
  /// 刷新（右上角刷新键、设置保留天数后的重读、失败项重试后的重读）失败时，
  /// 只有手里真的没有读数才该退回「读取失败」；已经铺开的轮次列表不该因为
  /// 一次网络抖动整块消失——与 `LibraryPage` / 文件结构页 / 分类树页 / 作者
  /// 挂载页同一口径。
  bool _hasLoaded = false;

  /// 刷新失败但手里已有日志时的顶部提示（不清空列表）。
  String? warn;

  /// owner 2026-11-25：「日志在设置页上限显示 10 条，剩下的点展开按键才显示」。
  /// 默认只铺 10 条，其余收起来——日志是排查用的，不该占满整页。
  bool expanded = false;
  static const int kCollapsedRuns = 10;

  /// 正在提交保留天数（避免连点）。
  bool busy = false;

  /// 注入的客户端优先；否则本页自建一个并在 dispose 关闭（与
  /// `collection_sync_panel` 同一理由：每个请求各建一个客户端且从不关闭，
  /// 反复进出的页面会各留一套连接池）。
  http.Client? _ownClient;
  http.Client get _client => widget.client ?? (_ownClient ??= http.Client());

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant SyncLogPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.base != widget.base || oldWidget.libId != widget.libId) {
      log = SyncLog.empty;
      _hasLoaded = false;
      expanded = false;
      load();
    }
  }

  @override
  void dispose() {
    _ownClient?.close();
    super.dispose();
  }

  int _generation = 0;

  Future<void> load() async {
    final request = ++_generation;
    setState(() {
      // 手里已有日志时不置 loading：刷新只是再读一遍，不能先把列表换成转圈。
      loading = !_hasLoaded;
      err = null;
      warn = null;
    });
    try {
      final r = await _client
          .get(syncLogsUri(widget.base, lib: widget.libId, limit: widget.limit),
              headers: widget.headers)
          .timeout(kTimeoutRead);
      throwIfHttpFailed(r.statusCode);
      dynamic raw;
      try {
        raw = decodeSyncJson(r.bodyBytes);
      } catch (_) {
        throw Exception('返回不是 JSON');
      }
      if (request != _generation || !mounted) return;
      if (serviceSaidFail(raw)) throw Exception('服务端未能读取同步日志');
      final next = parseSyncLog(raw);
      setState(() {
        if (next.isEmpty && !log.isEmpty) {
          warn = '本次未返回有效记录，显示的是上次结果';
        } else if (next.incomplete && !log.isEmpty) {
          warn = '本次同步日志不完整，显示的是上次结果';
        } else {
          log = next;
          if (raw is! Map || next.incomplete) {
            warn = '同步日志字段不完整，仅显示可读取的记录';
          }
        }
        _hasLoaded = true;
        err = null;
        loading = false;
      });
    } catch (e) {
      if (request != _generation || !mounted) return;
      setState(() {
        loading = false;
        if (_hasLoaded) {
          // 已读到过日志：只提示一句，轮次列表保持原样（服务端账本没变，
          // 变的只是这一次读取没成功）。
          warn = '${failureLine('同步日志读取', errorText(e))}（显示的是上次结果）';
        } else {
          err = errorText(e);
        }
      });
    }
  }

  Future<void> _retry(SyncRun run, List<String> ids) async {
    if (retrying) return;
    final body = syncRetryBody(runId: run.id, ids: ids);
    if (stringsOf(body['ids']).isEmpty) return;
    setState(() => retrying = true);
    try {
      final r = await _client
          .post(syncRetryUri(widget.base),
              headers: {...widget.headers, 'Content-Type': 'application/json'},
              body: jsonEncode(body))
          .timeout(kTimeoutWrite);
      dynamic parsed;
      try {
        parsed = decodeSyncJson(r.bodyBytes);
      } catch (_) {
        parsed = null;
      }
      if (!mounted) return;
      showToast(this, syncRetryResultLabel(r.statusCode, parsed));
      if (r.statusCode == 200) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (mounted) await load();
      }
    } catch (e) {
      if (!mounted) return;
      failureToast(this, '重试', errorText(e));
    } finally {
      if (mounted) setState(() => retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('sync-log-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.receipt_long, size: 16, color: cs.primary),
          const SizedBox(width: 6),
          const Expanded(
            child: Text('同步日志',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          IconButton(
            key: const ValueKey('sync-log-refresh'),
            tooltip: '刷新同步日志',
            visualDensity: VisualDensity.compact,
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh, size: 18),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 22, bottom: 4),
          child: Row(children: [
            Expanded(
              child: Text(
                '保留 ${log.keptDays} 天 · 最近 ${log.runs.length} 次同步'
                '${log.total > log.runs.length ? '（共 ${formatCount(log.total)}）' : ''}',
                // 三个读数（保留天数 / 本地轮次 / 服务端总数）每刷新一次就重写：
                // 轮次 `9→10`、总数 `99→100` 位数一变，紧跟的「次同步」与
                // 「（共 …）」起点就横挪，整行左右蹭。走等宽数字唯一出口。
                style: withTabularNumerals(
                    TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
              ),
            ),
            // owner 2026-11-25：保留天数可自己设置；过期的同步日志自动清除。
            // 只改同步日志，删除检测记录（_deleted.log）不受影响。
            TextButton(
              key: const ValueKey('sync-log-keepdays'),
              style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 28)),
              onPressed: busy ? null : _editKeepDays,
              child: const Text('设置保留天数', style: TextStyle(fontSize: 10.5)),
            ),
          ]),
        ),
        if (warn != null)
          Container(
            key: const ValueKey('sync-log-warn'),
            color: statusTint(kStatusWarn),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 15, color: kStatusWarn),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(warn!,
                      style:
                          const TextStyle(fontSize: 11, color: kStatusWarn))),
            ]),
          ),
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
                child: SizedBox(
                    width: 18,
                    height: 18,
                    child: InlineSpinner())),
          )
        else if (err != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(
                  child: Text(failureLine('同步日志读取', err!),
                      style: const TextStyle(fontSize: 11))),
              TextButton(onPressed: load, child: const Text('重试')),
            ]),
          )
        else if (log.runs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('暂无同步记录（服务端每次跑完爬虫会写一条）',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          )
        else
          for (final (i, r) in (expanded
                  ? log.runs
                  : log.runs.take(kCollapsedRuns).toList())
              .indexed)
            _runTile(r, i),
          if (log.runs.length > kCollapsedRuns)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
              child: TextButton.icon(
                key: const ValueKey('sync-log-expand'),
                onPressed: () => setState(() => expanded = !expanded),
                icon: Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18),
                label: Text(
                  expanded
                      ? '收起（只看最近 $kCollapsedRuns 条）'
                      : '展开全部 ${log.runs.length} 条'
                          '${log.total > log.runs.length ? '（服务端共 ${formatCount(log.total)}）' : ''}',
                  // 同一条读数规则：每轮同步后按钮文案变长，两个计数位数一变
                  // 字距就跳；11.5px 原样，只换字形。
                  style: withTabularNumerals(const TextStyle(fontSize: 11.5)),
                ),
              ),
            ),
        const SizedBox(height: 4),
      ],
    );
  }

  /// owner 2026-11-25：「可自己设置保留日志的天数，过期的日志自动清除，
  /// 但小心别把删除检测日志删了」。
  ///
  /// 这里只改**同步日志**的保留天数（1..90）。删除检测记录在
  /// `_deleted.log`，由另一个服务端脚本维护，接口完全不碰它。
  Future<void> _editKeepDays() async {
    if (busy) return;
    var days = log.keptDays > 0 ? log.keptDays : 7;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setLocal) {
          return AlertDialog(
            title: const Text('同步日志保留天数'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('超期记录会自动清除（范围 1–90 天）。\n'
                  '只清理同步日志，删除监测记录不受影响。',
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              Row(children: [
                const Text('天数'),
                Expanded(
                  child: Slider(
                    key: const ValueKey('sync-log-keepdays-slider'),
                    value: days.toDouble(),
                    min: 1,
                    max: 90,
                    divisions: 89,
                    label: '$days',
                    onChanged: (v) => setLocal(() => days = v.round()),
                  ),
                ),
                SizedBox(
                    width: 32,
                    child: Text('$days',
                        textAlign: TextAlign.end,
                        style: withTabularNumerals(
                            const TextStyle(fontSize: 14)))),
              ]),
            ]),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('取消')),
              FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(days),
                  child: const Text('保存')),
            ],
          );
        });
      },
    );
    if (picked == null || !mounted) return;
    setState(() => busy = true);
    try {
      final r = await _client
          .post(
            syncLogSettingsUri(widget.base),
            headers: {...widget.headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'keepDays': picked}),
          )
          .timeout(kTimeoutWrite);
      dynamic parsed;
      try {
        parsed = decodeSyncJson(r.bodyBytes);
      } catch (_) {
        parsed = null;
      }
      throwIfHttpFailed(r.statusCode);
      final saved = parseKeepDays(parsed, fallback: picked);
      if (!mounted) return;
      showToast(this, '已设为保留 $saved 天');
      await load();
    } catch (e) {
      if (!mounted) return;
      failureToast(this, '设置', errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _runTile(SyncRun r, int index) {
    final cs = Theme.of(context).colorScheme;
    final failColor = Colors.orange.shade800;
    // 服务端账本理论上 id 唯一；坏数据/残缺响应可能重复。重复 key 会让
    // 整块同步日志在构建时抛异常、只剩 CrashFallback（「此区域加载出错」）。
    // 正常唯一时保持原 key（既有测试/滚动状态沿用），重复时才追加序号。
    final dup = (expanded ? log.runs : log.runs.take(kCollapsedRuns))
            .where((e) => e.id == r.id)
            .length >
        1;
    final keySuffix = dup ? '-$index' : '';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Theme(
        // 去掉 ExpansionTile 展开时的分隔线，保持卡片干净
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('sync-run-${r.id}$keySuffix'),
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          childrenPadding: const EdgeInsets.only(left: 6, right: 6, bottom: 6),
          leading: r.running
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: InlineSpinner())
              : Icon(
                  switch (r.mode) {
                    'quick' => Icons.bolt,
                    'full' => Icons.sync,
                    'retry' => Icons.replay,
                    _ => Icons.play_arrow,
                  },
                  size: 18,
                  color: cs.primary,
                ),
          title: Text(r.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              // 摘要里「成功 N · 失败 N · 删除 N · 2.4s」每轮同步都会换位数，
              // 后面的分段跟着左右挪，同样走等宽数字唯一出口。
              style: withTabularNumerals(
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${r.unitLabel}'
              '${r.script.isEmpty ? '' : ' · ${r.script}'}'
              '${r.retryOf.isEmpty ? '' : ' · 重试 ${r.retryOf}'}'
              '${r.error.isEmpty ? '' : ' · ${r.error}'}'
              // 退出码的说法只有 `sync_ledger.syncExitLabel` 一处
              // （爬虫配置页的「上次运行」读同一条）。
              '${r.exit == null ? '' : ' · ${syncExitLabel(r.exit)}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
            ),
          ),
          children: [
            if (r.items.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                  child: Text(
                    r.hasFail ? '本轮失败 ${r.fail} 条（无逐条明细）' : '本轮无逐条明细',
                    style: withTabularNumerals(
                        TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                  ),
                ),
              )
            else ...[
              for (final (index, it) in r.items.indexed)
                ListTile(
                  key: ValueKey((r.id, it.id, index)),
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  title: Text(it.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                  subtitle: Text(
                    '${it.stateLabel}'
                    '${it.id.isEmpty ? '' : ' · ${it.id}'}'
                    '${it.why.isEmpty ? '' : ' · ${it.why}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10,
                        color: it.failed ? failColor : cs.onSurfaceVariant),
                  ),
                  trailing: it.failed
                      ? IconButton(
                          key: ValueKey('sync-item-retry-${r.id}-${it.id}$keySuffix'),
                          tooltip: '重试该条',
                          visualDensity: VisualDensity.compact,
                          onPressed: (retrying || r.id.trim().isEmpty || it.id.trim().isEmpty)
                              ? null
                              : () => _retry(r, [it.id]),
                          icon: const Icon(Icons.replay, size: 16),
                        )
                      : null,
                ),
              if (r.itemsTotal > r.items.length)
                Padding(
                  padding: const EdgeInsets.only(left: 10, bottom: 2),
                  child: Text('仅显示前 ${r.items.length} 条（共 ${formatCount(r.itemsTotal)}）',
                      style: withTabularNumerals(
                          TextStyle(fontSize: 10, color: cs.onSurfaceVariant))),
                ),
              if (r.hasFail)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: TextButton.icon(
                      key: ValueKey('sync-retry-all-${r.id}$keySuffix'),
                      onPressed: (retrying || r.id.trim().isEmpty || r.failedIds.isEmpty)
                          ? null
                          : () => _retry(r, r.failedIds),
                      icon: const Icon(Icons.replay, size: 16),
                      // L14 第二百一十一出口：轮次卡底部的「全部重试（N）」
                      // 读数随每次重试递减（本批失败项逐条重试成功一条少一条），
                      // 也可能因为服务端补报失败而变长。比例字形下 `9`→`10`
                      // 位数一变，按钮里的「全部重试（」与右括号一起横移，
                      // 按钮自身宽度也跟着跳。同组读数（标题行、轮次摘要、
                      // 「仅显示前 N 条」）已走唯一出口，这里补上最后一条。
                      // 只换字体特性，12px 与按钮主题色原样。
                      label: Text('全部重试（${r.failedIds.length}）',
                          style: withTabularNumerals(
                              const TextStyle(fontSize: 12))),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
