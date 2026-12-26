import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_update.dart';

// Pass paths as environment values, never as PowerShell source.
const _helper = r'''
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$work = $env:DIZI_STAGE
$target = $env:DIZI_TARGET
$source = Join-Path $work 'expanded'
$exe = Join-Path $target 'Dizi.exe'
try {
  $app = Get-Process -Id ([int]$env:DIZI_PID)
  $null = $app.Handle
  Expand-Archive -LiteralPath (Join-Path $work 'update.zip') -DestinationPath $source
  if (!(Test-Path -LiteralPath (Join-Path $source 'Dizi.exe') -PathType Leaf)) {
    throw 'Invalid package'
  }
} catch {
  [Console]::Out.WriteLine('INVALID')
  exit 1
}
[Console]::Out.WriteLine('READY')
[Console]::Out.Flush()
try {
  $app.WaitForExit()
  & "$env:SystemRoot\System32\robocopy.exe" $source $target /E /IS /IT /R:0 /W:0 /XJ | Out-Null
  if ($LASTEXITCODE -ge 8) { throw 'Copy failed' }
  Start-Process -FilePath $exe -WorkingDirectory $target
} catch {
  Add-Type -AssemblyName System.Windows.Forms
  [void][System.Windows.Forms.MessageBox]::Show('更新或重启失败，请检查安装目录权限并手动安装。', 'Dizi')
} finally {
  Remove-Item -LiteralPath $work -Recurse -Force
}
''';

Future<Directory> _stage(Directory target) async {
  try {
    return await target.createTemp('.dizi-update-');
  } on FileSystemException {
    final temp = await getTemporaryDirectory();
    return temp.createTemp('dizi-update-');
  }
}

Future<void> installWindowsUpdate(AppRelease release, UpdateProgress progress,
    void Function() extracting) async {
  final target = File(Platform.resolvedExecutable).parent;
  final work = await _stage(target);
  try {
    await downloadUpdate(release, File(p.join(work.path, 'update.zip')), progress);
    extracting();
    final encoded = base64Encode([
      for (final unit in _helper.codeUnits) ...[unit & 255, unit >> 8],
    ]);
    final shell = p.join(Platform.environment['SystemRoot']!, 'System32',
        'WindowsPowerShell', 'v1.0', 'powershell.exe');
    final helper = await Process.start(
      shell,
      ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden',
        '-EncodedCommand', encoded],
      environment: {
        'DIZI_STAGE': work.path,
        'DIZI_TARGET': target.path,
        'DIZI_PID': pid.toString(),
      },
      workingDirectory: target.path,
      // Windows 上 detachedWithStdio 会带上 DETACHED_PROCESS，PowerShell
      // 在这种无控制台模式下会立刻退出、不执行脚本（助手从未就绪，更新总是失败）。
      // 用 normal：Dart 内部走 CREATE_NO_WINDOW，仍可读取 READY，
      // 且父进程 exit(0) 后子进程继续存活完成覆盖与重启。
      mode: ProcessStartMode.normal,
    );
    helper.stderr.drain<void>().ignore();
    final ready = await helper.stdout.transform(utf8.decoder)
        .transform(const LineSplitter()).first;
    if (ready != 'READY') {
      throw const UpdateFailure('更新包解压失败或缺少 Dizi.exe，请重新下载');
    }
    exit(0);
  } finally {
    // exit(0) skips finally. After READY the helper owns cleanup.
    await work.delete(recursive: true);
  }
}
