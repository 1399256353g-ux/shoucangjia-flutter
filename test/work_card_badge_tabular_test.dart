// L14 契约（0.9.446）：封面时长角标必须用等宽数字。
//
// 角标是 `formatBadgeDuration` 的输出（`3:07` / `1:02:03`），贴在封面右下角
// 并且右对齐。比例字形下 1 比 0 窄，同一格位换作品时角标文字会左右横跳；
// 进度行与拖动气泡早就走 `kTabularNumerals` 出口，角标漏了 —— 同一规则、
// 三个出口，这里把第三个接上。
//
// 断言方式是「找到那张卡的 Text 并看它的样式」，不截图：
// 样式是纯数据，与设备/字体无关，三端结果一致。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shoucangjia/text_numerals.dart';
import 'package:shoucangjia/work_card.dart';

void main() {
  Future<Text> pumpBadge(WidgetTester tester, {String? badge}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 120,
            height: 160,
            child: WorkCard(
              title: '测试作品',
              typeLabel: '视频',
              coverUrl: '',
              badge: badge,
              onTap: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    return tester.widget<Text>(find.text(badge!));
  }

  testWidgets('封面时长角标使用等宽数字', (tester) async {
    final t = await pumpBadge(tester, badge: '3:07');
    expect(t.style?.fontFeatures, kTabularNumerals);
    // 其余视觉不动：10px、白 70%。
    expect(t.style?.fontSize, 10);
    expect(t.style?.color, Colors.white70);
  });

  testWidgets('无角标时不渲染', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 120,
            height: 160,
            child: WorkCard(
              title: '测试作品',
              typeLabel: '图文',
              coverUrl: '',
              onTap: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(Text).evaluate().where((e) {
      final style = (e.widget as Text).style;
      return style?.fontFeatures == kTabularNumerals;
    }), isEmpty);
  });
}
