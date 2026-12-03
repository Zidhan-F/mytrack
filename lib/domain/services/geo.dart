import 'dart:math' as math;

import '../models/track_point.dart';

const double earthRadiusMeters = 6371008.8;

/// Great-circle distance in metres (haversine).
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const rad = math.pi / 180;
  final dLat = (lat2 - lat1) * rad;
  final dLng = (lng2 - lng1) * rad;
  final a =
      math.pow(math.sin(dLat / 2), 2) + math.cos(lat1 * rad) * math.cos(lat2 * rad) * math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusMeters * math.asin(math.sqrt(a.clamp(0, 1).toDouble()));
}

double pointDistance(TrackPoint a, TrackPoint b) => haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude);

/// Sum of distances between consecutive points of the same segment.
/// Segment boundaries (pauses, GPS gaps) are never bridged.
double totalDistance(List<TrackPoint> points) {
  var sum = 0.0;
  for (var i = 1; i < points.length; i++) {
    if (points[i].segment == points[i - 1].segment) {
      sum += pointDistance(points[i - 1], points[i]);
    }
  }
  return sum;
}

/// Cumulative distance at every point (segment-aware), same length as [points].
List<double> cumulativeDistances(List<TrackPoint> points) {
  final result = List<double>.filled(points.length, 0);
  for (var i = 1; i < points.length; i++) {
    final step = points[i].segment == points[i - 1].segment ? pointDistance(points[i - 1], points[i]) : 0.0;
    result[i] = result[i - 1] + step;
  }
  return result;
}

/// Groups points into drawable polylines, one per segment.
List<List<TrackPoint>> segmentsOf(List<TrackPoint> points) {
  final groups = <List<TrackPoint>>[];
  for (final p in points) {
    if (groups.isEmpty || groups.last.last.segment != p.segment) {
      groups.add([p]);
    } else {
      groups.last.add(p);
    }
  }
  return groups;
}

class GeoBounds {
  const GeoBounds(this.minLat, this.minLng, this.maxLat, this.maxLng);
  final double minLat, minLng, maxLat, maxLng;

  double get centerLat => (minLat + maxLat) / 2;
  double get centerLng => (minLng + maxLng) / 2;
  bool get isPoint => (maxLat - minLat).abs() < 1e-6 && (maxLng - minLng).abs() < 1e-6;

  static GeoBounds? of(List<TrackPoint> points) => ofCoordinates([for (final p in points) (p.latitude, p.longitude)]);

  /// Bounds of `(latitude, longitude)` pairs.
  static GeoBounds? ofCoordinates(Iterable<(double, double)> coordinates) {
    if (coordinates.isEmpty) return null;
    var (minLat, minLng) = coordinates.first;
    var maxLat = minLat, maxLng = minLng;
    for (final (lat, lng) in coordinates) {
      minLat = math.min(minLat, lat);
      maxLat = math.max(maxLat, lat);
      minLng = math.min(minLng, lng);
      maxLng = math.max(maxLng, lng);
    }
    return GeoBounds(minLat, minLng, maxLat, maxLng);
  }
}
