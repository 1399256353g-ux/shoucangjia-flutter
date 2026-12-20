import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'color_codec.dart';
import 'contrast.dart';
import 'json_num.dart';
import 'prefs_json.dart';

/// 库种类 / 等级 —— 决定左上角角标的默认图案。
///
/// 与词条（颜色 + emoji）是两套东西：词条表达「属于哪个单元库」，
/// 角标表达「这是个什么层级的库」。所以角标只按种类区分，
/// 形状与尺寸在所有层级保持一致，仅图案（与可选颜色）不同。
enum LibBadgeKind {
  /// 顶级单元库（连接的媒体库根）。
  top,

  /// 中间层单元库。
  unit,

  /// 末梢基础库。
  ///
  /// 0.9.411：此前没有这一档，[kindOf] 只返回 top / unit，于是单元库页上的
  /// 基础库卡片画的是**中间层单元库**的图案（层叠方块）——与它自己的名字
  /// 「基础库」直接矛盾，owner 反馈「看不出有三种」。基础库卡片此前写死
  /// `kind: LibBadgeKind.basic` 的那一半（0.9.409 删除）正是为了绕开这个
  /// 缺口；真正缺的是 kindOf 里这个分支，补在这里，调用点仍只写事实。
  basic,
}

/// 角标图案的默认映射：每种层级一个固定图案。
///
/// 0.9.326：删掉第四档 `other`（「其它（非库语境）」）。owner 反复提「不明
/// 所以的文字」——设置页那一行没有任何用户能理解的含义，`lib/` 里也没有
/// 任何调用点会把角标画成它；留着只会让人问「第四种角标控制哪里」。
/// 没有归属的角标按 `basic` 处理，与词条侧删掉 `other` 是同一个决定。
const Map<LibBadgeKind, int> kDefaultCornerPattern = <LibBadgeKind, int>{
  LibBadgeKind.top: 0, // 六边形
  LibBadgeKind.unit: 1, // 层叠方块
  // 0.9.409：基础库（末梢）默认图案从「书页」改「菱形」。书页图案的
  // 主体是左右两条半透明竖线，在 18dp 上缩到约 1.8dp 宽，缩略图里先糊成
  // 一团、再被看成「和上面两档一样」，也就是 owner 说的「三种词条看不出
  // 区别」。菱形只剩一个实心轮廓，三档（多边形 / 层叠方块 / 菱形）在小
  // 尺寸下的剪影区别最大。用户自选过的图案不受影响（落盘值优先）。
  LibBadgeKind.basic: 3, // 菱形
};

/// 可选图案清单（顺序即 id）：图案用内置形状绘制，不依赖图标字体，
/// 保证桌面 / Android / iOS 上完全一致。
const List<String> kCornerPatternNames = <String>[
  '六边形', '层叠', '书页', '菱形', '三角', '圆点', '方框', '星',
];

/// 角标统一尺寸（形状一致是硬要求，任何层级都不得改）：
/// 逻辑边长 18dp、圆角 5dp、内边距 3dp。
const double kCornerBadgeSize = 18;
const double kCornerBadgeRadius = 5;
const double kCornerBadgePadding = 3;
const double kCornerBadgeInset = 6;

/// 图案色板：默认按层级取色，用户可改。
const Map<LibBadgeKind, int> kDefaultCornerColor = <LibBadgeKind, int>{
  LibBadgeKind.top: 0xFF1D4ED8,
  LibBadgeKind.unit: 0xFF047857,
  LibBadgeKind.basic: 0xFF6B7280,
};

/// 角标设置：图案与颜色都可自定义，按层级存。
/// 纯数据 + 纯函数，便于单测；不依赖 UI。
class LibraryCornerBadge {
  static const String prefsKey = 'lib_corner_badge_v1';

  /// 唯一变更信号：任何层级改了图案/颜色就自增一次。
  ///
  /// 角标是按层级取值的**静态**数据，卡片一旦建好就不会自己重建；
  /// 只靠设置页 `setState` 只有设置页自己会刷新，已经渲染在主页/单元库页的
  /// 角标会停在旧图案上 —— 这就是「更换后即时生效」做不到的根因。
  /// 组件内部订阅这一个 notifier，设置改了所有可见角标一起重建，
  /// 不需要各页面自己往上递回调。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 层级 → 图案 id。**私有**：对外只经 [patternFor] 读、[setPattern]
  /// 写。0.9.390：此前是公开 `static final Map`，`pattern[kind] = 7` 能绕过
  /// 「改值 → 通知 → 落盘」的写入口——设置页自己 setState 看着变了，其它
  /// 已渲染角标停在旧图案，重启回旧值。
  static final Map<LibBadgeKind, int> _pattern = <LibBadgeKind, int>{
    ...kDefaultCornerPattern,
  };

