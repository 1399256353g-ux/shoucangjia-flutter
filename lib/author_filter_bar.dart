/// J11：所有混合展示作者的页面共用的筛选条。
///
/// 左侧按钮打开统一筛选面板，右侧显示当前筛选摘要与命中数量，
/// 激活时提供一键清空。样式与 J10 在作者总览/排行榜上的入口一致。
library;

import 'package:flutter/material.dart';

import 'author_filter.dart';
import 'loading_view.dart';
import 'text_numerals.dart';

class AuthorFilterBar extends StatelessWidget {
  final AuthorFilterState filter;
  final bool loading;
  final String hint;
  /// 已激活时的摘要；为空时用 [AuthorFilterState.summary] 的默认文案。
  final String? summary;
  final VoidCallback onOpen;
  final VoidCallback onClear;

  const AuthorFilterBar({
    super.key,
    required this.filter,
    required this.onOpen,
    required this.onClear,
    this.loading = false,
    this.hint = '按媒体库/基础库、等级、作品类型叠加筛选',
    this.summary,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 6, 4),
      child: Row(children: [
        OutlinedButton.icon(
          onPressed: onOpen,
          icon: loading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: InlineSpinner())
              : const Icon(Icons.filter_alt_outlined, size: 16),
          // L14 第二百一十五出口：按钮文案里的已选条件数（`筛选 3`）。
          // 每勾/取消一个筛选项就重写一次，`9→10` 位数一变按钮就变宽，
          // 紧跟其后的摘要文字与右侧「清空筛选」按钮一起横挪；同一行
          // 右侧摘要（第十八出口）早已走唯一出口，这一处是漏抄。
          // 只换字体特性，字号/颜色继续由按钮主题给。
          label: Text(filter.isActive ? '筛选 ${filter.activeCount}' : '筛选',
              style: withTabularNumerals(const TextStyle())),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            filter.isActive ? (summary ?? filter.summary()) : hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // L14 第十八出口：摘要里的「命中 12/300」由三页（作者总览 /
            // 推荐 / 搜索）各拼一段传进来，`visible.length` 随筛选与分页
            // 变化，`9/300` → `12/300` 位数一变，整行右端就横挪。放在
            // 本组件统一收口，三个调用点不必各抄一次；字号 11 与
            // `scheme.onSurfaceVariant` 是已认可现状，只换字体特性。
            style: withTabularNumerals(
                TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
          ),
        ),
        if (filter.isActive)
          IconButton(
            tooltip: '清空筛选',
            visualDensity: VisualDensity.compact,
            onPressed: onClear,
            icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
          ),
      ]),
    );
  }
}
