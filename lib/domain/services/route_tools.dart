import 'dart:math' as math;

import '../models/geo_point.dart';
import '../models/track_point.dart';
import 'geo.dart';
import 'metrics.dart';

GeoPoint geoOf(TrackPoint p) => GeoPoint(p.latitude, p.longitude, p.altitude);

double geoDistance(GeoPoint a, GeoPoint b) => haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude);

double polylineLength(List<GeoPoint> points) {
  var sum = 0.0;
  for (var i = 1; i < points.length; i++) {
    sum += geoDistance(points[i - 1], points[i]);
  }
  return sum;
}

/// Local planar projection (metres) around [origin]; accurate for the few
/// kilometres a segment or route check spans.
class LocalProjection {
  LocalProjection(GeoPoint origin)
    : _lat0 = origin.latitude,
      _lng0 = origin.longitude,
      _kx = math.cos(origin.latitude * math.pi / 180) * earthRadiusMeters * math.pi / 180,
      _ky = earthRadiusMeters * math.pi / 180;

  final double _lat0, _lng0, _kx, _ky;

  ({double x, double y}) project(double lat, double lng) => (x: (lng - _lng0) * _kx, y: (lat - _lat0) * _ky);
}

/// Distance (m) from point p to segment a–b in projected coordinates.
double _pointToSegment(({double x, double y}) p, ({double x, double y}) a, ({double x, double y}) b) {
  final dx = b.x - a.x, dy = b.y - a.y;
  final len2 = dx * dx + dy * dy;
  final t = len2 == 0 ? 0.0 : (((p.x - a.x) * dx + (p.y - a.y) * dy) / len2).clamp(0.0, 1.0);
  final cx = a.x + t * dx, cy = a.y + t * dy;
  return math.sqrt((p.x - cx) * (p.x - cx) + (p.y - cy) * (p.y - cy));
}

/// Douglas–Peucker simplification keeping the shape within [toleranceMeters].
List<GeoPoint> simplify(List<GeoPoint> points, {double toleranceMeters = 5}) {
  if (points.length < 3) return List.of(points);
  final proj = LocalProjection(points.first);
  final xy = [for (final p in points) proj.project(p.latitude, p.longitude)];
  final keep = List<bool>.filled(points.length, false)
    ..[0] = true
    ..[points.length - 1] = true;
  final stack = <(int, int)>[(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (from, to) = stack.removeLast();
    var maxDistance = 0.0;
    var index = -1;
    for (var i = from + 1; i < to; i++) {
      final d = _pointToSegment(xy[i], xy[from], xy[to]);
      if (d > maxDistance) {
        maxDistance = d;
        index = i;
      }
    }
    if (index > 0 && maxDistance > toleranceMeters) {
      keep[index] = true;
      stack
        ..add((from, index))
        ..add((index, to));
    }
  }
  return [
    for (var i = 0; i < points.length; i++)
      if (keep[i]) points[i],
  ];
}

/// Points sampled every [spacing] metres along a polyline (always includes
/// both ends).
List<GeoPoint> resample(List<GeoPoint> points, double spacing) {
  if (points.length < 2) return List.of(points);
  final result = [points.first];
  var carried = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    final step = geoDistance(a, b);
    var position = spacing - carried;
    while (position < step) {
      final f = position / step;
      result.add(GeoPoint(a.latitude + (b.latitude - a.latitude) * f, a.longitude + (b.longitude - a.longitude) * f));
      position += spacing;
    }
    carried = step - (position - spacing);
  }
  if (geoDistance(result.last, points.last) > 1) result.add(points.last);
  return result;
}

/// Climb and average grade of a polyline with altitudes.
({double? gain, double? grade}) climbOf(List<TrackPoint> slice) {
  final alt = smoothedAltitudes(slice);
  final distance = totalDistance(slice);
  if (alt == null || distance < 1) return (gain: computeElevationGain(slice), grade: null);
  return (gain: computeElevationGain(slice), grade: (alt.last - alt.first) / distance * 100);
}

/// A timed pass over a segment inside an activity.
class SegmentMatch {
  const SegmentMatch({required this.startIndex, required this.endIndex, required this.elapsedSeconds});
  final int startIndex;
  final int endIndex;
  final int elapsedSeconds;
}