  /// 层级 → ARGB 颜色。**私有**，原因同 [_pattern]。
  static final Map<LibBadgeKind, int> _color = <LibBadgeKind, int>{
    ...kDefaultCornerColor,
  };

  /// 从库属性判定层级。
  ///
  /// - `isTop`：该库就是连接根（顶级单元库）。
  /// - `unitRel` 非空且不是顶级 → 中间层单元库。
  /// - 其余（末梢基础库 / 未知）→ basic。
  ///
  /// 判定只接受调用方已经算好的结构事实，不看任何目录名文本。
  ///
  /// 0.9.409：`isUnit` 参数已删。单元库卡片此前固定传 `isUnit: true`，
  /// 于是分支顺序（先 top 后 unit）成为**唯一**决定因素——参数看着像个
  /// 开关，实际没有任何调用方能让它产生第三种结果（PROJECT_RULES
  /// 「声明了却不再被读的机制一律删」）。
  ///
  /// 0.9.411：`isBasic` 是**真开关**（不是 0.9.409 那种改不了结果的参数）：
  /// 它把基础库卡片从「单元库」档分出来，三档才与设置页的三行一一对应、
  /// 才与基础库卡片自己的名字对得上。结构事实由调用方从
  /// [LibraryBadge.entryKindOfUnit] / [LibraryBadge.settingsRowKind] 取。
  static LibBadgeKind kindOf({bool isTop = false, bool isBasic = false}) {
    if (isTop) return LibBadgeKind.top;
    if (isBasic) return LibBadgeKind.basic;
    return LibBadgeKind.unit;
  }

  static int patternFor(LibBadgeKind kind) =>
      _pattern[kind] ?? kDefaultCornerPattern[kind] ?? 0;

  static int colorFor(LibBadgeKind kind) =>
      _color[kind] ?? kDefaultCornerColor[kind] ?? 0xFF6B7280;

  /// 设置页的候选色：调色板 + 「该层级当前/默认色（若不在调色板里）」。
  ///
  /// 0.9.359：设置页的色块此前只铺 `LibraryBadge.palette`（12 个词条色），
  /// 而三档角标的**默认色**（`0xFF1D4ED8` / `0xFF047857` / `0xFF6B7280`）
  /// 一个都不在里面。于是「恢复默认」之后整排色块没有任何一个高亮——用户
  /// 看到的是「当前颜色」那一行还写着旧的、色块区像什么都没选中。
  ///
  /// 默认色必须自带一个格子；已在调色板里的（基础库那档的灰恰好是
  /// `LibraryBadge.gray`）不重复加，避免同一颜色两个格子。
  /// 0.9.407：候选格**必须逐项去重**。旧写法只判「cur 不在调色板里」，
  /// 于是两种情况会出重复格子：调色板自己带同色两次（用户色表来自历史
  /// 落盘，重复并不罕见），或 cur 恰好等于调色板里某个色**且**列表又
  /// 被别处传入重复项。重复格子两格同色、点哪格都看不出选中状态，
  /// 正是「色块区像什么都没选中」的另一种形态。
  static List<int> colorChoices(
      {required LibBadgeKind kind, List<int> palette = const <int>[]}) {
    final cur = colorFor(kind);
    final out = <int>[];
    void add(int v) {
      if (!out.contains(v)) out.add(v);
    }

    add(cur);
    for (final v in palette) {
      add(v);
    }
    return out;
  }

  /// 图案 id 夹到合法范围（非法值回默认，不抛异常）。
  static int clampPattern(LibBadgeKind kind, int id) {
    if (id < 0 || id >= kCornerPatternNames.length) {
      return kDefaultCornerPattern[kind] ?? 0;
    }
    return id;
  }

  static Map<String, dynamic> toJson() => {
        'pattern': {for (final e in _pattern.entries) e.key.name: e.value},
        'color': {
          for (final e in _color.entries) e.key.name: colorToHex(colorFromArgb(e.value))
        },
      };

