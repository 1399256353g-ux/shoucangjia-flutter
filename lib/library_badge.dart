import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart'
    show
        Border,
        BorderRadius,
        BoxConstraints,
        BoxDecoration,
        BuildContext,
        Color,
        ConstrainedBox,
        Container,
        EdgeInsets,
        FontWeight,
        StatelessWidget,
        Text,
        TextAlign,
        TextOverflow,
        TextStyle,
        ValueListenableBuilder,
        ValueNotifier,
        Widget;

import 'package:flutter/painting.dart'
    show
        BoxFit,
        Canvas,
        DecorationImage,
        ImageConfiguration,
        ImageDecoderCallback,
        ImageInfo,
        ImageProvider,
        ImageRepeat,
        ImageStreamCompleter,
        Offset,
        OneFrameImageStreamCompleter,
        Paint,
        PaintingStyle;

import 'app_settings.dart';
import 'color_codec.dart';
import 'index_prefix.dart';
import 'label_fallback.dart';
import 'unit_fraction.dart';
import 'json_num.dart';
import 'lib_id.dart';
import 'prefs_json.dart';
import 'contrast.dart';
import 'unit_library.dart' show isMediaRootId;

/// 词条种类：**四种**（媒体库 / 单元库 / 基础库 / 作者）。
///
/// PROJECT_RULES §2.1（owner 原话）：「词条共四种：媒体库 / 单元库 /
/// 基础库 / 作者」。
///
/// 历史上这里是 top/unit/basic/other 四种，其中 `other`（「其它（作者卡等）」）
/// 是**无人使用的多余档**——没有任何页面会把词条画成它，设置页那一行也没人
/// 知道在控制哪里，已删除且不得复活。删掉它之后作者词条一直借用 `unit` 的
/// 外观：等级词条与单元库词条边框/底纹完全相同，于是「四种词条差异化」在
/// 作者这一档上根本没落地（owner 提的第四种词条在界面上不存在）。
///
/// 现在第四档是 **author**（作者等级词条），不是那个被删掉的 `other`：
/// 它有明确的控制对象（作者卡上那一枚等级词条），有独立外观，可单独恢复默认。
///
/// 四种词条**形状与尺寸完全一致**，差异只靠边框粗细/颜色与底纹浓度区分。
enum LibEntryKind {
  /// 媒体库（连接的根）：最粗边框 + 最亮边框色 + 最浓底纹。
  top,

  /// 中间层单元库：中等边框。
  unit,

  /// 末梢基础库：最细边框 + 最淡底纹。
  basic,

  /// 作者（等级词条）：挂在作者卡/播放页信息区的 D–S 那一枚。
  author,
}

/// 词条圆角：三种层级共用，**不可调**（形状一致是硬约束）。
const double kEntryRadius = 6;

/// 单个词条最大宽度（逻辑像素）。超出省略，不撑满信息区。
const double kBadgeChipMaxWidth = 120;

/// P1「四种词条差异化」的**底纹图案**（owner 2026-11-22 原话：「比如增加边框
/// 增加底纹等，可在设置中自定义，但形状大小还是保持一致」）。
///
/// 与外观（边框粗细/颜色/底纹浓度）同一个口径：**按层级**存一张表，默认值
/// 四档各不相同，用户可在设置里逐档改。图案画在词条内部（底纹层），不参与
/// 测量、不改变占位与圆角与字号——形状尺寸一致是硬约束。
enum EntryPattern {
  /// 纯色底纹（媒体库默认）。
  none,

  /// 斜纹（单元库默认）。
  diagonal,

  /// 水平细线（基础库默认）。
  lines,

  /// 细点阵（作者默认）。
  dots,
}

/// 每种图案在设置页的中文名（唯一一处，界面与测试都读它）。
const Map<EntryPattern, String> kEntryPatternNames = <EntryPattern, String>{
  EntryPattern.none: '纯色',
  EntryPattern.diagonal: '斜纹',
  EntryPattern.lines: '横线',
  EntryPattern.dots: '点阵',
};

/// 四档默认底纹：媒体库纯色、单元库斜纹、基础库横线、作者点阵。
///
/// 底色本来就是「按库」的色相，图案只做**同色系微差**——默认强度很低，
/// 不抢文字，但四种词条并排时能一眼分开（owner：「区分不够明显」）。
const Map<LibEntryKind, EntryPattern> kDefaultEntryPattern =
    <LibEntryKind, EntryPattern>{
  LibEntryKind.top: EntryPattern.none,
  LibEntryKind.unit: EntryPattern.diagonal,
  LibEntryKind.basic: EntryPattern.lines,
  LibEntryKind.author: EntryPattern.dots,
};

/// P1：单个层级的词条外观（只允许改边框粗细与底纹透明度）。
///
/// 刻意不暴露圆角/内边距/字号：形状与尺寸必须三级一致，
/// 层级差异只体现在边框与底纹上。
class EntryStyle {
  /// 边框粗细（逻辑像素），限制在 0–3。
  final double borderWidth;

  /// 边框不透明度（0–1）。
  final double borderAlpha;

  /// 底纹不透明度（0–1），即词条底色浓度。
  final double fillAlpha;

  /// 边框颜色（ARGB）。owner 2026-11-26：「边框颜色调不了」——此前边框色
  /// 写死在代码里（顶级白、其余黑），用户只能调粗细和透明度，没法调颜色。
  /// 现在可调；null 表示用该层级的默认色。
  final int? borderColor;

  const EntryStyle({
    required this.borderWidth,
    required this.borderAlpha,
    required this.fillAlpha,
    this.borderColor,
  });

  /// 边框粗细（0–3）。非有限值归 0——`NaN.clamp(0,3)` 实测返回 **3.0**，
  /// 会把「值损坏」画成最粗边框。
  static double clampW(double v) =>
      v.isFinite ? v.clamp(0.0, 3.0).toDouble() : 0.0;

  /// 不透明度（0–1），统一走 [unitFraction]。
  static double clampA(double v) => unitFraction(v);

  EntryStyle copyWith(
          {double? borderWidth,
          double? borderAlpha,
          double? fillAlpha,
          int? borderColor,
          bool clearBorderColor = false}) =>
      EntryStyle(
        borderWidth: clampW(borderWidth ?? this.borderWidth),
        borderAlpha: clampA(borderAlpha ?? this.borderAlpha),
        fillAlpha: clampA(fillAlpha ?? this.fillAlpha),
        borderColor:
            clearBorderColor ? null : (borderColor ?? this.borderColor),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'w': borderWidth,
        'ba': borderAlpha,
        'fa': fillAlpha,
        if (borderColor != null) 'bc': borderColor,
      };

