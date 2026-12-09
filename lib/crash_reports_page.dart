// 设置 → 诊断信息：看最近错误（0.9.23）。
//
// 展示内存里的错误记录（`CrashLog`）+ 本机落盘日志尾部（只读、不发送），
// 「复制全部」方便 owner 直接把问题贴回来。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'crash_guard.dart';
import 'byte_size.dart';
import 'count_label.dart';
import 'resize_cache_api.dart';
import 'text_numerals.dart';
import 'thumb_prefetch.dart';
import 'toast.dart';
import 'confirm_dialog.dart';
import 'loading_view.dart';
import 'ui_copy.dart';

class CrashReportsPage extends StatelessWidget {
  /// 顶部一行环境信息（如服务器地址），可为空。
  final String detail;

  /// 服务端缩图缓存统计 / 清理地址（无连接时为空）。
  final Uri? cacheStatsUri;
  final Uri? cachePruneUri;
  final Map<String, String> cacheHeaders;

  /// 作为「诊断」合并页的一个 tab 嵌入时置 true：
  /// 不套 Scaffold/AppBar，操作按钮移到内容顶部，避免双层标题栏。
  final bool embedded;

  const CrashReportsPage({
    super.key,
    this.detail = '',
    this.cacheStatsUri,
    this.cachePruneUri,
    this.cacheHeaders = const {},
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      AnimatedBuilder(
        animation: CrashLog.instance,
        builder: (context, _) {
          if (CrashLog.instance.count == 0) return const SizedBox.shrink();
          return IconButton(
            tooltip: '复制全部',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () async {
              await Clipboard.setData(
                  ClipboardData(text: CrashLog.instance.dump()));
              if (!context.mounted) return;
              showToastIn(context, '已复制错误记录');
            },
          );
        },
      ),
      AnimatedBuilder(
        animation: CrashLog.instance,
        builder: (context, _) {
          if (CrashLog.instance.count == 0) return const SizedBox.shrink();
          return IconButton(
            tooltip: '清空',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: CrashLog.instance.clear,
          );
        },
      ),
    ];
    if (embedded) {
      return Column(children: [
        Align(alignment: Alignment.centerRight, child: Row(
            mainAxisSize: MainAxisSize.min, children: actions)),
        Expanded(child: _body(context)),
      ]);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('诊断信息'),
        actions: actions,
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) => AnimatedBuilder(
        animation: CrashLog.instance,
        builder: (context, _) {
          final entries = CrashLog.instance.entries;
          return ListView(
            children: [
              // owner 2026-11-30：「错误记录中当前连接也去掉」。
              // 诊断页是排查崩溃/封面的地方，把当前地址摆在第一行只是噪声，
              // 还容易被当成错误本身。
              const _CrashLogFileTile(),
              _prefetchTile(),
              if (cacheStatsUri != null)
                _ResizeCacheTile(
                  statsUri: cacheStatsUri!,
                  pruneUri: cachePruneUri,
                  headers: cacheHeaders,
                ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.bug_report_outlined),
                // L14 第二十七出口：这一行随每条新错误重写（`最近 9 条错误`
                // → `最近 10 条错误`），比例字形下位数一变，「条错误」起点
                // 就横挪，与下面「只在内存里保留最近 50 条」左边界对不齐。
                // 同一页的预热行（第九出口）/缩图缓存行（第十二出口）已走
                // 唯一出口，此行为同一规则的漏抄。style 留空，仍从 ListTile
                // 主题继承字号/颜色，只换字体特性。
                title: Text(entries.isEmpty
                    ? '最近没有错误'
                    : '最近 ${entries.length} 条错误',
                    style: withTabularNumerals(const TextStyle())),
                subtitle: const Text('只在内存里保留最近 50 条，重启后清空'),
              ),
              const Divider(height: 1),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('运行正常，没有记录到错误。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey)),
                ),
              for (final e in entries)
                ExpansionTile(
                  leading: Icon(
                    e.kind == 'widget'
                        ? Icons.widgets_outlined
                        : Icons.bolt_outlined,
                    size: 20,
                  ),
                  title: Text(
                    e.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  // 同一条记录重复命中时尾部是 `×2` → `×10`，位数一变
                  // 前面的时间/类型整体相对右移；时间本身也是数字。走唯一
                  // 出口，11px / grey 原样。
                  subtitle: Text(
                    '${e.timeText} · ${e.kindLabel}'
                    '${e.hits > 1 ? ' · ×${e.hits}' : ''}',
                    style: withTabularNumerals(
                        const TextStyle(fontSize: 11, color: Colors.grey)),
                  ),
                  childrenPadding:
                      const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (e.stack.trim().isEmpty)
                      const Text('（无调用栈）',
                          style:
                              TextStyle(fontSize: 11, color: Colors.grey))
                    else
                      SelectableText(
                        e.stack,
                        style: const TextStyle(
                            fontSize: 10.5, fontFamily: 'monospace'),
                      ),
                  ],
                ),
            ],
          );
        },
      );

