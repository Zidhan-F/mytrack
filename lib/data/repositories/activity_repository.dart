import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/activity.dart';
import '../../domain/models/geo_point.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/best_efforts.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/metrics.dart';
import '../../domain/services/route_tools.dart';
import '../database/app_database.dart';

class StorageInfo {
  const StorageInfo({required this.activities, required this.points, this.photos = 0});
  final int activities;
  final int points;
  final int photos;
}

class ActivityPhoto {
  const ActivityPhoto({required this.id, required this.activityId, required this.path});
  final int id;
  final int activityId;
  final String path;
}

/// Persistence for activities, their GPS routes, best efforts and photos.
///
/// An activity is inserted as [ActivityStatus.inProgress] when recording
/// starts and points are appended in batches (checkpoints), so a session can
/// be recovered if the OS kills the app. Saving flips it to completed.
class ActivityRepository {
  ActivityRepository(this._db);

  final Database _db;

  /// Bump when derived data (best efforts, geometry, max speed) changes so
  /// [backfillDerived] recomputes existing activities.
  static const derivedVersion = 4;

  static const _table = 'activities';
  static const _points = 'track_points';
  static const _efforts = 'best_efforts';
  static const _photos = 'photos';

  // ---- Queries -----------------------------------------------------------

  /// Completed activities without points (with best efforts), newest first.
  Future<List<Activity>> completed() async {
    final rows = await _db.query(
      _table,
      where: 'status = ?',
      whereArgs: [ActivityStatus.completed.id],
      orderBy: 'started_at DESC, id DESC',
    );
    final efforts = await _effortsByActivity();
    return [for (final r in rows) _fromRow(r, efforts[r['id']] ?? const {})];
  }

  Future<Activity?> byId(int id, {bool withPoints = true}) async {
    final rows = await _db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final activity = _fromRow(rows.single, (await _effortsByActivity(id))[id] ?? const {});
    return withPoints ? activity.copyWith(points: await points(id)) : activity;
  }

  Future<List<TrackPoint>> points(int activityId) async {
    final rows = await _db.query(_points, where: 'activity_id = ?', whereArgs: [activityId], orderBy: 'id');
    return rows.map(AppDatabase.pointFromRow).toList();
  }

