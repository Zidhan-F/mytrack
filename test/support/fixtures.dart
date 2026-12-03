import 'dart:math' as math;

import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/models/track_point.dart';
import 'package:mytrack/domain/services/geo.dart';

/// Metres per degree of longitude on the equator for our earth radius.
const metersPerDegree = 111195.08;

/// Straight eastward track on the equator: one point every [stepSeconds]
/// at [speedMps], starting at [startLng].
List<TrackPoint> straightTrack({
  required int count,
  double speedMps = 3,
  int stepSeconds = 2,
  int segment = 0,
  double startLng = 0,
  int startElapsed = 0,
  DateTime? start,
  double? Function(int i)? altitude,
}) {
  final t0 = start ?? DateTime.utc(2026, 12, 1, 6);
  return List.generate(count, (i) {
    final meters = speedMps * stepSeconds * i;
    return TrackPoint(
      timestamp: t0.add(Duration(seconds: startElapsed + stepSeconds * i)),
      elapsedSeconds: startElapsed + stepSeconds * i,
      latitude: 0,
      longitude: startLng + meters / metersPerDegree,
      accuracy: 5,
      segment: segment,
      altitude: altitude?.call(i),
    );
  });
}

Activity activity({
  int? id,
  Sport sport = Sport.run,
  required DateTime startedAt,
  double meters = 5000,
  int seconds = 1800,
  String title = 'Lari pagi',
  int? best1k,
  int? best5k,
  List<TrackPoint> points = const [],
  double? elevation,
  int? rpe,
  WorkoutType workoutType = WorkoutType.none,
  int? gearId,
}) => Activity(
  id: id,
  sport: sport,
  title: title,
  startedAt: startedAt,
  endedAt: startedAt.add(Duration(seconds: seconds)),
  activeSeconds: seconds,
  distanceMeters: points.isEmpty ? meters : totalDistance(points),
  bestEfforts: {1000: ?best1k, 5000: ?best5k},
  elevationGainMeters: elevation,
  perceivedExertion: rpe,
  workoutType: workoutType,
  gearId: gearId,
  points: points,
);

/// A wobbly loop around central Jakarta, roughly [count] × 2 s at [speedMps].
List<TrackPoint> loopTrack({required int count, required double speedMps, required DateTime start}) {
  const centerLat = -6.2, centerLng = 106.82;
  final total = count * 2 * speedMps;
  final radius = total / (2 * math.pi * 1.06);
  return List.generate(count, (i) {
    final theta = 2 * math.pi * i / (count - 1);
    final r = radius * (1 + 0.22 * math.sin(3 * theta));
    final north = r * math.sin(theta), east = r * math.cos(theta) * 1.4;
    return TrackPoint(
      timestamp: start.add(Duration(seconds: i * 2)),
      elapsedSeconds: i * 2,
      latitude: centerLat + north / metersPerDegree,
      longitude: centerLng + east / (metersPerDegree * math.cos(centerLat * math.pi / 180)),
      accuracy: 4,
      segment: 0,
      altitude: 18 + 9 * math.sin(theta * 2),
    );
  });
}

/// A track along [waypoints] given in metres (east, north) from the origin on
/// the equator, one fix every [stepSeconds] at [speedMps].
List<TrackPoint> pathTrack(
  List<(double, double)> waypoints, {
  double speedMps = 4,
  int stepSeconds = 2,
  int segment = 0,
  int startElapsed = 0,
  DateTime? start,
}) {
  final t0 = start ?? DateTime.utc(2026, 12, 1, 6);
  final step = speedMps * stepSeconds;
  final result = <TrackPoint>[];
  var elapsed = startElapsed;
  void add(double east, double north) {
    result.add(
      TrackPoint(
        timestamp: t0.add(Duration(seconds: elapsed)),
        elapsedSeconds: elapsed,
        latitude: north / metersPerDegree,
        longitude: east / metersPerDegree,
        accuracy: 5,
        segment: segment,
      ),
    );
    elapsed += stepSeconds;
  }

  add(waypoints.first.$1, waypoints.first.$2);
  var carried = 0.0;
  for (var i = 1; i < waypoints.length; i++) {
    final (x0, y0) = waypoints[i - 1];
    final (x1, y1) = waypoints[i];
    final length = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
    var position = step - carried;
    while (position <= length) {
      final f = position / length;
      add(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f);
      position += step;
    }
    carried = length - (position - step);
  }
  return result;
}