  /// 容错解析：缺失或非法字段保留 [fallback] 的对应值。
  static EntryStyle fromJson(Object? v, EntryStyle fallback) {
    if (v is! Map) return fallback;
    final w = doubleOrNull(v['w']);
    final ba = doubleOrNull(v['ba']);
    final fa = doubleOrNull(v['fa']);
    // `bc` 缺失时必须是 fallback 的边框色，不能用 0 当哨兵：合法的黑色
    // 边框也是 0x00000000 之外的值，而「没有 bc 字段」与「bc 写了 0」在
    // intOf 下都得到 0，会把默认白边悄悄变成黑边。
    final hasBc = v.containsKey('bc');
    final bc = hasBc ? intOf(v['bc']) : null;
    return EntryStyle(
      borderWidth: clampW(w ?? fallback.borderWidth),
      borderAlpha: clampA(ba ?? fallback.borderAlpha),
      fillAlpha: clampA(fa ?? fallback.fillAlpha),
      borderColor: (bc == null || bc == 0) ? fallback.borderColor : bc,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EntryStyle &&
      other.borderWidth == borderWidth &&
      other.borderAlpha == borderAlpha &&
      other.fillAlpha == fillAlpha &&
      other.borderColor == borderColor;

  @override
  int get hashCode =>
      Object.hash(borderWidth, borderAlpha, fillAlpha, borderColor);
}

/// 三层级默认外观。
///
/// owner 2026-11-26：「各种词条区分不够明显，改方案」。
///
/// 旧的差异只有 1.2 / 0.8 / 0.5 的边框粗细，三档挤在一起，同屏几乎看不出；
/// 边框色还写死成「顶级白、其余黑」，跟底色接近时等于没有边框。
///
/// 新方案从**三个维度同时拉开**，任一眼都能分：
///  1. 边框粗细：2.0 / 1.3 / 0.8（差一倍以上）
///  2. 边框色：白 / 浅灰 / 极浅灰（与底色形成明确描边，且可自行调色）
///  3. 底纹浓度：0.96 / 0.90 / 0.80（逐级变透）
const Map<LibEntryKind, EntryStyle> kDefaultEntryStyle =
    <LibEntryKind, EntryStyle>{
  // 2026-11-27 事故复盘：上一版把这里从 1.2/0.8/0.5 改成 2.0/1.3/0.8，
  // 还把单元库/基础库的边框色从黑改成浅灰 —— 浅灰压在浅底纹上几乎看不见，
  // 词条发虚、层级也分不出来。默认值恢复到 owner 认可的原观感。
  LibEntryKind.top: EntryStyle(
      borderWidth: 1.2,
      borderAlpha: 0.85,
      fillAlpha: 0.94,
      borderColor: 0xFFFFFFFF),
  LibEntryKind.unit: EntryStyle(
      borderWidth: 0.8,
      borderAlpha: 0.35,
      fillAlpha: 0.90,
      borderColor: 0xFF000000),
  LibEntryKind.basic: EntryStyle(
      borderWidth: 0.5,
      borderAlpha: 0.18,
      fillAlpha: 0.86,
      borderColor: 0xFF000000),
  // 作者词条要能在同一排里与「基础库」分开，又不能抢过单元库/媒体库：
  // 边宽取 0.65（介于 0.8 与 0.5 之间），底纹 0.88（介于 0.90 与 0.86 之间）。
  // 形状/圆角/内边距/字号与其他三档完全相同（形状一致是硬约束）。
  LibEntryKind.author: EntryStyle(
      borderWidth: 0.65,
      borderAlpha: 0.26,
      fillAlpha: 0.88,
      borderColor: 0xFF000000),
};

/// 库词条（作者卡片左上角）的配色与标签逻辑。
/// 纯函数部分不依赖 UI，便于单元测试；颜色统一用 ARGB int 表示。
/// 词条颜色来源（owner 2026-11-25）。
///
/// 原来「自己没设色」时只有一条路：先继承所属顶级单元库色，顶级设过色就永远
/// 落回同一个颜色——看起来就是「默认被锁死在继承顶级」。
///
/// 现在给出显式选择：
///  - [inheritTop]：继承所属顶级单元库色（旧行为，默认）
///  - [autoAssign]：自动配色，按注册顺序在调色板里依次分配
///  - [fixedCustom]：本层自定义色
enum BadgeColorSource { inheritTop, autoAssign, fixedCustom }

class LibraryBadge {
  static const String prefsKey = 'lib_colors_v1';

  /// 唯一变更信号：任何颜色/外观/emoji 改了都自增一次。
  ///
  /// 词条取值来自静态 Map，卡片建好就不会自己重建；只靠设置页 setState
  /// 只能刷新设置页里的预览，**已显示在作者卡/基础库卡/播放页上的词条
  /// 会停在旧颜色**。组件内部订阅这一个 notifier，改完即刻生效。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static void _bump() => revision.value++;

  /// P1：媒体库词条色。与单元库/基础库的自定义色分开存：
  /// 顶级色是**向下继承**的默认值，单元库/基础库自己设了色才覆盖它。
  static const String topPrefsKey = 'lib_top_colors_v1';

  /// 词条 emoji 后缀（owner 2026-11-17）：每个单元库可选一个 emoji 追加在
  /// 词条名称后，作者卡/排行榜/基础库卡一眼区分。
  static const String emojiPrefsKey = 'lib_badge_emoji_v1';

  /// 与值表同键的「显式选过」标记（数组，存 `rel` 形式）。见 [setEmoji]。
  static const String _emojiExKey = 'ex';
  static final Set<String> _emojiExplicit = <String>{};

  /// 与外观值同键的「显式选过」标记：用户在设置页选了某档（哪怕选的正是
  /// 默认值）也记一笔，否则「选了默认值」与「从未设过」在界面上同形。
  static const String _styleExKey = 'se';
  static final Set<String> _styleExplicit = <String>{};

  /// owner 2026-11-25：「还有默认为什么是继承顶级锁死，好歹给几个选项吧，
  /// 比如自动分配颜色」。
  ///
  /// 原来「自己没设色」时**只有一条路**：先继承所属顶级单元库的色，顶级设过色
  /// 就永远落回同一个颜色——看起来就是「默认被锁死在继承顶级」。
  ///
  /// 现在给出显式来源选择（per-unit，缺省仍是继承顶级以保持既有观感）：
  ///  - [inheritTop]：继承所属顶级单元库色（旧行为，默认）
  ///  - [autoAssign]：自动配色——按注册顺序在调色板里依次分配，同屏易区分
  ///  - [fixedCustom]：自定义色（存在 [custom] 里，等价于以前「设过色」）
  /// 颜色来源偏好：unitId -> 来源。没记录的按 [BadgeColorSource.inheritTop]。
  /// 颜色来源的落盘写法。缺省值 [BadgeColorSource.inheritTop] 返回 null
  /// （不写表），这样「从没设过」和「设成继承」在表里同形。
  ///
  /// 0.9.396：表里改存**枚举名**，与图案表（[applyPatternJson] /
  /// [encodePatterns] 用 `kind.name`）同一套编码。此前这张表存 'auto'/'custom'
  /// 这套线上写法，两套编码并存、各配一个 `*FromWire`，读端改档时必须同时
  /// 记得改另一处。旧盘数据里的 'auto'/'custom' 在 [_sourceFromWire] 里仍然
  /// 认，下一次落盘即自动换成枚举名——不需要迁移脚本，也不会丢设置。
  static String? wireOfSource(BadgeColorSource src) =>
      src == BadgeColorSource.inheritTop ? null : src.name;

  /// 颜色来源表：unitId -> [BadgeColorSource.name]。**私有**。
  ///
  /// 0.9.393：以前是公开的可变 Map，测试与设置页都可以直接塞原始字符串
  /// （`colorSource['A'] = 'auto'`）——值与写入口不是同一个，表里存的名字
  /// 与枚举名也不一致。现在读走 [sourceFor] / [sourceForBasic]，写走 [setSource]，
  /// 读盘走 [applySourceJson]，编码走 [encodeSources]，只留这一条路径。
  static final Map<String, String> _colorSource = <String, String>{};
  static const String colorSourcePrefsKey = 'lib_badge_color_source_v1';

  /// 基础库的颜色来源单独存：同一个字符串在单元库/基础库两种语境下都可能
  /// 出现，共用一张表会串色（与 [basicCustom] 分开的理由相同）。
  static final Map<String, String> _basicSource = <String, String>{};
  static const String basicSourcePrefsKey = 'lib_badge_basic_source_v1';

  static BadgeColorSource _sourceFromWire(String? raw) {
    // 0.9.396 起新写法是枚举名；旧盘上的 'auto'/'custom' 继续认（只读兼容）。
    switch (raw) {
      // 新写法（枚举名，与图案表同一套编码）。
      case 'autoAssign':
        return BadgeColorSource.autoAssign;
      case 'fixedCustom':
        return BadgeColorSource.fixedCustom;
      // 旧盘数据（只读兼容；不会再被写回）。
      case 'auto':
        return BadgeColorSource.autoAssign;
      case 'custom':
        return BadgeColorSource.fixedCustom;
      default:
        return BadgeColorSource.inheritTop;
    }
  }

  /// 基础库的颜色来源（缺省继承顶级）。
  static BadgeColorSource sourceForBasic(String basicId) {
    if (basicId.isEmpty) return BadgeColorSource.inheritTop;
    // 读端与写端同一条规则：写端用 `removeByLibId` 删掉 `b` / `node:b`
    // 两种等价键，读端原样按下标查就会「设置页写着自动、卡片还是旧色」。
    return _sourceFromWire(lookupByLibId(_basicSource, basicId));
  }

  /// 某单元库的颜色来源（缺省继承顶级）。
  static BadgeColorSource sourceFor(String unitId) {
    if (unitId.isEmpty) return BadgeColorSource.inheritTop;
    return _sourceFromWire(lookupByLibId(_colorSource, unitId));
  }

  /// 两张来源表的编码（唯一一处：读盘 [applySourceJson] 与落盘 [encodeSources]）。
  static String _encodeSourceTable(Map<String, String> table) =>
      jsonEncode({for (final e in table.entries) e.key: e.value});

  static String encodeSources({bool basic = false}) =>
      _encodeSourceTable(basic ? _basicSource : _colorSource);

  static Future<void> _saveSources() async {
    await savePrefString(colorSourcePrefsKey, encodeSources());
    await savePrefString(basicSourcePrefsKey, encodeSources(basic: true));
  }

  /// 读盘：一张来源表整表替换。坏数据 / 非对象 / 未知名字一律不通（表清空或跳过）。
  ///
  /// 未知名字**丢弃而不是原样保留**：留着就等于承认有第三种编码，
  /// 下次编码时又会把它写回去（0.9.392 报告里那条「两套编码并存」）。
  static void applySourceJson(Object? v, {bool basic = false}) {
    final table = basic ? _basicSource : _colorSource;
    table.clear();
    if (v is! Map) return;
    for (final e in v.entries) {
      final name = e.key.toString();
      if (name.isEmpty) continue;
      final src = _sourceFromWire(e.value.toString());
      final wire = wireOfSource(src);
      if (wire == null) continue;
      table[name] = wire;
    }
  }

  /// 测试与迁移用：当前来源表的只读快照（不能直接改表）。
  static Map<String, String> sourceSnapshot({bool basic = false}) =>
      Map<String, String>.unmodifiable(basic ? _basicSource : _colorSource);

  /// 设置颜色来源。选 [BadgeColorSource.fixedCustom] 之前应已写入 [custom]；
  /// 切到其它来源时清掉本层自定义色，避免「来源说自动、实际还有残留自定义」。
  static Future<void> setSource(String unitId, BadgeColorSource src,
      {bool basic = false}) async {
    if (unitId.isEmpty) return;
    final table = basic ? _basicSource : _colorSource;
    removeByLibId(table, unitId);
    final wire = wireOfSource(src);
    // 缺省值不写表：表里只存在「设过」的条目，编码才不用同时处理「继承」这一档。
    if (wire != null) table[unitId] = wire;
    if (src != BadgeColorSource.fixedCustom) {
      // 来源不是「自定义」时清掉本层自定义色：否则会出现「来源写着自动、
      // 实际还在用残留自定义色」——这正是 owner 说的「恢复自动没反应」。
      //
      // 顶级与普通单元库的自定义色分属两张表；这里两张都清。
      // 不按 [isTopSelf] 分支：结构表没加载时它判不出顶级，旧色就会留着
      // （实测顶级切自动后 child 仍是 `0xFFFF0000`）。多清一次不存在的键
      // 是空操作（[removeByLibId] 只删命中的键）。
      if (basic) {
        removeByLibId(basicCustom, unitId);
      } else {
        removeByLibId(custom, unitId);
        removeByLibId(topCustom, unitId);
      }
    }
    _bump();
    await _saveSources();
  }

  /// 顶级单元库（SECRET）与无归属词条的固定灰色。
  static const int gray = 0xFF6B7280;

  /// 自动配色调色板：按库注册顺序依次分配，保证同屏库颜色区分明显。
  static const List<int> palette = <int>[
    0xFF2563EB, // 蓝
    0xFF16A34A, // 绿
    0xFFF59E0B, // 橙
    0xFFDC2626, // 红
    0xFF7C3AED, // 紫
    0xFF0891B2, // 青
    0xFFDB2777, // 玫红
    0xFF65A30D, // 橄榄
    0xFFEA580C, // 深橙
    0xFF0D9488, // 蓝绿
    0xFF9333EA, // 紫罗兰
    0xFF475569, // 石板灰
  ];

  /// 用户在设置里为某个库自定义的颜色；id -> ARGB。
  static final Map<String, int> custom = <String, int>{};

  /// 媒体库自定义色；topId -> ARGB。
  static final Map<String, int> topCustom = <String, int>{};

  /// P1：基础库（末梢）词条自定义色；basicId -> ARGB。
  /// 与单元库 id 分开存：同一字符串在两种语境下都可能出现，共用会串色。
  static final Map<String, int> basicCustom = <String, int>{};
  static const String basicPrefsKey = 'lib_basic_colors_v1';

  /// P1：层级 → 自定义外观（边框粗细 / 边框透明度 / 底纹浓度）。
  /// 没设过的层级走 [kDefaultEntryStyle]。
  static const String stylePrefsKey = 'lib_entry_style_v1';
  static final Map<LibEntryKind, EntryStyle> entryStyle =
      <LibEntryKind, EntryStyle>{...kDefaultEntryStyle};

  /// 某层级的生效外观（未自定义即为默认）。
  ///
  /// 统一在这里夹紧范围：即使有人直接写 `entryStyle[k] = EntryStyle(...)`
  /// 绕过 copyWith，渲染时也不会出现负边宽或超范围透明度。
  static EntryStyle styleFor(LibEntryKind kind) {
    final s = entryStyle[kind] ?? kDefaultEntryStyle[kind]!;
    // borderColor 必须一起带出来：漏掉它会让 `styleFor == kDefaultEntryStyle`
    // 永远不成立（默认白边被丢成 null），「恢复默认」与「是否自定义」都失灵。
    return EntryStyle(
      borderWidth: EntryStyle.clampW(s.borderWidth),
      borderAlpha: EntryStyle.clampA(s.borderAlpha),
      fillAlpha: EntryStyle.clampA(s.fillAlpha),
      borderColor: s.borderColor,
    );
  }

  /// 设置某层级外观；传 null 恢复该层默认。
  ///
  /// 0.9.398：值没变也分两种情形——此前没显式选过，这一按算「选了它」；
  /// 已显式且值没变才是空操作。见 [_styleExplicit]。
  static Future<void> setStyle(LibEntryKind kind, EntryStyle? style) async {
    final next = style ?? kDefaultEntryStyle[kind]!;
    final wasExplicit = _styleExplicit.contains(kind.name);
    if (entryStyle[kind] == next) {
      if (wasExplicit) return;
      _styleExplicit.add(kind.name);
      _bump();
      await saveStyle();
      return;
    }
    entryStyle[kind] = next;
    _styleExplicit.add(kind.name);
    _bump();
    await saveStyle();
  }

  /// 恢复某层级外观为默认，同时撤掉显式标记（否则行内仍写「已选过」）。
  /// 独立方法：`setStyle(kind, null)` 会把「恢复」记成一次显式选择。
  static Future<void> resetStyle(LibEntryKind kind) async {
    final hadEx = _styleExplicit.remove(kind.name);
    entryStyle[kind] = kDefaultEntryStyle[kind]!;
    if (hadEx) {
      _bump();
      await saveStyle();
    }
  }

  /// 该层级外观是否被显式选过（含「选了默认值」）。
  static bool isStyleExplicit(LibEntryKind kind) =>
      _styleExplicit.contains(kind.name);

  /// 层级 → 底纹图案（私有，原因同 [entryStyle]：取值与落盘必须是同一个
  /// 写入口）。没设过的层级走 [kDefaultEntryPattern]。
  static final Map<LibEntryKind, EntryPattern> _pattern =
      <LibEntryKind, EntryPattern>{...kDefaultEntryPattern};

  /// 某层级的生效图案（未自定义即为默认）。
  static EntryPattern patternFor(LibEntryKind kind) =>
      _pattern[kind] ?? kDefaultEntryPattern[kind]!;

  /// 设置某层级底纹图案；与当前生效值相同则静默返回（不通知、不落盘）。
  static Future<void> setPattern(LibEntryKind kind, EntryPattern p) async {
    if (patternFor(kind) == p && _pattern.containsKey(kind)) return;
    _pattern[kind] = p;
    _bump();
    await saveStyle();
  }

  // ---------------------------------------------------------------------
  // 单个词条（具体某个库）的外观覆盖
  //
  // owner 2026-11-22：「新增顶级单元库词条，可自定义颜色……基础库词条改为
  // 也可自定义颜色」。颜色早已按库存（[topCustom] / [custom] / [basicCustom]），
  // 外观（边框/底纹/图案）此前只有**按层级**一张表——同一个媒体库与它的
  // 下级只能长得一样。这里补上「按库」这一层：查到就用，查不到回落到
  // [styleFor] / [patternFor] 的层级值，再往下才是默认。
  //
  // 值表私有、导出时与层级表分开两个键：层级表是「四档模板」，
  // 按库表是「个体微调」，混进一张表后「恢复本层默认」会连模板一起清掉。
  // ---------------------------------------------------------------------

  static const String rowStylePrefsKey = 'lib_entry_row_style_v1';

  /// libId → (层级名 → 外观)。键按 [idFormsOf] 的多种写法都能查。
  static final Map<String, Map<String, EntryStyle>> _rowStyle =
      <String, Map<String, EntryStyle>>{};

  /// libId → 图案。
  static final Map<String, EntryPattern> _rowPattern =
      <String, EntryPattern>{};

  /// 读盘：任何层级缺失/非法都回落层级值，不阻断启动。
  static void _applyRowStyleJson(Object? v) {
    _rowStyle.clear();
    _rowPattern.clear();
    if (v is! Map) return;
    final styles = v['style'];
    if (styles is Map) {
      for (final e in styles.entries) {
        final m = e.value;
        if (m is! Map) continue;
        final per = <String, EntryStyle>{};
        for (final k in LibEntryKind.values) {
          if (!m.containsKey(k.name)) continue;
          per[k.name] =
              EntryStyle.fromJson(m[k.name], kDefaultEntryStyle[k]!);
        }
        if (per.isNotEmpty) _rowStyle[e.key.toString()] = per;
      }
    }
    final patterns = v['pattern'];
    if (patterns is Map) {
      for (final e in patterns.entries) {
        final p = patternFromWire(e.value);
        if (p != null) _rowPattern[e.key.toString()] = p;
      }
    }
  }

  /// 某个库上屏用的外观：按库覆盖优先，否则层级值。
  static EntryStyle styleForId(LibEntryKind kind, String libId) {
    final own = lookupByLibId(_rowStyle, libId);
    final s = (libId.isEmpty ? null : own?[kind.name]) ?? styleFor(kind);
    return EntryStyle(
      borderWidth: EntryStyle.clampW(s.borderWidth),
      borderAlpha: EntryStyle.clampA(s.borderAlpha),
      fillAlpha: EntryStyle.clampA(s.fillAlpha),
      borderColor: s.borderColor,
    );
  }

  /// 某个库上屏用的图案：按库覆盖优先，否则层级值。
  static EntryPattern patternForId(LibEntryKind kind, String libId) =>
      (libId.isEmpty ? null : lookupByLibId(_rowPattern, libId)) ??
      patternFor(kind);

  /// 本库是否有自己的外观或图案覆盖（设置页「恢复本层默认」的判据）。
  static bool hasRowStyle(String libId) =>
      libId.isNotEmpty &&
      (lookupByLibId(_rowStyle, libId)?.isNotEmpty == true ||
          lookupByLibId(_rowPattern, libId) != null);

  static Future<void> _saveRowStyle() => savePrefString(
      rowStylePrefsKey,
      jsonEncode(<String, dynamic>{
        'style': {
          for (final e in _rowStyle.entries)
            e.key: {
              for (final v in e.value.entries) v.key: v.value.toJson(),
            },
        },
        'pattern': {
          for (final e in _rowPattern.entries) e.key: e.value.name,
        },
      }));

  /// 设置某个库的外观；null 表示清掉本库覆盖（回落层级值）。
  static Future<void> setRowStyle(
      LibEntryKind kind, String libId, EntryStyle? style) async {
    if (libId.isEmpty) return;
    if (style == null) {
      final cur = lookupByLibId(_rowStyle, libId);
      if (cur == null || !cur.containsKey(kind.name)) return;
      removeByLibId(_rowStyle, libId);
      if (cur.length > 1) {
        final rest = Map<String, EntryStyle>.from(cur)..remove(kind.name);
        _rowStyle[libId] = rest;
      }
    } else {
      if (styleForId(kind, libId) == style && hasRowStyle(libId)) {
        final cur = lookupByLibId(_rowStyle, libId);
        if (cur?[kind.name] == style) return;
      }
      final cur = lookupByLibId(_rowStyle, libId);
      removeByLibId(_rowStyle, libId);
      final next = Map<String, EntryStyle>.from(cur ?? const {});
      next[kind.name] = style;
      _rowStyle[libId] = next;
    }
    _bump();
    await _saveRowStyle();
  }

  /// 设置某个库的底纹图案；null 表示清掉本库覆盖。
  static Future<void> setRowPattern(
      LibEntryKind kind, String libId, EntryPattern? p) async {
    if (libId.isEmpty) return;
    if (p == null) {
      if (lookupByLibId(_rowPattern, libId) == null) return;
      removeByLibId(_rowPattern, libId);
    } else {
      if (patternForId(kind, libId) == p &&
          lookupByLibId(_rowPattern, libId) == p) {
        return;
      }
      removeByLibId(_rowPattern, libId);
      _rowPattern[libId] = p;
    }
    _bump();
    await _saveRowStyle();
  }

  /// 清掉某个库的全部外观/图案覆盖。
  static Future<void> resetRow(String libId) async {
    if (libId.isEmpty) return;
    final a = removeByLibId(_rowStyle, libId);
    final b = removeByLibId(_rowPattern, libId);
    if (a + b == 0) return;
    _bump();
    await _saveRowStyle();
  }

  /// 恢复某层级图案为默认。
  static Future<void> resetPattern(LibEntryKind kind) =>
      setPattern(kind, kDefaultEntryPattern[kind]!);

  /// 该层级的「外观 + 图案」是否都不再是默认——设置页唯一判据。
  ///
  /// 0.9.387 删过「显式 || 偏离」的合体谓词；这里不是复活它：外观**没有**
  /// 显式表（[setStyle] 就是值本身），图案同理。设置页只问「这一行有没有
  /// 东西可恢复」，恢复默认之后必须立刻变成「默认」，所以只能看偏离。
  static bool isStyleCustom(LibEntryKind kind) =>
      styleFor(kind) != kDefaultEntryStyle[kind] ||
      patternFor(kind) != kDefaultEntryPattern[kind];

  static String encodeStyle() => jsonEncode(<String, dynamic>{
        'style': {
          for (final e in entryStyle.entries) e.key.name: e.value.toJson(),
        },
        'pattern': {
          for (final k in LibEntryKind.values) k.name: patternFor(k).name,
        },
        // 只落「显式选过」的层级：从未设过的层级不该因为写了一次盘就变成
        // 「已选过」。
        if (_styleExplicit.isNotEmpty)
          _styleExKey: <String>[
            for (final k in LibEntryKind.values)
              if (_styleExplicit.contains(k.name)) k.name,
          ],
      });

  static Future<void> saveStyle() =>
      savePrefString(stylePrefsKey, encodeStyle());

  /// 容错读入：任何层级缺失/非法都回落默认，不阻断启动。
  ///
  /// 0.9.391：落盘格式由「层级 → 外观」的平铺 Map 改成
  /// `{style: {...}, pattern: {...}}`（要有图案）。旧格式还在盘上，必须能读：
  /// 顶层没有 `style` 键时整张表按旧格式解析（图案全默认）。
  static void applyStyleJson(Object? v) {
    entryStyle
      ..clear()
      ..addAll(kDefaultEntryStyle);
    _pattern
      ..clear()
      ..addAll(kDefaultEntryPattern);
    _styleExplicit.clear();
    _bump();
    if (v is! Map) return;
    // 0.9.398：`se` 只认字符串项；旧盘（无 `se`）下「偏离默认」的层级视为
    // 显式——它确实是用户调出来的。
    final se = v[_styleExKey];
    if (se is List) {
      for (final k in se) {
        if (k is String && LibEntryKind.values.any((e) => e.name == k)) {
          _styleExplicit.add(k);
        }
      }
    }
    final legacy = !v.containsKey('style');
    final stylePart = legacy ? v : v['style'];
    if (stylePart is Map) {
      for (final k in LibEntryKind.values) {
        entryStyle[k] =
            EntryStyle.fromJson(stylePart[k.name], kDefaultEntryStyle[k]!);
      }
    }
    final patternPart = v['pattern'];
    if (patternPart is Map) {
      for (final k in LibEntryKind.values) {
        _pattern[k] = patternFromWire(patternPart[k.name]) ??
            kDefaultEntryPattern[k]!;
      }
    }
    if (se is! List) {
      for (final k in LibEntryKind.values) {
        if (styleFor(k) != kDefaultEntryStyle[k] ||
            patternFor(k) != kDefaultEntryPattern[k]) {
          _styleExplicit.add(k.name);
        }
      }
    }
  }

  /// 线名 → 图案；未知/缺失返回 null（调用方决定回落）。
  static EntryPattern? patternFromWire(Object? raw) {
    if (raw is! String) return null;
    for (final p in EntryPattern.values) {
      if (p.name == raw) return p;
    }
    return null;
  }

  /// 单元库 → 所属顶级单元库 id。由 `UnitBadgeRegistry.setFrom` 填入，
  /// 只做数据查询，不在这里解析目录名。
  static final Map<String, String> topOfUnit = <String, String>{};

  /// 单元库 → **直接上级**单元库。分发链逐级上行要靠它（`topOfUnit` 只到根）。
  ///
  /// owner 2026-11-27：「上级结构生成的词条要分发给下级啊」——中间层单元库
  /// 设的色此前无处可传：查询方只能一下跳到媒体库根，中间那层被跳过。
  static final Map<String, String> parentOfUnit = <String, String>{};

  /// 用户在设置里为某个库选择的 emoji 后缀；id -> emoji（最多 8 个字符）。
  static final Map<String, String> emoji = <String, String>{};

  /// 词条 emoji 可选集合（设置页一键选择，也允许键盘输入其它 emoji）。
  static const List<String> emojiChoices = <String>[
    // 常用 / 标记
    '🔥', '⭐', '🌟', '✨', '💧', '💎', '🎯', '✅', '❗', '❓',
    // 媒体
    '🎬', '📷', '🎞️', '📺', '🎧', '🎵', '🎮', '🖼️',
    // 自然 / 动物
    '🌻', '🌙', '☀️', '🌈', '🍀', '🌊', '🌸', '🍁', '🐾', '🐱', '🐶', '🦋',
    // 物件 / 情绪
    '🎁', '🍭', '🍓', '☕', '🧿', '🪩', '🕯️', '🔮', '💡', '📌', '🧩', '🛡️',
    // 人物 / 手势
    '😀', '😎', '🥳', '😍', '🤍', '❤️', '💙', '💜', '👍', '👀', '🙌', '👑',
    // 其他常用
    '🦶', '🐻', '🦊', '🐼', '🍺', '🍷', '🧊', '🚀', '🏆', '🎨', '📚', '🗂️',
  ];

  /// [emojiChoices] 的唯一性不变式：选择器按列表顺序铺格子，重复项会让
  /// 同一图案相邻出现两次，用户点哪一格都「没反应」（其实已经选中了同样
  /// 的后缀）。0.9.336 之前 `🌟` 就是这样出现了两次（66 项 / 65 个唯一值）。
  ///
  /// 这里只提供判定，**不做静默去重**：悄悄丢掉重复项会让「又加了一个重复」
  /// 在界面上看不出来；契约测试直接拿它断言，重复即红。
  static bool get emojiChoicesAreUnique =>
      emojiChoices.toSet().length == emojiChoices.length;

  static int autoColorAt(int index) {
    if (palette.isEmpty) return 0xFF6B7280;
    final i = (index % palette.length + palette.length) % palette.length;
    return palette[i];
  }

  // 0.9.346：`colorFor(libId)` 已删。它是**第三个取色入口**，而且只挂在
  // 测试上（`lib/` 零调用）：真实渲染全部走 `colorForUnit` /
  // `basicColorFor` / `autoColorOf`。留着它的坏处不是“多一个函数”，而是
  // 它第一步就查 `custom`——即 0.9.265 从 `autoColorOf` 里特意删掉的
  // 「自动配色读到残留自定义色」那条路径。测试拿它当“自动色基准”时，
  // 只要 `custom` 里还有旧值，断言就会以旧值为准，看起来“自动色就是那个”。
  // 自动色现在只能用 `autoColorOf`（永读自定义表）。

  /// 单元库配色：同一单元库在主页（`node:rel`）与 LibMeta（`rel`）里 id
  /// 形式不同，这里统一归一，保证作者词条与基础库卡颜色一致。
  /// 自动配色：按注册顺序取色，顺序里没有就按 id 稳定散列——同一个库任何时候
  /// 都得到同一个色（不用随机，避免每次重建换个颜色）。
  ///
  /// **绝不读用户自定义表**。0.9.265 修：上一版末尾 `return colorFor(relOf(...))`，
  /// 而那个入口第一步就是查 `custom`，于是「来源=自动分配」仍可能返回残留
  /// 自定义色（实测 `basicSource=auto` + 单元库 `custom` 有值 → 直接返回旧色）。
  /// 自动色能等于自定义色时，「来源」这个选项就名存实亡：用户选了自动、看到
  /// 的还是自己以前挑的颜色，只会认为开关又没生效。
  static int autoColorOf(String unitId, {List<String> order = const []}) {
    for (final f in idFormsOf(unitId)) {
      final i = order.indexOf(f);
      if (i >= 0) return autoColorAt(i);
    }
    final rel = relOf(unitId);
    var h = 0;
    for (final u in rel.codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    return autoColorAt(h);
  }

  static int colorForUnit(String unitId, {List<String> order = const []}) {
    if (unitId.isEmpty) return gray;
    // 「secret」（无归属的库根词条）是固定灰，不参与自动配色：
    // 它有 topCustom 覆盖时用覆盖色，否则恒为 gray。
    // 单连接形态下它同时就是媒体库根（树根），所以仍要尊重用户在本行
    // 选的「自动分配」：否则设置页选了自动、颜色却停在灰色，看起来像
    // 来源开关没生效（与下级库同一套语义）。
    if (unitId == 'secret') {
      if (sourceFor(unitId) == BadgeColorSource.autoAssign) {
        return autoColorOf(unitId, order: order);
      }
      return topColorFor('secret') ?? gray;
    }
    // owner 2026-11-25：按「颜色来源」决定走哪条链，不再写死「先继承顶级」。
    // owner 2026-11-29：判定顺序与来源表一致——**先看本层设没设色**，再看
    // 来源表怎么说。此前先按 [sourceFor] 分支：中间层选过「自定义」、表里还
    // 留着旧值、后来又把来源切回「继承上级」时，表说继承、值池里却有它的色，
    // 于是这一层自己显示继承色、下级分发链（[basicColorFor] 的 [_upstreamOf]）
    // 却把它当分发源——同一条链两个说法。现在本层有值就以本层为准。
    // 0.9.398：本层有值就以本层为准——这条对**这一层与它的下级**必须是同一个
    // 答案。此前 `allowCustom` 只跳过第一趟、紧接着第二趟 `if (allowCustom)` 又查
    // 了一遍同一张色表：同一个库在卡片上显示本层色、在派生路径上显示上一层的色
    // ——两个值、都不报错。0.9.398 起口径收敛成「本层有值就以本层为准」，与
    // [hasOwnColor] / [_upstreamOf] 同源，`allowCustom` 参数因此**已删除**（它
    // 声明了却不再被读，留着只会让调用方以为调用它还能改变结果）。
    if (sourceFor(unitId) != BadgeColorSource.autoAssign) {
      final own = colorValueAt(unitId);
      if (own != null) return own;
    }
    final src = sourceFor(unitId);
    if (src == BadgeColorSource.autoAssign) {
      return autoColorOf(unitId, order: order);
    }
    // 本层色已在上面取过。[colorValueAt] 按归属只查一张表（[ownsTopTable]：
    // 媒体库根 → topCustom、其余 → custom），两张表不会串色。
    if (src == BadgeColorSource.fixedCustom) {
      // 声明了自定义但没有值（被清过）：回落到自动配色，不留一个空壳状态。
      return autoColorOf(unitId, order: order);
    }
    // owner 2026-11-27：「上级结构生成的词条要分发给下级啊」。
    //
    // 从**直接上级**开始逐级上行，第一个设过色的那层就是分发源。
    // 此前只有「末梢分发 / 否则直达媒体库根」两种走法，中间层单元库
    // （有下级、自己也设了色）的色谁都拿不到——下级跳过它直达根。
    //
    // 遍历本身只有 [_upstreamOf] 一处：emoji 后缀必须与颜色走同一条链
    // （见 [emojiFor]），两处各写一遍必然分叉。
    final srcUnit = _upstreamOf(unitId, hasColorAt);
    if (srcUnit.isNotEmpty) {
      final inherited = colorValueAt(srcUnit);
      if (inherited != null) return inherited;
    }
    // owner 2026-11-29：链上一个「设过色」的层都没有时，若媒体库根本身
    // 还在按自动配色上屏，它的那张卡片已经拿到了一个色块——下级沿链却
    // 各自自动配色，同一棵结构里媒体库卡片与它下面的词条是两个颜色。
    //
    // 取值必须调**同一个函数**（colorForUnit 自身）而不是抄一份自动配色，
    // 否则又多一套口径。媒体库显式选了「自动分配」表示「这一层不下发」，
    // 保持语义不变：那时仍返回本层自动色。
    final topId = lookupByLibId(topOfUnit, unitId);
    if (topId != null &&
        relOf(topId) != relOf(unitId) &&
        sourceFor(topId) != BadgeColorSource.autoAssign) {
      return colorForUnit(topId, order: order);
    }
    return autoColorOf(unitId, order: order);
  }

  /// 分发源：从 [startId] 向上逐级找第一个「该层这一项有值」的层。
  ///
  /// [hasValue] 判断该层这一项是否设过（颜色查 `custom`/`topCustom`，
  /// emoji 查 `emoji`）。来源显式选了「自动分配」的层不向下传——它表达的是
  /// 「这一层不要用上级的值」，对颜色和 emoji 是同一个意思。
  ///
  /// [includeStart] 为 true 时先看 [startId] 自己（基础库词条色要从它所属的
  /// 单元库本层开始找）；为 false 时从直接上级开始（单元库自身颜色在
  /// [colorForUnit] 里已经先查过了）。
  ///
  /// 颜色与 emoji **必须**共用这一处：此前 `emojiFor` 只看「本层 → 媒体库根」，
  /// 中间层设的后缀谁都拿不到，而它的颜色却能分发下去——同一句「上级分发给
  /// 下级」在两项配置上表现不同，用户按颜色的预期设 emoji 就会觉得没生效。
  static String _upstreamOf(String startId, bool Function(String id) hasValue,
      {bool includeStart = false}) {
    // 不包含起点时先把起点标成已访问：数据里出现环（父子互为上级）时，
    // 循环会绕回起点自己，那会把「本层已查过」的色当成继承值返回。
    final visited = <String>{if (!includeStart) relOf(startId)};
    var cursor = includeStart
        ? startId
        : (lookupByLibId(parentOfUnit, startId) ?? '');
    while (cursor.isNotEmpty) {
      if (!visited.add(relOf(cursor))) break;
      if (sourceFor(cursor) != BadgeColorSource.autoAssign && hasValue(cursor)) {
        return cursor;
      }
      cursor = lookupByLibId(parentOfUnit, cursor) ?? '';
    }
    final topId = lookupByLibId(topOfUnit, startId);
    if (topId != null &&
        relOf(topId) != relOf(startId) &&
        visited.add(relOf(topId)) &&
        sourceFor(topId) != BadgeColorSource.autoAssign &&
        hasValue(topId)) {
      return topId;
    }
    return '';
  }

  /// 0.9.359：`decorationFor(kind, argb)` 已删。
  ///
  /// 它把底纹与边框合成一个 `BoxDecoration`，而渲染层从 0.9.356 起就分两层
  /// 画（`fillDecorationFor` 进 `decoration`、`borderDecorationFor` 进
  /// `foregroundDecoration`）——原因写在 [borderDecorationFor] 里：边框不能
  /// 参与布局测量。合成版于是成了**第三个入口**：`lib/` 内零调用，只有六个
  /// 测试文件在读它。留着它的坏处不是「多一个函数」，而是测试对着一个
  /// 生产路径上不存在的组合体断言「边框在 decoration 里」——真正渲染出来的
  /// 词条根本没有那条边框，断言永远绿。
  ///
  /// 现在测试一律分别断言两层：边框看 [borderDecorationFor]（宽度/颜色/圆角），
  /// 底纹看 [fillDecorationFor]（浓度/圆角）。

  /// 词条底纹（**不含边框**）。
  ///
  /// 拆成两层的唯一理由（owner 2026-11-27）：
  /// > 「还有叫你不要动词条占用面积的大小，调粗边框占用不就变大了吗」
  ///
  /// `Container` 会把 `decoration` 的 `padding`（即 `Border.dimensions`）
  /// 加到内容内边距上——边框一旦画在 `decoration` 里，边框粗细就同时决定
  /// 词条占位面积：1.2 与 0.5 三档并排时宽度差 1.4dp，改成设置里的 3.0 会
  /// 让整排词条跟着变宽、换行位置漂移。边框必须画在不参与测量的层。
  static BoxDecoration fillDecorationFor(LibEntryKind kind, int argb) {
    final st = styleFor(kind);
    return BoxDecoration(
      color: colorFromArgb(argb).withValues(alpha: st.fillAlpha),
      borderRadius: BorderRadius.circular(kEntryRadius),
    );
  }

  /// 底纹图案的颜色：与底色同色系、按「底纹浓度」取反后的亮度差。
  ///
  /// 图案只是同色系微差（默认很淡），必须随 [fillAlpha] 一起算——把图案
  /// 画成固定白/黑会让深色词条上出现刺眼条纹；按底色亮度选白或黑再把不
  /// 透明度压到 8%，则在任何底色上都只是「略深一点的同色」。
  static int patternColorOn(int argb) {
    // foregroundArgbOn 给出该底色上文字应当用的黑/白；图案用它、但大幅
    // 降低不透明度：文字要清、图案只要可见。
    final base = foregroundArgbOn(argb);
    final c = colorFromArgb(base).withValues(alpha: 0.10);
    return argbOfColor(c);
  }

  /// 把图案画进词条**内部**、裁到同一圆角里。
  ///
  /// 用 `DecorationImage` 而不是再包一层 `ClipRRect + CustomPaint`：后者会
  /// 再插一个 widget 层，且裁剪/尺寸由外层决定，很容易在某个入口漏掉
  /// （此前三种词条各自画一遍，设置页预览与卡片上的图案对不上）。
  /// `DecorationImage` 是同一
  /// 个 `BoxDecoration` 的一部分——占位、圆角、尺寸统统不变。
  static DecorationImage? patternImageFor(LibEntryKind kind, int argb) {
    return _patternImage(patternFor(kind), argb);
  }

  static DecorationImage? _patternImage(EntryPattern p, int argb,
      {double fillAlpha = 0.90}) {
    if (p == EntryPattern.none) return null;
    // 底色必须画进图案块里（见 _EntryPatternImage.fill）：
    // BoxDecoration.image 会盖住同级的 color。
    final fillArgb =
        argbOfColor(colorFromArgb(argb).withValues(alpha: fillAlpha));
    return DecorationImage(
      image: _EntryPatternImage(p, patternColorOn(argb), fillArgb),
      fit: BoxFit.cover,
      // 图案块很小（8–10 逻辑像素一格），按格重复；不插值，边缘清爽。
      repeat: ImageRepeat.repeat,
    );
  }

  /// 设置页「底纹图案」选项的缩略预览底：复用词条真正用的图案块
  /// （同一个 `_EntryPatternImage`），只是把浓度压到 55%，让 22×22 的
  /// 小方块里既看得到底色也看得到纹理。
  ///
  /// 不另画一遍：第 135 批的教训就是设置页与卡片各画一套，最后对不上。
  static BoxDecoration patternSwatchDecoration(EntryPattern p) {
    const int argb = 0xFF8B5CF6;
    return BoxDecoration(
      color: colorFromArgb(argb).withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(4),
      image: _patternImage(p, argb, fillAlpha: 0.55),
    );
  }

  /// 把图案合成进底纹（颜色 + 圆角 + 图案三者同一个 decoration）。
  static BoxDecoration fillDecorationWithPatternFor(
          LibEntryKind kind, int argb) {
    final st = styleFor(kind);
    return BoxDecoration(
      color: colorFromArgb(argb).withValues(alpha: st.fillAlpha),
      borderRadius: BorderRadius.circular(kEntryRadius),
      image: patternImageFor(kind, argb),
    );
  }

  /// 按**具体库**取外观/图案的底纹（词条是按库渲染的，入口只这一个）。
  ///
  /// 颜色仍按库（上层算好传进来），这里只把「边框/底纹/图案」换成该库的
  /// 覆盖值——颜色链与外观链**不共用**一张表，否则「恢复本库颜色」会连
  /// 外观一起清掉。
  static BoxDecoration fillDecorationForLib(
      LibEntryKind kind, String libId, int argb,
      {EntryStyle? overrideStyle, EntryPattern? overridePattern}) {
    // override 仅供「本库外观」对话框的实时预览用：把正在拖动的候选值直接
    // 画出来，不走落盘表。真正上屏的词条永远不传 override（读 styleForId /
    // patternForId），所以两条路径不会出现「预览是 A、卡片是 B」。
    final st = overrideStyle ?? styleForId(kind, libId);
    final pat = overridePattern ?? patternForId(kind, libId);
    final img = _patternImage(pat, argb, fillAlpha: st.fillAlpha);
    // owner 2026-11-30：「底纹图案没有作用、没有预览」。
    //
    // 根因不是图案没画，是画法：BoxDecoration 同时给 color 与 image 时，
    // image 会先铺满整块、把 color 盖住；而图案块除线条外全透明，用户看到
    // 的就是「一片什么都没有」。图案块必须自带底色。
    return BoxDecoration(
      color: img == null
          ? colorFromArgb(argb).withValues(alpha: st.fillAlpha)
          : null,
      borderRadius: BorderRadius.circular(kEntryRadius),
      image: img,
    );
  }

  /// 按具体库取边框（前景层，不参与测量）。
  static BoxDecoration borderDecorationForLib(
      LibEntryKind kind, String libId,
      {EntryStyle? overrideStyle}) {
    final st = overrideStyle ?? styleForId(kind, libId);
    final base = Color(st.borderColor ??
        (kind == LibEntryKind.top ? 0xFFFFFFFF : 0xFF000000));
    return BoxDecoration(
      borderRadius: BorderRadius.circular(kEntryRadius),
      border: Border.all(
          color: base.withValues(alpha: st.borderAlpha), width: st.borderWidth),
    );
  }

  /// 词条边框（前景层，`Container.foregroundDecoration` 用）。
  ///
  /// 前景装饰不参与布局：同一个词条无论边框 0.5 还是 3.0，占位面积与
  /// 文字位置都不变，只有视觉描边变粗。
  static BoxDecoration borderDecorationFor(LibEntryKind kind) {
    final st = styleFor(kind);
    final base = Color(st.borderColor ??
        (kind == LibEntryKind.top ? 0xFFFFFFFF : 0xFF000000));
    return BoxDecoration(
      borderRadius: BorderRadius.circular(kEntryRadius),
      border: Border.all(
          color: base.withValues(alpha: st.borderAlpha), width: st.borderWidth),
    );
  }

  /// P1：单元库 id → 词条层级（顶级单元库 / 中间单元库 / 其它）。
  ///
  /// 判定只看 [topOfUnit] 这张结构表：一个单元库自己就是顶级单元库时，
  /// 表里会有 `unitId → unitId`；否则它是下级单元库。
  /// 该单元库自己就是「连接的库根」（顶级单元库）。
  ///
  /// 只有这一种情形下，本层自定义色存在 [topCustom] 而不是 [custom]：
  /// 顶级色的读写走的是另一张表。判定必须只有一处——[entryKindOfUnit]、
  /// [colorForUnit]、[setSource] 三处各写一遍之后，必有一处忘记 `rel` 归一，
  /// 于是「顶级切自动」清的是空的 `custom` 表，`topCustom` 里的旧色原样留着。
  static bool isTopSelf(String unitId) {
    if (unitId.isEmpty || unitId == 'secret') return false;
    // 「媒体库」= 连接的库根：`media:<server>`、rel 为空。这与
    // [UnitLibrary.isMediaRoot] / [colorForUnit] 开头那一跳是同一个判定。
    if (isMediaRootId(unitId)) return true;
    // 0.9.400：旧实现还认「表里的父就是自己」这一种，但真实结构里
    // [topOfUnitIds] 从 `root.children` 起走、写的是 `topOfUnit[子] = 库根`，
    // **库根（media:) 自己从来不登记**；条目 ID 是目录名，与 rel 也不是一个
    // 命名空间（`top == rel` / `relOf(top) == rel` 永不成立）。于是设置页
    // 「媒体库」那一行根本没被认成媒体库：
    //   · 设的色写进 `custom`，卡片顶级词条读 `topCustom` → 设了色不生效；
    //   · 「恢复自动」清的是空的 `topCustom` → 点了没反应。
    // 旧逻辑整段删除，不是叠加第二套——库根只有 [isMediaRootId] 一个答案。
    return false;
  }

  /// 生成资格：只有**末梢**单元库能生成自己的单元库词条（owner 2026-11-22/27：
  /// 「单元库词条还是最下级的单元库有生成资格，以前的规则不变」）。
  ///
  /// 判定只读结构表 [parentOfUnit]（「子 → 父」，只登记有上级的节点）：
  /// 在**值**里出现过 = 它是某个节点的父 = 有下级 → 不是末级。
  /// 键与值都按 `rel` 归一后比，`node:x` 与 `x` 是同一个库。
  ///
  /// 一个 id 既不在键也不在值里（结构未加载、未知 id）按末级处理——没有证据
  /// 说它有下级，不在这里凭空判它「没资格」。`secret` 是无归属兜底，不是末级；
  /// `media:<server>`（rel 为空）是连接的库根，也不是末级。
  static bool isLeafUnitFor(String unitId) {
    if (unitId == 'secret') return false;
    final rel = relOf(unitId);
    // 媒体库根（`media:<server>`）rel 为空，它是「连接的库根」、在下级之上。
    if (rel.isEmpty) return false;
    // 表的键是「子」、值是「父」，且只登记有上级的节点（媒体库根不是键）。
    // 判定要点是「我是不是别人的父」——看**值**。但只在结构里出现过的 id 才
    // 可判：既不是键也不是值 = 结构没加载 / 未知 id，那时不凭空判「没资格」。
    // 媒体库根虽然不是键，但它作为某些节点的父出现在值里，所以照样能判。
    var known = false;
    var hasChild = false;
    final key = relOf(unitId);
    bool hit(String id) => id.isNotEmpty && key.isNotEmpty && relOf(id) == key;


    for (final e in parentOfUnit.entries) {
      if (hit(e.key)) known = true;
      if (hit(e.value)) {
        known = true;
        hasChild = true;
      }
    }
    if (!known) return true;
    return !hasChild;
  }

  static LibEntryKind entryKindOfUnit(String unitId) {
    // owner 2026-11-26：删掉 `other` 后，没有归属的词条按「单元库」画——
    // 它本来就是库级词条，不该单独占一档用户无法理解的层级。
    if (unitId.isEmpty || unitId == 'secret') return LibEntryKind.unit;
    // 0.9.400：这里原有的「表里查不到 = 单元库」是对 [isTopSelf] 的第二次
    // 表态，而且与它相反——库根 `media:<server>` 在真实结构里**从不登记**
    // （[topOfUnitIds] 从 `root.children` 起走），于是库根在这里被判成单元库，
    // 哪怕 [isTopSelf] 已认它是媒体库。层级只问 [isTopSelf] 一处。
    return isTopSelf(unitId) ? LibEntryKind.top : LibEntryKind.unit;
  }

  /// 这一层「有没有设过颜色」——分发链上的唯一判定。
  ///
  /// 0.9.347：此前这句 `lookupByLibId(custom, id) != null ||
  /// topColorFor(id) != null` 在 `colorForUnit`、`basicColorFor`、
  /// `inheritedColorFrom`、`inheritedColorFromBasic` 里各抄了一遍（四份逐字
  /// 相同），emoji 那一条又在 `emojiFor` 里写成另一种形态。四份里只要有一份
  /// 漏掉 `topCustom`，「顶级设的色能不能被下级拿到」就随调用路径不同而不同
  /// ——设置页说继承了、卡片上没有，两边都不报错。
  ///
  /// 现在分发链（[_upstreamOf]）的 `hasValue` 只允许传这三个判定函数。
  static bool hasColorAt(String id) => colorValueAt(id) != null;

  /// 单元库 / 媒体库根这一层「设过的颜色值」；没设过返回 null。
  ///
  /// 普通单元库存在 [custom]、媒体库根存在 [topCustom]。这个「两张表依次查」
  /// 的表达式此前在 `colorForUnit`（本层 / 继承）、`basicColorFor`、
  /// `hasOwnColor`、`inheritedColorFrom*` 里共写了五遍；任何一遍漏掉
  /// `topCustom`，就会出现「媒体库设的色在某些路径上能用、另一些路径上是空」
  /// ——两边都不报错。现在取值和判有值都只走这里。
  ///
  /// 0.9.403：`?? topColorFor(id)` 这一跳**没有限定 id 是媒体库根**，于是
  /// 基础库词条的 id 也会被拿去查 `topCustom`。基础库节点 id 形如
  /// `node:基础库rel`，而 [lookupByLibId] 的等价键集合里就有 `node:<rel>`
  /// ——一旦某个媒体库根的名字与某个基础库的 rel 撞上（同名目录很常见），
  /// 基础库词条就会显示**别的媒体库根**的颜色，而且 `hasColorAt` 也据此
  /// 认为它「自己设过色」，把整条继承链在那一层截断。
  ///
  /// 两张表各有归属：[topCustom] **只认媒体库根**（[ownsTopTable]），其余
  /// id 只查 [custom]。
  static int? colorValueAt(String id) {
    if (id.isEmpty) return null;
    final own = lookupByLibId(custom, id);
    if (own != null) return own;
    // 只有媒体库根才回落到另一张表；基础库 id（`node:<rel>`、与某个媒体库根
    // 同名）落到这里必须拿 null，不能把媒体库的颜色当成自己的。
    return ownsTopTable(id) ? topColorFor(id) : null;
  }

  /// 这个 id 的颜色归属哪张表：媒体库根 → [topCustom]，其余 → [custom]；
  /// 是媒体库根时返回它在 `topCustom` 里的键（即归一后的媒体库根 id），
  /// 否则返回空串。
  ///
  /// 判定只有**一处**：[isMediaRootId]（`media:` 前缀，与 [isTopSelf] 同源）。
  /// 此前这里还允许「结构表 `topOfUnit[id] == id`」也算媒体库根，那是给
  /// 早期裸 rel 形态的媒体库根开的后门——它在非 `media:` 命名的库里会把
  /// 普通单元库也判成媒体库根，媒体库自己设的色反而读不到（两条边都不报错）。
  ///
  /// 读（[colorValueAt]）与写（[setTopColor] / [setColor]）都只问这一处；
  /// 两边各判一次时，基础库 rel 与某个媒体库根重名就会「写进 custom、
  /// 读的时候被 topCustom 抢先」——那正是 0.9.403 修掉的缺陷：
  /// 基础库节点 id `node:<基础库rel>` 落在 [lookupByLibId] 的等价键集合里，
  /// 一旦与某个媒体库根同名，基础库词条会显示别的媒体库的颜色。
  static String mediaRootKeyOf(String id) {
    if (id.isEmpty) return '';
    // [relOf] 剥掉 `node:` 前缀（媒体库根条目 id 是 `node:media:<连接>`），
    // 与 [idFormsOf] 的归一规则同源。
    final rel = relOf(id);
    if (isMediaRootId(rel)) return rel;
    // 单连接形态的媒体库就是树根本身，id 恒为 `secret`（`buildUnitTree`
    // 的 `topId`），它不带 `media:` 前缀。此前这里不认它，而
    // [colorForUnit] 对 `secret` 只读 [topCustom]——设置页给媒体库那行
    // 选色时 [setTopColor] 认为「不是媒体库根」直接返回，色一个字节都没写，
    // 表现就是「词条配色不生效」。读写两端必须认同一个键。
    if (rel == 'secret') return rel;
    // 结构表把媒体库根登记成 `topOfUnit[root] = root`（[topOfUnitIds]）。
    // 早期库根 id 不含 `media:` 前缀（裸 rel），这条为它们保留；它要求
    // 「自己的上级是自己」，普通单元库（上级是上级）不会命中。
    final top = lookupByLibId(topOfUnit, id);
    if (top == null || relOf(top) != rel) return '';
    return rel;
  }

  /// 这个 id 的颜色是否归 [topCustom] 那一行。
  static bool ownsTopTable(String id) => mediaRootKeyOf(id).isNotEmpty;

  /// 这一层「有没有设过 emoji 后缀」（只看本层，不含继承）。
  static bool hasEmojiAt(String id) =>
      id.isNotEmpty && (lookupByLibId(emoji, id) ?? '').isNotEmpty;

  /// 设置页「媒体库」那一行该用哪一级的词条层级 —— **唯一判定**。
  ///
  /// owner 2026-11-22：「新增顶级单元库词条……基础库词条改为也可自定义颜色」。
  /// 0.9.400：设置页此前对每个分组**无条件**传 `LibEntryKind.top`，于是同一张
  /// 表里基础库行（`_basicTile`）也按媒体库外观渲染——颜色、后缀都对，唯独
  /// 词条长得比它所属的媒体库还重（边框更粗、底纹更实）。「基础库词条可自定义」
  /// 在界面上只落实了一半：值能改，视觉上它不是基础库词条。
  ///
  /// 判定与 [entryKindOfUnit] 同源：这一行是不是它自己的媒体库根
  /// （结构表里 `id → id`）就是媒体库词条，否则是单元库词条；基础库行由
  /// 调用方传 `basic: true`。结构没加载时按「不是根」处理——那正是
  /// [isTopSelf] 的答案，不在这里另写一套猜测。
  /// 设置页某一行该按哪种词条画。
  ///
  /// [isTop]：调用方**从结构上确知**这一行就是媒体库（分组头即媒体库本体）。
  ///
  /// 为什么需要它：单连接时树根 id 是 `secret`，[isTopSelf] 只认 `media:`
  /// 前缀，认不出来 → 媒体库那一行被画成单元库（owner 2026-12-03 反复指出的
  /// 「把单元库当媒体库」的另一面）。把结构事实作为参数传进来，判定仍然
  /// **只有这一个函数**，调用点不许多写第二条 if。
  static LibEntryKind settingsRowKind(String id,
      {bool basic = false, bool isTop = false}) {
    if (basic) return LibEntryKind.basic;
    if (isTop) return LibEntryKind.top;
    return isTopSelf(id) ? LibEntryKind.top : LibEntryKind.unit;
  }

  /// 顶级单元库自定义色；没设过返回 null（调用方继续走自动配色/继承链）。
  static int? topColorFor(String topId) {
    if (topId.isEmpty) return null;
    return lookupByLibId(topCustom, topId);
  }

  /// 基础库词条色：自己的自定义色优先，其次继承所属上级单元库 →
  /// 顶级单元库色，最后才是自动配色（顺序不可倒置：越具体越优先）。
  static int basicColorFor(String basicId, String unitId,
      {List<String> order = const []}) {
    final src = sourceForBasic(basicId);
    if (src == BadgeColorSource.autoAssign && basicId.isNotEmpty) {
      return autoColorOf(basicId, order: order);
    }
    if (basicId.isNotEmpty) {
      final c = basicColorAt(basicId);
      if (c != null) return c;
    }
    if (src == BadgeColorSource.fixedCustom) {
      return autoColorOf(basicId.isEmpty ? unitId : basicId, order: order);
    }
    // owner 2026-11-27：分发链要**逐级上行**，不能一下跳到媒体库根。
    //
    // 旧实现只有「末梢单元库才分发，否则直接取媒体库根色」。中间层单元库
    // （有下级、自己也设了色）的色因此谁都拿不到：下级跳过它、直达根。
    // 现在从「所属单元库本层」开始一级级往上找，第一个设过自定义色的
    // 就是分发源；与 [colorForUnit] / [emojiFor] 同一个 [_upstreamOf]。
    //
    // 此前这里另写了一份循环且**不看颜色来源**：中间层选了「自动分配」、
    // 表里却还留着旧色的情况下，它的颜色照样传给下级基础库，而它自己的
    // 词条已经显示自动色——同一层两个说法。
    final srcUnit = _upstreamOf(unitId, hasColorAt, includeStart: true);
    if (srcUnit.isNotEmpty) {
      final hit = colorValueAt(srcUnit);
      if (hit != null) return hit;
    }
    // 同 [colorForUnit]：全部没设色时，基础库词条与所属单元库卡片取同一色。
    final up = colorForUnit(unitId, order: order);
    final topId = lookupByLibId(topOfUnit, unitId);
    if (topId != null &&
        relOf(topId) != relOf(unitId) &&
        sourceFor(topId) != BadgeColorSource.autoAssign) {
      return colorForUnit(topId, order: order);
    }
    return up;
  }

  /// 本层是否真有「生效中的」自定义色。
  ///
  /// 判定必须同时看来源：来源是自动分配时，表里即便还留着旧自定义色
  /// （手工改过的配置）也不生效，界面不能报「自定义」。
  /// 顶级单元库的颜色存在另一张表（[topCustom]），这里一并收口，
  /// 调用方不要再各写 `topColorFor(...) ?? ...` / `customColorFor(...)`。
  static bool hasOwnColor(String unitId) {
    if (unitId.isEmpty) return false;
    if (sourceFor(unitId) == BadgeColorSource.autoAssign) return false;
    // 与 [colorForUnit] 同一条读法：两张表都查，不依赖 [topOfUnit] 是否
    // 已由注册表填好（冷启动阶段结构表还是空的）。
    return hasColorAt(unitId);
  }

  /// 基础库是否真有生效中的自定义色（来源=自动时不算）。
  static bool hasOwnBasicColor(String basicId) {
    if (basicId.isEmpty) return false;
    if (sourceForBasic(basicId) == BadgeColorSource.autoAssign) return false;
    return basicColorAt(basicId) != null;
  }

  /// 基础库本层**设过的**颜色；没设过返回 null。
  ///
  /// 0.9.350：写端（[setBasicColor] / [setSource]）一直用 [removeByLibId]
  /// 清掉 `<id>` 与 `node:<id>` 两种等价键，读端却写成 `basicCustom[basicId]`
  /// 只认原样那一个键。只要有调用方传过带前缀的 id（单元库树里的
  /// `LibNode.id` 就是 `node:<rel>` 形态），就会出现
  /// 「同一个基础库：设置页显示自定义、卡片上是自动色」——两边都不报错。
  ///
  /// 现在读只有这一处，且与写端共用 [lookupByLibId]。
  static int? basicColorAt(String basicId) =>
      basicId.isEmpty ? null : lookupByLibId(basicCustom, basicId);

  /// 本层此刻是否从**上级**继承到颜色（没有本层色，且逐级上行有可继承色）。
  ///
  /// 判定必须走同一条分发链（[_upstreamOf]）：owner 2026-11-27 之后，颜色
  /// 可以由**中间层**单元库分发，不再是「只有媒体库根一层」。旧实现只查
  /// `topOfUnit` 那一跳，于是「基础库的色其实是从中间层单元库拿的」在设置页
  /// 显示成「没有继承」——而卡片上明明是那个中间层的色。
  static bool inheritsTopColor(String unitId, {List<String> order = const []}) {
    if (unitId.isEmpty || unitId == 'secret') return false;
    if (hasOwnColor(unitId)) return false;
    return inheritedColorFrom(unitId).isNotEmpty;
  }

  /// 本层实际从哪一层继承了颜色；没有（或本层自己就有色）返回空串。
  ///
  /// 唯一实现是 [_upstreamOf]——颜色、后缀、基础库颜色三处共用，设置页只读
  /// 这个结果，不再自己写「查 topOfUnit 再看 topCustom」的短链。
  ///
  /// `hasValue` 一律走 [hasColorAt]（0.9.347）：这句判定此前在这个文件里
  /// 有四份拷贝，任何一份漏掉 `topCustom` 都会让「顶级色能否分发」随调用
  /// 路径而变。
  static String inheritedColorFrom(String unitId) {
    if (unitId.isEmpty || unitId == 'secret') return '';
    if (hasOwnColor(unitId)) return '';
    if (sourceFor(unitId) == BadgeColorSource.autoAssign) return '';
    return _upstreamOf(unitId, hasColorAt);
  }

  /// 基础库实际从哪一层继承了颜色（从所属单元库本层开始逐级上行）。
  static String inheritedColorFromBasic(String basicId, String unitId) {
    if (hasOwnBasicColor(basicId)) return '';
    if (sourceForBasic(basicId) == BadgeColorSource.autoAssign) return '';
    if (unitId.isEmpty || unitId == 'secret') return '';
    return _upstreamOf(unitId, hasColorAt, includeStart: true);
  }

  /// 设置页「来源」文案的**唯一**出口。
  ///
  /// 三处各写一遍 switch 之后必然分叉：基础库那行写成
  /// `own ? '自定义' : '继承'`，于是「来源=自动分配」被显示成「继承」，
  /// 用户改完看到文案没变，会以为开关没生效。
  /// [hasOwn] 本层真有自定义色；[inherits] 本层当前从上级继承到了色；
  /// [sourceName] 实际分发源的名字（媒体库名 / 单元库名）。
  ///
  /// 「继承上级」不告诉用户跟谁一样——同一个设置页上并列着媒体库、若干个
  /// 单元库与基础库，光说「继承」用户无法判断该去改哪一层。带上来源名
  /// 才能回答「我现在的色是从哪里来的」。
  /// 颜色来源的**短名**（片段按钮与列表摘要共用一份）。
  ///
  /// 0.9.359：设置页的 `SegmentedButton` 自己写了一遍
  /// `'继承上级' / '自动分配' / '自定义'`，[sourceLabelOf] 里又写一遍
  /// （还多一个「声明自定义但色被清掉 → 自动分配」的分支）。两处只要有一处
  /// 改动，用户在片段上看到的和列表里读到的那行就会是两个词。
  ///
  /// [fixedCustom] 在这里是「自定义」；「声明了自定义但没有值」那种状态由
  /// [sourceLabelOf] 负责显示成自动——那是**生效结果**，不是来源的名字。
  static String sourceShortLabel(BadgeColorSource src) => switch (src) {
        BadgeColorSource.inheritTop => '继承上级',
        BadgeColorSource.autoAssign => '自动分配',
        BadgeColorSource.fixedCustom => '自定义',
      };

  static String sourceLabelOf(BadgeColorSource src,
      {required bool hasOwn, required bool inherits, String sourceName = ''}) {
    if (hasOwn) return sourceShortLabel(BadgeColorSource.fixedCustom);
    switch (src) {
      case BadgeColorSource.autoAssign:
        return sourceShortLabel(BadgeColorSource.autoAssign);
      case BadgeColorSource.fixedCustom:
        // 声明了自定义、但色被清掉：此时真实生效的是自动配色。
        return sourceShortLabel(BadgeColorSource.autoAssign);
      case BadgeColorSource.inheritTop:
        // 继承源可能是媒体库根，也可能是更近的一层单元库（逐级分发），
        // 所以文案用「上级」而不是「顶级」——「顶级单元库」按 PROJECT_RULES
        // 只能在设计结构设置页内部使用，界面上叫「媒体库」。
        final n = sourceName.trim();
        return n.isEmpty ? '继承上级' : '继承 $n';
    }
  }

  /// 设置/清除基础库词条色。
  static Future<void> setBasicColor(String basicId, int? argb) async {
    if (basicId.isEmpty) return;
    if (basicColorAt(basicId) == argb) return;
    // 清除必须清掉全部等价键（`b` / `node:b`）。
    //
    // 旧写法只 `remove(basicId)`：传进来的 id 若带 `node:` 前缀
    // （单元库树里 `LibNode.id` 就是这种形态），带前缀那条键原样留着，
    // 于是点「恢复自动」后 [basicColorAt] 仍读得到旧色——按钮点了没反应，
    // 而表里已经没有任何界面能改到它。写端与读端、清端现在共用
    // [lookupByLibId] / [removeByLibId] 这一对。
    removeByLibId(basicCustom, basicId);
    if (argb != null) basicCustom[basicId] = argb;
    _bump();
    await saveBasic();
  }

  static String encodeBasic({Map<String, int>? source}) {
    final src = source ?? basicCustom;
    return jsonEncode({
      for (final e in src.entries) e.key: colorToHex(colorFromArgb(e.value)),
    });
  }

  static Future<void> saveBasic() =>
      savePrefString(basicPrefsKey, encodeBasic());

  /// 设置/清除顶级单元库颜色。清空即撤销该顶级单元库的向下继承。
  static Future<void> setTopColor(String topId, int? argb) async {
    if (topId.isEmpty) return;
    if (topColorFor(topId) == argb) return;
    removeByLibId(topCustom, topId);
    if (argb != null) {
      // 写端只认自己的表，键取 [mediaRootKeyOf]（与读端同一个归一口）。
      // 传入非媒体库根的 id（设置页曾这么传过）时写进 [custom]，
      // 免得读端按归属判据读不到、界面「设了色不生效」。
      final root = mediaRootKeyOf(topId);
      if (root.isEmpty) {
        // 历史调用方会传非媒体库根的 id；它不是「媒体库根」，就没有
        // 顶级色可言——不写进另一张表（写进去只会被 [colorValueAt] 当成
        // 这一层自己的颜色，界面上却显示在媒体库那一行）。
        return;
      }
      topCustom[root] = argb;
    }
    _bump();
    await saveTop();
  }

  static String encodeTop({Map<String, int>? source}) {
    final src = source ?? topCustom;
    return jsonEncode({
      for (final e in src.entries) e.key: colorToHex(colorFromArgb(e.value)),
    });
  }

  static Future<void> saveTop() => savePrefString(topPrefsKey, encodeTop());

  /// 根据底色亮度选择黑/白文字，保证对比度。
  /// 实现只在 [foregroundArgbOn] 一处（角标与本处必须同色）。
  static int textColorOn(int argb) => foregroundArgbOn(argb);

  /// 位置词条统一去掉文件夹名前面的序号：
  /// `(1) 名称` / `（1）名称` / `[1] 名称` / `01. 名称` / `01、名称` → `名称`。
  /// 目录名里的序号只是排序用，不应出现在作者/作品词条上。
  static String stripIndex(String name) {
    if (!AppSettings.stripLibIndex) return name.trim();
    final s = name.trim();
    if (s.isEmpty) return s;
    final out = stripIndexPrefix(s);
    return out.isEmpty ? s : out;
  }

  /// 卡片上最多展示 [max] 个库词条，多余的折叠为「+N」。
  static List<String> labels(List<String> libIds,
      {int max = 2, Map<String, String> names = const {}}) {
    final seen = <String>{};
    final ids = <String>[];
    for (final id in libIds) {
      if (id.isEmpty || !seen.add(id)) continue;
      ids.add(id);
    }
    final out = <String>[];
    for (var i = 0; i < ids.length && i < max; i++) {
      // 名字为空回落 id 的规则只有 `labelOrId` 一处：这里旧写法是裸
      // `name.isEmpty`，与服务端下发纯空格名字时的其他入口不一致。
      out.add(stripIndex(labelOrId(ids[i], names[ids[i]])));
    }
    if (ids.length > max) out.add('+${ids.length - max}');
    return out;
  }

  static Map<String, int> parse(String? raw) {
    final m = <String, int>{};
    // 读盘判定只有 `decodePrefJson` 一处；本函数只判结构（必须是对象）。
    final j = decodePrefJson(raw);
    if (j is Map) {
      for (final e in j.entries) {
        final n = argbFromJson(e.value);
        if (n != null) m['${e.key}'] = n;
      }
    }
    return m;
  }

  /// 单元库的 emoji 后缀：id 形式在主页（`node:rel`）与 LibMeta（`rel`）
  /// 之间不一致，两种形式都查；顶级 SECRET / 空 id 不显示。
  /// 词条 emoji 后缀（**含向下分发**）。
  ///
  /// owner 2026-11-26：「媒体库和基础库词条还没有分发」。
  ///
  /// 实测（探针跑过）：顶级设 `🔥` 后，下级单元库/基础库拿到的都是空串——
  /// 颜色有继承链，emoji 没有。同一层级的两项配置只有一半会分发，用户按
  /// 颜色的行为预期去设 emoji，就会觉得「设了没反应」。
  ///
  /// 口径与颜色**完全同一条链**（[_upstreamOf]）：
  ///  1. 本层设过 → 用自己的；
  ///  2. 本层来源是「自动分配」→ 不继承（用户显式要求不要上级的）；
  ///  3. 否则从直接上级逐级上行，第一个设过后缀的层就是分发源，
  ///     一路没有才退到媒体库根。
  ///
  /// 此前这里只查「本层 → 媒体库根」，中间层单元库设的后缀在此处是死值：
  /// 层级跳过一次，就与它的颜色分发行为相反。
  ///
  /// `secret`（无归属兜底）不参与继承：它不在任何媒体库下面。
  static String emojiFor(String unitId) {
    if (unitId.isEmpty || unitId == 'secret') return '';
    final own = lookupByLibId(emoji, unitId);
    if (own != null && own.isNotEmpty) return own;
    // 显式选了「自动分配」：不继承上级，避免与颜色语义分叉。
    if (sourceFor(unitId) == BadgeColorSource.autoAssign) return '';
    final src = _upstreamOf(unitId, hasEmojiAt);
    if (src.isEmpty) return '';
    return lookupByLibId(emoji, src) ?? '';
  }

  /// 基础库词条的后缀：本库设过用自己的，否则与所属单元库走同一条上行链。
  ///
  /// 两个调用点此前各写一份：基础库卡片把后缀拼进文字、再把 chip 的
  /// `unitId` 置空；作者卡那排基础库词条却把 `unitId` 设成基础库 id，
  /// 于是「基础库自己设过后缀」只在后者出现，前者永远丢掉。
  ///
  /// 0.9.410：本库来源是「自动分配」时**不继承**上级后缀——与
  /// [basicColorFor] 的第一条判定逐字对齐（那里 `src == autoAssign` 时
  /// 直接返回自动色，不回落到继承链）。此前这里没有这一步：基础库在设置页
  /// 选了「自动分配」，颜色立刻变成独立自动色，后缀却仍带着所属单元库继承
  /// 来的那个——同一张词条上两种分发口径，「选了自动分配」只对了一半。
  /// 这也正是 [emojiFor] 自己在单元库层要遵守的第 2 条，只是基础库这一档
  /// 此前漏了。
  static String basicEmojiFor(String basicId, String unitId) {
    if (basicId.isNotEmpty) {
      final own = lookupByLibId(emoji, basicId);
      if (own != null && own.isNotEmpty) return own;
      if (sourceForBasic(basicId) == BadgeColorSource.autoAssign) return '';
    }
    return emojiFor(unitId);
  }

  /// 本层**自己设过**的后缀（不含继承）。设置页的「已自定义 N 项」用它：
  /// [emojiFor] 会回传继承来的后缀，拿它数「设过什么」会把整棵子树算成
  /// 自定义项，group 摘要变成永远一堆数字。
  static String ownEmoji(String id) => lookupByLibId(emoji, id) ?? '';

  /// 词条样式弹窗里 emoji 输入框的初值：**只取本层设置**。
  ///
  /// 0.9.347 修的真缺陷：那个输入框此前用 [emojiFor]（含继承）初始化。于是
  /// 打开一个「本层没设、从上级继承到 🔥」的单元库，只想改个颜色、直接点
  /// 保存，就把继承来的 🔥 原样写进了本层——从此上级换后缀它不再跟。
  /// 用户什么都没做，继承关系却断了，而且界面上看不出任何变化。
  ///
  /// 与 [ownEmoji] 的区别只是语义命名：写路径读它就必须是本层值，
  /// 这样「谁允许返回继承值」在调用点一眼可辨。
  static String emojiForEdit(String id) => ownEmoji(id);

  /// 词条展示文字：去序号后的名称 + 该库 emoji 后缀。
  static String labelWithEmoji(String label, String unitId) {
    if (label.isEmpty || label.startsWith('+')) return label;
    final e = emojiFor(unitId);
    return e.isEmpty ? label : '$label$e';
  }

  /// 清洗用户输入的 emoji 后缀：去空白/控制字符，最多 8 个 UTF-16 单元。
  static String sanitizeEmoji(String raw) {
    final s = raw.replaceAll(RegExp(r'\s'), '');
    final buf = StringBuffer();
    var units = 0;
    for (final r in s.runes) {
      final w = r > 0xFFFF ? 2 : 1;
      if (units + w > 8) break;
      buf.writeCharCode(r);
      units += w;
    }
    return buf.toString();
  }

  static Map<String, String> parseEmoji(String? raw) {
    final m = <String, String>{};
    // 0.9.398：显式标记表是同一个键 [`_emojiExKey`] 下的数组，与值表同盘。旧盘是纯值表
    // （顶层没有这个键），这时**出现过的 id 即视为显式**——用户当初写下过
    // 后缀，只是那时还没有「显式」这个概念。
    _emojiExplicit.clear();
    final j = decodePrefJson(raw);
    if (j is Map) {
      final ex = j[_emojiExKey];
      for (final e in j.entries) {
        final key = '${e.key}';
        if (key == _emojiExKey) continue;
        final v = e.value;
        if (v is String) {
          final s = sanitizeEmoji(v);
          if (s.isNotEmpty) {
            m[key] = s;
            if (ex is! List) _emojiExplicit.add(relOf(key));
          }
        }
      }
      if (ex is List) {
        for (final x in ex) {
          if (x is String && x.trim().isNotEmpty) _emojiExplicit.add(relOf(x));
        }
      }
    }
    return m;
  }

  static String encodeEmoji({Map<String, String>? source}) {
    final src = source ?? emoji;
    return jsonEncode(<String, dynamic>{
      for (final e in src.entries) e.key: e.value,
      // 只写标记，不写「有哪些 id」——读端按值表本身校验。
      if (_emojiExplicit.isNotEmpty)
        _emojiExKey: <String>[
          for (final e in src.entries)
            if (_emojiExplicit.contains(relOf(e.key))) relOf(e.key),
        ],
    });
  }

  static String encode({Map<String, int>? source}) {
    final src = source ?? custom;
    return jsonEncode({
      for (final e in src.entries) e.key: colorToHex(colorFromArgb(e.value)),
    });
  }

  static Future<void> load() async {
    try {
      // 读盘本身也只走 `prefs_json`：这里不再自己拿 sp 逐个 `getString`。
      // 七个键里四个是 JSON 表（走 [decodePrefJson]），三个是同一条「读出来
      // → 解析」的链路，用 [readPrefString] 取原文即可。
      custom
        ..clear()
        ..addAll(parse(await readPrefString(prefsKey)));
      topCustom
        ..clear()
        ..addAll(parse(await readPrefString(topPrefsKey)));
      basicCustom
        ..clear()
        ..addAll(parse(await readPrefString(basicPrefsKey)));
      // 四张「字符串 → 表」的读盘判定都走 `decodePrefJson` 一处；
      // 这里只判「是不是对象」这个结构差异。

      applySourceJson(decodePrefJson(await readPrefString(colorSourcePrefsKey)));
      applySourceJson(decodePrefJson(await readPrefString(basicSourcePrefsKey)),
          basic: true);
      emoji
        ..clear()
        ..addAll(parseEmoji(await readPrefString(emojiPrefsKey)));
      // P1：三层级外观（边框粗细/透明度 + 底纹浓度）。
      // `applyStyleJson` 自己判 `is! Map`（含 null），不需要这里再包一层 try：
      // 坏 JSON 已经在 `decodePrefJson` 里变成 null，不会抛。
      applyStyleJson(decodePrefJson(await readPrefString(stylePrefsKey)));
      // P1：按库的外观/图案覆盖。与层级模板分两个键，坏数据只清这一张。
      _applyRowStyleJson(decodePrefJson(await readPrefString(rowStylePrefsKey)));
    } catch (_) {}
    // 0.9.390：六个 `_apply*` / 直接覆写里，只有外观 `applyStyleJson` 不通知。
    // 于是任何一处**单独** `await LibraryBadge.load()`（作者总览、另一页
    // initState）只要没同时改 emoji，就一次都不通知：已渲染词条停在旧值。
    // 与角标 `applyJson` 末尾那次 `_bump()` 对称——放在**填完**之后。
    _bump();
  }

  static Future<void> save() => savePrefString(prefsKey, encode());

  /// 单元库自定义颜色的当前值（`rel` / `node:rel` 两种形式都认）。
  /// 设置页用它判断「自动 / 自定义」，避免只删一种 id 后仍显示自定义色。
  /// 单元库 / 媒体库根这一层**自己设过**的色（不含继承），没设过返回 null。
  ///
  /// 0.9.403：与 [colorValueAt] 同一个归属判据——媒体库根的色在 [topCustom]，
  /// 其余在 [custom]。此前这里只查 [custom]，而设置页判「是不是自定义」用的
  /// 是 [hasOwnColor]（走 [colorValueAt]）：「设过 → 再设同一个值」不会在
  /// `setColor` 里被提前 return，于是点一次就白涨一次 [revision]（全屏重建）。
  /// 写入路径（[setColor]）也必须跟着归属走，否则设出来的色读不到。
  static int? customColorFor(String unitId) {
    if (unitId.isEmpty) return null;
    return colorValueAt(unitId);
  }

  /// 设置或清除单元库自定义颜色。
  /// 清除时把同一单元库的 `rel` / `node:rel` 两种键一起删掉。
  static Future<void> setColor(String libId, int? argb) async {
    if (libId.isEmpty) return;
    if (customColorFor(libId) == argb) return;
    removeByLibId(custom, libId);
    // 媒体库根的色归 [topCustom]（与 [colorValueAt] 同一归属），其余写 [custom]；
    // 两张表都清一次，切来源时不留残留（[removeByLibId] 是空操作安全的）。
    final root = mediaRootKeyOf(libId);
    if (root.isNotEmpty) removeByLibId(topCustom, root);
    if (argb != null) {
      if (root.isNotEmpty) {
        topCustom[root] = argb;
      } else {
        custom[libId] = argb;
      }
    }
    _bump();
    await save();
  }

  static Future<void> saveEmoji() =>
      savePrefString(emojiPrefsKey, encodeEmoji());

  /// 设置或清除单元库 emoji 后缀；同一单元库的 `rel` / `node:rel` 形式
  /// 一起清掉，避免两种 id 各留一份导致显示不一致。
  ///
  /// 去重比较用的是 [ownEmoji]（本层设置）而不是 [emojiFor]（含继承）。
  /// 旧写法比 `emojiFor`：本层没有自设后缀、刚好与上级继承来的那个相同时，
  /// 写入被当成「没变」直接 return——用户在本层显式选了一个后缀，表里却没有
  /// 这一条，之后上级改了后缀，这一层会跟着变。用户看到的是「我在这里设的
  /// 后缀自己没了」。
  static Future<void> setEmoji(String unitId, String? value) async {
    if (unitId.isEmpty) return;
    final v = sanitizeEmoji(value ?? '');
    // 0.9.398：值没变也分两种情形——此前从没显式选过，这一按就是「选了它」
    // （哪怕选的是「无后缀」）；已经显式且值没变，才是真的空操作。
    // 不这么分，用户在本层选了「无后缀」等于把这一条删掉，与「从未设过」
    // 同形，`emojiFor` 又把上级后缀继承回来——「我清掉的后缀自己回来了」。
    final rel = relOf(unitId);
    final wasExplicit = _emojiExplicit.contains(rel);
    if (ownEmoji(unitId) == v) {
      if (wasExplicit) return;
      _emojiExplicit.add(rel);
      _bump();
      await saveEmoji();
      return;
    }
    removeByLibId(emoji, unitId);
    if (v.isNotEmpty) {
      emoji[unitId] = v;
      _emojiExplicit.add(rel);
    }
    _bump();
    await saveEmoji();
  }

  /// 这一层「有没有显式选过后缀」——含「显式选了无后缀」。设置页计数只问这里。
  static bool isEmojiExplicit(String id) =>
      id.isNotEmpty && _emojiExplicit.contains(relOf(id));

  /// 撤销「显式」标记但保留值（「恢复默认」用）。二次调用是空操作。
  static Future<void> clearEmojiExplicit(String id) async {
    if (id.isEmpty) return;
    if (!_emojiExplicit.remove(relOf(id))) return;
    _bump();
    await saveEmoji();
  }
}

// 库词条：作者卡片左上角的小标签，颜色按库自动分配（设置里可改）
class LibBadgeChip extends StatelessWidget {
  final String label;
  final int color;

  /// 单元库 id（`rel` 或 `node:rel`）；给出时追加该库 emoji 后缀。
  final String unitId;

  /// P1：词条层级。三种层级共用同一形状/内边距/字号，只改边框与底纹。
  final LibEntryKind kind;

  /// 已算好的 emoji 后缀；null 表示按 [unitId] 走 [LibraryBadge.emojiFor]。
  final String? emoji;

  /// 预览用候选外观（「本库外观」对话框实时预览）。null = 读落盘表。
  /// 真正上屏的词条不传这两个值，保持「一个来源」。
  final EntryStyle? styleOverride;
  final EntryPattern? patternOverride;

  /// 单条词条最大宽度。信息区（播放页/作者头）用 [kBadgeChipMaxWidth]；
  /// 固定尺寸的小卡片（150dp 作者卡）必须传更小的值，否则媒体库+单元库
  /// 两级词条会换行、压到头像上——不是字太长的问题，是**卡片放不下两行**。
  final double maxWidth;

  const LibBadgeChip(
      {super.key,
      required this.label,
      required this.color,
      this.unitId = '',
      this.kind = LibEntryKind.unit,
      this.emoji,
      this.styleOverride,
      this.patternOverride,
      this.maxWidth = kBadgeChipMaxWidth});

  @override
  Widget build(BuildContext context) {
    // 订阅唯一变更信号：设置页改了颜色/外观/emoji，所有已显示词条立即跟着变。
    return ValueListenableBuilder<int>(
      valueListenable: LibraryBadge.revision,
      builder: (_, __, ___) => _paint(),
    );
  }

  Widget _paint() {
    final text = label.startsWith('+')
        ? label
        : () {
            final e = emoji ?? LibraryBadge.emojiFor(unitId);
            final base = LibraryBadge.stripIndex(label);
            return e.isEmpty ? base : '$base$e';
          }();
    // owner 2026-11-27：词条在播放页太长。库名最长 42 字、中位 15 字，
    // 不设上限就会撑满信息区。上限按「一行两三条」取，超出省略。
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        // 内边距是**固定值**（不是 `decoration.padding`）：边框改粗细时
        // 占位面积与文字位置都不许变（owner 2026-11-27「调粗边框占用不就
        // 变大了吗」）。底纹画在 decoration、边框画在 foregroundDecoration，
        // 后者不参与测量。
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        // P1 底纹图案：与底色同一个 decoration（`DecorationImage`），占位、
        // 圆角、尺寸都不变；边框仍在 foregroundDecoration。
        decoration: LibraryBadge.fillDecorationForLib(kind, unitId, color,
            overrideStyle: styleOverride, overridePattern: patternOverride),
        foregroundDecoration: LibraryBadge.borderDecorationForLib(kind, unitId,
            overrideStyle: styleOverride),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          // `height: 1`：行高等于字号，文字在上下固定的内边距里自然居中。
          // 用 1.25 时多出的行距并不均匀分到上下两半，单行文本看起来会
          // 偏下（owner 2026-11-27：「词条里的文字要放在词条区域的中央」）。
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9,
            height: 1.0,
            fontWeight: FontWeight.w600,
            color: colorFromArgb(LibraryBadge.textColorOn(color)),
          ),
        ),
      ),
    );
  }
}

