import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/first_frame_stat.dart';

void main() {
  group('FirstFrameStat.parseLine', () {
    test('写与读共用同一格式', () {
      final line = FirstFrameStat.reasonOf(180, poolHit: true);
      expect(line, 'firstframe:ms=180 pool=1');
      final s = FirstFrameStat.parseLine('12:00:00.123\t$line\t(stack)');
      expect(s, isNotNull);
      expect(s!.ms, 180);
      expect(s.poolHit, isTrue);
    });

    test('负数毫秒按 0 写（时钟回拨不产生负样本）', () {
      expect(FirstFrameStat.reasonOf(-40, poolHit: false), contains('ms=0'));
    });

    test('旧日志缺 pool= 字段按冷起归组，而不是丢掉', () {
      final s = FirstFrameStat.parseLine('firstframe:ms=420');
      expect(s, isNotNull);
      expect(s!.poolHit, isFalse);
    });

    test('不是起播行 / 毫秒缺失都返回 null', () {
      expect(FirstFrameStat.parseLine('stall:retryPlay#1'), isNull);
      expect(FirstFrameStat.parseLine('firstframe:pool=1'), isNull);
      expect(FirstFrameStat.parseLine('firstframe:ms=abc pool=1'), isNull);
    });

    test('pool 必须严格等于 1 才算命中（不打模糊匹配）', () {
      expect(FirstFrameStat.parseLine('firstframe:ms=10 pool=10')!.poolHit,
          isFalse);
      expect(FirstFrameStat.parseLine('firstframe:ms=10 pool=0')!.poolHit,
          isFalse);
    });

    test('多行文本只取起播行', () {
      const text = 'a\tstall:giveup\n'
          'b\tfirstframe:ms=100 pool=0\n'
          'c\tfirstframe:ms=20 pool=1\n';
      final list = FirstFrameStat.parse(text);
      expect(list.length, 2);
      expect(list[0].ms, 100);
      expect(list[1].poolHit, isTrue);
    });
  });

  group('FirstFrameStat.summarize', () {
    FirstFrameSample c(int ms) => FirstFrameSample(ms: ms, poolHit: false);
    FirstFrameSample h(int ms) => FirstFrameSample(ms: ms, poolHit: true);

    test('空输入两组都是空且计数 0', () {
      final s = FirstFrameStat.summarize(const []);
      expect(s.cold.isEmpty, isTrue);
      expect(s.hit.isEmpty, isTrue);
      expect(s.cold.count, 0);
    });

    test('奇数个取正中，偶数个取中间两数下取整平均', () {
      expect(FirstFrameStat.summarize([c(300), c(100), c(200)]).cold.medianMs,
          200);
      expect(FirstFrameStat.summarize([c(100), c(200), c(300), c(400)])
          .cold.medianMs, 250);
    });

    test('P90 取最近秩，单样本时 P90 = 最大值', () {
      final one = FirstFrameStat.summarize([c(777)]).cold;
      expect(one.p90Ms, 777);
      expect(one.maxMs, 777);
      final ten =
          FirstFrameStat.summarize(List.generate(10, (i) => c((i + 1) * 100)));
      expect(ten.cold.p90Ms, 900);
      expect(ten.cold.maxMs, 1000);
    });

    test('冷起与池命中分开统计，互不串样本', () {
      final s = FirstFrameStat.summarize([c(900), c(800), h(120), h(140)]);
      expect(s.cold.count, 2);
      expect(s.hit.count, 2);
      expect(s.cold.medianMs, 850);
      expect(s.hit.medianMs, 130);
      // 池命中必须显著低于冷起，否则「预载有效」这个结论不成立。
      expect(s.hit.medianMs, lessThan(s.cold.medianMs));
    });

    test('toString 带样本数，便于直接贴进验收记录', () {
      final s = FirstFrameStat.summarize([c(100), c(200)]).cold;
      expect(s.toString(), contains('2 条'));
      expect(s.toString(), contains('P90'));
    });
  });

  group('FirstFrameStat.dedupe', () {
    FirstFrameSample c(int ms) => FirstFrameSample(ms: ms, poolHit: false);

    test('同一条作品只留第一次样本', () {
      final list = [c(500), c(100), c(300)];
      final keys = ['A', 'B', 'A'];
      final out =
          FirstFrameStat.dedupe(list, (i) => keys[i]);
      expect(out.length, 2);
      expect(out[0].ms, 500);
      expect(out[1].ms, 100);
    });

    test('无从归属（空键）原样保留，不与别的样本合并', () {
      final list = [c(500), c(100), c(300)];
      final out = FirstFrameStat.dedupe(list, (i) => i == 1 ? 'B' : '');
      expect(out.length, 3);
    });

    test('去重后再统计：来回滑动不再把中位拉向被重放的那条', () {
      // 同一条作品 50ms 被重放 5 次，另外两条真冷起 900ms / 800ms。
      final raw = [c(50), c(50), c(50), c(900), c(800)];
      final keys = ['fav', 'fav', 'fav', 'x', 'y'];
      final before = FirstFrameStat.summarize(raw).cold.medianMs;
      final after =
          FirstFrameStat.summarize(FirstFrameStat.dedupe(raw, (i) => keys[i]))
              .cold
              .medianMs;
      expect(before, 50);
      expect(after, 800);
    });
  });
}
