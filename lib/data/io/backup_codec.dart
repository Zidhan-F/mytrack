import 'dart:convert';

import '../../domain/models/activity.dart';
import '../../domain/models/gear.dart';
import '../../domain/models/geo_point.dart';
import '../../domain/models/goal.dart';
import '../../domain/models/saved_route.dart';
import '../../domain/models/segment.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/metrics.dart';

class BackupDecodeResult {
  const BackupDecodeResult(
    this.activities,
    this.invalid, {
    this.gear = const [],
    this.routes = const [],
    this.segments = const [],
    this.goals = const [],
    this.challengeJoins = const {},
  });
  final List<Activity> activities;

  /// Entries that could not be parsed and were skipped.
  final int invalid;

  /// Gear keeps the id it had in the backup; [Activity.gearId] refers to it
  /// until the importer maps it to the new local id.
  final List<Gear> gear;
  final List<SavedRoute> routes;
  final List<Segment> segments;
  final List<Goal> goals;
  final Map<String, DateTime> challengeJoins;
}

/// Everything a backup contains.
class BackupData {
  const BackupData({
    required this.activities,
    this.gear = const [],
    this.routes = const [],
    this.segments = const [],
    this.goals = const [],
    this.challengeJoins = const {},
  });
  final List<Activity> activities;
  final List<Gear> gear;
  final List<SavedRoute> routes;
  final List<Segment> segments;
  final List<Goal> goals;
  final Map<String, DateTime> challengeJoins;
}

/// JSON backup of the whole library: activities with routes, gear, saved
/// routes, segments, goals and joined challenges. Photos are not included
/// (they stay on the device); segment efforts are recomputed on import.
abstract final class BackupCodec {
  static const format = 'mytrack-backup';
  static const version = 3;

  static String encode(BackupData data, {DateTime? exportedAt}) {
    final json = {
      'format': format,
      'version': version,
      'app': 'MY TRACK',
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'activities': [for (final a in data.activities) _activityToJson(a)],
      'gear': [for (final g in data.gear) _gearToJson(g)],
      'routes': [
        for (final r in data.routes)
          {
            'name': r.name,
            'sport': r.sport.id,
            'distanceMeters': r.distanceMeters,
            if (r.elevationGainMeters != null) 'elevationGainMeters': r.elevationGainMeters,
            'createdAt': r.createdAt.toUtc().toIso8601String(),
            'points': [for (final p in r.points) p.toJson()],
          },
      ],
      'segments': [
        for (final s in data.segments)
          {
            'name': s.name,
            'sport': s.sport.id,
            'distanceMeters': s.distanceMeters,
            if (s.elevationGainMeters != null) 'elevationGainMeters': s.elevationGainMeters,
            if (s.averageGradePercent != null) 'averageGradePercent': s.averageGradePercent,
            'starred': s.starred,
            'createdAt': s.createdAt.toUtc().toIso8601String(),
            'points': [for (final p in s.points) p.toJson()],
          },
      ],
      'goals': [
        for (final g in data.goals)
          {
            if (g.sport != null) 'sport': g.sport!.id,
            'metric': g.metric.id,
            'period': g.period.id,
            'target': g.target,
            'createdAt': g.createdAt.toUtc().toIso8601String(),
          },
      ],
      'challenges': {for (final e in data.challengeJoins.entries) e.key: e.value.toUtc().toIso8601String()},
    };
    return const JsonEncoder.withIndent(null).convert(json);
  }

