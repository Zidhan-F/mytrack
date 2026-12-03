import 'geo_point.dart';
import 'sport.dart';

/// A stretch of road or trail whose efforts are timed automatically every
/// time an activity passes over it (personal leaderboard).
class Segment {
  const Segment({
    this.id,
    required this.name,
    required this.sport,
    required this.points,
    required this.distanceMeters,
    this.elevationGainMeters,
    this.averageGradePercent,
    required this.createdAt,
    this.sourceActivityId,
    this.starred = true,
  });

  final int? id;
  final String name;
  final Sport sport;
  final List<GeoPoint> points;
  final double distanceMeters;
  final double? elevationGainMeters;
  final double? averageGradePercent;
  final DateTime createdAt;
  final int? sourceActivityId;
  final bool starred;

  Segment copyWith({int? id, String? name, bool? starred}) => Segment(
    id: id ?? this.id,
    name: name ?? this.name,
    sport: sport,
    points: points,
    distanceMeters: distanceMeters,
    elevationGainMeters: elevationGainMeters,
    averageGradePercent: averageGradePercent,
    createdAt: createdAt,
    sourceActivityId: sourceActivityId,
    starred: starred ?? this.starred,
  );
}

/// One timed pass over a [Segment] inside an activity.
class SegmentEffort {
  const SegmentEffort({
    this.id,
    required this.segmentId,
    required this.activityId,
    required this.startIndex,
    required this.endIndex,
    required this.elapsedSeconds,
    required this.startedAt,
    this.segmentName = '',
    this.activityTitle = '',
    this.segmentDistanceMeters = 0,
  });

  final int? id;
  final int segmentId;
  final int activityId;

  /// Indices into the activity's track points.
  final int startIndex;
  final int endIndex;
  final int elapsedSeconds;
  final DateTime startedAt;

  /// Joined for display; empty when not loaded.
  final String segmentName;
  final String activityTitle;
  final double segmentDistanceMeters;
}
