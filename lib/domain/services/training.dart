import 'dart:math' as math;

import '../models/activity.dart';
import '../models/sport.dart';
import 'stats.dart';

/// Typical RPE for an untagged session of each sport.
int _baseRpe(Sport sport) => switch (sport) {
  Sport.run => 5,
  Sport.ride => 4,
  Sport.walk => 3,
  Sport.hike => 5,
};

/// Perceived exertion used for training load: the athlete's own rating when
/// present, otherwise an estimate from the workout type and from how fast the
/// session was compared with the athlete's [typicalSpeed] for the sport.
({int rpe, bool estimated}) effectiveRpe(Activity a, {double? typicalSpeed}) {
  final own = a.perceivedExertion;
  if (own != null) return (rpe: own.clamp(1, 10), estimated: false);
  var rpe = switch (a.workoutType) {
    WorkoutType.race => 8.0,
    WorkoutType.workout => 7.0,
    WorkoutType.longRun => 6.0,
    WorkoutType.none => _baseRpe(a.sport).toDouble(),
  };
  if (typicalSpeed != null && typicalSpeed > 0 && a.activeSeconds > 0 && a.distanceMeters > 0) {
    final ratio = (a.distanceMeters / a.activeSeconds) / typicalSpeed;
    rpe += ((ratio - 1) * 10).clamp(-2.0, 2.0);
  }
  return (rpe: rpe.round().clamp(1, 10), estimated: true);
}

/// Relative effort as session-RPE training load (Foster et al. 2001):
/// RPE × active minutes. Comparable across sports, no heart rate needed.
({int score, bool estimated}) relativeEffort(Activity a, {double? typicalSpeed}) {
  final r = effectiveRpe(a, typicalSpeed: typicalSpeed);
  return (score: (r.rpe * a.activeSeconds / 60).round(), estimated: r.estimated);
}

/// Median average speed per sport over activities before [before] within
/// [days], used to judge how hard a session was without heart rate.
Map<Sport, double> typicalSpeeds(List<Activity> all, {DateTime? before, int days = 90}) {
  final end = before ?? DateTime.now();
  final start = end.subtract(Duration(days: days));
  final bySport = <Sport, List<double>>{};
  for (final a in all) {
    if (a.status != ActivityStatus.completed || a.activeSeconds <= 0 || a.distanceMeters <= 0) continue;
    if (a.startedAt.isBefore(start) || !a.startedAt.isBefore(end)) continue;
    (bySport[a.sport] ??= []).add(a.distanceMeters / a.activeSeconds);
  }
  return {for (final e in bySport.entries) e.key: (e.value..sort())[e.value.length ~/ 2]};
}

/// One day of the fitness & freshness model.
class FitnessDay {
  const FitnessDay(this.day, {required this.load, required this.fitness, required this.fatigue});
  final DateTime day;
  final double load;

  /// Chronic training load (42-day exponentially weighted average).
  final double fitness;

  /// Acute training load (7-day exponentially weighted average).
  final double fatigue;

  /// Positive: fresh; strongly negative: overreaching.
  double get form => fitness - fatigue;
}

/// Banister impulse–response model: fitness and fatigue are exponentially
/// weighted averages of daily relative effort. Returns the last [days] days
/// ending on [today]; history before that warms the model up.
List<FitnessDay> fitnessSeries(List<Activity> all, DateTime today, {int days = 90}) {
  final completed = all.where((a) => a.status == ActivityStatus.completed).toList();
  final end = DateTime(today.year, today.month, today.day);
  final windowStart = DateTime(end.year, end.month, end.day - days + 1);
  if (completed.isEmpty) {
    return [
      for (var i = 0; i < days; i++)
        FitnessDay(DateTime(windowStart.year, windowStart.month, windowStart.day + i), load: 0, fitness: 0, fatigue: 0),
    ];
  }

  final loads = <DateTime, double>{};
  for (final a in completed) {
    final speeds = typicalSpeeds(completed, before: a.startedAt);
    final day = DateTime(a.startedAt.year, a.startedAt.month, a.startedAt.day);
    loads[day] = (loads[day] ?? 0) + relativeEffort(a, typicalSpeed: speeds[a.sport]).score;
  }

  final first = loads.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  final start = first.isBefore(windowStart) ? first : windowStart;
  final kFitness = 1 - math.exp(-1 / 42), kFatigue = 1 - math.exp(-1 / 7);
  var fitness = 0.0, fatigue = 0.0;
  final result = <FitnessDay>[];
  for (var d = start; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    final load = loads[d] ?? 0;
    fitness += (load - fitness) * kFitness;
    fatigue += (load - fatigue) * kFatigue;
    if (!d.isBefore(windowStart)) result.add(FitnessDay(d, load: load, fitness: fitness, fatigue: fatigue));
  }
  return result;
}

