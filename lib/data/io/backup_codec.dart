import 'dart:convert';

import '../../domain/models/activity.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/metrics.dart';

class BackupDecodeResult {
  const BackupDecodeResult(this.activities, this.invalid);
  final List<Activity> activities;

  /// Entries that could not be parsed and were skipped.
  final int invalid;
}

/// JSON backup of the whole history (activities + routes).
abstract final class BackupCodec {
  static const format = 'mytrack-backup';
  static const version = 2;

  static String encode(List<Activity> activities, {DateTime? exportedAt}) {
    final data = {
      'format': format,
      'version': version,
      'app': 'MY TRACK',
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'activities': [for (final a in activities) _activityToJson(a)],
    };
    return const JsonEncoder.withIndent(null).convert(data);
  }

  /// Accepts v2 backups and the v1 MVP export (a bare list of workouts).
  static BackupDecodeResult decode(String source) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const FormatException('File bukan JSON yang valid.');
    }

    final List<Object?> entries;
    var legacy = false;
    if (root is Map<String, Object?>) {
      if (root['format'] != format) throw const FormatException('Bukan file backup MY TRACK.');
      final v = root['version'];
      if (v is! int || v > version) {
        throw const FormatException('Versi backup tidak didukung. Perbarui aplikasi.');
      }
      entries = root['activities'] as List<Object?>? ?? const [];
    } else if (root is List<Object?>) {
      legacy = true;
      entries = root;
    } else {
      throw const FormatException('Struktur backup tidak dikenal.');
    }

    final activities = <Activity>[];
    var invalid = 0;
    for (final entry in entries) {
      try {
        final json = Map<String, Object?>.from(entry! as Map);
        activities.add(legacy ? _fromLegacyJson(json) : _activityFromJson(json));
      } catch (_) {
        invalid++;
      }
    }
    return BackupDecodeResult(activities, invalid);
  }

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
    if (a.best1kSeconds != null) 'best1kSeconds': a.best1kSeconds,
    if (a.best5kSeconds != null) 'best5kSeconds': a.best5kSeconds,
    if (a.best10kSeconds != null) 'best10kSeconds': a.best10kSeconds,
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
      best1kSeconds: (j['best1kSeconds'] as num?)?.toInt(),
      best5kSeconds: (j['best5kSeconds'] as num?)?.toInt(),
      best10kSeconds: (j['best10kSeconds'] as num?)?.toInt(),
      points: points,
    );
    // Older or hand-made backups may lack derived values.
    final hasDerived = j.containsKey('best1kSeconds') || j.containsKey('elevationGainMeters');
    return hasDerived ? activity : _withMetrics(activity);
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
      elevationGainMeters: m.elevationGainMeters,
      best1kSeconds: m.best1kSeconds,
      best5kSeconds: m.best5kSeconds,
      best10kSeconds: m.best10kSeconds,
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
