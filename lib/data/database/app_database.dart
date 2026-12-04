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
  /// v3: best efforts table, gear, routes, segments + efforts, photos, goals,
  ///     challenge joins; activity tags (workout type, RPE, gear) and cached
  ///     geometry (start/end, bounds) for matching.
  /// v4: personal journal fields (mood, weather) on activities and saved
  ///     structured interval workouts (`interval_workouts` table).
  static const version = 4;

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    return f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await _createV2(db);
          await _migrateV2ToV3(db);
          await _migrateV3ToV4(db);
        },
        onUpgrade: upgrade,
      ),
    );
  }

  /// Schema as of v2; v3 is applied on top so fresh installs and upgrades
  /// end up identical.
  static Future<void> _createV2(DatabaseExecutor db) async {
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
    if (oldVersion < 2 && newVersion >= 2) await _migrateV1ToV2(db);
    if (oldVersion < 3 && newVersion >= 3) await _migrateV2ToV3(db);
    if (oldVersion < 4 && newVersion >= 4) await _migrateV3ToV4(db);
  }

  static Future<void> _migrateV3ToV4(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE activities ADD COLUMN mood TEXT');
    await db.execute('ALTER TABLE activities ADD COLUMN weather TEXT');
    await db.execute('''
      CREATE TABLE interval_workouts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sport TEXT NOT NULL,
        steps TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
  }

  static Future<void> _migrateV2ToV3(DatabaseExecutor db) async {
    for (final column in [
      "workout_type TEXT NOT NULL DEFAULT 'none'",
      'rpe INTEGER',
      'gear_id INTEGER',
      'manual INTEGER NOT NULL DEFAULT 0',
      'max_speed_mps REAL',
      'start_lat REAL',
      'start_lng REAL',
      'end_lat REAL',
      'end_lng REAL',
      'min_lat REAL',
      'min_lng REAL',
      'max_lat REAL',
      'max_lng REAL',
      // Simplified route (JSON) for feed cards and the heatmap.
      'summary_polyline TEXT',
      // Version of derived data (best efforts, geometry); stale rows are
      // recomputed by ActivityRepository.backfillDerived.
      'derived_v INTEGER NOT NULL DEFAULT 0',
    ]) {
      await db.execute('ALTER TABLE activities ADD COLUMN $column');
    }
    await db.execute('''
      CREATE TABLE best_efforts (
        activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
        distance_m INTEGER NOT NULL,
        seconds INTEGER NOT NULL,
        PRIMARY KEY (activity_id, distance_m)
      )''');
    for (final (column, meters) in [('best_1k_s', 1000), ('best_5k_s', 5000), ('best_10k_s', 10000)]) {
      await db.execute(
        'INSERT INTO best_efforts (activity_id, distance_m, seconds) '
        'SELECT id, $meters, $column FROM activities WHERE $column IS NOT NULL',
      );
    }
    await db.execute('''
      CREATE TABLE gear (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        name TEXT NOT NULL,
        brand TEXT NOT NULL DEFAULT '',
        model TEXT NOT NULL DEFAULT '',
        initial_m REAL NOT NULL DEFAULT 0,
        alert_m REAL,
        retired INTEGER NOT NULL DEFAULT 0,
        default_for TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE routes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sport TEXT NOT NULL,
        points TEXT NOT NULL,
        distance_m REAL NOT NULL,
        elevation_gain_m REAL,
        source_activity_id INTEGER,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE segments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sport TEXT NOT NULL,
        points TEXT NOT NULL,
        distance_m REAL NOT NULL,
        elevation_gain_m REAL,
        avg_grade REAL,
        starred INTEGER NOT NULL DEFAULT 1,
        source_activity_id INTEGER,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE segment_efforts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        segment_id INTEGER NOT NULL REFERENCES segments(id) ON DELETE CASCADE,
        activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
        start_index INTEGER NOT NULL,
        end_index INTEGER NOT NULL,
        elapsed_s INTEGER NOT NULL,
        started_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_efforts_segment ON segment_efforts(segment_id, elapsed_s)');
    await db.execute('CREATE INDEX idx_efforts_activity ON segment_efforts(activity_id)');
    await db.execute('''
      CREATE TABLE photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
        path TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_photos_activity ON photos(activity_id)');
    await db.execute('''
      CREATE TABLE goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sport TEXT,
        metric TEXT NOT NULL,
        period TEXT NOT NULL,
        target REAL NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE TABLE challenge_joins (id TEXT PRIMARY KEY, joined_at INTEGER NOT NULL)');
  }

  /// Moves MVP v1 JSON payload rows into the normalised schema.
  static Future<void> _migrateV1ToV2(Database db) async {
    await _createV2(db);
    final hasLegacy = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'workouts'"))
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
