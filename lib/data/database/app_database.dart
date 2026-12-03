import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/metrics.dart';

/// SQLite schema and migrations. Everything stays on the device.
abstract final class AppDatabase {
  static const fileName = 'mytrack.db';

  /// v1: MVP prototype (`workouts` table with a JSON payload).
  /// v2: normalised `activities` + `track_points`, in-progress sessions.
  static const version = 2;

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    return f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => createSchema(db),
        onUpgrade: upgrade,
      ),
    );
  }

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE activities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sport TEXT NOT NULL,
        title TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER,
        active_seconds INTEGER NOT NULL DEFAULT 0,
        distance_m REAL NOT NULL DEFAULT 0,
        current_segment INTEGER NOT NULL DEFAULT 0,
        elevation_gain_m REAL,
        calories_kcal REAL,
        best_1k_s INTEGER,
        best_5k_s INTEGER,
        best_10k_s INTEGER,
        updated_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_activities_status_started ON activities(status, started_at DESC)');
    await db.execute('''
      CREATE TABLE track_points (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
        ts INTEGER NOT NULL,
        elapsed_s INTEGER NOT NULL,
        lat REAL NOT NULL,
        lng REAL NOT NULL,
        accuracy REAL NOT NULL,
        altitude REAL,
        speed REAL,
        segment INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_points_activity ON track_points(activity_id, id)');
  }

  static Future<void> upgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _migrateV1ToV2(db);
  }

  /// Moves MVP v1 JSON payload rows into the normalised schema.
  static Future<void> _migrateV1ToV2(Database db) async {
    await createSchema(db);
    final hasLegacy = (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'workouts'",
    ))
        .isNotEmpty;
    if (!hasLegacy) return;

    final rows = await db.query('workouts', orderBy: 'id');
    await db.transaction((txn) async {
      for (final row in rows) {
        final json = jsonDecode(row['payload']! as String) as Map<String, Object?>;
        final started = DateTime.parse(json['started']! as String);
        final sport = Sport.fromId(json['sport'] as String?);
        final seconds = (json['seconds'] as num?)?.toInt() ?? 0;
        final points = [
          for (final raw in (json['points'] as List<Object?>? ?? const []))
            _legacyPoint(Map<String, Object?>.from(raw! as Map), started),
        ];
        final meters = (json['meters'] as num?)?.toDouble() ?? totalDistance(points);
        final metrics = ActivityMetrics.compute(
          points: points,
          sport: sport,
          activeSeconds: seconds,
          distanceMeters: meters,
        );
        final now = DateTime.now().millisecondsSinceEpoch;
        final id = await txn.insert('activities', {
          'sport': sport.id,
          'title': (json['title'] as String?)?.trim().isNotEmpty == true ? json['title'] : sport.label,
          'notes': json['notes'] as String? ?? '',
          'status': 'completed',
          'started_at': started.millisecondsSinceEpoch,
          'ended_at': started.add(Duration(seconds: seconds)).millisecondsSinceEpoch,
          'active_seconds': seconds,
          'distance_m': meters,
          'elevation_gain_m': metrics.elevationGainMeters,
          'best_1k_s': metrics.best1kSeconds,
          'best_5k_s': metrics.best5kSeconds,
          'best_10k_s': metrics.best10kSeconds,
          'updated_at': now,
        });
        final batch = txn.batch();
        for (final point in points) {
          batch.insert('track_points', pointRow(id, point));
        }
        await batch.commit(noResult: true);
      }
      await txn.execute('DROP TABLE workouts');
    });
  }

  static TrackPoint _legacyPoint(Map<String, Object?> j, DateTime started) {
    final second = (j['second'] as num?)?.toInt() ?? 0;
    final alt = (j['alt'] as num?)?.toDouble();
    return TrackPoint(
      timestamp: started.add(Duration(seconds: second)),
      elapsedSeconds: second,
      latitude: (j['lat']! as num).toDouble(),
      longitude: (j['lng']! as num).toDouble(),
      accuracy: (j['acc'] as num?)?.toDouble() ?? 0,
      segment: (j['segment'] as num?)?.toInt() ?? 0,
      altitude: alt == 0 ? null : alt,
    );
  }

  static Map<String, Object?> pointRow(int activityId, TrackPoint p) => {
        'activity_id': activityId,
        'ts': p.timestamp.millisecondsSinceEpoch,
        'elapsed_s': p.elapsedSeconds,
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy,
        'altitude': p.altitude,
        'speed': p.speed,
        'segment': p.segment,
      };

  static TrackPoint pointFromRow(Map<String, Object?> r) => TrackPoint(
        timestamp: DateTime.fromMillisecondsSinceEpoch(r['ts']! as int),
        elapsedSeconds: r['elapsed_s']! as int,
        latitude: (r['lat']! as num).toDouble(),
        longitude: (r['lng']! as num).toDouble(),
        accuracy: (r['accuracy']! as num).toDouble(),
        altitude: (r['altitude'] as num?)?.toDouble(),
        speed: (r['speed'] as num?)?.toDouble(),
        segment: r['segment']! as int,
      );
}
