/// G10：播放记忆与「已看完」标记（纯逻辑 + 本地存储）。
///
/// 只有本机记忆，不上报服务端：
/// - 播放中周期性记录「库/作品」的观看位置与时长；
/// - 退出播放页/切后台/切下一条时立即落盘；
/// - 再次打开同一作品时从上次位置续播；
/// - 位置到达片尾（剩余不足 4s 或进度 ≥95%）即视为「已看完」，列表打标；
/// - 重新从头观看后标记自动消失（按最新位置实时判定）。
library;

import 'dart:async';
import 'json_num.dart';
import 'unit_fraction.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'prefs_json.dart';
import 'time_labels.dart';
import 'work_key.dart';

/// SharedPreferences 键：整个观看记录表存在一个 JSON 字符串里。
const String kWatchProgressPrefsKey = 'watch_progress_v1';

/// 记录条数上限，超出按更新时间淘汰最旧的（防止无限增长）。
const int kWatchStoreLimit = 800;

/// 距片尾不足该毫秒数即视为看完。
const int kWatchedTailMs = 4000;

/// 或者播放进度达到该比例也视为看完。
const double kWatchedFraction = 0.95;

/// 小于该位置不记忆（开头几秒没有续播意义）。
const int kMinResumeMs = 4000;

/// 单条作品的观看记录。
class WatchProgress {
  final int positionMs;
  final int durationMs;
  final bool done;
  final int updatedAt;

  const WatchProgress({
    required this.positionMs,
    required this.durationMs,
    required this.done,
    required this.updatedAt,
  });

  /// 0–1 的观看进度；时长为 0 时返回 0。
  double get fraction {
    if (durationMs <= 0) return 0;
    return unitFraction(positionMs / durationMs);
  }

  Map<String, dynamic> toJson() => {
        'p': positionMs,
        'd': durationMs,
        'f': done ? 1 : 0,
        't': updatedAt,
      };

  /// 容错解析：任何字段类型不对都按 0/false 处理。
  static WatchProgress? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    int n(dynamic v) => intOf(v);
    final p = n(raw['p']);
    final d = n(raw['d']);
    if (p < 0 || d < 0) return null;
    if (d == 0 && p == 0) return null;
    return WatchProgress(
      positionMs: p,
      durationMs: d,
      done: boolOf(raw['f']),
      updatedAt: n(raw['t']),
    );
  }
}

/// 生成作品观看记录的存储键；作品 id 为空时返回空串（调用方应跳过）。
///
/// 拼装只有 `work_key.workKey` 一处：三份逐字相同的实现里，任何一份先被
/// 改动（例如把 `lib` 也 trim／不 trim）都会让观看记录与播放量落到不同的键上，
/// 表现为「播放进度记得、封面却按未播放算」。本文件只转发。
String watchProgressKey({required String lib, required String id}) =>
    workKey(lib: lib, id: id);

/// 位置是否已看完：剩余不足 [kWatchedTailMs] 或进度 ≥ [kWatchedFraction]。
bool watchedDone({required int positionMs, required int durationMs}) {
  if (durationMs <= 0) return false;
  if (positionMs <= 0) return false;
  if (durationMs - positionMs <= kWatchedTailMs) return true;
  return positionMs / durationMs >= kWatchedFraction;
}

/// 续播位置：无记录 / 已看完 / 太靠前时返回 0（从头播放）。
int resumeMs(WatchProgress? p) {
  if (p == null || p.done) return 0;
  if (p.positionMs < kMinResumeMs) return 0;
  if (p.durationMs > 0 && p.positionMs >= p.durationMs) return 0;
  // 回退 1 秒，避免从解码边界起播卡住
  return p.positionMs > 1000 ? p.positionMs - 1000 : p.positionMs;
}

/// 容错解析整表；非法 JSON / 非法条目直接丢弃。
Map<String, WatchProgress> parseWatchProgress(String? raw) {
  final out = <String, WatchProgress>{};
  final decoded = decodePrefJson(raw);
  if (decoded is! Map) return out;
  decoded.forEach((k, v) {
    final key = '$k'.trim();
    if (key.isEmpty) return;
    final p = WatchProgress.fromJson(v);
    if (p != null) out[key] = p;
  });
  return out;
}

