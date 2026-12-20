import 'json_num.dart';

/// 余额仅作展示。能否送出由当前连接的写入响应决定。
class DropQuota {
  final int? remaining, day, week, globalDay, globalWeek;

  const DropQuota({this.remaining, this.day, this.week, this.globalDay, this.globalWeek});

  factory DropQuota.fromJson(Map data) {
    final left = data['remaining'];
    final fields = left is Map ? left : const {};
    int? count(dynamic value) {
      final n = intOrNull(value);
      return n != null && n >= 0 ? n : null;
    }

    return DropQuota(
      remaining: count(left),
      day: count(fields['dayLeft'] ?? fields['day'] ?? data['dayLeft']),
      week: count(fields['weekLeft'] ?? fields['week'] ?? data['weekLeft']),
      globalDay: count(fields['gDayLeft'] ?? data['gDayLeft']),
      globalWeek: count(fields['gWeekLeft'] ?? data['gWeekLeft']),
    );
  }

  String get suffix => [
    if (remaining != null) '剩余 $remaining',
    if (globalDay != null) '全站今日剩余 $globalDay',
    if (globalWeek != null) '全站本周剩余 $globalWeek',
    if (day != null) '该作品今日剩余 $day',
    if (week != null) '该作品本周剩余 $week',
  ].map((s) => ' · $s').join();
}
