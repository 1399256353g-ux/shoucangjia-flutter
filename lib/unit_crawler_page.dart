import 'dart:convert';
import 'byte_size.dart';
import 'json_num.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'http_json.dart';

import 'home_action.dart';
import 'interval_label.dart';
import 'lib_names.dart';
import 'sync_ledger.dart';
import 'sync_log_panel.dart';
import 'time_labels.dart';
import 'unit_crawler.dart';
import 'unit_library.dart';
import 'error_text.dart';
import 'load_error_view.dart';
import 'toast.dart';
import 'loading_view.dart';
import 'api_timeout.dart';
import 'status_color.dart';
import 'text_styles.dart';
import 'text_numerals.dart';

/// L5-D：单个单元库的爬虫配置页。
///
/// 配置与脚本都留在该单元库目录下（`crawler/`），运行互不影响；
/// 顶级单元库（SECRET）不提供本页。
class UnitCrawlerPage extends StatefulWidget {
  final UnitLibrary unit;
  final String base;
  final Map<String, String> headers;

  /// 当前注册库 id；同步源读写走 `/api/settings?lib=`。
  final String libId;
  final http.Client? client;

  /// 「删除监测」入口（owner 2026-11-27：挪到每个单元库的爬虫配置页）。
  ///
  /// 为空表示当前环境没有这个入口（例如测试），此时条目不渲染。
  final VoidCallback? onOpenDeletedMonitor;

  const UnitCrawlerPage({
    super.key,
    required this.unit,
    required this.base,
    required this.headers,
    this.libId = '',
    this.client,
    this.onOpenDeletedMonitor,
  });

  @override
  State<UnitCrawlerPage> createState() => _UnitCrawlerPageState();
}

class _UnitCrawlerPageState extends State<UnitCrawlerPage> {
  /// 本页滚动位置归本页所有。
  ///
  /// owner 2026-12-15：「爬虫配置页滑到最底部自动跳回最顶端」。此前 ListView
  /// 没给 controller，会挂到 PrimaryScrollController 上；页面里任意子组件
  /// （日志面板刷新、文本域聚焦）触发一次重新挂载，共享的 primary 位置就可能
  /// 被重置成 0。这里把 controller 与 PageStorageKey 都归本页，滚动位置只由
  /// 本页读写。
  /// 页面自己的滚动控制器：与系统共享的 PrimaryScrollController 解绑，
  /// 滚动位置只由本页维护。
  final ScrollController _scroll = ScrollController();
  bool _stickBottom = false;

  bool loading = true;
  bool saving = false;
  bool running = false;
  String? err;
  String path = '';
  UnitCrawlerConfig config = const UnitCrawlerConfig();
  List<UnitCrawlerScript> scripts = const [];

  /// 刷新失败时的顶部提示（保留上次结果，不整屏顶掉）。
  String? warn;

  /// 是否成功读到过一次配置。首屏失败仍走错误页；已经有一份读数时，
  /// 后续刷新失败只挂 [warn]，不把脚本列表/同步源/间隔设置一起清掉。
  bool _hasLoaded = false;

  /// M7：服务端下发的运行记录（上次/下次/最近结果）。
  Map<String, dynamic> schedule = const {};

  /// 注入的客户端优先；否则本页自建一个并在 dispose 关闭。
  http.Client? _ownClient;
  http.Client get _client => widget.client ?? (_ownClient ??= http.Client());

  String get _configUrl => unitCrawlerUrl(widget.base, '/api/unit/crawler',
      unitId: widget.unit.id, rel: widget.unit.rel);

  String get _runUrl => unitCrawlerUrl(widget.base, '/api/unit/run-crawler',
      unitId: widget.unit.id, rel: widget.unit.rel);

  /// 脚本是否真的存在且可运行（单一判定口在 `UnitCrawlerConfig.scriptReadyIn`）。
  bool get hasScript => config.scriptReadyIn(scripts);

