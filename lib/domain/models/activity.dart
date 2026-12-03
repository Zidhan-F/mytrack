import 'sport.dart';
import 'track_point.dart';

enum ActivityStatus {
  /// Being recorded (or recovered after the app was killed).
  inProgress('in_progress'),

  /// Saved by the user.
  completed('completed');

  const ActivityStatus(this.id);
  final String id;

  static ActivityStatus fromId(String id) =>
      ActivityStatus.values.firstWhere((s) => s.id == id, orElse: () => ActivityStatus.completed);
}

/// A recorded workout.
///
/// Lists load activities without [points] (summaries); the detail screen
/// loads the route separately. Derived metrics are computed once when the
/// activity is saved or imported (see `ActivityMetrics`).
class Activity {
  const Activity({
    this.id,
    required this.sport,
    required this.title,
    this.notes = '',
    required this.startedAt,
    this.endedAt,
    required this.activeSeconds,
    required this.distanceMeters,
    this.elevationGainMeters,
    this.caloriesKcal,
    this.best1kSeconds,
    this.best5kSeconds,
    this.best10kSeconds,
    this.status = ActivityStatus.completed,
    this.points = const [],
  });

  final int? id;
  final Sport sport;
  final String title;
  final String notes;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int activeSeconds;
  final double distanceMeters;

  /// Estimated from GPS altitude; `null` when altitude data is insufficient.
  final double? elevationGainMeters;

  /// Estimated from body weight; `null` when no weight is set.
  final double? caloriesKcal;
  final int? best1kSeconds;
  final int? best5kSeconds;
  final int? best10kSeconds;
  final ActivityStatus status;
  final List<TrackPoint> points;

  double get distanceKm => distanceMeters / 1000;

  Activity copyWith({
    int? id,
    Sport? sport,
    String? title,
    String? notes,
    DateTime? startedAt,
    DateTime? endedAt,
    int? activeSeconds,
    double? distanceMeters,
    double? elevationGainMeters,
    double? caloriesKcal,
    int? best1kSeconds,
    int? best5kSeconds,
    int? best10kSeconds,
    ActivityStatus? status,
    List<TrackPoint>? points,
  }) =>
      Activity(
        id: id ?? this.id,
        sport: sport ?? this.sport,
        title: title ?? this.title,
        notes: notes ?? this.notes,
        startedAt: startedAt ?? this.startedAt,
        endedAt: endedAt ?? this.endedAt,
        activeSeconds: activeSeconds ?? this.activeSeconds,
        distanceMeters: distanceMeters ?? this.distanceMeters,
        elevationGainMeters: elevationGainMeters ?? this.elevationGainMeters,
        caloriesKcal: caloriesKcal ?? this.caloriesKcal,
        best1kSeconds: best1kSeconds ?? this.best1kSeconds,
        best5kSeconds: best5kSeconds ?? this.best5kSeconds,
        best10kSeconds: best10kSeconds ?? this.best10kSeconds,
        status: status ?? this.status,
        points: points ?? this.points,
      );

  @override
  String toString() => 'Activity($id, ${sport.id}, $title, ${distanceMeters.toStringAsFixed(0)} m)';
}
