/// 挂载分组变更的全局信号（**唯一**）。
///
/// owner 2026-12-02：「其他库没有同步啊，各自显示自己的，卡片也是」。
///
/// 根因：挂载设置写完后只有**当前这一张面板**重新加载；基础库页、作者页、
/// 作者总览各自手里握着一份已经取回的作者列表，谁也不会因为别处改了分组
/// 而重新取。于是「在 A 库改完，切到 B 库看还是老样子」。
///
/// 这里只做一件事：每成功写一次分组就 +1。订阅方收到就重新拉自己的数据。
/// 不做增量合并——分组是「谁和谁算一个人」的全局事实，增量同步必然漏。
library;

import 'package:flutter/foundation.dart';

final ValueNotifier<int> mountRevision = ValueNotifier<int>(0);

/// 写入成功后调用。
void bumpMountRevision() => mountRevision.value++;
