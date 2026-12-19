// T4：设置 → 缓存。
//
// 显示当前缓存目录/占用，允许调整上限（128–2048 MB）、自动清理开关与
// 保留天数，并提供「立即清空」（二次确认，清完提示释放字节数）。
import 'dart:io';

import 'package:file_selector/file_selector.dart' show getDirectoryPath;
import 'package:flutter/material.dart';

import 'count_label.dart';
import 'cover_cache.dart';
import 'home_action.dart';
import 'toast.dart';
import 'confirm_dialog.dart';
import 'text_numerals.dart';
import 'text_styles.dart';

class CacheSettingsPage extends StatefulWidget {
  const CacheSettingsPage({super.key});

  @override
  State<CacheSettingsPage> createState() => _CacheSettingsPageState();
}

class _CacheSettingsPageState extends State<CacheSettingsPage> {
  CacheUsage usage = CacheUsage.empty;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final u = await DiziCache.measure();
    if (!mounted) return;
    setState(() {
      usage = u;
      loading = false;
    });
  }

  Future<void> _chooseDirectory({bool reset = false}) async {
    try {
      final parent = reset ? null : await getDirectoryPath();
      if (!mounted || (!reset && parent == null)) return;
      await DiziCache.chooseWindowsRoot(parent);
      if (!mounted) return;
      setState(() {});
      showToast(this, '缓存位置已保存，重启后生效');
    } on FormatException {
      if (mounted) showToast(this, '请选择系统盘和现有缓存目录以外的本地文件夹', bad: true);
    } on FileSystemException {
      if (mounted) showToast(this, '无法保存缓存位置，请检查磁盘和写入权限', bad: true);
    }
  }

  Future<void> _clear() async {
    final ok = await confirmAction(
      context,
      title: '立即清空缓存',
      message: '将删除 ${usage.human} 的全部封面缓存，下次浏览会重新下载。确定继续？',
      confirmLabel: '清空',
      destructive: true,
    );
    if (!ok) return;
    final freed = await DiziCache.clearAll();
    await _refresh();
    if (!mounted) return;
    showToast(this, '已释放 ${formatBytes(freed)}');
  }

  @override
  Widget build(BuildContext context) {
    final dir = DiziCache.rootDir.isEmpty ? '（未初始化）' : DiziCache.rootDir;
    return Scaffold(
      appBar: AppBar(title: const Text('缓存'), actions: const [HomeAction()]),
      body: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
          // owner 2026-12-07（2-5）：「缓存设置页去掉『固定 E 盘』文案」。
          //
          // 缓存位置由 `DiziCache.rootDir` 决定（Windows 现在是 `E:\Dizi\cache\
          // covers`，但同一项需求 2-6 已列入「缓存目录支持自定义位置」）。
          // 把「固定落 E 盘 / 不会写 C 盘」写死在说明里，等于让页面替实现承诺
          // 一件它并不保证的事；改为指向页面上真正的事实来源——下方「缓存目录」
          // 那一行直接显示 `DiziCache.rootDir` 的实际值。
          child: Text(
              '封面与缩略图缓存只写入本 App 的缓存目录（见下方「缓存目录」），'
              '不会写入媒体库。超出上限按「最久未使用」淘汰。',
              style: kHintTextStyle),
        ),
        ListTile(
          leading: const Icon(Icons.folder_open),
          title: const Text('缓存目录'),
          subtitle: SelectableText(dir,
              style: const TextStyle(fontSize: 12)),
        ),
        if (Platform.isWindows)
          ListTile(
            leading: const Icon(Icons.drive_file_move_outline),
            title: const Text('更改缓存位置'),
            subtitle: Text(DiziCache.nextRoot == DiziCache.rootDir
                ? '将在所选文件夹中新建专用目录，重启后生效，旧缓存保留'
                : '下次启动尝试使用 ${DiziCache.nextRoot}，旧缓存保留'),
            onTap: _chooseDirectory,
            trailing: DiziCache.nextRoot == kWindowsCacheDir
                ? null
                : TextButton(
                    onPressed: () => _chooseDirectory(reset: true),
                    child: const Text('恢复默认')),
          ),
        ListTile(
          leading: const Icon(Icons.data_usage),
          title: const Text('当前占用'),
          // L14：这一行每次「重新统计」都重写——文件数 `999 → 1000`、占用
          // `9.9 MB → 10.0 MB` 位数一变，紧跟着的「个文件」「上限」与末尾
          // 容量单位一起横挪。走唯一出口，字号/颜色仍由 ListTile 主题给。
          //
          // 文件数同时是「计数」：封面缓存只增不减，跑几个月就到六位以上，
          // 诊断页同一量（缩图缓存文件数）早已走 `formatCount`（→ `12.3万`），
          // 这里裸插值会在同一行里出现 `9.8 MB · 123456 个文件` 与相邻页
          // 缩写口径两种写法。`usage.human` 已走 `formatBytes`，两者是各自的
          // 唯一出口；只换文件数的出口，分隔符/文案结构/字号/颜色一字未动。
          subtitle: Text(loading
              ? '统计中…'
              : '${usage.human} · ${formatCount(usage.files)} 个文件 · 上限 ${DiziCache.maxMb} MB',
              style: withTabularNumerals(const TextStyle())),
          trailing: IconButton(
            tooltip: '重新统计',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.speed),
          title: const Text('缓存上限'),
          subtitle: const Text('超出后按最久未使用淘汰'),
          trailing: DropdownButton<int>(
            value: DiziCache.maxMb,
            items: [
              for (final mb in DiziCache.maxMbOptions)
                DropdownMenuItem(value: mb, child: Text('$mb MB')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              await DiziCache.setMaxMb(v);
              await _refresh();
              if (mounted) setState(() {});
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.auto_delete_outlined),
          title: const Text('自动清理'),
          subtitle: const Text('启动、运行中与退出前自动清理过期/超限条目'),
          value: DiziCache.autoClean,
          onChanged: (v) async {
            await DiziCache.setAutoClean(v);
            if (mounted) setState(() {});
          },
        ),
        ListTile(
          leading: const Icon(Icons.event_available),
          title: const Text('保留天数'),
          subtitle: const Text('超过该天数未访问的缓存会被清理'),
          trailing: DropdownButton<int>(
            value: DiziCache.keepDays,
            items: [
              for (final d in DiziCache.keepDayOptions)
                DropdownMenuItem(value: d, child: Text('$d 天')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              await DiziCache.setKeepDays(v);
              if (mounted) setState(() {});
            },
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.delete_sweep_outlined, color: Colors.red),
          title: const Text('立即清空'),
          subtitle: const Text('删除全部封面缓存，显示释放的空间'),
          onTap: loading ? null : _clear,
        ),
      ]),
    );
  }
}
