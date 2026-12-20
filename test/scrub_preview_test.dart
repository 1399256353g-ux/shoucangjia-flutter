import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/player_controls.dart';
import 'package:shoucangjia/scrub_preview.dart';

void main() {
  const one = Duration(seconds: 1);
  const two = Duration(seconds: 2);
  const three = Duration(seconds: 3);

  test('取帧位置在视频内，末端避开 EOF，非法输入归零', () {
    expect(previewPosition(two, .5), one);
    expect(previewPosition(two, -1), Duration.zero);
    expect(previewPosition(two, double.nan), Duration.zero);
    expect(previewPosition(two, 1.2), const Duration(milliseconds: 1920));
    expect(previewPosition(Duration.zero, 1), Duration.zero);
    expect(previewPosition(const Duration(milliseconds: 10), 1), Duration.zero);
  });

  testWidgets('拖动合并到最新目标，解码串行，松手丢弃排队请求', (tester) async {
    final seen = <Duration>[];
    final first = Completer<void>();
    final queue = PreviewQueue((target) async {
      seen.add(target);
      await first.future;
    });
    queue.request(one);
    queue.request(two);
    await tester.pump(const Duration(milliseconds: 60));
    expect(seen, [two]);
    queue.request(one);
    queue.request(three);
    await tester.pump(one);
    expect(seen, [two]);
    first.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(seen, [two, three]);
    queue.request(three);
    await tester.pump(one);
    queue.request(one);
    queue.close();
    await tester.pump(one);
    expect(seen, [two, three]);
  });

  testWidgets('打开媒体期间改拖到另一位置，首帧直接取最新目标', (tester) async {
    final ready = Completer<void>();
    final seen = <Duration>[];
    late final PreviewQueue queue;
    queue = PreviewQueue((target) async {
      await ready.future;
      seen.add(queue.takeLatest(target));
    });
    queue.request(one);
    await tester.pump(const Duration(milliseconds: 60));
    queue.request(two);
    ready.complete();
    await tester.pump();
    expect(seen, [two]);
    queue.request(one);
    await tester.pump(const Duration(milliseconds: 120));
    expect(seen, [two, one]);
    queue.close();
  });

  testWidgets('单图预览显示序号且不遮挡舞台手势', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => tapped = true,
          ),
        ),
        const Center(
          child: ScrubBubble(label: '1/1', preview: Icon(Icons.image)),
        ),
      ]),
    ));
    expect(find.text('1/1'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byIcon(Icons.image)));
    expect(tapped, isTrue);
  });

  testWidgets('时间与画面共用进度值，浮层不拦截点击', (tester) async {
    final progress = ValueNotifier<double>(.2);
    addTearDown(progress.dispose);
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => tapped = true,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ScrubBar(
            fraction: progress,
            active: true,
            visible: true,
            labelFor: (f) => f.toStringAsFixed(1),
            previewFor: (f) => Text('frame $f'),
          ),
        ),
      ),
    ));
    progress.value = .8;
    await tester.pump();
    expect(find.text('0.8'), findsOneWidget);
    expect(find.text('frame 0.8'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('frame 0.8')));
    expect(tapped, isTrue);
  });
}
