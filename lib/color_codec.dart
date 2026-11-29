/// 颜色序列化的唯一实现：颜色对象 ⇄ 字符串 / JSON 数值（第十四批）。
///
/// 历史（保留，说明为什么只有这一份）：
///
/// 此前这组编解码被写了两次（`LibraryBadge.parse` / `encode` 与
/// `LibraryCornerBadge.applyJson` / `toJson`），两份都只是「够用」：
///
/// * 读入恒为 `0xFF000000 | (n & 0xFFFFFF)`——**把已有 alpha 抹掉**；
/// * `#abc` 这种三位简写在两份实现里都被读成 `0xFF000ABC`（应为 `0xFFAABBCC`）。
///
/// 后来收成一份，但这一份对外只认 `int`（ARGB）——于是每个调用点都自己
/// 补一句 `.toARGB32()` / `Color(n)`，`Color.value` 被 deprecated 之后
/// 也就没人知道该用哪个入口。本批把入口改成**只吃/只吐 `Color`**：
///
/// * 存取层（词条三张表、角标一张表、行外观）本来就是 `Map<String, int>`，
///   这里用 [argbFromJson] / [argbToHex] 收住「JSON ⇄ ARGB 数值」；
/// * 需要给 `Color` 的地方（画布、主题、预览）用 [colorFromJson] /
///   [colorToJson]，ARGB 只在文件内部出现，调用方看不到 `int`。
///
/// `.toARGB32()` 的出现次数因此是契约可查的（见 `color_value_api_145_test`）。
library;

import 'dart:ui' show Color;

import 'json_num.dart';

/// 解析 `#rgb` / `#rrggbb` / `#aarrggbb`（`#` 可省，大小写不限）。
///
/// 非法输入返回 null，由调用方保留旧值（不抛异常、不写半截）。
int? argbFromHex(String raw) {
  var s = raw.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (s.startsWith('0x') || s.startsWith('0X')) s = s.substring(2);
  if (s.isEmpty || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(s)) return null;
  switch (s.length) {
    case 3: // #rgb → #rrggbb
      final r = s[0], g = s[1], b = s[2];
      s = '$r$r$g$g$b$b';
      break;
    case 6: // rrggbb → 不透明（下方统一补 ff）
    case 8: // aarrggbb
      break;
    default:
      return null;
  }
  // 三位已展开成六位；六位与八位都在这里统一按「六位补 ff」处理。
  final n = int.tryParse(s.length == 6 ? 'ff$s' : s, radix: 16);
  if (n == null) return null;
  return n & 0xFFFFFFFF;
}

/// JSON 值 → ARGB：数值直接用（越界/非有限值视为无效），字符串走 [argbFromHex]。
int? argbFromJson(Object? v) {
  if (v is num) {
    final n = intOrNull(v);
    if (n == null) return null;
    return (n >= 0 && n <= 0xFFFFFFFF) ? n : null;
  }
  if (v is String) return argbFromHex(v);
  return null;
}

/// ARGB → 8 位小写十六进制（不补 `0x`），供 prefs/JSON 存储使用。
String argbToHex(int argb) =>
    (argb & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');

/// ARGB 数值 → 颜色对象。**全仓把 int 变回 `Color` 只走这里**。
Color colorFromArgb(int argb) => Color(argb & 0xFFFFFFFF);

/// 颜色对象 → ARGB 数值。`Color.value` 已 deprecated，全仓只在此处
/// 折算（`.toARGB32()` 的出现次数被契约钉住）。
int argbOfColor(Color color) => color.toARGB32();

/// JSON 值 → 颜色对象；非法输入返回 null。
Color? colorFromJson(Object? v) {
  final n = argbFromJson(v);
  return n == null ? null : colorFromArgb(n);
}

/// 颜色对象 → 存储用的十六进制字符串。
String colorToHex(Color color) => argbToHex(argbOfColor(color));
