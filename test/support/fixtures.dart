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
}) =>
    Activity(
      id: id,
      sport: sport,
      title: title,
      startedAt: startedAt,
      endedAt: startedAt.add(Duration(seconds: seconds)),
      activeSeconds: seconds,
      distanceMeters: points.isEmpty ? meters : totalDistance(points),
      best1kSeconds: best1k,
      best5kSeconds: best5k,
      points: points,
    );
