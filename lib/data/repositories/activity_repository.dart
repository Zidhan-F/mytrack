import 'package:sqflite/sqflite.dart';

import '../../domain/models/activity.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/metrics.dart';
import '../database/app_database.dart';

class StorageInfo {
  const StorageInfo({required this.activities, required this.points});
  final int activities;
  final int points;
}

/// Persistence for activities and their GPS routes.
///
/// An activity is inserted as [ActivityStatus.inProgress] when recording
/// starts and points are appended in batches (checkpoints), so a session can
/// be recovered if the OS kills the app. Saving flips it to completed.
class ActivityRepository {
  ActivityRepository(this._db);

  final Database _db;

  static const _table = 'activities';
  static const _points = 'track_points';

  // ---- Queries -----------------------------------------------------------

  /// Completed activities without points, newest first.
  Future<List<Activity>> completed() async {
    final rows = await _db.query(
      _table,
      where: 'status = ?',
      whereArgs: [ActivityStatus.completed.id],
      orderBy: 'started_at DESC, id DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<Activity?> byId(int id, {bool withPoints = true}) async {
    final rows = await _db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final activity = _fromRow(rows.single);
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
    final activity = _fromRow(rows.single);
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
    return StorageInfo(activities: a ?? 0, points: p ?? 0);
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
  }) =>
      _db.transaction((txn) async {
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
  }) async {
    await _db.update(
      _table,
      {
        'title': title,
        'notes': notes,
        'status': ActivityStatus.completed.id,
        'ended_at': endedAt.millisecondsSinceEpoch,
        'active_seconds': activeSeconds,
        'distance_m': distanceMeters,
        ..._metricsRow(metrics),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---- Editing -----------------------------------------------------------

  /// Inserts a completed activity with its points (used by backup import).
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
          'best_1k_s': a.best1kSeconds,
          'best_5k_s': a.best5kSeconds,
          'best_10k_s': a.best10kSeconds,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        });
        final batch = txn.batch();
        for (final p in a.points) {
          batch.insert(_points, AppDatabase.pointRow(id, p));
        }
        await batch.commit(noResult: true);
        return id;
      });

  Future<void> updateDetails(int id, {required String title, required String notes}) => _db.update(
        _table,
        {'title': title, 'notes': notes, 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );

  /// Recomputes the calorie estimate of every activity (after a weight change).
  Future<void> updateCalories(double? Function(Activity a) estimate) async {
    final list = await completed();
    final batch = _db.batch();
    for (final a in list) {
      batch.update(_table, {'calories_kcal': estimate(a)}, where: 'id = ?', whereArgs: [a.id]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> delete(int id) => _db.delete(_table, where: 'id = ?', whereArgs: [id]);

  Future<void> clearAll() => _db.transaction((txn) async {
        await txn.delete(_points);
        await txn.delete(_table);
      });

  // ---- Mapping -----------------------------------------------------------

  static Map<String, Object?> _metricsRow(ActivityMetrics m) => {
        'elevation_gain_m': m.elevationGainMeters,
        'calories_kcal': m.caloriesKcal,
        'best_1k_s': m.best1kSeconds,
        'best_5k_s': m.best5kSeconds,
        'best_10k_s': m.best10kSeconds,
      };

  static Activity _fromRow(Map<String, Object?> r) => Activity(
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
        best1kSeconds: r['best_1k_s'] as int?,
        best5kSeconds: r['best_5k_s'] as int?,
        best10kSeconds: r['best_10k_s'] as int?,
      );
}
