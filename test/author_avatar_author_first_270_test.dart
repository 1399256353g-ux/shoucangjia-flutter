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
    // 0.9.663：三处（播放页/作者卡/基础库页）共用 `authorAvatarPathFor`：
    // 手动 → 作者级索引 → 行值 → 作品 av。这里钉住顺序本身。
    final at = src.indexOf('String authorAvatarPathFor(');
    expect(at, greaterThan(0));
    final body =
        src.substring(at, (at + 700).clamp(0, src.length));
    final iManual = body.indexOf('manualAvatarFor(name)');
    final iIndex = body.indexOf('_authorAvatarOf(name)');
    final iRow = body.indexOf('rowAv.trim()');
    final iWork = body.indexOf('workAv.trim()');
    expect(iManual, greaterThanOrEqualTo(0));
    expect(iIndex, greaterThan(iManual), reason: '作者级索引必须在手动之后');
    expect(iRow, greaterThan(iIndex), reason: '行值只能在索引没有时兜底');
    expect(iWork, greaterThan(iRow), reason: '作品 av 是最后一档');
    // 作者卡与播放页都必须走这个函数，不能各拼一套。
    expect(src.contains('authorAvatarPathFor(name, workAv: mediaPath)'), isTrue);
    expect(
      src.contains('String avatarFor(Map w) => authorAvatarPathFor(') &&
          src.contains('workAv: scopedAvatarPath('),
      isTrue,
      reason: '播放页 avatarFor 也必须走同一入口',
    );
  });
}