  List<UnitCrawlerScript> get runnableScripts =>
      scripts.where((s) => s.looksRunnable).toList(growable: false);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _ownClient?.close();
    super.dispose();
  }

  bool _onScrollNotification(ScrollNotification n) {
    final m = n.metrics;
    if (m.axis == Axis.vertical) {
      _stickBottom = m.pixels >= m.maxScrollExtent - 8;
    }
    return false;
  }

  bool _onMetricsNotification(ScrollMetricsNotification n) {
    if (_stickBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final p = _scroll.position;
        if (p.hasContentDimensions && p.pixels < p.maxScrollExtent) {
          p.jumpTo(p.maxScrollExtent);
        }
      });
    }
    return false;
  }

  Widget _scrollWrap(Widget child) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetricsNotification,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: child,
        ),
      );

  /// 同步设置「恢复默认设置」：重置开关/间隔/冷却/备注，保留一个真实可运行的
  /// 脚本（默认 sync.sh 不存在时不要凭空变成一个不能保存的脚本）。
  Future<void> _restoreDefaults() async {
    if (!hasScript) return;
    const base = UnitCrawlerConfig();
    var script = base.script;
    if (!runnableScripts.any((s) => s.name == script)) {
      if (runnableScripts.any((s) => s.name == config.script)) {
        script = config.script;
      } else if (runnableScripts.isNotEmpty) {
        script = runnableScripts.first.name;
      }
    }
    setState(() => config = UnitCrawlerConfig(
          enabled: base.enabled,
          quickCheck: base.quickCheck,
          quickMin: base.quickMin,
          fullMin: base.fullMin,
          cooldownMin: base.cooldownMin,
          note: base.note,
          script: script,
        ));
    await save();
    if (mounted) showToast(this, '已恢复默认同步设置');
  }

  Future<void> load() async {
    setState(() {
      // 手里已有读数时不置 loading：刷新只是再读一遍，不能让整页先退回骨架。
      loading = !_hasLoaded;
      err = null;
      warn = null;
    });
    try {
      final r = await _client
          .get(Uri.parse(_configUrl), headers: widget.headers)
          .timeout(kTimeoutReadSlow);
      final j = jsonMapOf(r);
      throwIfApiFailed(r.statusCode, j);
      if (!mounted) return;
      setState(() {
        path = '${j['path'] ?? ''}';
        config = UnitCrawlerConfig.fromJson(mapOrNull(j['crawler']));
        scripts = UnitCrawlerScript.listFrom(j['scripts']);
        // 两次 mapOrNull + 一次 `== true`：`1` / `"true"` 会显得未运行，
        // 按钮回到「运行」而服务端其实还在跑。布尔解析统一走 json_num。
        running = boolOf(mapOrNull(j['running'])?['running']);
        schedule = mapOrNull(j['schedule']) ?? const <String, dynamic>{};
        _hasLoaded = true;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_hasLoaded) {
          // 跑完爬虫后那次自动重载、或手动刷新时网络一抖，脚本列表与同步源
          // 不该整屏消失——只提示一句，界面继续显示上次读到的配置。
          warn = '${failureLine('刷新', errorText(e))}（显示的是上次结果）';
        } else {
          err = errorText(e);
        }
        loading = false;
      });
    }
  }

  Future<void> save() async {
    if (!hasScript) return;
    setState(() => saving = true);
    try {
      final r = await _client
          .post(Uri.parse(_configUrl),
              headers: {
                ...widget.headers,
                'Content-Type': 'application/json',
              },
              body: jsonEncode(config.toJson()))
          .timeout(kTimeoutWrite);
      final j = jsonMapOf(r);
      throwIfApiFailed(r.statusCode, j);
      if (!mounted) return;
      setState(() {
        config = UnitCrawlerConfig.fromJson(mapOrNull(j['crawler']));
        scripts = UnitCrawlerScript.listFrom(j['scripts']);
      });
      showToast(this, '单元库爬虫配置已保存');
    } catch (e) {
      if (mounted) {
        failureToast(this, '保存', errorText(e));
      }
    }
    if (mounted) setState(() => saving = false);
  }

  Future<void> run() async {
    if (!hasScript || running) return;
    setState(() => running = true);
    try {
      final r = await _client
          .post(Uri.parse(_runUrl), headers: widget.headers)
          .timeout(kTimeoutWrite);
      final j = jsonMapOf(r);
      throwIfApiFailed(r.statusCode, j);
      if (!mounted) return;
      showToast(this, '已启动 ${j['script'] ?? config.script}（进程 ${j['pid']}）');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await load();
    } catch (e) {
      if (!mounted) return;
      setState(() => running = false);
      failureToast(this, '启动', errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // owner 2026-11-26：库名要跟「省略序号」开关走，与卡片/词条同一口径。
        // 0.9.353：再补上「名字空 → 回落 id」——只剥序号的写法在服务端下发
        // 空名时标题只剩一个「爬虫配置 ·」。
        title: Text('爬虫配置 · ${libEntryTitle(widget.unit.id, widget.unit.name)}'),
        actions: [
          const HomeAction(),
          TextButton(
            onPressed: (!hasScript || saving) ? null : save,
            child: Text(saving ? '保存中…' : '保存'),
          ),
        ],
      ),
      body: err != null
          ? _errorView()
          : loading
              ? const LoadingView()
              : _scrollWrap(ListView(
                  key: const PageStorageKey('unit-crawler-scroll'),
                  controller: _scroll,
                  primary: false,
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (warn != null) _warnBanner(),
                    // 标题已经写明是哪个单元库，这里只留一行「这个库在磁盘
                    // 上的绝对路径」。此前还有一行 `单元库：<相对路径>`，与
                    // 绝对路径说的是同一件事的两种坐标：相对路径要用户自己
                    // 拼库根才找得到，读起来像两条不同的信息。
                    if (path.isNotEmpty)
                      Text(path,
                          key: const ValueKey('unit-crawler-path'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: kHintTextStyle),
                    const SizedBox(height: 12),
                    _capabilityBanner(),
                    if (!hasScript) ...[
                      const SizedBox(height: 8),
                      Text(
                          _scriptDir().isEmpty
                              ? '服务端未返回该目录的绝对路径'
                              : '脚本目录：${_scriptDir()}',
                          style: const TextStyle(
                              fontSize: 11, color: Colors.grey)),
                    ],
                    const Divider(height: 28),
                    SwitchListTile(
                      key: const ValueKey('unit-crawler-enabled'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('启用同步调度'),
                      subtitle: Text(hasScript
                          ? '保存后由 NAS 调度读取；无脚本时不可用'
                          : '无爬虫脚本，同步设置不可用'),
                      value: hasScript && config.enabled,
                      onChanged: hasScript
                          ? (v) => setState(
                              () => config = config.copyWith(enabled: v))
                          : null,
                    ),
                    const SizedBox(height: 8),
                    // 同步频率：快检只扫新增/删除，全量才完整抓取。
                    _ScheduleSummary(schedule: schedule),
                    // S3：同步日志（时间/库/成功/失败/耗时；失败项可展开单条重试）
                    const SizedBox(height: 6),
                    SyncLogPanel(
                      base: widget.base,
                      headers: widget.headers,
                      libId: widget.libId,
                      client: widget.client,
                    ),
                    // owner 2026-11-27：「删除监控页塞到对应单元库的爬虫配置
                    // 页面下去，爬虫没有这个功能就显示不支持」。
                    //
                    // 删除监测的数据来自该单元库目录下的 `_deleted.log`，
                    // 由该单元库自己的爬虫脚本写入——所以作用域就是本页的
                    // 单元库，入口也只放在这里，不再在总设置页出现一份。
                    if (widget.onOpenDeletedMonitor != null)
                      _deletedMonitorTile(),
                    const Divider(height: 28),
                    const Divider(height: 28),
                    SwitchListTile(
                      key: const ValueKey('unit-crawler-quick'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('启用快检'),
                      subtitle: const Text('只扫新增/删除，开销小；发现新作品再排全量'),
                      value: hasScript && config.quickCheck,
                      onChanged: hasScript
                          ? (v) => setState(
                              () => config = config.copyWith(quickCheck: v))
                          : null,
                    ),
                    const SizedBox(height: 4),
                    Text('快检间隔',
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      for (final m in kQuickMinOptions)
                        ChoiceChip(
                          label: Text(everyMinutesLabel(m)),
                          selected: config.quickMin == m,
                          onSelected: hasScript
                              ? (_) => setState(
                                  () => config = config.copyWith(quickMin: m))
                              : null,
                        ),
                    ]),
                    const SizedBox(height: 10),
                    Text('全量同步间隔',
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      for (final m in kFullMinOptions)
                        ChoiceChip(
                          label: Text(everyMinutesLabel(m)),
                          selected: config.fullMin == m,
                          onSelected: hasScript
                              ? (_) => setState(
                                  () => config = config.copyWith(fullMin: m))
                              : null,
                        ),
                    ]),
                    const SizedBox(height: 10),
                    Text('快检冷却',
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      for (final m in kCooldownOptions)
                        ChoiceChip(
                          label: Text(minutesLabel(m)),
                          selected: config.cooldownMin == m,
                          onSelected: hasScript
                              ? (_) => setState(() =>
                                  config = config.copyWith(cooldownMin: m))
                              : null,
                        ),
                    ]),
                    const SizedBox(height: 8),
                    // L14 第二百三十五出口：本页「当前：快检每 30 分钟 · 全量每
                    // 6 小时 · 冷却 1 小时」是三个计数串成的一行（读数入口
                    // `UnitCrawlerConfig.intervalLabel`），上面每点一个间隔
                    // ChoiceChip 就整行重写。比例字形下 `9 → 10` 位数一变，
                    // 紧跟其后的「分钟 / 小时 · 全量…」起点就横挪，同一行里
                    // 三段读数各自跳。同页运行摘要（第二百零七出口）早已走
                    // 唯一出口，这一行是漏抄。只换字体特性，11px / grey 原样。
                    Text('当前：${config.intervalLabel}',
                        style: withTabularNumerals(
                            const TextStyle(fontSize: 11, color: Colors.grey))),
                    TextFormField(
                      initialValue: config.note,
                      enabled: hasScript,
                      decoration: const InputDecoration(labelText: '备注'),
                      maxLines: 2,
                      onChanged: (v) =>
                          config = config.copyWith(note: clipNote(v)),
                    ),
                    const Divider(height: 28),
                    _scriptPicker(),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      key: const ValueKey('unit-crawler-run'),
                      onPressed: (hasScript && !running) ? run : null,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(unitCrawlerRunLabel(running)),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '脚本写入该单元库的 crawler/ 目录；每个单元库独立运行，互不影响。',
                      style: kHintTextStyle,
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('unit-crawler-reset-defaults'),
                        onPressed: (hasScript && !saving)
                            ? _restoreDefaults
                            : null,
                        icon: const Icon(Icons.restart_alt, size: 18),
                        label: const Text('恢复默认设置'),
                      ),
                    ),
                  ],
                )),
    );
  }

  Widget _errorView() => LoadErrorView.loadFailed(err!, onRetry: load);

  /// 顶部 warn 横幅：与 `LibraryPage` / `LibraryRankPage` / 作者挂载页同一套
  /// 样式（`statusTint(kStatusWarn)` + 警告图标 + 11px 橙字）。
  Widget _warnBanner() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        color: statusTint(kStatusWarn),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, size: 16, color: kStatusWarn),
          const SizedBox(width: 6),
          Expanded(
              child: Text(warn!,
                  style: const TextStyle(fontSize: 11, color: kStatusWarn))),
        ]),
      );

  Widget _capabilityBanner() {
    final ok = hasScript;
    return Container(
      key: const ValueKey('unit-crawler-capability'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: statusTint(ok ? kStatusOk : kStatusWarn),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Icon(ok ? Icons.check_circle : Icons.warning_amber,
            size: 18, color: ok ? kStatusOk : kStatusWarn),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            ok ? '已配置脚本：${config.script}' : '该单元库没有爬虫脚本，不支持同步设置',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ]),
    );
  }

  /// 脚本目录的**绝对路径**：只有服务端给了 `path` 才有。
  ///
  /// 0.9.322：此前服务端没给绝对路径时回落到 `widget.unit.rel`（相对路径），
  /// 同一页于是同时出现「`/vol1/.../A`」和「`A/crawler`」两种坐标，
  /// 用户拿后者去磁盘上找不到。现在拿不到就不显示（由调用点决定那句提示）。
  String _scriptDir() => crawlerScriptDir(path);

  /// owner 2026-11-27：「删除监测塞到对应单元库的爬虫配置页面下去，
  /// 爬虫没有这个功能就显示不支持」。
  ///
  /// 判定复用本页唯一的 [`hasScript`]：没有脚本的单元库不会有
  /// `_deleted.log`，入口置灰并写明原因，不再让用户点进去看空页。
  Widget _deletedMonitorTile() {
    final ok = hasScript;
    return ListTile(
      key: const ValueKey('unit-deleted-monitor'),
      contentPadding: EdgeInsets.zero,
      enabled: ok,
      leading: Icon(ok ? Icons.delete_outline : Icons.delete_forever_outlined,
          color: ok ? null : Colors.grey),
      title: const Text('删除监测'),
      subtitle: Text(
        ok ? '本单元库已删除 / 取消收藏的作品记录 · 只读日志，不动媒体' : '该单元库没有爬虫脚本，因此不支持删除监测',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, color: ok ? Colors.grey : kStatusWarn),
      ),
      trailing: Icon(Icons.chevron_right,
          color: ok ? null : Colors.grey.withValues(alpha: 0.4)),
      // 页面不 import `main.dart`（那边已经 import 本文件，双向依赖会让
      // `main` 的顶层单例在两个库之间形成环）。入口地址由调用方注入。
      onTap: (ok && widget.onOpenDeletedMonitor != null)
          ? widget.onOpenDeletedMonitor
          : null,
    );
  }

  Widget _scriptPicker() {
    final list = runnableScripts;
    final current =
        list.any((s) => s.name == config.script) ? config.script : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('爬虫脚本', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        if (list.isEmpty)
          const Text('未发现脚本（支持 .sh / .py / .js）',
              style: kHintTextStyle)
        else
          DropdownButtonFormField<String>(
            key: const ValueKey('unit-crawler-script'),
            initialValue: current,
            decoration: const InputDecoration(labelText: '选择要运行的脚本'),
            items: [
              for (final s in list)
                DropdownMenuItem(
                  value: s.name,
                  child: Text('${s.name} · ${formatBytes(s.size)}'),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => config = config.copyWith(script: v));
            },
          ),
        if (list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                _scriptDir().isEmpty
                    ? '服务端未返回该目录的绝对路径'
                    : '目录：${_scriptDir()}',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ),
      ],
    );
  }
}

