import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show BuildContext;
import 'package:provider/provider.dart';

import '../data/io/gpx_codec.dart';
import '../data/repositories/interval_repository.dart';
import '../data/repositories/library_repository.dart';
import '../domain/models/activity.dart';
import '../domain/models/gear.dart';
import '../domain/models/goal.dart';
import '../domain/models/saved_route.dart';
import '../domain/models/segment.dart';
import '../domain/models/sport.dart';
import '../domain/models/track_point.dart';
import '../domain/models/workout_plan.dart';
import '../domain/services/route_tools.dart';
import 'activities_controller.dart';
import 'segment_indexer.dart';
import 'settings_controller.dart';

/// Shoes and bikes with their distance; follows the activity history.
class GearController extends ChangeNotifier {
  GearController(this._repository, this._activities) {
    _activities.addListener(load);
  }

  final GearRepository _repository;
  final ActivitiesController _activities;

  List<GearUsage> _usage = const [];
  List<GearUsage> get usage => _usage;
  List<Gear> get active => [
    for (final u in _usage)
      if (!u.gear.retired) u.gear,
  ];

  Gear? byId(int? id) => id == null ? null : _usage.where((u) => u.gear.id == id).firstOrNull?.gear;

  /// Gear used by default when recording [sport].
  Gear? defaultFor(Sport sport) => active.where((g) => g.defaultFor.contains(sport)).firstOrNull;

  /// Active gear that fits [sport] (shoes for foot sports, bikes for rides).
  List<Gear> forSport(Sport sport) => [
    for (final g in active)
      if (g.kind.sports.contains(sport)) g,
  ];

  Future<void> load() async {
    try {
      _usage = await _repository.usage();
      notifyListeners();
    } catch (e) {
      debugPrint('MY TRACK gear load failed: $e');
    }
  }

  Future<int> save(Gear g) async {
    final id = await _repository.save(g);
    await load();
    return id;
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await _activities.load();
  }

  @override
  void dispose() {
    _activities.removeListener(load);
    super.dispose();
  }
}

/// Saved routes to follow while recording.
class RoutesController extends ChangeNotifier {
  RoutesController(this._repository);

  final RouteRepository _repository;
  List<SavedRoute> _routes = const [];
  List<SavedRoute> get routes => _routes;

  Future<void> load() async {
    try {
      _routes = await _repository.all();
      notifyListeners();
    } catch (e) {
      debugPrint('MY TRACK routes load failed: $e');
    }
  }

  /// Saves the GPS route of [a] (with points) as a reusable route.
  Future<int> addFromActivity(Activity a, String name) =>
      _add(name: name, sport: a.sport, points: a.points, gain: a.elevationGainMeters, sourceActivityId: a.id);

  /// Saves an imported GPX track or route.
  Future<int> addFromGpx(GpxTrack track, {required String name, required Sport sport}) =>
      _add(name: name, sport: sport, points: track.points, gain: null);

  Future<int> _add({
    required String name,
    required Sport sport,
    required List<TrackPoint> points,
    required double? gain,
    int? sourceActivityId,
  }) async {
    if (points.length < 2) throw const FormatException('Rute membutuhkan minimal dua titik GPS.');
    final geo = simplify([for (final p in points) geoOf(p)]);
    final id = await _repository.insert(
      SavedRoute(
        name: name,
        sport: sport,
        points: geo,
        distanceMeters: polylineLength(geo),
        elevationGainMeters: gain ?? climbOf(points).gain,
        sourceActivityId: sourceActivityId,
        createdAt: DateTime.now(),
      ),
    );
    await load();
    return id;
  }

  Future<void> rename(int id, String name) async {
    await _repository.rename(id, name);
    await load();
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await load();
  }
}

/// Segments with the athlete's best time and number of efforts on each.
class SegmentsController extends ChangeNotifier {
  SegmentsController(this._repository, this._indexer, this._activities) {
    _activities.addListener(load);
  }

  final SegmentRepository _repository;
  final SegmentIndexer _indexer;
  final ActivitiesController _activities;

  List<Segment> _segments = const [];
  Map<int, SegmentEffort> _best = const {};
  Map<int, int> _counts = const {};

  List<Segment> get segments => _segments;
  SegmentEffort? bestOf(int segmentId) => _best[segmentId];
  int effortCount(int segmentId) => _counts[segmentId] ?? 0;

  Future<void> load() async {
    try {
      final (segments, efforts) = await (_repository.all(), _repository.allEfforts()).wait;
      final best = <int, SegmentEffort>{};
      final counts = <int, int>{};
      for (final e in efforts) {
        counts[e.segmentId] = (counts[e.segmentId] ?? 0) + 1;
        final b = best[e.segmentId];
        if (b == null || e.elapsedSeconds < b.elapsedSeconds) best[e.segmentId] = e;
      }
      _segments = segments;
      _best = best;
      _counts = counts;
      notifyListeners();
    } catch (e) {
      debugPrint('MY TRACK segments load failed: $e');
    }
  }