/// 编码整表（按键排序，输出稳定）。
String encodeWatchProgress(Map<String, WatchProgress> items) {
  final keys = items.keys.toList()..sort();
  final map = <String, dynamic>{};
  for (final k in keys) {
    map[k] = items[k]!.toJson();
  }
  return jsonEncode(map);
}

/// 超出上限时淘汰最久未更新的条目。
///
/// **同秒记录必须按 key 确定次序**：旧实现只按 `updatedAt` 降序，而
/// `List.sort` 不保证稳定——一大批记录落在同一毫秒（批量导入、时钟精度、
/// 刚从另一个设备同步过来）时，「哪一条被淘汰」取决于内部排序的偶然结果，
/// 实测同样的 40 条记录、不同的输入顺序，保留下来的集合完全不同
/// （`k13,k1…k9` vs `k26,k38,…k30`）。后果是用户的播放记忆被无故删掉一条，
/// 而且重跑一次删掉的可能又是另一条——`k13` 能留下来纯属排序巧合。
///
/// 这与 `work_plays.pruneWorkPlays` 是同一件事（那里早已按 key 兜底），
/// 这里补齐同一规则：次数/时间相同时**按键名升序**，结果与输入顺序无关。
Map<String, WatchProgress> pruneWatchProgress(
  Map<String, WatchProgress> items, {
  int limit = kWatchStoreLimit,
}) {
  if (items.length <= limit || limit <= 0) return items;
  final entries = items.entries.toList()
    ..sort((a, b) {
      final c = b.value.updatedAt.compareTo(a.value.updatedAt);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
  return {for (final e in entries.take(limit)) e.key: e.value};
}

/// 单调递增的写入时间戳（纯函数，便于单测）。
///
/// [wall] 是本次墙钟（`DateTime.now().millisecondsSinceEpoch`）；[last] 是上一次
/// 发出的值。规则只有三条：
///  - [last] 不在 [isValidEpochMs] 区间内 → 直接取 [wall]（坏值不参与比较）；
///  - [wall] 比 [last] 大 → 取 [wall]（正常前进）；
///  - 否则 `last + 1`（同毫秒连续写入 / 时钟回拨时仍严格递增），
///    但 [last] 已到区间上限时退回 [wall]，不让它越过可信区间。
///
/// 区间判定复用 `time_labels.isValidEpochMs`：盘上的 `updatedAt` 来自
/// `intOf(raw['t'])`，不设上限，写成 int 上限的坏值会让旧实现的 `+1` 在
/// int64 上回绕成负数——刚写入的记录立刻被当成最旧淘汰。
int nextStampOf(int wall, int last) {
  if (!isValidEpochMs(last)) return wall;
  if (wall > last) return wall;
  if (last >= kMaxEpochMs) return wall;
  return last + 1;
}

/// 本地观看记录仓库：内存缓存 + 延迟落盘 + 变更通知（列表角标自动刷新）。
class WatchProgressStore {
  WatchProgressStore._();

  /// 每次变更自增，列表用 ValueListenableBuilder 监听即可刷新角标。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 每条作品单独的通知（0.9.71）：卡片进度层只监听自己那条记录。
  ///
  /// 旧实现每张卡都监听全局 `revision`，而播放中每 3 秒就 `record()` 一次，
  /// 网格里所有卡片的进度层（含没有观看记录的）都会被一起重建——
  /// 桌面端列表页在后台时也在白重绘。现在只有被写入的那条会收到通知。
  static final Map<String, ValueNotifier<int>> _keyRev =
      <String, ValueNotifier<int>>{};

  /// 取某条作品的变更通知；该条还没有记录时退回全局 [revision]。
  ///
  /// 通知器**只**在 [record] / [markDone] 首次写入那条记录时创建（与 `_items`
  /// 的键集合同源），[remove] 与 [flush] 淘汰时一并删除。不再在这里惰性新建：
  /// 旧实现按「浏览过」创建，而消费方长按寻址、预取列表都会调用本方法，
  /// 键集合因此比记录表大得多，且从未回收。缺项退回全局通知不会漏刷新——
  /// 那一刻该条没有记录，卡片本来就不画进度层；等它第一次被写入时会先建
  /// 通知器再 `++`（见 [_keyNotifierFor]），监听它的卡片仍会收到。
  static ValueListenable<int> listenable(String lib, String id) {
    final key = watchProgressKey(lib: lib, id: id);
    if (key.isEmpty) return revision;
    return _keyRev[key] ?? revision;
  }

  /// 写入那条记录时创建（或取用）它的通知器；键为空时返回 null。
  static ValueNotifier<int>? _keyNotifierFor(String key) {
    if (key.isEmpty) return null;
    return _keyRev.putIfAbsent(key, () => ValueNotifier<int>(0));
  }

  /// 记录已写入才调用：此时该条必然在表里，也就该有它自己的通知器。
  /// 不在表里的键**不建**、也**不**退回全局 [revision]（键集合与记录表同源）。
  static void _bumpKey(String key) {
    if (key.isEmpty || !_items.containsKey(key)) return;
    _keyNotifierFor(key)?.value++;
  }

  /// 丢掉一条记录的全部会话痕迹：通知器与节流时间戳（两者与记录表同寿命）。
  static void _forget(String key) {
    if (key.isEmpty) return;
    _keyRev.remove(key)?.dispose();
    _lastWriteAt.remove(key);
  }

  static Map<String, WatchProgress> _items = <String, WatchProgress>{};
  static bool _loaded = false;
  static Timer? _flush;
  static final Map<String, int> _lastWriteAt = <String, int>{};

  /// 最近一次发出的写入时间戳（毫秒），见 [_nextStamp]。
  static int _lastStamp = 0;

  /// 单调递增的写入时间戳。
  ///
  /// 旧实现直接取 `DateTime.now().millisecondsSinceEpoch`：批量导入、同步清理、
  /// 同一帧内连续写几条时，这些记录常常落在**同一毫秒**。`pruneWatchProgress`
  /// 只能退到按 key 排序，于是「刚写进去的那条」可能因为键名靠前被当成最旧淘汰，
  /// 比它更早写的反而留下——用户看到的就是「刚看过的作品没有记忆」，
  /// CI 上表现为「超过上限被淘汰的那条，其通知器也一起消失」这一用例偶发失败。
  /// 这里保证后一次写入的时间戳至少比上一次大 1ms：写入顺序即淘汰顺序。
  /// 系统时钟回拨时同样成立（不退回旧值）。
  ///
  /// `_lastStamp` 的可信区间只在 [nextStampOf] 一处判定：盘上的 `updatedAt`
  /// 是 `intOf` 直接取来的（不设区间），写成 int 上限时这里再加 1 会在
  /// int64 上回绕成负数，`record()` 里紧接着的 `pruneWatchProgress` 就会把
  /// 刚记录的那条当成「最旧」当场淘汰。
  static int _nextStamp() {
    _lastStamp = nextStampOf(DateTime.now().millisecondsSinceEpoch, _lastStamp);
    return _lastStamp;
  }

  static Map<String, WatchProgress> get items => Map.unmodifiable(_items);

  /// 只加载一次；页面初始化时调用，重复调用安全。
  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    // 真正读盘之前必然没有记录：把上一轮（或测试里）残留的影子键先丢掉，
    // 否则覆盖写入的那些键就算「键还在表里」，影子表可能反过来长过记录表。
    _syncAuxMaps();
    // 读盘只有 `readPrefString` 一处（缺键 / 读失败都是 null，解析层退化为空表）。
    _items = pruneWatchProgress(
        parseWatchProgress(await readPrefString(kWatchProgressPrefsKey)));
    // 盘上的最大值接上单调戳，避免重启后新写入的时间戳反而比旧记录小。
    // 只采纳可信区间内的值：坏值（int 上限/int 下限）不参与比较，否则
    // `_nextStamp` 的「+1ms」会从那个值继续加，把整条链推成负数。
    for (final p in _items.values) {
      if (isValidEpochMs(p.updatedAt) && p.updatedAt > _lastStamp) {
        _lastStamp = p.updatedAt;
      }
    }
    revision.value++;
  }

  static WatchProgress? of(String lib, String id) {
    final key = watchProgressKey(lib: lib, id: id);
    if (key.isEmpty) return null;
    return _items[key];
  }

  static bool isDone(String lib, String id) => of(lib, id)?.done ?? false;

  /// 记录一次播放位置；[force] 为 false 时同一条作品最快 3 秒写一次内存。
  static void record({
    required String lib,
    required String id,
    required int positionMs,
    required int durationMs,
    bool force = false,
  }) {
    final key = watchProgressKey(lib: lib, id: id);
    if (key.isEmpty || positionMs < 0) return;
    final now = _nextStamp();
    final prev = _items[key];
    final shouldWrite = force ||
        prev == null ||
        (now - (_lastWriteAt[key] ?? 0) >= 3000) ||
        (positionMs - prev.positionMs).abs() >= 3000 ||
        (durationMs > 0 && prev.durationMs == 0);
    if (!shouldWrite) return;
    _items[key] = WatchProgress(
      positionMs: positionMs,
      durationMs: durationMs > 0 ? durationMs : (prev?.durationMs ?? 0),
      done: watchedDone(positionMs: positionMs, durationMs: durationMs),
      updatedAt: now,
    );
    // 立即淘汰：记录表的长度上限在写入点守住，而不是等下一次落盘。
    // 旧实现只在 flush 里 prune——播放中每 3 秒一条、连看几条新作品，
    // 内存与每次落盘的编码量会先涨上去，退出前还可能一条都没被淘汰。
    _items = pruneWatchProgress(_items);
    // 两张会话表都是记录表的影子：剪掉已经不在表里的键（含刚被淘汰的老记录）。
    _syncAuxMaps();
    _lastWriteAt[key] = now;
    _keyNotifierFor(key);
    // 先更新数据再发通知，监听者重建时读到的是新值。
    _bumpKey(key);
    revision.value++;
    _scheduleFlush();
  }

  /// 显式标记看完（播放器 completed 事件，位置可能停在片尾前一点）。
  static void markDone({required String lib, required String id}) {
    final key = watchProgressKey(lib: lib, id: id);
    if (key.isEmpty) return;
    final prev = _items[key];
    final dur = prev?.durationMs ?? 0;
    _items[key] = WatchProgress(
      positionMs: dur > 0 ? dur : (prev?.positionMs ?? 0),
      durationMs: dur,
      done: true,
      updatedAt: _nextStamp(),
    );
    _items = pruneWatchProgress(_items);
    _syncAuxMaps();
    _keyNotifierFor(key);
    _bumpKey(key);
    revision.value++;
    _scheduleFlush(immediate: true);
  }

  /// 清除单条记录（重新观看后重置场景）。
  static void remove(String lib, String id) {
    final key = watchProgressKey(lib: lib, id: id);
    if (key.isEmpty || !_items.containsKey(key)) return;
    _items.remove(key);
    _bumpKey(key);
    _forget(key);
    revision.value++;
    _scheduleFlush();
  }

  static void _scheduleFlush({bool immediate = false}) {
    if (immediate) {
      _flush?.cancel();
      _flush = null;
      unawaited(flush());
      return;
    }
    _flush?.cancel();
    _flush = Timer(const Duration(milliseconds: 600), () {
      _flush = null;
      unawaited(flush());
    });
  }

  /// 立即落盘。
  static Future<void> flush() {
    _items = pruneWatchProgress(_items);
    _syncAuxMaps();
    return savePrefString(
        kWatchProgressPrefsKey, encodeWatchProgress(_items));
  }

  /// 记录表被淘汰（[pruneWatchProgress]）之后，让两张会话表跟着收缩。
  ///
  /// 淘汰的条目永远不会再被读到；留着它的通知器意味着下一张同名卡片可能
  /// 先接到一个已经过时的计数器，留着它的时间戳则让 [record] 误判「3 秒内
  /// 刚写过」而丢掉一次写入。两张表都只对现存记录有意义。
  static void _syncAuxMaps() {
    _keyRev.removeWhere((k, notifier) {
      if (_items.containsKey(k)) return false;
      notifier.dispose();
      return true;
    });
    _lastWriteAt.removeWhere((k, _) => !_items.containsKey(k));
  }

  @visibleForTesting
  static void resetForTest() {
    _items = <String, WatchProgress>{};
    _keyRev.clear();
    _loaded = false;
    _lastWriteAt.clear();
    _lastStamp = 0;
    _flush?.cancel();
    _flush = null;
    revision.value++;
  }
}