/// M7：同步配置页顶部的运行记录摘要（上次/下次 + 最近结果）。
class _ScheduleSummary extends StatelessWidget {
  final Map<String, dynamic> schedule;
  const _ScheduleSummary({required this.schedule});

  static String _t(dynamic v) {
    final ms = intOf(v);
    return monthDayTimeOfMs(ms);
  }

  /// 「 · 已完成」/「 · 退出码 1（有失败）」/ 空串（本轮无退出码）。
  static String _exitPart(dynamic raw) {
    final label = syncExitLabel(raw == null ? null : intOf(raw));
    return label.isEmpty ? '' : ' · $label';
  }

  @override
  Widget build(BuildContext context) {
    if (schedule.isEmpty) return const SizedBox.shrink();
    final mode = '${schedule['lastMode'] ?? ''}';
    final exit = schedule['lastExit'];
    final qh = intOf(schedule['quickRunsHour']);
    // L14 第二百零七出口：本卡片两行都是「会变的数字 + 紧跟的固定文案」——
    // 第一行是上次运行的时间（`12-06 03:07`，小时/分钟位数会变）、
    // 第二行是两个下次运行时间与本小时已快检次数（`本小时已快检 3 次`）。
    // 计划刷新一次就整行重写，比例字形下 `3→10` 位数一变，后面
    // 「次（每小时最多 3 次）」的起点就横挪；同一张卡两行左侧对齐，
    // 宽度一跳整块摘要的重心都在动。只换字体特性，11px / onSurfaceVariant 原样。
    final style = withTabularNumerals(TextStyle(
        fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          // owner 2026-11-27：「不要出现不明所以的文字」——`exit 0` 是脚本
          // 视角的说法。说法本体在 `sync_ledger.syncExitLabel`（同步日志同一条）。
          '上次运行 ${_t(schedule['lastRun'])}'
          '${mode.isEmpty ? '' : ' · ${mode == 'quick' ? '快检' : '全量'}'}'
          '${_exitPart(exit)}',
          style: style,
        ),
        const SizedBox(height: 2),
        Text(
          '下次快检 ${_t(schedule['nextQuick'])} · 下次全量 ${_t(schedule['nextFull'])}'
          // 3 是服务端每小时快检上限（M8），写成 `$qh/3` 只会让人猜分母是什么。
          ' · 本小时已快检 $qh 次（每小时最多 3 次）',
          style: style,
        ),
      ]),
    );
  }
}