  /// 0.9.407：先全部写完再 bump **一次**。旧写法在 `resetDefaults()` 之后就
  /// `_bump()`，随后才逐项赋值——订阅者在第一帧读到的是「默认图案 + 默认色」，
  /// 第二帧才变成读盘值。角标是首帧可见的小控件，这就是启动时那一下闪烁；
  /// 而且一次 load 通知两次，所有卡片白重建一轮。
  static void applyJson(Map<String, dynamic> j) {
    resetDefaults();
    final p = j['pattern'];
    if (p is Map) {
      for (final k in LibBadgeKind.values) {
        final v = intOrNull(p[k.name]);
        if (v != null) _pattern[k] = clampPattern(k, v);
      }
    }
    final c = j['color'];
    if (c is Map) {
      for (final k in LibBadgeKind.values) {
        final n = argbFromJson(c[k.name]);
        if (n != null) _color[k] = n;
      }
    }
    _bump();
  }

  static void resetDefaults() {
    _pattern
      ..clear()
      ..addAll(kDefaultCornerPattern);
    _color
      ..clear()
      ..addAll(kDefaultCornerColor);
  }

  static Future<void> load() async {
    // 读盘判定只有 `readPrefJson` 一处（空串 / 纯空格 / 坏 JSON 都是 null）。
    final j = await readPrefJson(prefsKey);
    if (j is Map) applyJson(Map<String, dynamic>.from(j));
  }

  static Future<void> save() => savePrefString(prefsKey, jsonEncode(toJson()));

  static Future<void> setPattern(LibBadgeKind kind, int id) async {
    final next = clampPattern(kind, id);
    if (_pattern[kind] == next) return;
    _pattern[kind] = next;
    _bump();
    await save();
  }

  static Future<void> setColor(LibBadgeKind kind, int argb) async {
    if (_color[kind] == argb) return;
    _color[kind] = argb;
    _bump();
    await save();
  }

  /// 恢复某层级的图案与颜色。
  static Future<void> resetKind(LibBadgeKind kind) async {
    final p = kDefaultCornerPattern[kind] ?? 0;
    final c = kDefaultCornerColor[kind] ?? 0xFF6B7280;
    if (_pattern[kind] == p && _color[kind] == c) return;
    _pattern[kind] = p;
    _color[kind] = c;
    _bump();
    await save();
  }

  static void _bump() => revision.value++;
}

/// 左上角角标：所有层级同一形状尺寸，只有图案与颜色不同。
class LibCornerBadge extends StatelessWidget {
  final LibBadgeKind kind;

  /// 图案覆盖：非空时画这个图案，而不是当前为该层级选中的那个。
  ///
  /// owner 2026-11-25：「角标自定义设置里的图标都是一样的」。
  /// 设置页每个候选格子原来都渲染成 `LibCornerBadge(kind: kind)`，
  /// 也就是永远画「当前选中图案」，八个候选自然长得一模一样。
  /// 传 `pattern` 才能在候选格里预览各自的图案。
  final int? pattern;

  LibCornerBadge({super.key, required this.kind, this.pattern})
      : _ownKey = key;

  /// 调用方给的 key（可能为 null）。本 widget 的 `key` 字段已被框架拿走，
  /// 构造后无法区分「没给」与「给了但相等」，所以在初始化列表里自己留一份。
  final Key? _ownKey;

  /// 自动键：调用方**没给** key 时才用它，绝不覆盖调用方的 key。
  ///
  /// 0.9.395：此前它被硬塞在 `_paint` 返回的 `Container` 上，而
  /// `LibCornerBadge` 本身没有 key。Column 里有三个候选格时，
  /// 三个 `LibCornerBadge` 都是「无 key 的同类 widget」，Flutter 按位置
  /// 匹配后只保留一个元素，设置页预览就成了「八个候选长一样」——正是
  /// owner 说的「角标自定义设置里的图标都是一样的」。键必须落在
  /// 参与列表匹配的那一层（widget 本身），内层 Container 上的键管不到。
  Key? get effectiveKey => _ownKey ??
      ValueKey(pattern == null
          ? 'lib-corner-badge-${kind.name}'
          : 'lib-corner-badge-${kind.name}-$pattern');

  @override
  Widget build(BuildContext context) {
    // 订阅唯一变更信号：设置页改了图案/颜色，所有已渲染角标立即跟着变。
    return _Rebadged(key: effectiveKey, child: _listened(context));
  }

