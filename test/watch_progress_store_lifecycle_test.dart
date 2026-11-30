import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/watch_progress.dart';

/// 0.9.417：观看记录的两张会话表（逐条通知器、3 秒节流时间戳）必须与记录表同寿命。
///
/// 旧行为：通知器按「浏览过」创建、节流表只增不减——记录被
/// [pruneWatchProgress] 淘汰之后，两张表里仍留着那一批键，App 常驻越久越大。
/// 新行为：两张表都是记录表的影子，记录在就在，记录没了就一起删。
void main() {
  setUp(() => WatchProgressStore.resetForTest());
  tearDown(() => WatchProgressStore.resetForTest());

  test('淘汰掉的记录不再占用通知器：新卡片退回全局 revision', () {
    // 取一次通知器但不写入——旧实现会在这一步凭空长出一条键。
    final before = WatchProgressStore.listenable('L', 'never-played');
    expect(identical(before, WatchProgressStore.revision), isTrue,
        reason: '没有记录的作品必须退回全局通知（不按「浏览过」建通知器）');

    WatchProgressStore.record(
        lib: 'L', id: 'p', positionMs: 5000, durationMs: 60000, force: true);
    final own = WatchProgressStore.listenable('L', 'p');
    expect(identical(own, WatchProgressStore.revision), isFalse,
        reason: '有记录的作品才有自己的通知器');
  });

  test('remove 之后该条退回全局 revision（通知器被回收）', () {
    WatchProgressStore.record(
        lib: 'L', id: 'x', positionMs: 8000, durationMs: 60000, force: true);
    expect(identical(WatchProgressStore.listenable('L', 'x'),
        WatchProgressStore.revision), isFalse);
    WatchProgressStore.remove('L', 'x');
    expect(identical(WatchProgressStore.listenable('L', 'x'),
        WatchProgressStore.revision), isTrue);
  });

  test('超过上限被淘汰的那条，其通知器也一起消失', () async {
    // 淘汰只发生在写入点 / 落盘那一步（pruneWatchProgress）；这里要验证的是
    // 「记录没了，影子表里的键也没了」。淘汰次序按 updatedAt 与 key 确定。
    // 先建立存储层：否则 record() 排的 600ms 落盘定时器会在本用例之后
    // 用一份更旧的 _items 覆盖掉这里的结果。
    await WatchProgressStore.ensureLoaded();
    WatchProgressStore.resetForTest();
    await WatchProgressStore.ensureLoaded();
    // 本文件跑在同进程里，其它文件可能给全局 revision 挂了监听。先记下旧值，
    // 用一条必经的中间写入把时间拉开，再用「旧值 + 1 次提升」证明
    // 该条确实有通知器；否则监听会落到全局 notifier 上，把别的读写也算进来。
    final base = WatchProgressStore.revision.value;
    // 先写入一条，确认它有自己的通知器（不依赖别的用例留下的全局监听）。
    WatchProgressStore.record(
        lib: 'L', id: 'seed', positionMs: 1000, durationMs: 60000, force: true);
    WatchProgressStore.record(
        lib: 'L', id: 'bump', positionMs: 1000, durationMs: 60000, force: true);
    expect(WatchProgressStore.revision.value, base + 2,
        reason: '每次写入提升一次全局 revision（与本文件的监听无关）');
    const total = kWatchStoreLimit + 3;
    for (var i = 0; i < total; i++) {
      final id = 'w${i.toString().padLeft(4, '0')}';
      WatchProgressStore.record(
          lib: 'L', id: id, positionMs: 5000 + i, durationMs: 60000,
          force: true);
    }
    // 写入点即淘汰：不等落盘，记录表长度上限就已守住。
    expect(WatchProgressStore.items.length, kWatchStoreLimit);
    // seed 先写（updatedAt 最小），必然最先出局；w0000..w0002 与随后几条
    // 可能落在同一毫秒，次序退到按 key 比较，因此只断言 seed。
    for (final gone in ['seed']) {
      expect(WatchProgressStore.items.containsKey('L/$gone'), isFalse,
          reason: '$gone 应已被淘汰');
      expect(
          identical(WatchProgressStore.listenable('L', gone),
              WatchProgressStore.revision),
          isTrue,
          reason: '被淘汰的记录不得继续占用通知器：$gone');
    }
    // 仍在表里的那条依旧持有自己的通知器。
    final alive = 'w${(total - 1).toString().padLeft(4, '0')}';
    expect(WatchProgressStore.items.containsKey('L/$alive'), isTrue);
    expect(identical(WatchProgressStore.listenable('L', alive),
        WatchProgressStore.revision), isFalse);
  });

  test('记录表空了之后，节流时间戳不会再把新写入当成「刚写过」', () {
    WatchProgressStore.record(
        lib: 'L', id: 'k', positionMs: 9000, durationMs: 60000, force: true);
    WatchProgressStore.remove('L', 'k');
    // 重新写入、不强制：若上一轮的节流时间戳还在，这次会被 3 秒窗口吃掉。
    WatchProgressStore.record(
        lib: 'L', id: 'k', positionMs: 10000, durationMs: 60000);
    expect(WatchProgressStore.of('L', 'k')?.positionMs, 10000);
  });
}