  Future<Segment?> byId(int id) => _repository.byId(id);

  Future<List<SegmentEffort>> effortsFor(int segmentId) => _repository.effortsForSegment(segmentId);

  Future<List<SegmentEffort>> effortsInActivity(int activityId) => _repository.effortsForActivity(activityId);

  /// Creates a segment from part of an activity route and matches it against
  /// the whole history. Returns the new segment id.
  Future<int> create(Activity a, {required int startIndex, required int endIndex, required String name}) async {
    final slice = a.points.sublist(startIndex, endIndex + 1);
    final geo = simplify([for (final p in slice) geoOf(p)], toleranceMeters: 3);
    final distance = polylineLength(geo);
    if (distance < 100) throw const FormatException('Segmen minimal 100 m.');
    final climb = climbOf(slice);
    final segment = Segment(
      name: name,
      sport: a.sport,
      points: geo,
      distanceMeters: distance,
      elevationGainMeters: climb.gain,
      averageGradePercent: climb.grade,
      sourceActivityId: a.id,
      createdAt: DateTime.now(),
    );
    final id = await _repository.insert(segment);
    await _indexer.indexSegment(segment.copyWith(id: id));
    await _activities.load(); // refreshes achievement counts, then this controller
    return id;
  }

  Future<void> toggleStar(Segment s) async {
    await _repository.update(s.copyWith(starred: !s.starred));
    await load();
  }

  Future<void> rename(Segment s, String name) async {
    await _repository.update(s.copyWith(name: name));
    await load();
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await _activities.load();
  }

  @override
  void dispose() {
    _activities.removeListener(load);
    super.dispose();
  }
}

/// Goals and joined challenges. Progress is computed from the history.
class GoalsController extends ChangeNotifier {
  GoalsController(this._repository, this._settings);

  final PlanRepository _repository;
  final SettingsController _settings;

  List<Goal> _goals = const [];
  Map<String, DateTime> _joined = const {};

  List<Goal> get goals => _goals;
  Map<String, DateTime> get joined => _joined;
  bool isJoined(String challengeId) => _joined.containsKey(challengeId);

  Future<void> load() async {
    try {
      if (!_settings.weeklyGoalMigrated) {
        // v1 had a single weekly distance target in the settings.
        if ((await _repository.goals()).isEmpty) {
          await _repository.saveGoal(
            Goal(
              metric: GoalMetric.distance,
              period: GoalPeriod.week,
              target: _settings.value.weeklyGoalKm * 1000,
              createdAt: DateTime.now(),
            ),
          );
        }
        await _settings.markWeeklyGoalMigrated();
      }
      final (goals, joined) = await (_repository.goals(), _repository.joinedChallenges()).wait;
      _goals = goals;
      _joined = joined;
      notifyListeners();
    } catch (e) {
      debugPrint('MY TRACK goals load failed: $e');
    }
  }

  Future<void> saveGoal(Goal g) async {
    await _repository.saveGoal(g);
    await load();
  }

  Future<void> deleteGoal(int id) async {
    await _repository.deleteGoal(id);
    await load();
  }

  Future<void> join(String challengeId) async {
    await _repository.join(challengeId);
    await load();
  }

  Future<void> leave(String challengeId) async {
    await _repository.leave(challengeId);
    await load();
  }
}

/// Saved structured interval workouts (built-in templates + custom SQLite).
class IntervalsController extends ChangeNotifier {
  IntervalsController(this._repository);

  final IntervalRepository _repository;
  List<IntervalWorkout> _custom = const [];

  List<IntervalWorkout> get custom => _custom;
  List<IntervalWorkout> get all => [..._custom, ...IntervalWorkout.builtInPresets()];

  Future<void> load() async {
    try {
      _custom = await _repository.all();
      notifyListeners();
    } catch (e) {
      debugPrint('MY TRACK intervals load failed: $e');
    }
  }

  Future<IntervalWorkout> add(IntervalWorkout w) async {
    final id = await _repository.insert(w);
    await load();
    return _custom.firstWhere((e) => e.id == id, orElse: () => w);
  }

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await load();
  }
}

/// Reloads every store after a backup import or a full wipe.
Future<void> reloadLibrary(BuildContext context) async {
  final activities = context.read<ActivitiesController>();
  final routes = context.read<RoutesController>();
  final goals = context.read<GoalsController>();
  final intervals = context.read<IntervalsController>();
  await Future.wait([activities.load(), routes.load(), goals.load(), intervals.load()]);
}
