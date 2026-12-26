import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_update.dart';
import 'windows_update.dart';

class AppUpdatePage extends StatefulWidget {
  const AppUpdatePage({super.key, required this.base});

  final String base;

  @override
  State<AppUpdatePage> createState() => _AppUpdatePageState();
}

class _AppUpdatePageState extends State<AppUpdatePage> {
  String current = '';
  String status = '';
  AppRelease? available;
  bool busy = false;
  double? progress;

  @override
  void initState() {
    super.initState();
    _run();
  }

  String _size(int bytes) => '${(bytes / 1048576).toStringAsFixed(2)} MB';

  Future<void> _check() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      current = info.buildNumber.isEmpty
          ? info.version
          : '${info.version}+${info.buildNumber}';
    });
    if (!Platform.isWindows && !Platform.isAndroid && !Platform.isIOS) {
      throw const UpdateFailure('此平台请前往下载页查看更新');
    }
    final release = await checkUpdate(widget.base, Platform.operatingSystem);
    if (compareVersions(release.version, current) > 0) {
      available = release;
      status = '';
    } else {
      status = '已是最新版本（当前 $current）';
    }
  }

  Future<void> _install(AppRelease release) async {
    if (Platform.isWindows) {
      await installWindowsUpdate(release, (bytes, total) {
        if (!mounted) return;
        setState(() {
          progress = total == null ? null : bytes / total;
          status = '已下载 ${_size(bytes)}';
        });
      }, () {
        if (!mounted) return;
        setState(() {
          progress = null;
          status = '正在解压并准备重启…';
        });
      });
    } else if (Platform.isIOS) {
      await Clipboard.setData(ClipboardData(text: release.url.toString()));
      status = '已复制 IPA 下载链接，请在电脑上下载并签名后安装';
    } else {
      // Android：应用内下载完整 APK，再交给系统安装器，全自动。
      final dir = await getExternalStorageDirectory() ??
          await getTemporaryDirectory();
      final safe = release.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final file = File(p.join(dir.path, 'Dizi-$safe.apk'));
      await downloadUpdate(release, file, (bytes, total) {
        if (!mounted) return;
        setState(() {
          progress = total == null ? null : bytes / total;
          status = '正在下载 ${_size(bytes)}';
        });
      });
      if (!mounted) return;
      setState(() {
        progress = null;
        status = '下载完成，正在打开系统安装器…';
      });
      final result = await OpenFilex.open(file.path,
          type: 'application/vnd.android.package-archive');
      if (result.type == ResultType.done) {
        status = '已打开系统安装器，请按提示完成安装';
      } else if (result.type == ResultType.permissionDenied) {
        throw const UpdateFailure('请允许 Dizi 安装未知应用后重试');
      } else if (result.type == ResultType.fileNotFound) {
        throw const UpdateFailure('更新包不存在，请重试');
      } else {
        throw const UpdateFailure('无法打开系统安装器，请重试');
      }
    }
  }

  Future<void> _run() async {
    if (busy) return;
    final release = available;
    setState(() {
      busy = true;
      progress = null;
      status = release == null ? '正在检查更新…' : '正在准备更新…';
    });
    try {
      if (release == null) {
        await _check();
      } else {
        await _install(release);
      }
    } on UpdateFailure catch (error) {
      status = error.message;
    } on TimeoutException {
      status = '连接超时，请检查网络后重试';
    } on FileSystemException {
      status = '无法写入更新文件，请检查磁盘空间和目录权限';
    } on ProcessException {
      status = '无法启动更新助手，请检查 PowerShell 是否可用';
    } catch (_) {
      status = release != null
          ? '更新失败，请重试'
          : current.isEmpty
              ? '无法读取当前版本，请重试'
              : '检查失败，请检查服务器连接和更新信息后重试';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final release = available;
    return PopScope(
      canPop: !(busy && release != null),
      child: Scaffold(
        appBar: AppBar(title: const Text('检查更新')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (current.isNotEmpty) Text('当前版本  $current'),
            if (release != null) ...[
              const SizedBox(height: 16),
              Text('最新版本  ${release.version}',
                  style: Theme.of(context).textTheme.titleLarge),
              if (release.size != null) Text('更新包大小  ${_size(release.size!)}'),
              if (release.notes.isNotEmpty) ...[
                const Divider(height: 32),
                Text(release.notes),
              ],
              const SizedBox(height: 16),
              Text(Platform.isWindows
                  ? '下载完成后将自动安装并重启 Dizi。请确认当前服务器可信。'
                  : Platform.isIOS
                      ? '将复制 IPA 下载链接，需在电脑上签名后安装。'
                      : '下载完成后将自动打开系统安装器，按提示完成安装。'),
            ],
            const SizedBox(height: 20),
            if (busy) LinearProgressIndicator(value: progress),
            if (status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(status),
              ),
            FilledButton(
              onPressed: busy ? null : _run,
              child: Text(release == null ? '重新检查' : '立即更新'),
            ),
          ],
        ),
      ),
    );
  }
}
