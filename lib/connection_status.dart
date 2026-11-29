// P5 连接语义：主页左上角的连接状态图标。
//
// 规则（owner 2026-11-23；2026-11-27 原话：「网络连接关闭单个媒体库连接后
// 即和对应服务端断连，左上角变更为叉号，重新开启要重新输入密码」）：
//  - 全部连接都在线 → 对钩/云图标；
//  - 有连接被关闭（与服务器断连）→ 图标变**叉号**，并在 tooltip 里给出条数；
//  - 点击图标：有断连时直接进「网络连接」（断连行就在那里，一行一个
//    「连接」按钮；重连必须重输密码，入口只留一个）；全部在线时进设置。
//    旧实现无条件打开设置首页，用户还要再点一次「网络连接」——图标本身
//    写着「点此重连」，却要两步才能看到要重连的那一行。
//
// 状态来源只有一处：[serversFromPrefs]（与设置页同源，键名由
// `ConnPrefsKeys.servers` 定义）。
// 设置页改动后 bump [connectionRevision]，主页图标立即重读，不加定时器。

import 'package:flutter/material.dart';

import 'library_rank.dart' show libraryOnline;
import 'multi_server.dart';
import 'status_color.dart';

/// 连接配置版本号：任何「断开 / 重连 / 增删」都要 bump。
final ValueNotifier<int> connectionRevision = ValueNotifier<int>(0);

/// 读取当前已断连的连接数量。
Future<int> loadDisconnectedCount() async {
  try {
    return disconnectedCount(await loadServersFromPrefs());
  } catch (_) {
    return 0;
  }
}

/// 左上角图标这一档：有断连显示叉号，否则云对钩。
///
/// `down` 是断连条数，**负数不算断连**（读取层出错时返回 0，不会返回负数；
/// 这里按「> 0」判定，避免把不可能的数当状态用）。
bool connectionIconDown(int down) => down > 0;

/// 左上角图标的图形与提示（一处决定，[ConnectionStatusIcon] 直接取用）。
///
/// 0.9.406：本轮之前这条判定写在 widget 的 `build` 里（`final off = down > 0`），
/// 断连计数 `loadDisconnectedCount` 与「这个数怎么变成图标」分在两个文件外，
/// 于是「多点一条断连该不该显示叉号」只能靠跑 UI 判断。现在两者同源可单测，
/// 图形仍是 owner 指定的叉号（`close_rounded`）。
IconData connectionIconData(int down) =>
    connectionIconDown(down) ? Icons.close_rounded : Icons.cloud_done_outlined;

/// 左上角图标的 tooltip 文案。
String connectionIconTooltip(int down) => connectionIconDown(down)
    ? '已断连 $down 条连接（点此重连）'
    : '连接正常（点此管理网络连接）';

/// 库在不在线：**库自己的三态字段**（`baseOk`/`indexOk`）为假即离线。
///
/// 与 [ConnectionStatusIcon] 的「连接有没有被关闭」是两个问题：一条连接可以
/// 在线（密码正确、请求能发出去），而它其中某个库的索引目录坏了。排行榜用它
/// 决定某个库参不参与排行（[libraryOnline]），首页卡片用它决定贴不贴连接状态。
/// 判定转发 `library_rank.libraryOnline`，不在本文件另写一份。
bool libraryOfflineForBadge(Map<String, dynamic> lib) => !libraryOnline(lib);

/// 左上角连接状态图标。
class ConnectionStatusIcon extends StatefulWidget {
  /// 点击图标时的动作（打开网络连接设置）。
  final VoidCallback? onTap;

  /// 点击图标时的动作，**带断连条数**。
  ///
  /// 主页传这个：断了就直奔「网络连接」页（重连那一行就在那里），没断才进
  /// 设置。给了它就不再看 [onTap]——两个回调同时生效会让同一图标点一次
  /// 推两页，与「同一问题第二个兜底」同性质。
  final void Function(int down)? onTapWithCount;

  /// 当前断连条数（页面刚拿到时可以先给一个值，避免首帧图标闪一下）。
  final int initialDown;

  const ConnectionStatusIcon(
      {super.key, this.onTap, this.onTapWithCount, this.initialDown = 0});

  @override
  State<ConnectionStatusIcon> createState() => _ConnectionStatusIconState();
}

class _ConnectionStatusIconState extends State<ConnectionStatusIcon> {
  late int down = widget.initialDown;

  @override
  void initState() {
    super.initState();
    _load();
    connectionRevision.addListener(_load);
  }

  @override
  void dispose() {
    connectionRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final n = await loadDisconnectedCount();
    if (mounted && n != down) setState(() => down = n);
  }

  @override
  Widget build(BuildContext context) {
    final off = connectionIconDown(down);
    // 断连这一档是**叉号**（owner 2026-11-27 原话），不是断开的链环：
    // 右上角断连行用同一个图形，同一状态在两个位置写给用户的是同一个符号。
    return IconButton(
      key: const ValueKey('connection-status'),
      tooltip: connectionIconTooltip(down),
      onPressed: widget.onTapWithCount != null
          ? () => widget.onTapWithCount!(down)
          : widget.onTap,
      icon: Icon(
        connectionIconData(down),
        color: off ? kStatusBad : kStatusOk,
      ),
    );
  }
}
