import 'dart:math' as math;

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
