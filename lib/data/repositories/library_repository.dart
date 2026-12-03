import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/activity.dart';
import '../../domain/models/gear.dart';
import '../../domain/models/geo_point.dart';
import '../../domain/models/goal.dart';
import '../../domain/models/saved_route.dart';
import '../../domain/models/segment.dart';
import '../../domain/models/sport.dart';

String _encodePoints(List<GeoPoint> points) => jsonEncode([for (final p in points) p.toJson()]);

List<GeoPoint> _decodePoints(Object? raw) => [
  for (final p in jsonDecode(raw! as String) as List<Object?>) GeoPoint.fromJson(p),
];

int _now() => DateTime.now().millisecondsSinceEpoch;

DateTime _time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms! as int);

/// Shoes and bikes.
class GearRepository {
  GearRepository(this._db);
  final Database _db;

  Future<List<Gear>> all() async => [
    for (final r in await _db.query('gear', orderBy: 'retired, created_at')) _fromRow(r),
  ];

  /// Every gear with its distance from completed activities.
  Future<List<GearUsage>> usage() async {
    final gear = await all();
    final rows = await _db.rawQuery(
      'SELECT gear_id, SUM(distance_m) AS meters, COUNT(*) AS n, MAX(started_at) AS last '
      'FROM activities WHERE status = ? AND gear_id IS NOT NULL GROUP BY gear_id',
      [ActivityStatus.completed.id],
    );
    final byId = {for (final r in rows) r['gear_id']! as int: r};
    return [
      for (final g in gear)
        GearUsage(
          g,
          activityMeters: (byId[g.id]?['meters'] as num?)?.toDouble() ?? 0,
          activities: (byId[g.id]?['n'] as int?) ?? 0,
          lastUsed: byId[g.id]?['last'] == null ? null : _time(byId[g.id]!['last']),
        ),
    ];
  }

  Future<int> save(Gear g) async {
    final row = {
      'kind': g.kind.id,
      'name': g.name,
      'brand': g.brand,
      'model': g.model,
      'initial_m': g.initialMeters,
      'alert_m': g.alertMeters,
      'retired': g.retired ? 1 : 0,
      'default_for': g.defaultFor.map((s) => s.id).join(','),
      'created_at': g.createdAt.millisecondsSinceEpoch,
    };
    return _db.transaction((txn) async {
      // Only one default gear per sport.
      if (g.defaultFor.isNotEmpty) {
        final others = g.id == null
            ? await txn.query('gear')
            : await txn.query('gear', where: 'id != ?', whereArgs: [g.id]);
        for (final other in others) {
          final current = _sports(other['default_for']);
          final remaining = current.difference(g.defaultFor);
          if (remaining.length != current.length) {
            await txn.update(
              'gear',
              {'default_for': remaining.map((s) => s.id).join(',')},
              where: 'id = ?',
              whereArgs: [other['id']],
            );
          }
        }
      }
      if (g.id == null) return txn.insert('gear', row);
      await txn.update('gear', row, where: 'id = ?', whereArgs: [g.id]);
      return g.id!;
    });
  }

  /// Deletes gear and unlinks it from activities (their distance stays).
  Future<void> delete(int id) => _db.transaction((txn) async {
    await txn.update('activities', {'gear_id': null}, where: 'gear_id = ?', whereArgs: [id]);
    await txn.delete('gear', where: 'id = ?', whereArgs: [id]);
  });

  Future<void> clearAll() => _db.delete('gear');

  static Set<Sport> _sports(Object? raw) => {
    for (final id in (raw as String? ?? '').split(','))
      if (id.isNotEmpty) Sport.fromId(id),
  };

  static Gear _fromRow(Map<String, Object?> r) => Gear(
    id: r['id']! as int,
    kind: GearKind.fromId(r['kind'] as String?),
    name: r['name']! as String,
    brand: r['brand'] as String? ?? '',
    model: r['model'] as String? ?? '',
    initialMeters: (r['initial_m'] as num?)?.toDouble() ?? 0,
    alertMeters: (r['alert_m'] as num?)?.toDouble(),
    retired: r['retired'] == 1,
    defaultFor: _sports(r['default_for']),
    createdAt: _time(r['created_at']),
  );
}

