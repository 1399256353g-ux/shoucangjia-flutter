import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/slot_audio.dart';

void main() {
  test('在途增益先完成，撤销旧淡入，静音完成后新槽才能出声', () async {
    final a = SlotAudio();
    final b = SlotAudio();
    final entered = Completer<void>();
    final release = Completer<void>();
    final levels = [0.0, 0.0];
    final writes = <double>[];
    var owner = 0;
    Future<void> write(int slot, double v) async {
      if (v == 20) {
        entered.complete();
        await release.future;
      }
      levels[slot] = v;
      writes.add(v);
      expect(levels.where((x) => x > 0).length, lessThanOrEqualTo(1));
    }

    Future<void> gain(double v) =>
        a.volume(v, (x) => write(0, x), ownsAudio: () => owner == 0);
    final first = gain(20);
    await entered.future;
    final lateFade = gain(40);
    owner = -1;
    final mute = gain(0);
    release.complete();
    await Future.wait([first, lateFade, mute]);
    owner = 1;
    await b.volume(60, (x) => write(1, x), ownsAudio: () => owner == 1);
    await gain(80);
    expect(writes, [20, 0, 60]);
  });

  test('音轨命令失败仍能按序执行下一次静音', () async {
    final slot = SlotAudio();
    await expectLater(slot.submit(() async => throw StateError('1')), throwsStateError);
    var muted = false;
    await slot.submit(() async { muted = true; });
    expect(muted, isTrue);
  });
}