  /// The most recent unfinished recording, with its points.
  Future<Activity?> findInProgress() async {
    final rows = await _db.query(
      _table,
      where: 'status = ?',
      whereArgs: [ActivityStatus.inProgress.id],
      orderBy: 'started_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final activity = _fromRow(rows.single, const {});
    return activity.copyWith(points: await points(activity.id!));
  }

  /// Segment stored with the last checkpoint of an in-progress session.
  Future<int> currentSegment(int id) async {
    final rows = await _db.query(_table, columns: ['current_segment'], where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? 0 : rows.single['current_segment']! as int;
  }

  Future<StorageInfo> storageInfo() async {
    final a = Sqflite.firstIntValue(
      await _db.rawQuery('SELECT COUNT(*) FROM $_table WHERE status = ?', [ActivityStatus.completed.id]),
    );
    final p = Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM $_points'));
    final f = Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM $_photos'));
    return StorageInfo(activities: a ?? 0, points: p ?? 0, photos: f ?? 0);
  }

  /// Activities of [a]'s sport that start and end near it and have a similar
  /// distance: candidates for "similar activities" (confirm with the route).
  Future<List<Activity>> similarCandidates(Activity a, {double startEndDegrees = 0.0025}) async {
    final rows = await _db.query(
      _table,
      columns: ['start_lat', 'start_lng', 'end_lat', 'end_lng'],
      where: 'id = ?',
      whereArgs: [a.id],
    );
    if (rows.isEmpty || rows.single['start_lat'] == null) return const [];
    final g = rows.single;
    double v(String k) => (g[k]! as num).toDouble();
    final d = startEndDegrees;
    final candidates = await _db.query(
      _table,
      where:
          'status = ? AND sport = ? AND id != ? AND manual = 0 AND distance_m BETWEEN ? AND ? '
          'AND start_lat BETWEEN ? AND ? AND start_lng BETWEEN ? AND ? '
          'AND end_lat BETWEEN ? AND ? AND end_lng BETWEEN ? AND ?',
      whereArgs: [
        ActivityStatus.completed.id,
        a.sport.id,
        a.id,
        a.distanceMeters * 0.85,
        a.distanceMeters * 1.15,
        v('start_lat') - d,
        v('start_lat') + d,
        v('start_lng') - d,
        v('start_lng') + d,
        v('end_lat') - d,
        v('end_lat') + d,
        v('end_lng') - d,
        v('end_lng') + d,
      ],
      orderBy: 'started_at DESC',
    );
    final efforts = await _effortsByActivity();
    return [for (final r in candidates) _fromRow(r, efforts[r['id']] ?? const {})];
  }

  /// Ids of completed GPS activities of [sport] whose bounds contain both
  /// ends of a segment: the only ones worth matching against it.
  Future<List<int>> idsCovering(Sport sport, GeoBounds segmentBounds, {double slackDegrees = 0.0005}) async {
    final b = segmentBounds;
    final rows = await _db.query(
      _table,
      columns: ['id'],
      where:
          'status = ? AND sport = ? AND manual = 0 AND min_lat <= ? AND max_lat >= ? AND min_lng <= ? AND max_lng >= ?',
      whereArgs: [
        ActivityStatus.completed.id,
        sport.id,
        b.minLat + slackDegrees,
        b.maxLat - slackDegrees,
        b.minLng + slackDegrees,
        b.maxLng - slackDegrees,
      ],
    );
    return [for (final r in rows) r['id']! as int];
  }

  // ---- Recording session -------------------------------------------------

  Future<int> createSession(Sport sport, DateTime startedAt) => _db.insert(_table, {
    'sport': sport.id,
    'title': sport.label,
    'status': ActivityStatus.inProgress.id,
    'started_at': startedAt.millisecondsSinceEpoch,
    'updated_at': DateTime.now().millisecondsSinceEpoch,
  });

  /// Appends [newPoints] and stores the running totals in one transaction.
  Future<void> checkpoint(
    int id, {
    required List<TrackPoint> newPoints,
    required int activeSeconds,
    required double distanceMeters,
    required int segment,
  }) => _db.transaction((txn) async {
    final batch = txn.batch();
    for (final p in newPoints) {
      batch.insert(_points, AppDatabase.pointRow(id, p));
    }
    batch.update(
      _table,
      {
        'active_seconds': activeSeconds,
        'distance_m': distanceMeters,
        'current_segment': segment,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await batch.commit(noResult: true);
  });

  Future<void> completeSession(
    int id, {
    required String title,
    required String notes,
    required DateTime endedAt,
    required int activeSeconds,
    required double distanceMeters,
    required ActivityMetrics metrics,
    required List<TrackPoint> points,
    WorkoutType workoutType = WorkoutType.none,
    int? perceivedExertion,
    ActivityMood? mood,
    ActivityWeather? weather,
    int? gearId,
  }) => _db.transaction((txn) async {
    await txn.update(
      _table,
      {
        'title': title,
        'notes': notes,
        'status': ActivityStatus.completed.id,
        'ended_at': endedAt.millisecondsSinceEpoch,
        'active_seconds': activeSeconds,
        'distance_m': distanceMeters,
        'workout_type': workoutType.id,
        'rpe': perceivedExertion,
        'mood': mood?.id,
        'weather': weather?.id,
        'gear_id': gearId,
        ..._metricsRow(metrics),
        ..._geometryRow(points),
        'derived_v': derivedVersion,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _writeEfforts(txn, id, metrics.bestEfforts);
  });

  // ---- Editing -----------------------------------------------------------

  /// Inserts a completed activity with its points (manual entry, GPX and
  /// backup import). Derived values must already be on [a].
  Future<int> insertCompleted(Activity a) => _db.transaction((txn) async {
    final id = await txn.insert(_table, {
      'sport': a.sport.id,
      'title': a.title,
      'notes': a.notes,
      'status': ActivityStatus.completed.id,
      'started_at': a.startedAt.millisecondsSinceEpoch,
      'ended_at': a.endedAt?.millisecondsSinceEpoch,
      'active_seconds': a.activeSeconds,
      'distance_m': a.distanceMeters,
      'current_segment': a.points.isEmpty ? 0 : a.points.last.segment,
      'elevation_gain_m': a.elevationGainMeters,
      'calories_kcal': a.caloriesKcal,
      'max_speed_mps': a.maxSpeedMps,
      'workout_type': a.workoutType.id,
      'rpe': a.perceivedExertion,
      'mood': a.mood?.id,
      'weather': a.weather?.id,
      'gear_id': a.gearId,
      'manual': a.manual ? 1 : 0,
      ..._geometryRow(a.points),
      'derived_v': derivedVersion,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    });
    final batch = txn.batch();
    for (final p in a.points) {
      batch.insert(_points, AppDatabase.pointRow(id, p));
    }
    await batch.commit(noResult: true);
    await _writeEfforts(txn, id, a.bestEfforts);
    return id;
  });

  /// Saves the editable fields of [a]. Changing the sport recomputes best
  /// efforts, whose distances depend on the sport.
  Future<void> updateDetails(Activity a) async {
    final before = await byId(a.id!, withPoints: false);
    await _db.update(
      _table,
      {
        'title': a.title,
        'notes': a.notes,
        'sport': a.sport.id,
        'workout_type': a.workoutType.id,
        'rpe': a.perceivedExertion,
        'mood': a.mood?.id,
        'weather': a.weather?.id,
        'gear_id': a.gearId,
        if (before != null && before.sport != a.sport) 'derived_v': 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [a.id],
    );
    if (before != null && before.sport != a.sport) await backfillDerived();
  }

  /// Recomputes the calorie estimate of every activity (after a weight change).
  Future<void> updateCalories(double? Function(Activity a) estimate) async {
    final list = await completed();
    final batch = _db.batch();
    for (final a in list) {
      batch.update(_table, {'calories_kcal': estimate(a)}, where: 'id = ?', whereArgs: [a.id]);
    }
    await batch.commit(noResult: true);
  }

  /// Recomputes derived data for activities saved by an older app version.
  /// Returns how many activities were updated.
  Future<int> backfillDerived() async {
    final stale = await _db.query(
      _table,
      columns: ['id', 'sport', 'manual'],
      where: 'status = ? AND derived_v < ?',
      whereArgs: [ActivityStatus.completed.id, derivedVersion],
    );
    for (final row in stale) {
      final id = row['id']! as int;
      final pts = row['manual'] == 1 ? const <TrackPoint>[] : await points(id);
      final sport = Sport.fromId(row['sport']! as String);
      final cum = pts.length < 2 ? null : cumulativeDistances(pts);
      await _db.transaction((txn) async {
        await txn.update(
          _table,
          {if (cum != null) 'max_speed_mps': maxSustainedSpeed(pts), ..._geometryRow(pts), 'derived_v': derivedVersion},
          where: 'id = ?',
          whereArgs: [id],
        );
        await _writeEfforts(txn, id, cum == null ? const {} : computeBestEfforts(pts, sport, cumulative: cum));
      });
    }
    return stale.length;
  }

  /// Deletes the activity (route, efforts and photo rows cascade) and returns
  /// the photo files that the caller should remove from disk.
  Future<List<String>> delete(int id) async {
    final files = [for (final p in await photos(id)) p.path];
    await _db.delete(_table, where: 'id = ?', whereArgs: [id]);
    return files;
  }

  Future<List<String>> clearAll() async {
    final files = [
      for (final r in await _db.query(_photos, columns: ['path'])) r['path']! as String,
    ];
    await _db.transaction((txn) async {
      await txn.delete(_photos);
      await txn.delete('segment_efforts');
      await txn.delete(_efforts);
      await txn.delete(_points);
      await txn.delete(_table);
    });
    return files;
  }

  // ---- Photos ------------------------------------------------------------

  Future<List<ActivityPhoto>> photos(int activityId) async {
    final rows = await _db.query(_photos, where: 'activity_id = ?', whereArgs: [activityId], orderBy: 'id');
    return [
      for (final r in rows) ActivityPhoto(id: r['id']! as int, activityId: activityId, path: r['path']! as String),
    ];
  }

  /// First photo of every activity that has one, for feed cards.
  Future<Map<int, String>> coverPhotos() async {
    final rows = await _db.rawQuery(
      'SELECT activity_id, path FROM $_photos WHERE id IN (SELECT MIN(id) FROM $_photos GROUP BY activity_id)',
    );
    return {for (final r in rows) r['activity_id']! as int: r['path']! as String};
  }

  Future<void> addPhotos(int activityId, List<String> paths) async {
    final batch = _db.batch();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final path in paths) {
      batch.insert(_photos, {'activity_id': activityId, 'path': path, 'created_at': now});
    }
    await batch.commit(noResult: true);
  }

  /// Removes a photo row and returns its file path.
  Future<String?> removePhoto(int photoId) async {
    final rows = await _db.query(_photos, where: 'id = ?', whereArgs: [photoId]);
    if (rows.isEmpty) return null;
    await _db.delete(_photos, where: 'id = ?', whereArgs: [photoId]);
    return rows.single['path']! as String;
  }

  // ---- Mapping -----------------------------------------------------------

  Future<Map<int, Map<int, int>>> _effortsByActivity([int? id]) async {
    final rows = id == null
        ? await _db.query(_efforts)
        : await _db.query(_efforts, where: 'activity_id = ?', whereArgs: [id]);
    final result = <int, Map<int, int>>{};
    for (final r in rows) {
      (result[r['activity_id']! as int] ??= {})[r['distance_m']! as int] = r['seconds']! as int;
    }
    return result;
  }

  static Future<void> _writeEfforts(DatabaseExecutor db, int id, Map<int, int> efforts) async {
    await db.delete(_efforts, where: 'activity_id = ?', whereArgs: [id]);
    for (final e in efforts.entries) {
      await db.insert(_efforts, {'activity_id': id, 'distance_m': e.key, 'seconds': e.value});
    }
  }

  static Map<String, Object?> _metricsRow(ActivityMetrics m) => {
    'elevation_gain_m': m.elevationGainMeters,
    'calories_kcal': m.caloriesKcal,
    'max_speed_mps': m.maxSpeedMps,
  };

  static Map<String, Object?> _geometryRow(List<TrackPoint> pts) {
    final b = GeoBounds.of(pts);
    if (b == null) return const {};
    return {
      'summary_polyline': encodeSummary(pts),
      'start_lat': pts.first.latitude,
      'start_lng': pts.first.longitude,
      'end_lat': pts.last.latitude,
      'end_lng': pts.last.longitude,
      'min_lat': b.minLat,
      'min_lng': b.minLng,
      'max_lat': b.maxLat,
      'max_lng': b.maxLng,
    };
  }

  static Activity _fromRow(Map<String, Object?> r, Map<int, int> efforts) => Activity(
    id: r['id']! as int,
    sport: Sport.fromId(r['sport']! as String),
    title: r['title']! as String,
    notes: r['notes'] as String? ?? '',
    status: ActivityStatus.fromId(r['status']! as String),
    startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at']! as int),
    endedAt: r['ended_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['ended_at']! as int),
    activeSeconds: r['active_seconds']! as int,
    distanceMeters: (r['distance_m']! as num).toDouble(),
    elevationGainMeters: (r['elevation_gain_m'] as num?)?.toDouble(),
    caloriesKcal: (r['calories_kcal'] as num?)?.toDouble(),
    maxSpeedMps: (r['max_speed_mps'] as num?)?.toDouble(),
    bestEfforts: efforts,
    workoutType: WorkoutType.fromId(r['workout_type'] as String?),
    perceivedExertion: r['rpe'] as int?,
    mood: ActivityMood.fromId(r['mood'] as String?),
    weather: ActivityWeather.fromId(r['weather'] as String?),
    gearId: r['gear_id'] as int?,
    manual: r['manual'] == 1,
    summary: decodeSummary(r['summary_polyline']),
  );

  /// Simplified route stored with the activity (≈15 m tolerance, at most
  /// ~400 points) so lists can draw it without loading every GPS fix.
  static String encodeSummary(List<TrackPoint> pts) {
    var tolerance = 15.0;
    var line = simplify([for (final p in pts) geoOf(p)], toleranceMeters: tolerance);
    while (line.length > 400) {
      tolerance *= 2;
      line = simplify(line, toleranceMeters: tolerance);
    }
    return jsonEncode([
      for (final p in line) [double.parse(p.latitude.toStringAsFixed(5)), double.parse(p.longitude.toStringAsFixed(5))],
    ]);
  }

  static List<GeoPoint> decodeSummary(Object? raw) {
    if (raw is! String || raw.isEmpty) return const [];
    try {
      return [for (final p in jsonDecode(raw) as List<Object?>) GeoPoint.fromJson(p)];
    } on Object {
      return const [];
    }
  }
}