/// 设置页「底纹图案」选项的缩略预览（owner 2026-12-11 第 41 条：
/// 「底纹图案无预览」——此前四项只有中文名，选之前看不到纹理）。
///
/// 绘制来源与词条同一处（[LibraryBadge.patternSwatchDecoration] →
/// 同一个 `_EntryPatternImage`）；尺寸固定 22×22，纯预览，不参与测量，
/// 也不改词条本身的形状/尺寸/圆角。
class EntryPatternSwatch extends StatelessWidget {
  final EntryPattern pattern;

  const EntryPatternSwatch(this.pattern, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: LibraryBadge.patternSwatchDecoration(pattern),
    );
  }
}

/// P1 底纹图案的**绘制**实现（`DecorationImage` 的 image provider）。
///
/// 为什么是 `ImageProvider` 而不包一层 `CustomPaint`：词条底纹必须与底色
/// 在**同一个** `BoxDecoration` 里（圆角裁剪、占位测量都由它决定），
/// `DecorationImage` 恰好接受任意 `ImageProvider`，于是图案成为 decoration
/// 的一部分而不是第二个图层——四种词条各自加边框/底纹时，占位面积仍然一致。
///
/// 图案是纯函数（enum + 一个颜色），不读盘、不进图片缓存：`loadImage` 直接
/// 把合成好的 12×12 块交给 `ImageInfo`，再由 decoration 按格重复。
class _EntryPatternImage extends ImageProvider<_EntryPatternImage> {
  final EntryPattern pattern;
  final int color;

