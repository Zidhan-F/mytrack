import 'dart:math' as math;

import '../models/activity.dart';
import '../models/goal.dart';
import '../models/sport.dart';
import 'stats.dart';
import 'training.dart';

/// Sums over a set of activities.
class Totals {
  const Totals({this.count = 0, this.distanceMeters = 0, this.activeSeconds = 0, this.elevationMeters = 0});
  final int count;
  final double distanceMeters;
  final int activeSeconds;
  final double elevationMeters;

  Totals add(Activity a) => Totals(
    count: count + 1,
    distanceMeters: distanceMeters + a.distanceMeters,
    activeSeconds: activeSeconds + a.activeSeconds,
    elevationMeters: elevationMeters + (a.elevationGainMeters ?? 0),
  );

  Totals scaled(double factor) => Totals(
    count: (count * factor).round(),
    distanceMeters: distanceMeters * factor,
    activeSeconds: (activeSeconds * factor).round(),
    elevationMeters: elevationMeters * factor,
  );
}

Totals totalsOf(Iterable<Activity> activities, {Sport? sport, DateTime? from, DateTime? to}) {
  var t = const Totals();
  for (final a in activities) {
    if (a.status != ActivityStatus.completed) continue;
    if (sport != null && a.sport != sport) continue;
    if (from != null && a.startedAt.isBefore(from)) continue;
    if (to != null && !a.startedAt.isBefore(to)) continue;
    t = t.add(a);
  }
  return t;
}

/// The profile statistics block: recent four-week weekly average, this year
/// and all time, for one sport.
class ProfileStats {
  const ProfileStats({
    required this.sport,
    required this.recentWeeklyAverage,
    required this.yearToDate,
    required this.allTime,
    this.longest,
  });

  final Sport sport;
  final Totals recentWeeklyAverage;
  final Totals yearToDate;
  final Totals allTime;
  final Activity? longest;
}

ProfileStats profileStats(List<Activity> all, Sport sport, DateTime now) {
  final weekStart = startOfWeek(now);
  final fourWeeksAgo = DateTime(weekStart.year, weekStart.month, weekStart.day - 21);
  Activity? longest;
  for (final a in all) {
    if (a.sport == sport && a.status == ActivityStatus.completed) {
      if (longest == null || a.distanceMeters > longest.distanceMeters) longest = a;
    }
  }
  return ProfileStats(
    sport: sport,
    recentWeeklyAverage: totalsOf(all, sport: sport, from: fourWeeksAgo).scaled(1 / 4),
    yearToDate: totalsOf(all, sport: sport, from: DateTime(now.year)),
    allTime: totalsOf(all, sport: sport),
    longest: longest,
  );
}

/// Distance per week for the last [weeks] weeks ending this week (oldest
/// first), optionally for one sport: the profile progress chart.
List<({DateTime weekStart, Totals totals})> weeklyTotals(
  List<Activity> all,
  DateTime now, {
  int weeks = 12,
  Sport? sport,
}) {
  final thisWeek = startOfWeek(now);
  return [
    for (var i = weeks - 1; i >= 0; i--)
      () {
        final start = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * i);
        final end = DateTime(start.year, start.month, start.day + 7);
        return (weekStart: start, totals: totalsOf(all, sport: sport, from: start, to: end));
      }(),
  ];
}

class GoalProgress {
  const GoalProgress(this.goal, {required this.value, required this.range, required this.expectedFraction});
  final Goal goal;
  final double value;
  final PeriodRange range;

  /// Share of the period already elapsed: where the athlete should be by now.
  final double expectedFraction;

  double get fraction => goal.target <= 0 ? 0 : (value / goal.target).clamp(0.0, 1.0);
  bool get reached => value >= goal.target;
  bool get onTrack => reached || fraction + 0.001 >= expectedFraction;
}

StatsPeriod _statsPeriod(GoalPeriod p) => switch (p) {
  GoalPeriod.week => StatsPeriod.week,
  GoalPeriod.month => StatsPeriod.month,
  GoalPeriod.year => StatsPeriod.year,
};

