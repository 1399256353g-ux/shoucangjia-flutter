/// 起播耗时（`firstframe:*` 诊断行）的解析与分组统计（纯逻辑）。
///
/// 背景（owner 2026-11-29）：P3「预载判据」要求「冷起 vs 池命中」两组数据分别
/// 给出「样本数、中位、P90」，而且**必须按条去重**。此前 `pause.log` 里
/// `firstframe:ms=…` 行是三处各读各的：
///
///  * 真机验收靠人手翻日志，肉眼数「大概都是几百毫秒」；
///  * 没有任何去重——同一条作品来回滑动，同一条记录被算进样本越多，
///    「中位数」就越来越像那条作品的耗时，而不是播放器的耗时；
///  * `pool=` 字段解析写在验收脚本里，脚本与播放器代码各有一份「什么算命中」。
///
/// 于是同一条日志有两个说法。本文件把这件可单测的事收成一处：
/// [FirstFrameStat.parseLine] 读一行，[FirstFrameStat.summarize] 出分组统计。
/// 播放器侧（`main.dart`）只负责把 `pool=0/1` 写对，不再自己格式化/解析。
///
/// 隐私红线（AGENTS.md）：诊断行只含毫秒数与 0/1，**不含**媒体地址、库名、
/// 文件名；本文件同样不接受、不产出任何内容字段。
library;

/// 一条起播耗时样本。
class FirstFrameSample {
  /// 从 open() 下发到位置确认前进 0.5s 的毫秒数。
  final int ms;

  /// 是否命中预载池（换槽位，不重新 open）。
  final bool poolHit;

  const FirstFrameSample({required this.ms, required this.poolHit});
}

/// 一组样本的统计结果。
class FirstFrameGroup {
  final int count;
  final int medianMs;
  final int p90Ms;
  final int maxMs;

  const FirstFrameGroup({
    required this.count,
    required this.medianMs,
    required this.p90Ms,
    required this.maxMs,
  });

  static const FirstFrameGroup empty = FirstFrameGroup(
      count: 0, medianMs: 0, p90Ms: 0, maxMs: 0);

  bool get isEmpty => count == 0;

  @override
  String toString() =>
      '$count 条  中位 ${medianMs}ms  P90 ${p90Ms}ms  最大 ${maxMs}ms';
}

/// `firstframe:` 诊断行的唯一解析/统计实现。
class FirstFrameStat {
  FirstFrameStat._();

  /// 诊断行的原因前缀（写与读共用这一个常量）。
  static const String reasonPrefix = 'firstframe:';

  /// 组装播放器要写进 `pause.log` 的原因文本。
  ///
  /// 只接受毫秒数与命中标志，格式固定：`firstframe:ms=180 pool=1`。
  /// 负数毫秒按 0 处理（时钟回拨时 `difference` 可能是负的，写进日志后
  /// 解析不出负样本会污染统计）。
  static String reasonOf(int ms, {required bool poolHit}) =>
      '${reasonPrefix}ms=${ms < 0 ? 0 : ms} pool=${poolHit ? 1 : 0}';

  /// 从一条诊断行（或其中的 reason 字段）解析样本；不是起播行返回 null。
  ///
  /// 接受整行（`HH:mm:ss.SSS\tfirstframe:…`）也接受只有 reason 的片段，
  /// 因为测试与诊断页两条读法都要能用同一个函数。缺 `pool=` 时按未命中
  /// 处理——旧版本日志里没有该字段，按「冷起」归组比丢掉样本更诚实。
  static FirstFrameSample? parseLine(String line) {
    final i = line.indexOf(reasonPrefix);
    if (i < 0) return null;
    final body = line.substring(i + reasonPrefix.length);
    final ms = int.tryParse(_field(body, 'ms') ?? '');
    if (ms == null || ms < 0) return null;
    return FirstFrameSample(ms: ms, poolHit: _field(body, 'pool') == '1');
  }

  /// 解析一段多行文本（`pause.log` 的全部或尾部）。
  static List<FirstFrameSample> parse(String text) {
    final out = <FirstFrameSample>[];
    for (final line in text.split('\n')) {
      final s = parseLine(line);
      if (s != null) out.add(s);
    }
    return out;
  }

  /// 按池命中分组统计。
  static ({FirstFrameGroup cold, FirstFrameGroup hit}) summarize(
      List<FirstFrameSample> samples) {
    final cold = <int>[];
    final hit = <int>[];
    for (final s in samples) {
      (s.poolHit ? hit : cold).add(s.ms);
    }
    return (cold: _group(cold), hit: _group(hit));
  }

  /// 同一条作品重复出现的样本只留**第一次**（滑动来回时后续几条是同一
  /// 次起播的重放，重复计入会把中位数拉向那条作品的耗时）。
  ///
  /// [keyOf] 返回该样本所属作品的稳定键；返回空串表示「无从归属」，原样保留
  /// （不擅自把未知样本算成一条）。
  static List<FirstFrameSample> dedupe(
    List<FirstFrameSample> samples,
    String Function(int index) keyOf,
  ) {
    final seen = <String>{};
    final out = <FirstFrameSample>[];
    for (var i = 0; i < samples.length; i++) {
      final k = keyOf(i);
      if (k.isEmpty) {
        out.add(samples[i]);
        continue;
      }
      if (!seen.add(k)) continue;
      out.add(samples[i]);
    }
    return out;
  }

  static String? _field(String body, String name) {
        final m = RegExp(r'(?:^|\s)' + RegExp.escape(name) + r'=(\d+)').firstMatch(body);
    return m?.group(1);
  }

  /// 中位（偶数个取中间两数的下取整平均）、P90（最近秩）、最大。
  static FirstFrameGroup _group(List<int> values) {
    if (values.isEmpty) return FirstFrameGroup.empty;
    final v = List<int>.from(values)..sort();
    final n = v.length;
    final median = n.isOdd ? v[n ~/ 2] : (v[n ~/ 2 - 1] + v[n ~/ 2]) ~/ 2;
    var rank = (0.9 * n).ceil() - 1;
    if (rank < 0) rank = 0;
    if (rank >= n) rank = n - 1;
    return FirstFrameGroup(
        count: n, medianMs: median, p90Ms: v[rank], maxMs: v[n - 1]);
  }
}