  /// 方块底色（含透明度）。必须由这里画：BoxDecoration 同时给 color 与
  /// image 时图片会盖住 color，图案块若透明就只剩线条、看不到底纹。
  final int fill;

  const _EntryPatternImage(this.pattern, this.color, this.fill);

  @override
  Future<_EntryPatternImage> obtainKey(ImageConfiguration configuration) =>
      Future<_EntryPatternImage>.value(this);

  @override
  ImageStreamCompleter loadImage(
      _EntryPatternImage key, ImageDecoderCallback decode) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.value(ImageInfo(image: _paintTile())),
    );
  }

  /// 合成 12×12 的图案块（逻辑尺寸由 `BoxDecoration` 按逻辑像素重复）。
  ui.Image _paintTile() {
    const int s = 12;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    // 先铺底色再画线条：同一个方块两层，重复铺开就是「有底纹的词条」。
    c.drawRect(
        ui.Rect.fromLTWH(0, 0, s.toDouble(), s.toDouble()),
        Paint()..color = Color(fill));
    final line = Paint()
      ..color = Color(color)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    switch (pattern) {
      case EntryPattern.none:
        break;
      case EntryPattern.diagonal:
        c.drawLine(const Offset(-2, 8), const Offset(8, -2), line);
        c.drawLine(const Offset(4, 14), const Offset(14, 4), line);
      case EntryPattern.lines:
        c.drawLine(const Offset(0, 6), const Offset(12, 6), line);
      case EntryPattern.dots:
        final dot = Paint()..color = Color(color);
        c.drawCircle(const Offset(3, 3), 0.9, dot);
        c.drawCircle(const Offset(9, 9), 0.9, dot);
    }
    return rec.endRecording().toImageSync(s, s);
  }

  @override
  bool operator ==(Object other) =>
      other is _EntryPatternImage &&
      other.pattern == pattern &&
      other.color == color &&
      other.fill == fill;

  @override
  int get hashCode => Object.hash(pattern, color);
}
