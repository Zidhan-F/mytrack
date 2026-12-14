import 'dart:math' as math;

import '../models/activity.dart';
import '../models/sport.dart';
import '../models/track_point.dart';
import 'geo.dart';
import 'metrics.dart';

/// A sample for distance-based charts: [x] metres from the start.
class ChartSample {
  const ChartSample(this.x, this.y);
  final double x;
  final double y;
}

/// Speed (m/s) along the route, smoothed over a window of about 150 m and
/// sampled at up to [samples] evenly spaced distances. Pauses and GPS gaps
/// do not count because the cumulative distance and active time both stop.
List<ChartSample> speedProfile(List<TrackPoint> points, {int samples = 160}) {
  if (points.length < 3) return const [];
  final cum = cumulativeDistances(points);
  final total = cum.last;
  if (total < 100) return const [];
  final window = math.max(150.0, total / samples * 2);
  final step = total / samples;

  double timeAt(double d) {
    if (d <= 0) return points.first.elapsedSeconds.toDouble();
    if (d >= total) return points.last.elapsedSeconds.toDouble();
    var lo = 0, hi = cum.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (cum[mid] < d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final span = cum[hi] - cum[lo];
    final f = span <= 0 ? 0.0 : (d - cum[lo]) / span;
    return points[lo].elapsedSeconds + (points[hi].elapsedSeconds - points[lo].elapsedSeconds) * f;
  }

  final result = <ChartSample>[];
  for (var k = 0; k <= samples; k++) {
    final d = k * step;
    final from = math.max(0.0, d - window / 2), to = math.min(total, d + window / 2);
    final dt = timeAt(to) - timeAt(from);
    if (dt > 0) result.add(ChartSample(d, (to - from) / dt));
  }
  return result;
}

/// Grade Adjusted equivalent flat speed (m/s) along the route, or empty when
/// altitude is unavailable. Follows Minetti's energy cost slope model.
List<ChartSample> gapProfile(List<TrackPoint> points, {int samples = 160}) {
  if (points.length < 10) return const [];
  final alt = smoothedAltitudes(points);
  if (alt == null) return const [];
  final cum = cumulativeDistances(points);
  final total = cum.last;
  if (total < 100) return const [];
  final window = math.max(150.0, total / samples * 2);
  final step = total / samples;

  (double time, double altitude) sampleAt(double d) {
    if (d <= 0) return (points.first.elapsedSeconds.toDouble(), alt.first);
    if (d >= total) return (points.last.elapsedSeconds.toDouble(), alt.last);
    var lo = 0, hi = cum.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (cum[mid] < d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final span = cum[hi] - cum[lo];
    final f = span <= 0 ? 0.0 : (d - cum[lo]) / span;
    final t = points[lo].elapsedSeconds + (points[hi].elapsedSeconds - points[lo].elapsedSeconds) * f;
    final a = alt[lo] + (alt[hi] - alt[lo]) * f;
    return (t, a);
  }

  final result = <ChartSample>[];
  for (var k = 0; k <= samples; k++) {
    final d = k * step;
    final from = math.max(0.0, d - window / 2), to = math.min(total, d + window / 2);
    final dist = to - from;
    if (dist <= 5) continue;
    final s0 = sampleAt(from), s1 = sampleAt(to);
    final dt = s1.$1 - s0.$1;
    if (dt <= 0) continue;
    final rawSpeed = dist / dt;
    final grade = ((s1.$2 - s0.$2) / dist).clamp(-0.45, 0.45);
    result.add(ChartSample(d, rawSpeed * gapMultiplierForGrade(grade)));
  }
  return result;
}

/// Overall Grade Adjusted Pace (seconds per [unitMeters]), or `null` when
/// altitude or distance (< 50 m) is insufficient.
double? gradeAdjustedPaceSeconds(List<TrackPoint> points, {double unitMeters = 1000}) {
  if (points.length < 10) return null;
  final alt = smoothedAltitudes(points);
  if (alt == null) return null;
  final cum = cumulativeDistances(points);
  if (cum.last < 50) return null;

  var equivDist = 0.0;
  var movingSecs = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    if (a.segment != b.segment) continue;
    final dt = b.elapsedSeconds - a.elapsedSeconds;
    if (dt <= 0 || dt > 30) continue;
    final d = pointDistance(a, b);
    if (d < 0.5) continue;
    final grade = ((alt[i] - alt[i - 1]) / math.max(d, 4.0)).clamp(-0.45, 0.45);
    equivDist += d * gapMultiplierForGrade(grade);
    movingSecs += dt;
  }
  if (equivDist < 50 || movingSecs <= 0) return null;
  return movingSecs / (equivDist / unitMeters);
}

/// Smoothed altitude (m) along the route, or empty without altitude data.
List<ChartSample> elevationProfile(List<TrackPoint> points, {int samples = 160}) {
  final alt = smoothedAltitudes(points);
  if (alt == null) return const [];
  final cum = cumulativeDistances(points);
  if (cum.last < 50) return const [];
  final every = math.max(1, points.length ~/ samples);
  return [
    for (var i = 0; i < points.length; i += every) ChartSample(cum[i], alt[i]),
    if ((points.length - 1) % every != 0) ChartSample(cum.last, alt.last),
  ];
}

/// Recent speed (m/s) over the last [windowSeconds] of active time in the
/// current GPS segment, for the live "current pace" readout.
double? currentSpeed(List<TrackPoint> points, {int windowSeconds = 30}) {
  if (points.length < 2) return null;
  final last = points.last;
  var distance = 0.0;
  var k = points.length - 1;
  while (k > 0 &&
      points[k - 1].segment == last.segment &&
      last.elapsedSeconds - points[k - 1].elapsedSeconds <= windowSeconds) {
    distance += pointDistance(points[k - 1], points[k]);
    k--;
  }
  final dt = last.elapsedSeconds - points[k].elapsedSeconds;
  if (dt < 5 || distance < 5) return null;
  return distance / dt;
}

/// One bucket in a Strava-style pace / speed zone breakdown.
class PaceZoneBucket {
  const PaceZoneBucket({
    required this.zone,
    required this.label,
    required this.seconds,
    required this.fraction,
    required this.minSpeedMps,
    required this.maxSpeedMps,
  });

  /// 1 (slowest / recovery) through 5 (fastest / surge).
  final int zone;
  final String label;
  final int seconds;
  final double fraction;
  final double? minSpeedMps;
  final double? maxSpeedMps;
}

/// Estimates an athlete's threshold speed (m/s) for Strava-style pace zones from
/// historical 10K/5K efforts or top runs, defaulting to 5:00 /km (3.33 m/s).
double estimateThresholdSpeedMps(List<Activity> activities, {Sport sport = Sport.run}) {
  final candidates = <double>[];
  for (final a in activities) {
    if (a.status != ActivityStatus.completed || a.sport != sport) continue;
    final e10 = a.bestEfforts[10000];
    if (e10 != null && e10 > 0) candidates.add((10000 / e10) * 0.98);
    final e5 = a.bestEfforts[5000];
    if (e5 != null && e5 > 0) candidates.add((5000 / e5) * 0.93);
    if (a.distanceMeters >= 3000 && a.activeSeconds >= 600) {
      candidates.add((a.distanceMeters / a.activeSeconds) * 1.03);
    }
  }
  if (candidates.isEmpty) return 1000 / 300; // 5:00 /km default
  candidates.sort();
  return candidates[(candidates.length * 0.85).floor().clamp(0, candidates.length - 1)].clamp(1.6, 6.5);
}

/// Splits moving GPS time into Strava's six running pace zones anchored to
/// [thresholdSpeedMps] (or estimated from the session's median when omitted).
List<PaceZoneBucket> computePaceZones(List<TrackPoint> points, {double? thresholdSpeedMps}) {
  if (points.length < 10) return const [];
  final raw = <({double speed, int dt})>[];
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    if (a.segment != b.segment) continue;
    final dt = b.elapsedSeconds - a.elapsedSeconds;
    if (dt <= 0 || dt > 30) continue;
    final d = pointDistance(a, b);
    final v = d / dt;
    if (v < 0.3 || v > 25) continue;
    raw.add((speed: v, dt: dt));
  }
  if (raw.length < 6) return const [];

  final sorted = [for (final s in raw) s.speed]..sort();
  final threshold = (thresholdSpeedMps != null && thresholdSpeedMps > 0)
      ? thresholdSpeedMps
      : sorted[sorted.length ~/ 2] * 1.06;
  if (threshold <= 0) return const [];

  // Strava threshold speed percentages:
  // Z1 < 78%, Z2 78-88%, Z3 88-94%, Z4 94-101%, Z5 101-110%, Z6 >= 110%.
  final cuts = [threshold * 0.78, threshold * 0.88, threshold * 0.94, threshold * 1.01, threshold * 1.10];
  const labels = ['Pemulihan', 'Ketahanan', 'Tempo', 'Ambang', 'VO2 Max', 'Anaerobik'];
  final secs = List<int>.filled(6, 0);
  var total = 0;
  for (final s in raw) {
    var idx = 5;
    for (var k = 0; k < cuts.length; k++) {
      if (s.speed < cuts[k]) {
        idx = k;
        break;
      }
    }
    secs[idx] += s.dt;
    total += s.dt;
  }
  if (total <= 0) return const [];

  return [
    for (var i = 0; i < 6; i++)
      PaceZoneBucket(
        zone: i + 1,
        label: labels[i],
        seconds: secs[i],
        fraction: secs[i] / total,
        minSpeedMps: i == 0 ? null : cuts[i - 1],
        maxSpeedMps: i == 5 ? null : cuts[i],
      ),
  ];
}
