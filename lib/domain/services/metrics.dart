import 'dart:math' as math;

import '../models/sport.dart';
import '../models/track_point.dart';
import 'geo.dart';

/// Seconds per [unitMeters] (e.g. per km); `null` when the distance is too
/// short for a meaningful pace.
double? paceSeconds(double meters, int seconds, {double unitMeters = 1000}) {
  if (meters < 10 || seconds <= 0) return null;
  return seconds / (meters / unitMeters);
}

/// Units (e.g. km) per hour; `null` when no time elapsed.
double? speedPerHour(double meters, int seconds, {double unitMeters = 1000}) {
  if (seconds <= 0) return null;
  return (meters / unitMeters) / (seconds / 3600);
}

class SplitTime {
  const SplitTime({
    required this.index,
    required this.distanceMeters,
    required this.seconds,
    required this.isPartial,
    required this.unitMeters,
  });

  /// 1-based split number.
  final int index;
  final double distanceMeters;
  final int seconds;

  /// The trailing split shorter than one unit.
  final bool isPartial;
  final double unitMeters;

  /// Pace normalised to one full unit, so partial splits compare fairly.
  double get paceSeconds => seconds / (distanceMeters / unitMeters);
}

/// Splits per [unitMeters] using active time, interpolated at each boundary.
List<SplitTime> computeSplits(List<TrackPoint> points, {double unitMeters = 1000}) {
  if (points.length < 2) return const [];
  final cum = cumulativeDistances(points);
  final splits = <SplitTime>[];
  var nextMark = unitMeters;
  var lastMarkTime = points.first.elapsedSeconds.toDouble();

  for (var i = 1; i < points.length; i++) {
    while (cum[i] >= nextMark) {
      final d0 = cum[i - 1], d1 = cum[i];
      final t0 = points[i - 1].elapsedSeconds.toDouble(), t1 = points[i].elapsedSeconds.toDouble();
      final fraction = d1 > d0 ? (nextMark - d0) / (d1 - d0) : 1.0;
      final markTime = t0 + (t1 - t0) * fraction;
      splits.add(
        SplitTime(
          index: splits.length + 1,
          distanceMeters: unitMeters,
          seconds: math.max(0, (markTime - lastMarkTime).round()),
          isPartial: false,
          unitMeters: unitMeters,
        ),
      );
      lastMarkTime = markTime;
      nextMark += unitMeters;
    }
  }

  final remaining = cum.last - (nextMark - unitMeters);
  final remainingSeconds = (points.last.elapsedSeconds - lastMarkTime).round();
  if (remaining >= unitMeters * 0.05 && remainingSeconds > 0) {
    splits.add(
      SplitTime(
        index: splits.length + 1,
        distanceMeters: remaining,
        seconds: remainingSeconds,
        isPartial: true,
        unitMeters: unitMeters,
      ),
    );
  }
  return splits;
}

/// Fastest active time to cover [targetMeters] anywhere in the activity.
int? bestEffortSeconds(List<TrackPoint> points, double targetMeters, {List<double>? cumulative}) {
  if (points.length < 2) return null;
  final cum = cumulative ?? cumulativeDistances(points);
  if (cum.last < targetMeters) return null;

  double? best;
  var i = 0;
  for (var j = 1; j < points.length; j++) {
    if (cum[j] < targetMeters) continue;
    while (i + 1 < j && cum[j] - cum[i + 1] >= targetMeters) {
      i++;
    }
    final startDistance = cum[j] - targetMeters;
    final d0 = cum[i], d1 = cum[i + 1];
    final t0 = points[i].elapsedSeconds.toDouble(), t1 = points[i + 1].elapsedSeconds.toDouble();
    final fraction = d1 > d0 ? ((startDistance - d0) / (d1 - d0)).clamp(0.0, 1.0) : 0.0;
    final startTime = t0 + (t1 - t0) * fraction;
    final effort = points[j].elapsedSeconds - startTime;
    if (effort > 0 && (best == null || effort < best)) best = effort;
  }
  return best?.round();
}

