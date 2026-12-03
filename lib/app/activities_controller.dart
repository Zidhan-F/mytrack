import 'package:flutter/foundation.dart';

import '../core/photo_store.dart';
import '../data/io/gpx_codec.dart';
import '../data/repositories/activity_repository.dart';
import '../data/repositories/library_repository.dart';
import '../domain/models/activity.dart';
import '../domain/models/sport.dart';
import '../domain/services/best_efforts.dart';
import '../domain/services/geo.dart';
import '../domain/services/metrics.dart';
import '../domain/services/route_tools.dart';
import '../domain/services/training.dart';
import 'segment_indexer.dart';

/// Saved history shared by every tab, with the derived data the feed and
/// the detail page show (achievements, relative effort, cover photos).
class ActivitiesController extends ChangeNotifier {
  ActivitiesController(this._repository, {required this._segments, required this._indexer, required this._photos});

  final ActivityRepository _repository;
  final SegmentRepository _segments;
  final SegmentIndexer _indexer;
  final PhotoStore _photos;

  List<Activity> _activities = const [];
  Map<int, List<EffortAchievement>> _achievements = const {};
  Map<int, int> _segmentPodiums = const {};
  Map<int, String> _covers = const {};
  final Map<int, ({int score, bool estimated})> _effortCache = {};
  bool _loading = true;
  bool _backfilled = false;
  String? _error;

  List<Activity> get activities => _activities;
  bool get loading => _loading;
  String? get error => _error;

  /// Best-effort podiums of an activity, ranked at the time it was recorded.
  List<EffortAchievement> achievementsOf(int id) => _achievements[id] ?? const [];

  /// Best-effort plus segment podiums, shown as the trophy count on feed cards.
  int achievementCount(int id) => achievementsOf(id).length + (_segmentPodiums[id] ?? 0);

  String? coverOf(int id) => _covers[id];

  Future<void> load() async {
    try {
      if (!_backfilled) {
        _backfilled = true;
        await _repository.backfillDerived();
      }
      final (list, covers, efforts) = await (
        _repository.completed(),
        _repository.coverPhotos(),
        _segments.allEfforts(),
      ).wait;
      final podiums = segmentPodiums(efforts);
      final perActivity = <int, int>{};
      for (final e in efforts) {
        if (podiums.containsKey(e.id)) perActivity[e.activityId] = (perActivity[e.activityId] ?? 0) + 1;
      }
      _activities = list;
      _covers = covers;
      _achievements = effortAchievements(list);
      _segmentPodiums = perActivity;
      _effortCache.clear();
      _error = null;
    } catch (e) {
      _error = 'Gagal membuka penyimpanan: $e';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Relative effort (session RPE), judged against the athlete's typical
  /// speed for the sport in the 90 days before the activity.
  ({int score, bool estimated}) relativeEffortOf(Activity a) {
    final id = a.id;
    if (id == null) return relativeEffort(a);
    return _effortCache[id] ??= relativeEffort(
      a,
      typicalSpeed: typicalSpeeds(_activities, before: a.startedAt)[a.sport],
    );
  }

  /// Full activity including its route.
  Future<Activity?> detail(int id) => _repository.byId(id);

  Future<List<ActivityPhoto>> photos(int id) => _repository.photos(id);

  /// Lets the user add photos to an activity; returns how many were added.
  Future<int> addPhotos(int id, {required bool camera}) async {
    final paths = await pickPhotos(camera: camera);
    if (paths.isEmpty) return 0;
    await attachPhotos(id, paths);
    await load();
    return paths.length;
  }

  /// Picks photos before the activity exists (save screen); they are stored
  /// copies that must be attached or discarded.
  Future<List<String>> pickPhotos({required bool camera}) => _photos.pick(camera: camera);

  Future<void> attachPhotos(int id, List<String> paths) => _repository.addPhotos(id, paths);

  Future<void> discardPhotos(List<String> paths) => _photos.delete(paths);

  Future<void> removePhoto(ActivityPhoto photo) async {
    final path = await _repository.removePhoto(photo.id);
    if (path != null) await _photos.delete([path]);
    await load();
  }

  Future<void> delete(int id) async {
    final files = await _repository.delete(id);
    await _photos.delete(files);
    await load();
  }

  /// Saves edited fields; a sport change re-matches segments.
  Future<void> updateDetails(Activity a) async {
    final before = _activities.where((x) => x.id == a.id).firstOrNull;
    await _repository.updateDetails(a);
    if (before != null && before.sport != a.sport) await _indexer.indexActivity(a.id!);
    await load();
  }

  /// Recomputes calorie estimates for the whole history after a weight change.
  Future<void> recomputeCalories(double? weightKg) async {
    await _repository.updateCalories(
      (a) => estimateCalories(
        sport: a.sport,
        distanceMeters: a.distanceMeters,
        activeSeconds: a.activeSeconds,
        weightKg: weightKg,
      ),
    );
    await load();
  }

  /// Called after the tracker saved activity [id].
  Future<void> onRecorded(int id) async {
    await _indexer.indexActivity(id);
    await load();
  }

  /// Manually entered activity (no GPS route).
  Future<int> addManual(Activity a) async {
    final id = await _repository.insertCompleted(a.copyWith(manual: true));
    await load();
    return id;
  }

  /// Creates an activity from a timed GPX track. Returns `null` when the same
  /// activity is already in the history.
  Future<int?> importGpx(GpxTrack track, {required Sport sport, required String title, double? weightKg}) async {
    if (!track.hasTime || track.points.length < 2) {
      throw const FormatException('File GPX ini tidak berisi waktu, jadi hanya dapat disimpan sebagai rute.');
    }
    final points = track.points;
    final active = points.last.elapsedSeconds;
    final distance = totalDistance(points);
    final m = ActivityMetrics.compute(
      points: points,
      sport: sport,
      activeSeconds: active,
      distanceMeters: distance,
      weightKg: weightKg,
    );
    final activity = Activity(
      sport: sport,
      title: title,
      startedAt: points.first.timestamp,
      endedAt: points.last.timestamp,
      activeSeconds: active,
      distanceMeters: distance,
      elevationGainMeters: m.elevationGainMeters,
      caloriesKcal: m.caloriesKcal,
      maxSpeedMps: m.maxSpeedMps,
      bestEfforts: m.bestEfforts,
      points: points,
    );
    if (_activities.any((a) => duplicateKey(a) == duplicateKey(activity))) return null;
    final id = await _repository.insertCompleted(activity);
    await _indexer.indexActivity(id);
    await load();
    return id;
  }

  /// Earlier activities that followed the same route, newest first.
  Future<List<Activity>> similarTo(Activity a) async {
    if (a.points.length < 2) return const [];
    final mine = simplify([for (final p in a.points) geoOf(p)], toleranceMeters: 10);
    final result = <Activity>[];
    for (final candidate in await _repository.similarCandidates(a)) {
      final points = await _repository.points(candidate.id!);
      if (points.length < 2) continue;
      if (routesSimilar(mine, simplify([for (final p in points) geoOf(p)], toleranceMeters: 10))) {
        result.add(candidate);
      }
    }
    return result;
  }

  Future<StorageInfo> storageInfo() => _repository.storageInfo();

  /// Identifies the same activity across imports.
  static String duplicateKey(Activity a) =>
      '${a.sport.id}|${a.startedAt.millisecondsSinceEpoch ~/ 1000}|${a.distanceMeters.round()}';
}
