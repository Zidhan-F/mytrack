import '../data/repositories/activity_repository.dart';
import '../data/repositories/library_repository.dart';
import '../domain/models/segment.dart';
import '../domain/models/track_point.dart';
import '../domain/services/geo.dart';
import '../domain/services/route_tools.dart';

/// Keeps segment efforts in sync with activities: a new segment is matched
/// against every activity that could contain it, and a new activity against
/// every segment of its sport.
class SegmentIndexer {
  SegmentIndexer(this._activities, this._segments);

  final ActivityRepository _activities;
  final SegmentRepository _segments;

  static GeoBounds? _boundsOf(Segment s) =>
      GeoBounds.ofCoordinates([for (final p in s.points) (p.latitude, p.longitude)]);

  /// Matches [segment] (already stored) against the history; returns the
  /// number of efforts found.
  Future<int> indexSegment(Segment segment) async {
    final bounds = _boundsOf(segment);
    if (segment.id == null || bounds == null) return 0;
    final efforts = <SegmentEffort>[];
    for (final id in await _activities.idsCovering(segment.sport, bounds)) {
      final points = await _activities.points(id);
      efforts.addAll(_efforts(segment, id, points));
    }
    await _segments.replaceForSegment(segment.id!, efforts);
    return efforts.length;
  }

  /// Matches one activity against every segment of its sport.
  Future<int> indexActivity(int activityId) async {
    final activity = await _activities.byId(activityId);
    if (activity == null || activity.points.length < 2) {
      await _segments.replaceForActivity(activityId, const []);
      return 0;
    }
    final bounds = GeoBounds.of(activity.points)!;
    const slack = 0.0005;
    final efforts = <SegmentEffort>[];
    for (final s in await _segments.all()) {
      if (s.sport != activity.sport || s.id == null) continue;
      final b = _boundsOf(s);
      if (b == null ||
          b.minLat < bounds.minLat - slack ||
          b.maxLat > bounds.maxLat + slack ||
          b.minLng < bounds.minLng - slack ||
          b.maxLng > bounds.maxLng + slack) {
        continue;
      }
      efforts.addAll(_efforts(s, activityId, activity.points));
    }
    await _segments.replaceForActivity(activityId, efforts);
    return efforts.length;
  }

  static List<SegmentEffort> _efforts(Segment s, int activityId, List<TrackPoint> points) => [
    for (final m in matchSegment(s.points, points))
      SegmentEffort(
        segmentId: s.id!,
        activityId: activityId,
        startIndex: m.startIndex,
        endIndex: m.endIndex,
        elapsedSeconds: m.elapsedSeconds,
        startedAt: points[m.startIndex].timestamp,
      ),
  ];
}