  /// Accepts v2–v3 backups and the v1 MVP export (a bare list of workouts).
  static BackupDecodeResult decode(String source) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const FormatException('File bukan JSON yang valid.');
    }

    final List<Object?> entries;
    var legacy = false;
    Map<String, Object?> meta = const {};
    if (root is Map<String, Object?>) {
      if (root['format'] != format) throw const FormatException('Bukan file backup MY TRACK.');
      final v = root['version'];
      if (v is! int || v > version) {
        throw const FormatException('Versi backup tidak didukung. Perbarui aplikasi.');
      }
      entries = root['activities'] as List<Object?>? ?? const [];
      meta = root;
    } else if (root is List<Object?>) {
      legacy = true;
      entries = root;
    } else {
      throw const FormatException('Struktur backup tidak dikenal.');
    }

    var invalid = 0;
    List<T> each<T>(Object? list, T Function(Map<String, Object?> j) parse) {
      final result = <T>[];
      for (final entry in (list as List<Object?>? ?? const [])) {
        try {
          result.add(parse(Map<String, Object?>.from(entry! as Map)));
        } catch (_) {
          invalid++;
        }
      }
      return result;
    }

    final activities = each(entries, legacy ? _fromLegacyJson : _activityFromJson);
    final gear = each(meta['gear'], _gearFromJson);
    final routes = each(
      meta['routes'],
      (j) => SavedRoute(
        name: (j['name']! as String).trim(),
        sport: Sport.fromId(j['sport'] as String?),
        points: [for (final p in j['points']! as List<Object?>) GeoPoint.fromJson(p)],
        distanceMeters: _nonNegativeDouble(j['distanceMeters']),
        elevationGainMeters: (j['elevationGainMeters'] as num?)?.toDouble(),
        createdAt: DateTime.parse(j['createdAt']! as String).toLocal(),
      ),
    );
    final segments = each(
      meta['segments'],
      (j) => Segment(
        name: (j['name']! as String).trim(),
        sport: Sport.fromId(j['sport'] as String?),
        points: [for (final p in j['points']! as List<Object?>) GeoPoint.fromJson(p)],
        distanceMeters: _nonNegativeDouble(j['distanceMeters']),
        elevationGainMeters: (j['elevationGainMeters'] as num?)?.toDouble(),
        averageGradePercent: (j['averageGradePercent'] as num?)?.toDouble(),
        starred: j['starred'] as bool? ?? true,
        createdAt: DateTime.parse(j['createdAt']! as String).toLocal(),
      ),
    );
    final goals = each(
      meta['goals'],
      (j) => Goal(
        sport: j['sport'] == null ? null : Sport.fromId(j['sport'] as String?),
        metric: GoalMetric.fromId(j['metric'] as String?),
        period: GoalPeriod.fromId(j['period'] as String?),
        target: _nonNegativeDouble(j['target']),
        createdAt: DateTime.parse(j['createdAt']! as String).toLocal(),
      ),
    );
    final joins = <String, DateTime>{};
    final rawJoins = meta['challenges'];
    if (rawJoins is Map) {
      for (final e in rawJoins.entries) {
        final t = DateTime.tryParse('${e.value}');
        if (t != null) joins['${e.key}'] = t.toLocal();
      }
    }
    return BackupDecodeResult(
      activities,
      invalid,
      gear: gear,
      routes: routes,
      segments: segments,
      goals: goals,
      challengeJoins: joins,
    );
  }

  static Map<String, Object?> _gearToJson(Gear g) => {
    'ref': g.id,
    'kind': g.kind.id,
    'name': g.name,
    'brand': g.brand,
    'model': g.model,
    'initialMeters': g.initialMeters,
    if (g.alertMeters != null) 'alertMeters': g.alertMeters,
    'retired': g.retired,
    'defaultFor': [for (final s in g.defaultFor) s.id],
    'createdAt': g.createdAt.toUtc().toIso8601String(),
  };

  static Gear _gearFromJson(Map<String, Object?> j) => Gear(
    id: (j['ref'] as num?)?.toInt(),
    kind: GearKind.fromId(j['kind'] as String?),
    name: (j['name']! as String).trim(),
    brand: j['brand'] as String? ?? '',
    model: j['model'] as String? ?? '',
    initialMeters: _nonNegativeDouble(j['initialMeters'] ?? 0),
    alertMeters: (j['alertMeters'] as num?)?.toDouble(),
    retired: j['retired'] as bool? ?? false,
    defaultFor: {for (final s in (j['defaultFor'] as List<Object?>? ?? const [])) Sport.fromId(s as String?)},
    createdAt: DateTime.parse(j['createdAt']! as String).toLocal(),
  );

  static Map<String, Object?> _activityToJson(Activity a) => {
    'sport': a.sport.id,
    'title': a.title,
    'notes': a.notes,
    'startedAt': a.startedAt.toUtc().toIso8601String(),
    if (a.endedAt != null) 'endedAt': a.endedAt!.toUtc().toIso8601String(),
    'activeSeconds': a.activeSeconds,
    'distanceMeters': a.distanceMeters,
    if (a.elevationGainMeters != null) 'elevationGainMeters': a.elevationGainMeters,
    if (a.caloriesKcal != null) 'caloriesKcal': a.caloriesKcal,
    if (a.maxSpeedMps != null) 'maxSpeedMps': a.maxSpeedMps,
    'bestEfforts': {for (final e in a.bestEfforts.entries) '${e.key}': e.value},
    if (a.workoutType != WorkoutType.none) 'workoutType': a.workoutType.id,
    if (a.perceivedExertion != null) 'perceivedExertion': a.perceivedExertion,
    if (a.mood != null) 'mood': a.mood!.id,
    if (a.weather != null) 'weather': a.weather!.id,
    if (a.gearId != null) 'gearRef': a.gearId,
    if (a.manual) 'manual': true,
    'points': [for (final p in a.points) p.toJson()],
  };

  static Activity _activityFromJson(Map<String, Object?> j) {
    final sport = Sport.fromId(j['sport'] as String?);
    final points = [
      for (final p in (j['points'] as List<Object?>? ?? const []))
        TrackPoint.fromJson(Map<String, Object?>.from(p! as Map)),
    ];
    final seconds = _nonNegativeInt(j['activeSeconds']);
    final meters = _nonNegativeDouble(j['distanceMeters']);
    final rpe = (j['perceivedExertion'] as num?)?.toInt();
    final rawEfforts = j['bestEfforts'];
    final activity = Activity(
      sport: sport,
      title: _title(j['title'], sport),
      notes: j['notes'] as String? ?? '',
      startedAt: DateTime.parse(j['startedAt']! as String).toLocal(),
      endedAt: j['endedAt'] == null ? null : DateTime.parse(j['endedAt']! as String).toLocal(),
      activeSeconds: seconds,
      distanceMeters: meters,
      elevationGainMeters: (j['elevationGainMeters'] as num?)?.toDouble(),
      caloriesKcal: (j['caloriesKcal'] as num?)?.toDouble(),
      maxSpeedMps: (j['maxSpeedMps'] as num?)?.toDouble(),
      bestEfforts: rawEfforts is Map
          ? {for (final e in rawEfforts.entries) int.parse('${e.key}'): (e.value as num).toInt()}
          : const {},
      workoutType: WorkoutType.fromId(j['workoutType'] as String?),
      perceivedExertion: rpe == null || rpe < 1 || rpe > 10 ? null : rpe,
      mood: ActivityMood.fromId(j['mood'] as String?),
      weather: ActivityWeather.fromId(j['weather'] as String?),
      gearId: (j['gearRef'] as num?)?.toInt(),
      manual: j['manual'] as bool? ?? false,
      points: points,
    );
    // v2 backups only carried 1/5/10 km; recompute the full set from the route.
    return rawEfforts is Map ? activity : _withMetrics(activity);
  }

  static Activity _fromLegacyJson(Map<String, Object?> j) {
    final sport = Sport.fromId(j['sport'] as String?);
    final started = DateTime.parse(j['started']! as String);
    final points = <TrackPoint>[];
    for (final raw in (j['points'] as List<Object?>? ?? const [])) {
      final p = Map<String, Object?>.from(raw! as Map);
      final second = (p['second'] as num?)?.toInt() ?? 0;
      final alt = (p['alt'] as num?)?.toDouble();
      points.add(
        TrackPoint(
          timestamp: started.add(Duration(seconds: second)),
          elapsedSeconds: second,
          latitude: (p['lat']! as num).toDouble(),
          longitude: (p['lng']! as num).toDouble(),
          accuracy: (p['acc'] as num?)?.toDouble() ?? 0,
          segment: (p['segment'] as num?)?.toInt() ?? 0,
          altitude: alt == 0 ? null : alt,
        ),
      );
    }
    final seconds = _nonNegativeInt(j['seconds']);
    return _withMetrics(
      Activity(
        sport: sport,
        title: _title(j['title'], sport),
        notes: j['notes'] as String? ?? '',
        startedAt: started,
        endedAt: started.add(Duration(seconds: seconds)),
        activeSeconds: seconds,
        distanceMeters: j['meters'] == null ? totalDistance(points) : _nonNegativeDouble(j['meters']),
        points: points,
      ),
    );
  }

  static Activity _withMetrics(Activity a) {
    final m = ActivityMetrics.compute(
      points: a.points,
      sport: a.sport,
      activeSeconds: a.activeSeconds,
      distanceMeters: a.distanceMeters,
    );
    return a.copyWith(
      elevationGainMeters: a.elevationGainMeters ?? m.elevationGainMeters,
      maxSpeedMps: m.maxSpeedMps,
      bestEfforts: m.bestEfforts,
    );
  }

  static String _title(Object? value, Sport sport) {
    final t = (value as String?)?.trim() ?? '';
    return t.isEmpty ? sport.label : t;
  }

  static int _nonNegativeInt(Object? v) {
    final n = (v! as num).toInt();
    if (n < 0) throw const FormatException('Nilai negatif');
    return n;
  }

  static double _nonNegativeDouble(Object? v) {
    final n = (v! as num).toDouble();
    if (!n.isFinite || n < 0) throw const FormatException('Nilai tidak valid');
    return n;
  }
}
