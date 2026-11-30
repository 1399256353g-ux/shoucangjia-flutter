import 'dart:ui' show FontFeature;

import 'package:flutter/painting.dart' show TextStyle;

/// 等宽数字（tabular figures）的唯一出口。
///
/// 进度、时长、计数这类会随时变化的数字若用比例字形，1 比 0 窄、每次数值一变
/// 整行就横跳；切到等宽字形后字符格固定，跳动消失。
/// 原先有 5 处手写 `FontFeature.tabularFigures()`（播放页时间/拖动气泡/两个计数/
/// 平台 UID），全屏时间下标与其余计数各自漏写，是同一规则的多份抄写。
const List<FontFeature> kTabularNumerals = [FontFeature.tabularFigures()];

/// 把 [style] 的无衬线字体特性换成等宽数字，其余属性原样保留。
///
/// 用在「同一层级的两个文字必须对齐」的场合（如时间上方的集数标签），
/// 保证与只给了字体特性的写法得到完全一致的文本样式。
TextStyle withTabularNumerals(TextStyle style) =>
    style.copyWith(fontFeatures: kTabularNumerals);
