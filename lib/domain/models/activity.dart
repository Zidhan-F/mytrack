import 'geo_point.dart';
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

/// What kind of session this was, as tagged by the athlete.
enum WorkoutType {
  none('none', 'Umum'),
  race('race', 'Lomba'),
  longRun('long', 'Jarak jauh'),
  workout('workout', 'Latihan intensif');

  const WorkoutType(this.id, this.label);
  final String id;
  final String label;

  static WorkoutType fromId(String? id) =>
      WorkoutType.values.firstWhere((w) => w.id == id, orElse: () => WorkoutType.none);
}

/// Labels for the 1–10 perceived exertion scale (session RPE).
String exertionLabel(int rpe) => switch (rpe) {
  <= 3 => 'Mudah',
  <= 6 => 'Sedang',
  <= 8 => 'Berat',
  _ => 'Maksimal',
};

/// Personal feeling logged for the session.
enum ActivityMood {
  fresh('fresh', 'Segar'),
  normal('normal', 'Normal'),
  tired('tired', 'Lelah');

  const ActivityMood(this.id, this.label);
  final String id;
  final String label;

  static ActivityMood? fromId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final m in values) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// Weather condition logged for the session.
enum ActivityWeather {
  sunny('sunny', 'Cerah'),
  cloudy('cloudy', 'Mendung'),
  rainy('rainy', 'Hujan'),
  hot('hot', 'Panas');

  const ActivityWeather(this.id, this.label);
  final String id;
  final String label;

  static ActivityWeather? fromId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final w in values) {
      if (w.id == id) return w;
    }
    return null;
  }
}

/// A recorded or manually entered workout.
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
    this.maxSpeedMps,
    this.bestEfforts = const {},
    this.workoutType = WorkoutType.none,
    this.perceivedExertion,
    this.mood,
    this.weather,
    this.gearId,
    this.manual = false,
    this.status = ActivityStatus.completed,
    this.points = const [],
    this.summary = const [],
  });

  final int? id;
  final Sport sport;
  final String title;

  /// Free-text description written by the athlete.
  final String notes;
  final DateTime startedAt;
  final DateTime? endedAt;

  /// Moving time: pauses excluded.
  final int activeSeconds;
  final double distanceMeters;

  /// Estimated from GPS altitude; `null` when altitude data is insufficient.
  final double? elevationGainMeters;

  /// Estimated from body weight; `null` when no weight is set.
  final double? caloriesKcal;

  /// Highest sustained speed (m/s), `null` without a route.
  final double? maxSpeedMps;

  /// Fastest active time (s) per standard distance (m), see `best_efforts.dart`.
  final Map<int, int> bestEfforts;
  final WorkoutType workoutType;

  /// Session RPE 1–10 chosen by the athlete; `null` when not rated.
  final int? perceivedExertion;

  /// Optional personal feeling logged for the session.
  final ActivityMood? mood;

  /// Optional weather condition logged for the session.
  final ActivityWeather? weather;
  final int? gearId;

  /// Entered by hand: no route, no GPS-derived metrics.
  final bool manual;

  /// Simplified route for lists and the heatmap (empty for manual entries).
  final List<GeoPoint> summary;
  final ActivityStatus status;
  final List<TrackPoint> points;

  double get distanceKm => distanceMeters / 1000;

  /// Wall-clock duration including pauses.
  int get elapsedSeconds => endedAt == null ? activeSeconds : endedAt!.difference(startedAt).inSeconds;

  int? get best1kSeconds => bestEfforts[1000];
  int? get best5kSeconds => bestEfforts[5000];
  int? get best10kSeconds => bestEfforts[10000];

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
    double? maxSpeedMps,
    Map<int, int>? bestEfforts,
    WorkoutType? workoutType,
    int? perceivedExertion,
    bool clearExertion = false,
    ActivityMood? mood,
    bool clearMood = false,
    ActivityWeather? weather,
    bool clearWeather = false,
    int? gearId,
    bool clearGear = false,
    bool? manual,
    List<GeoPoint>? summary,
    ActivityStatus? status,
    List<TrackPoint>? points,
  }) => Activity(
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
    maxSpeedMps: maxSpeedMps ?? this.maxSpeedMps,
    bestEfforts: bestEfforts ?? this.bestEfforts,
    workoutType: workoutType ?? this.workoutType,
    perceivedExertion: clearExertion ? null : perceivedExertion ?? this.perceivedExertion,
    mood: clearMood ? null : mood ?? this.mood,
    weather: clearWeather ? null : weather ?? this.weather,
    gearId: clearGear ? null : gearId ?? this.gearId,
    manual: manual ?? this.manual,
    summary: summary ?? this.summary,
    status: status ?? this.status,
    points: points ?? this.points,
  );

  @override
  String toString() => 'Activity($id, ${sport.id}, $title, ${distanceMeters.toStringAsFixed(0)} m)';
}