/// Estimated cumulative climb from GPS altitude, or `null` when the device
/// did not provide usable altitude data. Smoothed with a moving average and
/// a hysteresis threshold to ignore GPS altitude noise.
double? computeElevationGain(List<TrackPoint> points, {double threshold = 3, int window = 5}) {
  final altitudes = [
    for (final p in points)
      if (p.altitude != null && p.altitude!.isFinite) p.altitude!,
  ];
  if (altitudes.length < 10 || altitudes.every((a) => a.abs() < 0.01)) return null;

  final half = window ~/ 2;
  final smoothed = List<double>.generate(altitudes.length, (i) {
    final from = math.max(0, i - half), to = math.min(altitudes.length - 1, i + half);
    var sum = 0.0;
    for (var k = from; k <= to; k++) {
      sum += altitudes[k];
    }
    return sum / (to - from + 1);
  });

  var gain = 0.0;
  var reference = smoothed.first;
  for (final value in smoothed.skip(1)) {
    if (value - reference >= threshold) {
      gain += value - reference;
      reference = value;
    } else if (reference - value >= threshold) {
      reference = value;
    }
  }
  return gain;
}

/// Rough calorie estimate (kcal). Running/walking use the ACSM metabolic
/// equations on flat ground; cycling uses speed-based MET bands. Always label
/// the result as an estimate in the UI.
double? estimateCalories({
  required Sport sport,
  required double distanceMeters,
  required int activeSeconds,
  required double? weightKg,
}) {
  if (weightKg == null || weightKg <= 0 || activeSeconds <= 0) return null;
  final minutes = activeSeconds / 60;
  final metersPerMinute = distanceMeters / minutes;
  switch (sport) {
    case Sport.run:
      // VO2 (ml/kg/min) = 0.2·v + 3.5; ≈5 kcal per litre O2.
      final vo2 = 0.2 * metersPerMinute + 3.5;
      return vo2 * weightKg / 1000 * 5 * minutes;
    case Sport.walk:
      final vo2 = 0.1 * metersPerMinute + 3.5;
      return vo2 * weightKg / 1000 * 5 * minutes;
    case Sport.ride:
      final kmh = metersPerMinute * 60 / 1000;
      final met = kmh < 16
          ? 4.0
          : kmh < 19
          ? 6.8
          : kmh < 22
          ? 8.0
          : kmh < 25
          ? 10.0
          : 12.0;
      return met * weightKg * (activeSeconds / 3600);
  }
}

/// Derived values stored with a saved activity.
class ActivityMetrics {
  const ActivityMetrics({
    this.elevationGainMeters,
    this.caloriesKcal,
    this.best1kSeconds,
    this.best5kSeconds,
    this.best10kSeconds,
  });

  final double? elevationGainMeters;
  final double? caloriesKcal;
  final int? best1kSeconds;
  final int? best5kSeconds;
  final int? best10kSeconds;

  static ActivityMetrics compute({
    required List<TrackPoint> points,
    required Sport sport,
    required int activeSeconds,
    required double distanceMeters,
    double? weightKg,
  }) {
    final cum = points.length < 2 ? null : cumulativeDistances(points);
    return ActivityMetrics(
      elevationGainMeters: computeElevationGain(points),
      caloriesKcal: estimateCalories(
        sport: sport,
        distanceMeters: distanceMeters,
        activeSeconds: activeSeconds,
        weightKg: weightKg,
      ),
      best1kSeconds: cum == null ? null : bestEffortSeconds(points, 1000, cumulative: cum),
      best5kSeconds: cum == null ? null : bestEffortSeconds(points, 5000, cumulative: cum),
      best10kSeconds: cum == null ? null : bestEffortSeconds(points, 10000, cumulative: cum),
    );
  }
}