/// Saved routes to follow while recording.
class RouteRepository {
  RouteRepository(this._db);
  final Database _db;

  Future<List<SavedRoute>> all() async => [
    for (final r in await _db.query('routes', orderBy: 'created_at DESC')) _fromRow(r),
  ];

  Future<SavedRoute?> byId(int id) async {
    final rows = await _db.query('routes', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _fromRow(rows.single);
  }

  Future<int> insert(SavedRoute r) => _db.insert('routes', {
    'name': r.name,
    'sport': r.sport.id,
    'points': _encodePoints(r.points),
    'distance_m': r.distanceMeters,
    'elevation_gain_m': r.elevationGainMeters,
    'source_activity_id': r.sourceActivityId,
    'created_at': r.createdAt.millisecondsSinceEpoch,
  });

  Future<void> rename(int id, String name) => _db.update('routes', {'name': name}, where: 'id = ?', whereArgs: [id]);

  Future<void> delete(int id) => _db.delete('routes', where: 'id = ?', whereArgs: [id]);

  Future<void> clearAll() => _db.delete('routes');

  static SavedRoute _fromRow(Map<String, Object?> r) => SavedRoute(
    id: r['id']! as int,
    name: r['name']! as String,
    sport: Sport.fromId(r['sport']! as String),
    points: _decodePoints(r['points']),
    distanceMeters: (r['distance_m']! as num).toDouble(),
    elevationGainMeters: (r['elevation_gain_m'] as num?)?.toDouble(),
    sourceActivityId: r['source_activity_id'] as int?,
    createdAt: _time(r['created_at']),
  );
}

/// Segments and the efforts matched on them.
class SegmentRepository {
  SegmentRepository(this._db);
  final Database _db;

  Future<List<Segment>> all() async => [
    for (final r in await _db.query('segments', orderBy: 'starred DESC, created_at DESC')) _fromRow(r),
  ];