/// Finds every pass over [segment] (in its direction) in [points].
///
/// A pass starts at the fix closest to the segment start (within
/// [tolerance]), ends at the fix closest to the segment end after covering
/// 80–150 % of the segment length without a pause or GPS gap, and must stay
/// near the whole segment: checkpoints along it are each within
/// [tolerance] + 10 m of the pass.
List<SegmentMatch> matchSegment(List<GeoPoint> segment, List<TrackPoint> points, {double tolerance = 25}) {
  if (segment.length < 2 || points.length < 2) return const [];
  final length = polylineLength(segment);
  if (length < 50) return const [];
  final bounds = GeoBounds.of(points)!;
  final slack = (tolerance + 10) / 111000;
  bool outside(GeoPoint p) =>
      p.latitude < bounds.minLat - slack ||
      p.latitude > bounds.maxLat + slack ||
      p.longitude < bounds.minLng - slack / math.max(0.1, math.cos(p.latitude * math.pi / 180)) ||
      p.longitude > bounds.maxLng + slack / math.max(0.1, math.cos(p.latitude * math.pi / 180));
  if (outside(segment.first) || outside(segment.last)) return const [];

  final start = segment.first, end = segment.last;
  final cum = cumulativeDistances(points);
  final proj = LocalProjection(start);
  final checkpoints = [
    for (final c in resample(segment, math.max(25, length / 20))) proj.project(c.latitude, c.longitude),
  ];
  final matches = <SegmentMatch>[];
  double dist(TrackPoint p, GeoPoint g) => haversineMeters(p.latitude, p.longitude, g.latitude, g.longitude);

  var i = 0;
  while (i < points.length - 1) {
    if (dist(points[i], start) > tolerance) {
      i++;
      continue;
    }
    // Closest approach to the start within this run of nearby fixes.
    var startIndex = i;
    while (i + 1 < points.length &&
        points[i + 1].segment == points[i].segment &&
        dist(points[i + 1], start) <= tolerance) {
      i++;
      if (dist(points[i], start) < dist(points[startIndex], start)) startIndex = i;
    }

    int? endIndex;
    for (var j = startIndex + 1; j < points.length; j++) {
      if (points[j].segment != points[startIndex].segment) break;
      final covered = cum[j] - cum[startIndex];
      if (covered > length * 1.5 + tolerance) break;
      if (covered >= length * 0.8 - tolerance && dist(points[j], end) <= tolerance) {
        var e = j;
        while (e + 1 < points.length &&
            points[e + 1].segment == points[j].segment &&
            dist(points[e + 1], end) < dist(points[e], end)) {
          e++;
        }
        endIndex = e;
        break;
      }
    }

    if (endIndex != null && _covers(checkpoints, points, startIndex, endIndex, proj, tolerance + 10)) {
      matches.add(
        SegmentMatch(
          startIndex: startIndex,
          endIndex: endIndex,
          elapsedSeconds: points[endIndex].elapsedSeconds - points[startIndex].elapsedSeconds,
        ),
      );
      i = endIndex + 1;
    } else {
      i = startIndex + 1;
    }
  }
  return matches;
}

bool _covers(
  List<({double x, double y})> checkpoints,
  List<TrackPoint> points,
  int from,
  int to,
  LocalProjection proj,
  double limit,
) {
  final path = [for (var k = from; k <= to; k++) proj.project(points[k].latitude, points[k].longitude)];
  for (final c in checkpoints) {
    var near = false;
    for (var k = 1; k < path.length && !near; k++) {
      near = _pointToSegment(c, path[k - 1], path[k]) <= limit;
    }
    if (!near && path.length == 1) near = _pointToSegment(c, path.first, path.first) <= limit;
    if (!near) return false;
  }
  return true;
}

/// Whether two routes follow the same path: same start and end area and
/// every sampled point of each is near the other.
bool routesSimilar(List<GeoPoint> a, List<GeoPoint> b, {double tolerance = 60}) {
  if (a.length < 2 || b.length < 2) return false;
  final la = polylineLength(a), lb = polylineLength(b);
  if (la < 200 || lb < 200 || (la - lb).abs() > math.max(la, lb) * 0.15) return false;
  if (geoDistance(a.first, b.first) > tolerance * 2.5 || geoDistance(a.last, b.last) > tolerance * 2.5) return false;
  bool near(List<GeoPoint> samples, List<GeoPoint> path) {
    final proj = LocalProjection(path.first);
    final xy = [for (final p in path) proj.project(p.latitude, p.longitude)];
    for (final s in samples) {
      final p = proj.project(s.latitude, s.longitude);
      var ok = false;
      for (var k = 1; k < xy.length && !ok; k++) {
        ok = _pointToSegment(p, xy[k - 1], xy[k]) <= tolerance;
      }
      if (!ok) return false;
    }
    return true;
  }

  final sa = resample(simplify(a), math.max(50, la / 25));
  final sb = resample(simplify(b), math.max(50, lb / 25));
  return near(sa, simplify(b)) && near(sb, simplify(a));
}

/// Removes the first and last [meters] of a track so exported files do not
/// reveal where the athlete lives or works.
List<TrackPoint> trimEnds(List<TrackPoint> points, double meters) {
  if (meters <= 0 || points.length < 2) return points;
  final cum = cumulativeDistances(points);
  if (cum.last <= meters * 2) return const [];
  return [
    for (var i = 0; i < points.length; i++)
      if (cum[i] >= meters && cum[i] <= cum.last - meters) points[i],
  ];
}

/// Where the athlete is along [route]: the distance still to go from the
/// closest point of the route, and how far away from the route they are.
({double remainingMeters, double offRouteMeters, double totalMeters}) routeProgress(
  List<GeoPoint> route,
  GeoPoint position,
) {
  if (route.length < 2) return (remainingMeters: 0, offRouteMeters: 0, totalMeters: 0);
  final proj = LocalProjection(route.first);
  final xy = [for (final p in route) proj.project(p.latitude, p.longitude)];
  final cum = List<double>.filled(route.length, 0);
  for (var i = 1; i < route.length; i++) {
    cum[i] = cum[i - 1] + geoDistance(route[i - 1], route[i]);
  }
  final p = proj.project(position.latitude, position.longitude);
  var bestDistance = double.infinity;
  var along = 0.0;
  for (var i = 1; i < xy.length; i++) {
    final a = xy[i - 1], b = xy[i];
    final dx = b.x - a.x, dy = b.y - a.y;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : (((p.x - a.x) * dx + (p.y - a.y) * dy) / len2).clamp(0.0, 1.0);
    final d = _pointToSegment(p, a, b);
    if (d < bestDistance) {
      bestDistance = d;
      along = cum[i - 1] + (cum[i] - cum[i - 1]) * t;
    }
  }
  return (remainingMeters: math.max(0, cum.last - along), offRouteMeters: bestDistance, totalMeters: cum.last);
}
