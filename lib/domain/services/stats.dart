import '../models/activity.dart';
import '../models/sport.dart';

enum StatsPeriod {
  week('Minggu'),
  month('Bulan'),
  year('Tahun');

  const StatsPeriod(this.label);
  final String label;
}

/// Monday 00:00 (local) of the week containing [t].
DateTime startOfWeek(DateTime t) => DateTime(t.year, t.month, t.day - (t.weekday - DateTime.monday));

class PeriodRange {
  const PeriodRange(this.start, this.end);
  final DateTime start;

  /// Exclusive.
  final DateTime end;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
}

PeriodRange rangeFor(StatsPeriod period, DateTime now, {int offset = 0}) {
  switch (period) {
    case StatsPeriod.week:
      final start = startOfWeek(now);
      final s = DateTime(start.year, start.month, start.day + 7 * offset);
      return PeriodRange(s, DateTime(s.year, s.month, s.day + 7));
    case StatsPeriod.month:
      final s = DateTime(now.year, now.month + offset);
      return PeriodRange(s, DateTime(s.year, s.month + 1));
    case StatsPeriod.year:
      final s = DateTime(now.year + offset);
      return PeriodRange(s, DateTime(s.year + 1));
  }
}

class PeriodSummary {
  const PeriodSummary({
    required this.period,
    required this.range,
    required this.activities,
    required this.distanceMeters,
    required this.activeSeconds,
    required this.buckets,
    required this.labels,
  });

  final StatsPeriod period;
  final PeriodRange range;
  final List<Activity> activities;
  final double distanceMeters;
  final int activeSeconds;

  /// Distance (m) per day (week), per week (month) or per month (year).
  final List<double> buckets;
  final List<String> labels;

  int get count => activities.length;
}

const weekdayLabels = ['S', 'S', 'R', 'K', 'J', 'S', 'M'];
const monthLabels = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

PeriodSummary summarize(List<Activity> all, StatsPeriod period, DateTime now, {int offset = 0}) {
  final range = rangeFor(period, now, offset: offset);
  final inRange = all.where((a) => a.status == ActivityStatus.completed && range.contains(a.startedAt)).toList();

  late final List<double> buckets;
  late final List<String> labels;
  switch (period) {
    case StatsPeriod.week:
      labels = weekdayLabels;
      buckets = List.filled(7, 0);
      for (final a in inRange) {
        buckets[a.startedAt.weekday - 1] += a.distanceMeters;
      }
    case StatsPeriod.month:
      final days = DateTime(range.start.year, range.start.month + 1, 0).day;
      final weeks = (days / 7).ceil();
      labels = [for (var i = 1; i <= weeks; i++) '$i'];
      buckets = List.filled(weeks, 0);
      for (final a in inRange) {
        buckets[(a.startedAt.day - 1) ~/ 7] += a.distanceMeters;
      }
    case StatsPeriod.year:
      labels = monthLabels;
      buckets = List.filled(12, 0);
      for (final a in inRange) {
        buckets[a.startedAt.month - 1] += a.distanceMeters;
      }
  }

  return PeriodSummary(
    period: period,
    range: range,
    activities: inRange,
    distanceMeters: inRange.fold(0, (sum, a) => sum + a.distanceMeters),
    activeSeconds: inRange.fold(0, (sum, a) => sum + a.activeSeconds),
    buckets: buckets,
    labels: labels,
  );
}

/// Percentage change of distance versus the previous period, `null` when the
/// previous period has no distance to compare with.
double? distanceChangePercent(List<Activity> all, StatsPeriod period, DateTime now) {
  final current = summarize(all, period, now).distanceMeters;
  final previous = summarize(all, period, now, offset: -1).distanceMeters;
  if (previous <= 0) return null;
  return (current - previous) / previous * 100;
}

class RecordEntry<T extends num> {
  const RecordEntry(this.value, this.activity);
  final T value;
  final Activity activity;
}

class SportRecords {
  const SportRecords({
    required this.sport,
    this.longestDistance,
    this.longestDuration,
    this.fastest1k,
    this.fastest5k,
    this.fastest10k,
  });

  final Sport sport;
  final RecordEntry<double>? longestDistance;
  final RecordEntry<int>? longestDuration;
  final RecordEntry<int>? fastest1k;
  final RecordEntry<int>? fastest5k;
  final RecordEntry<int>? fastest10k;

  bool get isEmpty => longestDistance == null;
}

SportRecords recordsFor(List<Activity> all, Sport sport) {
  RecordEntry<double>? distance;
  RecordEntry<int>? duration, k1, k5, k10;

  RecordEntry<int>? fastest(RecordEntry<int>? current, int? value, Activity a) {
    if (value == null || value <= 0) return current;
    return current == null || value < current.value ? RecordEntry(value, a) : current;
  }

  for (final a in all) {
    if (a.sport != sport || a.status != ActivityStatus.completed) continue;
    if (a.distanceMeters > 0 && (distance == null || a.distanceMeters > distance.value)) {
      distance = RecordEntry(a.distanceMeters, a);
    }
    if (a.activeSeconds > 0 && (duration == null || a.activeSeconds > duration.value)) {
      duration = RecordEntry(a.activeSeconds, a);
    }
    k1 = fastest(k1, a.best1kSeconds, a);
    k5 = fastest(k5, a.best5kSeconds, a);
    k10 = fastest(k10, a.best10kSeconds, a);
  }
  return SportRecords(
    sport: sport,
    longestDistance: distance,
    longestDuration: duration,
    fastest1k: k1,
    fastest5k: k5,
    fastest10k: k10,
  );
}