  Future<Segment?> byId(int id) async {
    final rows = await _db.query('segments', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _fromRow(rows.single);
  }

  Future<int> insert(Segment s) => _db.insert('segments', {
    'name': s.name,
    'sport': s.sport.id,
    'points': _encodePoints(s.points),
    'distance_m': s.distanceMeters,
    'elevation_gain_m': s.elevationGainMeters,
    'avg_grade': s.averageGradePercent,
    'starred': s.starred ? 1 : 0,
    'source_activity_id': s.sourceActivityId,
    'created_at': s.createdAt.millisecondsSinceEpoch,
  });

  Future<void> update(Segment s) =>
      _db.update('segments', {'name': s.name, 'starred': s.starred ? 1 : 0}, where: 'id = ?', whereArgs: [s.id]);

  Future<void> delete(int id) => _db.transaction((txn) async {
    await txn.delete('segment_efforts', where: 'segment_id = ?', whereArgs: [id]);
    await txn.delete('segments', where: 'id = ?', whereArgs: [id]);
  });

  Future<void> clearAll() => _db.transaction((txn) async {
    await txn.delete('segment_efforts');
    await txn.delete('segments');
  });

  /// Efforts on a segment, fastest first.
  Future<List<SegmentEffort>> effortsForSegment(int segmentId) async => [
    for (final r in await _db.rawQuery(
      'SELECT e.*, a.title AS activity_title, s.name AS segment_name, s.distance_m AS segment_distance '
      'FROM segment_efforts e JOIN activities a ON a.id = e.activity_id JOIN segments s ON s.id = e.segment_id '
      'WHERE e.segment_id = ? ORDER BY e.elapsed_s, e.started_at',
      [segmentId],
    ))
      _effortFromRow(r),
  ];

  /// Efforts inside an activity, in the order they happened.
  Future<List<SegmentEffort>> effortsForActivity(int activityId) async => [
    for (final r in await _db.rawQuery(
      'SELECT e.*, a.title AS activity_title, s.name AS segment_name, s.distance_m AS segment_distance '
      'FROM segment_efforts e JOIN activities a ON a.id = e.activity_id JOIN segments s ON s.id = e.segment_id '
      'WHERE e.activity_id = ? ORDER BY e.start_index',
      [activityId],
    ))
      _effortFromRow(r),
  ];

  /// Every effort (lightweight) for leaderboards and achievement badges.
  Future<List<SegmentEffort>> allEfforts() async => [
    for (final r in await _db.query('segment_efforts', orderBy: 'started_at')) _effortFromRow(r),
  ];

  Future<void> replaceForSegment(int segmentId, List<SegmentEffort> efforts) => _db.transaction((txn) async {
    await txn.delete('segment_efforts', where: 'segment_id = ?', whereArgs: [segmentId]);
    for (final e in efforts) {
      await txn.insert('segment_efforts', _effortRow(e));
    }
  });

  Future<void> replaceForActivity(int activityId, List<SegmentEffort> efforts) => _db.transaction((txn) async {
    await txn.delete('segment_efforts', where: 'activity_id = ?', whereArgs: [activityId]);
    for (final e in efforts) {
      await txn.insert('segment_efforts', _effortRow(e));
    }
  });

  static Map<String, Object?> _effortRow(SegmentEffort e) => {
    'segment_id': e.segmentId,
    'activity_id': e.activityId,
    'start_index': e.startIndex,
    'end_index': e.endIndex,
    'elapsed_s': e.elapsedSeconds,
    'started_at': e.startedAt.millisecondsSinceEpoch,
  };

  static SegmentEffort _effortFromRow(Map<String, Object?> r) => SegmentEffort(
    id: r['id']! as int,
    segmentId: r['segment_id']! as int,
    activityId: r['activity_id']! as int,
    startIndex: r['start_index']! as int,
    endIndex: r['end_index']! as int,
    elapsedSeconds: r['elapsed_s']! as int,
    startedAt: _time(r['started_at']),
    activityTitle: r['activity_title'] as String? ?? '',
    segmentName: r['segment_name'] as String? ?? '',
    segmentDistanceMeters: (r['segment_distance'] as num?)?.toDouble() ?? 0,
  );

  static Segment _fromRow(Map<String, Object?> r) => Segment(
    id: r['id']! as int,
    name: r['name']! as String,
    sport: Sport.fromId(r['sport']! as String),
    points: _decodePoints(r['points']),
    distanceMeters: (r['distance_m']! as num).toDouble(),
    elevationGainMeters: (r['elevation_gain_m'] as num?)?.toDouble(),
    averageGradePercent: (r['avg_grade'] as num?)?.toDouble(),
    starred: r['starred'] == 1,
    sourceActivityId: r['source_activity_id'] as int?,
    createdAt: _time(r['created_at']),
  );
}

/// Goals and challenge participation.
class PlanRepository {
  PlanRepository(this._db);
  final Database _db;

  Future<List<Goal>> goals() async => [
    for (final r in await _db.query('goals', orderBy: 'created_at'))
      Goal(
        id: r['id']! as int,
        sport: r['sport'] == null ? null : Sport.fromId(r['sport']! as String),
        metric: GoalMetric.fromId(r['metric'] as String?),
        period: GoalPeriod.fromId(r['period'] as String?),
        target: (r['target']! as num).toDouble(),
        createdAt: _time(r['created_at']),
      ),
  ];

  Future<int> saveGoal(Goal g) async {
    final row = {
      'sport': g.sport?.id,
      'metric': g.metric.id,
      'period': g.period.id,
      'target': g.target,
      'created_at': g.createdAt.millisecondsSinceEpoch,
    };
    if (g.id == null) return _db.insert('goals', row);
    await _db.update('goals', row, where: 'id = ?', whereArgs: [g.id]);
    return g.id!;
  }

  Future<void> deleteGoal(int id) => _db.delete('goals', where: 'id = ?', whereArgs: [id]);

  Future<Map<String, DateTime>> joinedChallenges() async => {
    for (final r in await _db.query('challenge_joins')) r['id']! as String: _time(r['joined_at']),
  };

  Future<void> join(String id) =>
      _db.insert('challenge_joins', {'id': id, 'joined_at': _now()}, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<void> leave(String id) => _db.delete('challenge_joins', where: 'id = ?', whereArgs: [id]);

  /// Restores a join with its original date (backup import).
  Future<void> restoreJoin(String id, DateTime joinedAt) => _db.insert('challenge_joins', {
    'id': id,
    'joined_at': joinedAt.millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<void> clearAll() => _db.transaction((txn) async {
    await txn.delete('goals');
    await txn.delete('challenge_joins');
  });
}