class StreakInfo {
  const StreakInfo({
    required this.currentWeeks,
    required this.longestWeeks,
    required this.currentDays,
    required this.longestDays,
    required this.activeThisWeek,
    required this.activeToday,
  });

  final int currentWeeks;
  final int longestWeeks;
  final int currentDays;
  final int longestDays;
  final bool activeThisWeek;
  final bool activeToday;
}

/// Weekly and daily streaks. A streak stays alive until a whole week (or
/// day) passes without activity, so the current week counts only once the
/// athlete has moved in it.
StreakInfo streaks(List<Activity> all, DateTime now) {
  final dates = [
    for (final a in all)
      if (a.status == ActivityStatus.completed) a.startedAt,
  ];
  final weeks = {for (final d in dates) startOfWeek(d)};
  final days = {for (final d in dates) DateTime(d.year, d.month, d.day)};

  int current(Set<DateTime> set, DateTime latest, DateTime Function(DateTime, int) step) {
    var cursor = set.contains(latest) ? latest : step(latest, -1);
    var count = 0;
    while (set.contains(cursor)) {
      count++;
      cursor = step(cursor, -1);
    }
    return count;
  }

  int longest(Set<DateTime> set, DateTime Function(DateTime, int) step) {
    var best = 0;
    for (final d in set) {
      if (set.contains(step(d, -1))) continue; // not the start of a run
      var length = 0;
      var cursor = d;
      while (set.contains(cursor)) {
        length++;
        cursor = step(cursor, 1);
      }
      best = math.max(best, length);
    }
    return best;
  }

  DateTime weekStep(DateTime d, int n) => DateTime(d.year, d.month, d.day + 7 * n);
  DateTime dayStep(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

  final thisWeek = startOfWeek(now);
  final today = DateTime(now.year, now.month, now.day);
  return StreakInfo(
    currentWeeks: current(weeks, thisWeek, weekStep),
    longestWeeks: longest(weeks, weekStep),
    currentDays: current(days, today, dayStep),
    longestDays: longest(days, dayStep),
    activeThisWeek: weeks.contains(thisWeek),
    activeToday: days.contains(today),
  );
}

enum WeeklyEffortBand { below, onTarget, above }

/// Strava-style weekly Relative Effort total compared against the athlete's
/// prior 3-week typical range.
class WeeklyEffortSummary {
  const WeeklyEffortSummary({
    required this.currentScore,
    required this.typicalMin,
    required this.typicalMax,
    required this.dailyScores,
    required this.band,
  });

  final int currentScore;
  final int typicalMin;
  final int typicalMax;

  /// Seven entries for Monday (0) through Sunday (6) of the current week.
  final List<int> dailyScores;
  final WeeklyEffortBand band;

  String get statusLabel => switch (band) {
    WeeklyEffortBand.below => 'Di bawah rentang mingguan',
    WeeklyEffortBand.onTarget => 'Sesuai rentang mingguan',
    WeeklyEffortBand.above => 'Di atas rentang mingguan',
  };
}

WeeklyEffortSummary weeklyEffortSummary(List<Activity> all, DateTime now) {
  final completed = all.where((a) => a.status == ActivityStatus.completed).toList();
  final thisWeekStart = startOfWeek(now);
  final nextWeekStart = DateTime(thisWeekStart.year, thisWeekStart.month, thisWeekStart.day + 7);
  final speeds = typicalSpeeds(completed, before: nextWeekStart);

  int weekScore(DateTime start) {
    final end = DateTime(start.year, start.month, start.day + 7);
    var total = 0;
    for (final a in completed) {
      if (!a.startedAt.isBefore(start) && a.startedAt.isBefore(end)) {
        total += relativeEffort(a, typicalSpeed: speeds[a.sport]).score;
      }
    }
    return total;
  }

  final daily = List<int>.filled(7, 0);
  var current = 0;
  for (final a in completed) {
    if (!a.startedAt.isBefore(thisWeekStart) && a.startedAt.isBefore(nextWeekStart)) {
      final score = relativeEffort(a, typicalSpeed: speeds[a.sport]).score;
      current += score;
      final idx = a.startedAt.weekday - 1;
      if (idx >= 0 && idx < 7) daily[idx] += score;
    }
  }

  final prior = [
    for (var w = 1; w <= 3; w++)
      weekScore(DateTime(thisWeekStart.year, thisWeekStart.month, thisWeekStart.day - 7 * w)),
  ];
  final avg = prior.reduce((a, b) => a + b) / prior.length;
  final low = avg <= 0 ? 30 : (avg * 0.75).round();
  final high = avg <= 0 ? 90 : math.max(low + 20, (avg * 1.25).round());
  final band = current < low
      ? WeeklyEffortBand.below
      : current > high
      ? WeeklyEffortBand.above
      : WeeklyEffortBand.onTarget;

  return WeeklyEffortSummary(currentScore: current, typicalMin: low, typicalMax: high, dailyScores: daily, band: band);
}
