/// 封面版本计数：**唯一**的「封面已经被改过」信号。
///
/// owner 2026-11-30：「手动设置封面无法马上生效，刷新了也不行，只能在过往
/// 使用里面选最新设置的那张才能生效」。
///
/// 独立成文件（不放 main.dart）是因为它有两个使用方：主页与单元库页。
/// 单元库页若 `import 'main.dart'` 会形成循环导入。一个计数器不值得冒险。
library;

import 'package:flutter/foundation.dart';

/// 每成功设置一次封面（上传 / 还原 / 清除）就 +1。
///
/// 订阅方只需「变了就重建」；地址里的版本参数由 `withCoverRev` 拼，
/// 重建即穿透图片缓存。
final ValueNotifier<int> coverRevision = ValueNotifier<int>(0);
