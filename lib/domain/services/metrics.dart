import 'dart:math' as math;

import '../models/sport.dart';
import '../models/track_point.dart';
import 'best_efforts.dart';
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
    this.elevationDelta,
    this.gapSeconds,
  });

  /// 1-based split number.
  final int index;
  final double distanceMeters;
  final int seconds;

  /// The trailing split shorter than one unit.
  final bool isPartial;
  final double unitMeters;

  /// Smoothed altitude change over the split (m), `null` without altitude.
  final double? elevationDelta;

  /// Grade Adjusted Pace (Minetti 2002 slope-compensated pace, s/unit), `null` without altitude.
  final double? gapSeconds;

  /// Pace normalised to one full unit, so partial splits compare fairly.
  double get paceSeconds => seconds / (distanceMeters / unitMeters);
}

/// Minetti et al. gradient factor converting actual speed on fractional [grade]
/// (`rise / run`) into equivalent flat-ground running speed multiplier.
double gapMultiplierForGrade(double grade) {
  final g = grade.clamp(-0.45, 0.45);
  final cost =
      (155.4 * math.pow(g, 5) - 30.4 * math.pow(g, 4) - 43.3 * math.pow(g, 3) + 46.3 * math.pow(g, 2) + 19.5 * g + 3.6);
  return (cost / 3.6).clamp(0.65, 3.2);
}

/// Splits per [unitMeters] using active time, interpolated at each boundary.
List<SplitTime> computeSplits(List<TrackPoint> points, {double unitMeters = 1000}) {
  if (points.length < 2) return const [];
  final cum = cumulativeDistances(points);
  final alt = smoothedAltitudes(points);
  final splits = <SplitTime>[];
  var nextMark = unitMeters;
  var lastMarkTime = points.first.elapsedSeconds.toDouble();
  var lastMarkAlt = alt?.first;

  double? altAt(int i, double fraction) => alt == null ? null : alt[i - 1] + (alt[i] - alt[i - 1]) * fraction;
  double? splitGap(double rawPace, double? elevDelta, double distMeters) {
    if (elevDelta == null || distMeters < 10) return null;
    final grade = (elevDelta / distMeters).clamp(-0.45, 0.45);
    return rawPace / gapMultiplierForGrade(grade);
  }

  for (var i = 1; i < points.length; i++) {
    while (cum[i] >= nextMark) {
      final d0 = cum[i - 1], d1 = cum[i];
      final t0 = points[i - 1].elapsedSeconds.toDouble(), t1 = points[i].elapsedSeconds.toDouble();
      final fraction = d1 > d0 ? (nextMark - d0) / (d1 - d0) : 1.0;
      final markTime = t0 + (t1 - t0) * fraction;
      final markAlt = altAt(i, fraction);
      final secs = math.max(0, (markTime - lastMarkTime).round());
      final elev = markAlt == null || lastMarkAlt == null ? null : markAlt - lastMarkAlt;
      final rawPace = secs.toDouble();
      splits.add(
        SplitTime(
          index: splits.length + 1,
          distanceMeters: unitMeters,
          seconds: secs,
          isPartial: false,
          unitMeters: unitMeters,
          elevationDelta: elev,
          gapSeconds: splitGap(rawPace, elev, unitMeters),
        ),
      );
      lastMarkTime = markTime;
      lastMarkAlt = markAlt;
      nextMark += unitMeters;
    }
  }

  final remaining = cum.last - (nextMark - unitMeters);
  final remainingSeconds = (points.last.elapsedSeconds - lastMarkTime).round();
  if (remaining >= unitMeters * 0.05 && remainingSeconds > 0) {
    final elev = alt == null || lastMarkAlt == null ? null : alt.last - lastMarkAlt;
    final rawPace = remainingSeconds / (remaining / unitMeters);
    splits.add(
      SplitTime(
        index: splits.length + 1,
        distanceMeters: remaining,
        seconds: remainingSeconds,
        isPartial: true,
        unitMeters: unitMeters,
        elevationDelta: elev,
        gapSeconds: splitGap(rawPace, elev, remaining),
      ),
    );
  }
  return splits;
}

/// Per-point altitude smoothed with a centred moving average, or `null` when
/// the device did not provide usable altitude data. Missing samples are
/// filled from their neighbours so the list aligns with [points].
List<double>? smoothedAltitudes(List<TrackPoint> points, {int window = 5}) {
  final valid = points.where((p) => p.altitude != null && p.altitude!.isFinite).length;
  if (valid < 10 || points.every((p) => (p.altitude ?? 0).abs() < 0.01)) return null;
  final raw = List<double?>.generate(points.length, (i) {
    final a = points[i].altitude;
    return a != null && a.isFinite ? a : null;
  });
  // Fill gaps with the last known value (or the first known for the head).
  final firstKnown = raw.firstWhere((a) => a != null)!;
  var last = firstKnown;
  final filled = [for (final a in raw) last = a ?? last];
  final half = window ~/ 2;
  return List<double>.generate(filled.length, (i) {
    final from = math.max(0, i - half), to = math.min(filled.length - 1, i + half);
    var sum = 0.0;
    for (var k = from; k <= to; k++) {
      sum += filled[k];
    }
    return sum / (to - from + 1);
  });
}

/// Highest speed (m/s) sustained over at least [windowSeconds] of active
/// time, so a single noisy fix cannot produce an absurd maximum.
double? maxSustainedSpeed(List<TrackPoint> points, {int windowSeconds = 10}) {
  if (points.length < 2) return null;
  final cum = cumulativeDistances(points);
  double? best;
  var i = 0;
  for (var j = 1; j < points.length; j++) {
    if (points[j].segment != points[i].segment) {
      i = j;
      continue;
    }
    while (i + 1 < j &&
        points[i + 1].segment == points[j].segment &&
        points[j].elapsedSeconds - points[i + 1].elapsedSeconds >= windowSeconds) {
      i++;
    }
    final dt = points[j].elapsedSeconds - points[i].elapsedSeconds;
    if (dt < windowSeconds) continue;
    final speed = (cum[j] - cum[i]) / dt;
    if (best == null || speed > best) best = speed;
  }
  return best;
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
  final smoothed = smoothedAltitudes(points, window: window);
  if (smoothed == null) return null;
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
    case Sport.hike:
      // Compendium of Physical Activities: hiking cross-country ≈ 6 MET.
      return 6.0 * weightKg * (activeSeconds / 3600);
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
  const ActivityMetrics({this.elevationGainMeters, this.caloriesKcal, this.maxSpeedMps, this.bestEfforts = const {}});

  final double? elevationGainMeters;
  final double? caloriesKcal;
  final double? maxSpeedMps;
  final Map<int, int> bestEfforts;

  int? get best1kSeconds => bestEfforts[1000];
  int? get best5kSeconds => bestEfforts[5000];
  int? get best10kSeconds => bestEfforts[10000];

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
      maxSpeedMps: maxSustainedSpeed(points),
      bestEfforts: cum == null ? const {} : computeBestEfforts(points, sport, cumulative: cum),
    );
  }
}
