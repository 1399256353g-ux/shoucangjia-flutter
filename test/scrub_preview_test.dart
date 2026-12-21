import 'dart:async';
import 'dart:io';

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

  test('单图不挂载进度层，图文不解码预览，离屏播放器启用视频轨', () {
    final page = File('lib/main.dart').readAsStringSync();
    expect(page, contains('if (!isV && pics.length < 2) return'));
    expect(page, isNot(contains('ScrubBubble(')));
    expect(page, contains('opacity: _scrubActive ? 1 : fade'));
    final decoder = File('lib/scrub_preview.dart').readAsStringSync();
    expect(decoder, contains('VideoController(_player'));
    expect(decoder, contains('controller: _controller'));
    expect(decoder, contains('play: false'));
    expect(decoder, contains('_controller.waitUntilFirstFrameRendered'));
    expect(decoder, contains('output.wid.addListener(onSurface)'));
    expect(decoder, contains('await output.lock.synchronized'));
    expect(decoder.indexOf('await _waitForOutput()'),
        inInclusiveRange(0, decoder.indexOf('await _player.seek(target)')));
    expect(decoder, isNot(contains('.screenshot(')));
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
            previewFor: (f) => ColoredBox(
              color: Colors.blue,
              child: Text('frame $f'),
            ),
          ),
        ),
      ),
    ));
    progress.value = .8;
    await tester.pump();
    expect(find.text('0.8'), findsOneWidget);
    expect(find.text('frame 0.8'), findsOneWidget);
    expect(tester.getTopLeft(find.text('frame 0.8')).dy,
        greaterThanOrEqualTo(tester.getTopLeft(find.byType(ScrubBar)).dy));
    await tester.tapAt(tester.getCenter(find.text('frame 0.8')));
    expect(tapped, isTrue);
  });
}