GoalProgress goalProgress(Goal goal, List<Activity> all, DateTime now, {int offset = 0}) {
  final range = rangeFor(_statsPeriod(goal.period), now, offset: offset);
  final t = totalsOf(all, sport: goal.sport, from: range.start, to: range.end);
  final value = switch (goal.metric) {
    GoalMetric.distance => t.distanceMeters,
    GoalMetric.time => t.activeSeconds.toDouble(),
    GoalMetric.elevation => t.elevationMeters,
    GoalMetric.count => t.count.toDouble(),
  };
  final total = range.end.difference(range.start).inSeconds;
  final elapsed = now.difference(range.start).inSeconds.clamp(0, total);
  return GoalProgress(goal, value: value, range: range, expectedFraction: offset < 0 ? 1 : elapsed / total);
}

/// "Year in Sport" recap.
class YearSummary {
  const YearSummary({
    required this.year,
    required this.totals,
    required this.activeDays,
    required this.bySport,
    required this.monthlyDistance,
    required this.longestStreakDays,
    this.longest,
    this.mostElevation,
    this.favoriteSport,
  });

  final int year;
  final Totals totals;
  final int activeDays;
  final Map<Sport, Totals> bySport;
  final List<double> monthlyDistance;
  final int longestStreakDays;
  final Activity? longest;
  final Activity? mostElevation;
  final Sport? favoriteSport;

  bool get isEmpty => totals.count == 0;

  int get busiestMonth {
    var best = 0;
    for (var m = 1; m < 12; m++) {
      if (monthlyDistance[m] > monthlyDistance[best]) best = m;
    }
    return best;
  }
}

YearSummary yearSummary(List<Activity> all, int year) {
  final inYear = [
    for (final a in all)
      if (a.status == ActivityStatus.completed && a.startedAt.year == year) a,
  ];
  var totals = const Totals();
  final bySport = <Sport, Totals>{};
  final monthly = List<double>.filled(12, 0);
  final days = <DateTime>{};
  Activity? longest, climb;
  for (final a in inYear) {
    totals = totals.add(a);
    bySport[a.sport] = (bySport[a.sport] ?? const Totals()).add(a);
    monthly[a.startedAt.month - 1] += a.distanceMeters;
    days.add(DateTime(a.startedAt.year, a.startedAt.month, a.startedAt.day));
    if (longest == null || a.distanceMeters > longest.distanceMeters) longest = a;
    if ((a.elevationGainMeters ?? 0) > (climb?.elevationGainMeters ?? 0)) climb = a;
  }
  Sport? favorite;
  for (final e in bySport.entries) {
    if (favorite == null || e.value.activeSeconds > bySport[favorite]!.activeSeconds) favorite = e.key;
  }
  return YearSummary(
    year: year,
    totals: totals,
    activeDays: days.length,
    bySport: bySport,
    monthlyDistance: monthly,
    longestStreakDays: inYear.isEmpty ? 0 : streaks(inYear, DateTime(year, 12, 31)).longestDays,
    longest: longest,
    mostElevation: climb,
    favoriteSport: favorite,
  );
}

/// Calendar weeks (Monday first) from [from] to [to] for the training log,
/// newest first, each with its activities by weekday (0 = Monday).
List<({DateTime weekStart, List<List<Activity>> days, Totals totals})> trainingLog(
  List<Activity> all,
  DateTime now, {
  int weeks = 12,
  Sport? sport,
}) {
  final thisWeek = startOfWeek(now);
  final result = <({DateTime weekStart, List<List<Activity>> days, Totals totals})>[];
  for (var i = 0; i < weeks; i++) {
    final start = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * i);
    final end = DateTime(start.year, start.month, start.day + 7);
    final days = List.generate(7, (_) => <Activity>[]);
    var totals = const Totals();
    for (final a in all) {
      if (a.status != ActivityStatus.completed || (sport != null && a.sport != sport)) continue;
      if (a.startedAt.isBefore(start) || !a.startedAt.isBefore(end)) continue;
      days[a.startedAt.weekday - 1].add(a);
      totals = totals.add(a);
    }
    result.add((weekStart: start, days: days, totals: totals));
  }
  return result;
}

/// Largest single-day distance in [log], used to scale training log dots.
double maxDayDistance(List<({DateTime weekStart, List<List<Activity>> days, Totals totals})> log) {
  var best = 0.0;
  for (final w in log) {
    for (final d in w.days) {
      best = math.max(best, d.fold(0.0, (s, a) => s + a.distanceMeters));
    }
  }
  return best;
}
