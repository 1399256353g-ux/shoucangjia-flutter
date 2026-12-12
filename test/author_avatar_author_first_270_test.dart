import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 第 27 条（owner 2026-12-12）回归契约：
/// 「作者页换了头像，播放页/作者卡还是旧图」——两页必须是同一条顺序，
/// 作者级索引 `av` 先于作品自带 `av`。
///
/// 这里做源码契约而不是 widget 断言：`AuthorAvatar` 一旦拿到非空路径就会走
/// 网络加载，widget 测试里拿不到真实图，断言不到「最终用哪一张」。
/// 播放页（`_PlayerPageState`）0.9.637 已改，`main.AuthorAvatar` 当时漏了。
void main() {
  final src =
      File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');

  test('AuthorAvatar：作者级 av 优先，作品 av 只兜底', () {
    expect(
      src.contains('final fallbackAvatar = authorAv.isNotEmpty'),
      isTrue,
      reason: 'AuthorAvatar 必须显式先选作者级 av 再兜底作品 av',
    );
    expect(
      src.contains('? authorAv\n        : pickAuthorAvatarPath(own: mediaPath)'),
      isTrue,
      reason: '兜底链只能在没有作者级 av 时才看作品 av',
    );
    // 旧写法把两档一起交给同档竞争的纯函数，`own` 在前 → 作品 av 永远赢。
    expect(
      src.contains('own: mediaPath,\n        crawler: authorAv,'),
      isFalse,
      reason: '不得再把作品 av 与作者级 av 一起塞进 pickAuthorAvatarPath',
    );
  });
}