  /// 首屏缩略图预热 + 图片缓存现状（0.9.26）。
  ///
  /// 字节与张数一律走 [formatBytes] / [formatCount]：这里原先自己算了
  /// `(bytes / 1048576).toStringAsFixed(1)` 拼成 `3.5 MB`，而同一页下面的
  /// 「缩图缓存」行用的是 [formatBytes]（`31.5 MB` / `1.50 GB`）。
  /// 两个读数并排显示时，一个到 GB 就换单位、一个永远停在 MB：
  /// 上限 2 GB 的图片缓存写成 `2048 MB`，而旁边一行写着 `2.00 GB`——
  /// 同一个 App、同一屏、同一个量纲两种写法。
  Widget _prefetchTile() {
    final p = ThumbPrefetch.instance;
    final cache = PaintingBinding.instance.imageCache;
    final used = formatBytes(cache.currentSizeBytes);
    final cap = formatBytes(cache.maximumSizeBytes);
    final pending = p.stats.pending;
    return AnimatedBuilder(
      animation: p,
      builder: (context, _) {
        final s = p.stats;
        return ListTile(
          dense: true,
          leading: p.busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: InlineSpinner())
              : const Icon(Icons.bolt_outlined),
          // L14 第九个出口：这一行是**预热进行中每批都会重写**的读数
          // （`2/2` → `10/40` → `40/40`）。比例字形下 1 比 0 窄，位数一换
          // 整行宽度就跳，而它下面一行（失败/跳过/进行中）随时在变，两行
          // 同一个卡片里左右不对齐。走 text_numerals 的唯一出口，字号/行高
          // /颜色一字未改（style 留空，仍从 ListTile 主题继承）。
          title: Text(
              s.requested == 0
                  ? '首屏缩略图：尚未预热'
                  : '首屏缩略图：${s.loaded}/${s.requested} 张就绪',
              style: withTabularNumerals(const TextStyle())),
          subtitle: Text(
            '失败 ${s.failed} · 跳过 ${s.skipped}'
            '${pending > 0 ? ' · 进行中 $pending' : ''}'
            ' · 最近 ${s.lastRunText}\n'
            '图片缓存 ${formatCount(cache.currentSize)} 张 / $used'
            '（上限 $cap）',
            style: withTabularNumerals(
                const TextStyle(fontSize: 11, height: 1.35)),
          ),
        );
      },
    );
  }
}

/// 服务端缩图缓存（`?w=`）现状 + 手动清理（0.9.28）。
///
/// 只读 `/api/cache/stats`；清理走 `/api/cache/prune`，服务端只删
/// `~/.cache/gallery-resize` 自己的文件，不会碰作品原图。
class _ResizeCacheTile extends StatefulWidget {
  final Uri statsUri;
  final Uri? pruneUri;
  final Map<String, String> headers;

  const _ResizeCacheTile({
    required this.statsUri,
    required this.pruneUri,
    required this.headers,
  });

  @override
  State<_ResizeCacheTile> createState() => _ResizeCacheTileState();
}

class _ResizeCacheTileState extends State<_ResizeCacheTile> {
  ResizeCacheStats? stats;
  bool loading = true;
  bool pruning = false;