  Widget _listened(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: LibraryCornerBadge.revision,
      builder: (_, __, ___) => _paint(),
    );
  }

  Widget _paint() {
    final argb = LibraryCornerBadge.colorFor(kind);
    final fg = foregroundArgbOn(argb);
    final shownPattern = pattern ?? LibraryCornerBadge.patternFor(kind);
    return Container(
      width: kCornerBadgeSize,
      height: kCornerBadgeSize,
      decoration: BoxDecoration(
        color: colorFromArgb(argb).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(kCornerBadgeRadius),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      padding: const EdgeInsets.all(kCornerBadgePadding),
      child: CustomPaint(
        painter: _CornerGlyphPainter(
          pattern: shownPattern,
          color: Color(fg),
        ),
      ),
    );
  }

}

/// 内置图案的唯一绘制实现：只用标准几何形状，跨平台一致、无字体依赖。
///
/// 角标（[LibCornerBadge]）与词条（`LibBadgeChip` 的 glyphOnly 形态）都调
/// 这一个函数——层级图案只允许有一套画法，否则同一层级会在两处长得不一样。
void paintCornerGlyph(Canvas canvas, Size size, int pattern, Color color) {
  final p = Paint()
    ..color = color
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  final w = size.width, h = size.height;
  final cx = w / 2, cy = h / 2;
  switch (pattern % kCornerPatternNames.length) {
      case 0: // 六边形
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final a = -1.5707963 + i * 1.0471976;
          final x = cx + cx * 0.98 * math.cos(a);
          final y = cy + cy * 0.98 * math.sin(a);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        path.close();
        canvas.drawPath(path, p);
        break;
      case 1: // 层叠：两层错开的圆角块
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(0, h * 0.28, w * 0.72, h * 0.62),
              Radius.circular(w * 0.14)),
          p,
        );
        p.color = color.withValues(alpha: 0.55);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.28, 0, w * 0.72, h * 0.62),
              Radius.circular(w * 0.14)),
          p,
        );
        break;
      case 2: // 书页：竖线 + 折角
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.1, 0, w * 0.8, h),
              Radius.circular(w * 0.12)),
          p,
        );
        p.color = color.withValues(alpha: 0.45);
        canvas.drawRect(Rect.fromLTWH(w * 0.34, h * 0.34, w * 0.1, h * 0.48), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.54, h * 0.34, w * 0.1, h * 0.48), p);
        break;
      case 3: // 菱形
        final path = Path()
          ..moveTo(cx, 0)
          ..lineTo(w, cy)
          ..lineTo(cx, h)
          ..lineTo(0, cy)
          ..close();
        canvas.drawPath(path, p);
        break;
      case 4: // 三角
        final path = Path()
          ..moveTo(cx, 0)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(path, p);
        break;
      case 5: // 圆点
        canvas.drawCircle(Offset(cx, cy), w * 0.42, p);
        break;
      case 6: // 方框（空心）
        p.style = PaintingStyle.stroke;
        p.strokeWidth = w * 0.18;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.12, h * 0.12, w * 0.76, h * 0.76),
              Radius.circular(w * 0.1)),
          p,
        );
        break;
      default: // 星
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final a = -1.5707963 + i * 0.6283185;
          final r = i.isEven ? 1.0 : 0.46;
          final x = cx + cx * 0.98 * r * math.cos(a);
          final y = cy + cy * 0.98 * r * math.sin(a);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        path.close();
        canvas.drawPath(path, p);
        break;
  }
}

/// 只为了在 `LibCornerBadge` 外面挂一个键：键留在本 widget 上时，
/// 同类型的多个角标在 Column/Wrap 里按位置匹配，内层键管不到列表匹配。
class _Rebadged extends StatelessWidget {
  final Widget child;
  const _Rebadged({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

/// 角标本体：把 [paintCornerGlyph] 包成 painter（只负责重绘判定）。
class _CornerGlyphPainter extends CustomPainter {
  final int pattern;
  final Color color;

  const _CornerGlyphPainter({required this.pattern, required this.color});

  @override
  void paint(Canvas canvas, Size size) =>
      paintCornerGlyph(canvas, size, pattern, color);

  @override
  bool shouldRepaint(covariant _CornerGlyphPainter old) =>
      old.pattern != pattern || old.color != color;
}

class CornerGlyph extends StatelessWidget {
  final LibBadgeKind kind;
  final Color color;
  const CornerGlyph({super.key, required this.kind, required this.color});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: LibraryCornerBadge.revision,
    builder: (_, __, ___) => CustomPaint(
      size: const Size.square(8),
      painter: _CornerGlyphPainter(
        pattern: LibraryCornerBadge.patternFor(kind), color: color),
    ),
  );
}
