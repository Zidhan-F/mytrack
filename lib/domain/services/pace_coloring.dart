import 'dart:math' as math;

import '../models/track_point.dart';
import 'geo.dart';

/// A small contiguous slice of a track with a normalised speed ratio in
/// `[0.0, 1.0]` (`0.0` = slowest percentile, `1.0` = fastest percentile).
class PaceColoredSlice {
  const PaceColoredSlice({required this.points, required this.speedRatio});
  final List<TrackPoint> points;
  final double speedRatio;
}

/// Computes smoothed, percentile-normalised pace slices for a route so slow
/// sections map to ~0.0, steady sections to ~0.5, and fast sections to ~1.0.
///
/// Segment boundaries (pauses / GPS gaps) are never bridged. Consecutive edges
/// with similar speed ratios are merged into chunks to keep map polyline counts
/// small and fast to render.
List<PaceColoredSlice> computePaceColoredSlices(List<TrackPoint> points, {int buckets = 6}) {
  if (points.length < 2) return const [];
  final rawSpeeds = <double?>[];
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    if (a.segment != b.segment) {
      rawSpeeds.add(null);
      continue;
    }
    final dt = b.elapsedSeconds - a.elapsedSeconds;
    if (dt <= 0) {
      rawSpeeds.add(null);
      continue;
    }
    final d = pointDistance(a, b);
    rawSpeeds.add(d / dt);
  }

  // Moving average over 5 neighbours inside the same segment.
  final smoothed = List<double?>.filled(rawSpeeds.length, null);
  final valid = <double>[];
  for (var i = 0; i < rawSpeeds.length; i++) {
    if (rawSpeeds[i] == null) continue;
    var sum = 0.0;
    var count = 0;
    for (var j = math.max(0, i - 2); j <= math.min(rawSpeeds.length - 1, i + 2); j++) {
      final v = rawSpeeds[j];
      if (v != null) {
        sum += v;
        count++;
      }
    }
    final avg = sum / count;
    smoothed[i] = avg;
    valid.add(avg);
  }
  if (valid.isEmpty) {
    return [
      for (final seg in segmentsOf(points))
        if (seg.length > 1) PaceColoredSlice(points: seg, speedRatio: 0.5),
    ];
  }

  valid.sort();
  final lo = valid[((valid.length - 1) * 0.1).round()];
  final hi = valid[((valid.length - 1) * 0.9).round()];
  final span = hi - lo;

  int bucketOf(double speed) {
    final norm = span <= 0.15 ? 0.5 : ((speed - lo) / span).clamp(0.0, 1.0);
    return (norm * (buckets - 1)).round().clamp(0, buckets - 1);
  }

  final slices = <PaceColoredSlice>[];
  List<TrackPoint>? currentPts;
  int? currentBucket;

  void flush() {
    if (currentPts != null && currentPts!.length > 1 && currentBucket != null) {
      slices.add(
        PaceColoredSlice(points: currentPts!, speedRatio: buckets <= 1 ? 0.5 : currentBucket! / (buckets - 1)),
      );
    }
    currentPts = null;
    currentBucket = null;
  }

  for (var i = 0; i < smoothed.length; i++) {
    final s = smoothed[i];
    if (s == null) {
      flush();
      continue;
    }
    final b = bucketOf(s);
    final p0 = points[i], p1 = points[i + 1];
    if (currentBucket == b && currentPts != null) {
      currentPts!.add(p1);
    } else {
      flush();
      currentBucket = b;
      currentPts = [p0, p1];
    }
  }
  flush();
  return slices;
}