  /// 本卡片自己的 HTTP 客户端：与周边五个项目页同一口径（页面内复用、
  /// 销毁时关闭）。不传时那两个函数会为每次调用新建一个再关掉——
  /// 诊断页每刷新一次就白开一条连接池。
  late final http.Client _client = http.Client();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => loading = true);
    final s = await fetchResizeCacheStats(widget.statsUri, widget.headers,
        client: _client);
    if (!mounted) return;
    setState(() {
      stats = s;
      loading = false;
    });
  }

  Future<void> _prune() async {
    final uri = widget.pruneUri;
    if (uri == null || pruning) return;
    final ok = await confirmAction(
      context,
      title: '清理缩图缓存',
      message: '只会删除服务端生成的缩图缓存（卡片、头像、海报的小图），'
          '不会删除或改动任何作品原图。下次浏览会按需重新生成。',
      confirmLabel: '清理',
    );
    if (!ok || !mounted) return;
    setState(() => pruning = true);
    final msg = await pruneResizeCache(uri, widget.headers, client: _client);
    if (!mounted) return;
    setState(() => pruning = false);
    showToast(this, msg ?? '清理失败，检查服务器连接');
    if (msg != null) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final percent = s?.usedPercent;
    final String title;
    if (loading && s == null) {
      title = '缩图缓存：读取中…';
    } else if (s == null) {
      title = '缩图缓存：读取失败';
    } else {
      title = '缩图缓存 ${s.usageText}'
          // 张数与下面 `countersText` 同口径：缓存文件数是只增不减的累计量
          // （服务端跑几个月就到六位以上），这里裸插值会让同一张卡片出现
          // 「（1234567 张）」配「命中 1.2k」两种写法。
          '${s.files > 0 ? '（${formatCount(s.files)} 张）' : ''}';
    }
    final subtitle = s == null
        ? '服务端按显示宽度生成的缩图，只读原图、不覆盖媒体'
        : '${s.countersText}\n'
            '命中率 ${s.hitRateText}'
            '${percent != null ? ' · 占用上限的 $percent%' : ''}'
            '${s.pruneDeleted > 0 ? ' · 已自动清理 ${formatCount(s.pruneDeleted)} 个' : ''}';
    return ListTile(
      dense: true,
      leading: loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: InlineSpinner())
          : const Icon(Icons.photo_size_select_small_outlined),
      title: Text(title, style: withTabularNumerals(const TextStyle())),
      subtitle: Text(subtitle,
          style: withTabularNumerals(
              const TextStyle(fontSize: 11, height: 1.35))),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: kRefreshTooltip,
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: loading ? null : _refresh,
          ),
          if (widget.pruneUri != null)
            IconButton(
              tooltip: '清理缩图缓存',
              icon: pruning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: InlineSpinner())
                  : const Icon(Icons.cleaning_services_outlined, size: 20),
              onPressed: pruning ? null : _prune,
            ),
        ],
      ),
    );
  }
}

/// 本机落盘日志：路径 + 最近写入时间 + 尾部内容（0.9.37）。
///
/// 闪退（尤其 Windows 上的封面闪退）后 owner 无法取到终端输出，
/// 这里把 `crash.log` 的尾部直接读出来，可一键复制。只读本机文件，
/// 不发网络请求、不写回。
class _CrashLogFileTile extends StatefulWidget {
  const _CrashLogFileTile();

  @override
  State<_CrashLogFileTile> createState() => _CrashLogFileTileState();
}

class _CrashLogFileTileState extends State<_CrashLogFileTile> {
  bool _loading = true;
  String _info = '';
  String _tail = '';
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final info = await crashLogFileInfo();
    final tail = await readCrashLogTail();
    if (!mounted) return;
    setState(() {
      _info = info ?? '';
      _tail = tail;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = _info.isNotEmpty;
    final path = CrashLog.logPath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          dense: true,
          leading: _loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: InlineSpinner())
              : Icon(hasFile
                  ? Icons.description_outlined
                  : Icons.note_alt_outlined),
          // L14 第二百零八出口：这一行标题带的是**会长的读数**——
          // `_info` 为 `3.5 KB · 最近写入 12-06 05:12`，日志每写一条就变大，
          // `999 KB → 1.0 MB`、`9.9 MB → 10.0 MB` 位数一变，紧跟的
          // 「· 最近写入」和分钟读数就横挪。同页预热行（第九出口）、
          // 缩图缓存行（第十二出口）、错误条数（第二十七出口）已走唯一出口，
          // 这一行是同一规则的漏抄。style 留空，仍从 ListTile 主题继承字号/颜色。
          title: Text(hasFile ? '崩溃日志文件：$_info' : '崩溃日志文件：暂无',
              style: withTabularNumerals(const TextStyle())),
          subtitle: Text(
            '$path\n'
            '${hasFile ? '只读本机文件，不上传；点开可看最近内容' : '闪退后重开应用再看，日志写在应用所在机器的本地磁盘'}',
            style: const TextStyle(fontSize: 11, height: 1.35),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: kRefreshTooltip,
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: _loading ? null : _load,
              ),
              IconButton(
                tooltip: '复制日志',
                icon: const Icon(Icons.copy_all_outlined, size: 20),
                onPressed: _tail.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: _tail));
                        if (!context.mounted) return;
                        showToast(this, '已复制日志内容');
                      },
              ),
            ],
          ),
          onTap: _tail.isEmpty
              ? null
              : () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded && _tail.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x0F000000),
              borderRadius: BorderRadius.circular(8),
            ),
            constraints: const BoxConstraints(maxHeight: 280),
            child: SingleChildScrollView(
              child: SelectableText(
                _tail,
                style:
                    const TextStyle(fontSize: 10.5, fontFamily: 'monospace'),
              ),
            ),
          ),
      ],
    );
  }
}
