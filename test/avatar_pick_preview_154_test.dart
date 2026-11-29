import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.9.413 · 批 A 收尾：候选头像从来只有文件名（owner 2026-11-29）。
///
/// 「设置头像」原来是纯文本列表——用户要先在 NAS 上记住 `.avatars` 里哪个
/// 文件长什么样，再来这里按名字猜。名和人对不上，就会设错人。
///
/// 这一批加的是**清单预览**（缩略图），不是新判定：能不能注册仍然只问
/// 服务端白名单（`isServerAvatarFileName`）与 `/api/avatar/set`，客户端
/// 不另做图片检查。三条约束：
///  1. 预览地址必须走 `cfg.mediaUrl`（与播放页封面同一条链），不在面板里
///     另拼一份 `/api/media?...`——两份拼法只差转义时，带 `#` 的文件名
///     一条能显示一条 404；
///  2. 库取自**扫描到该文件的库**，不是「当前库」：同名文件多库都有时按
///     当前库路由会 401；
///  3. 卡片上显示当前头像本身，不再只是「已手动 / 自动」两个字。
String _src(String f) => File('lib/$f').readAsStringSync();

/// 从 [marker] 起截到下一个同级成员（下一个 2 空格缩进的 `///` / 声明）
/// 太长，这里只取够用的窗口：源码断言只需要看到这一段里的写法。
String _window(String src, String marker, [int n = 2400]) {
  final i = src.indexOf(marker);
  expect(i, greaterThanOrEqualTo(0), reason: '找不到 $marker');
  final end = i + n < src.length ? i + n : src.length;
  return src.substring(i, end);
}

void main() {
  final src = _src('author_mount_sheet.dart');

  test('选头像页有缩略图，且走 cfg.mediaUrl 而不是自拼 /api/media', () {
    final pick = _window(src, 'class _AvatarFilePickPage');
    expect(pick.contains('Image.network'), isTrue,
        reason: '选头像列表必须有预览图，不是只有文件名');
    expect(pick.contains('errorBuilder'), isTrue,
        reason: '加载失败要有占位，不能把整行撑成红块');
    expect(pick.contains('/api/media'), isFalse,
        reason: '地址必须走 cfg.mediaUrl，这里不得自拼 /api/media');
    final helper = _window(src, 'String _avatarPreviewUrl');
    expect(helper.contains('cfg.mediaUrl'), isTrue);
    expect(helper.contains("'.avatars/"), isTrue);
  });

  test('预览的库取自扫描表，不是当前库', () {
    expect(src.contains('Map<String, String> _avatarFileLib'), isTrue);
    expect(src.contains('fileLib.putIfAbsent(name, () => lib)'), isTrue,
        reason: '扫描到谁就记谁，同名文件多库都有时不能按当前库猜');
    final helper = _window(src, 'String _avatarPreviewUrl', 600);
    expect(helper.contains('_avatarFileLib[name]'), isTrue);
  });

  test('卡片上有当前头像缩略图', () {
    final card = _window(src, 'Widget _avatarCard');
    expect(card.contains('_avatarPreviewUrl(_serverAvatarFile)'), isTrue,
        reason: '卡片要显示当前登记的那张图本身');
    expect(card.contains('_serverAvatarFile.isNotEmpty'), isTrue,
        reason: '没有登记时不画空洞');
  });
}
