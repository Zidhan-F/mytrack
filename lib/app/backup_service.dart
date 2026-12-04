import '../core/photo_store.dart';
import '../data/io/backup_codec.dart';
import '../data/repositories/activity_repository.dart';
import '../data/repositories/interval_repository.dart';
import '../data/repositories/library_repository.dart';
import '../domain/models/gear.dart';
import '../domain/models/goal.dart';
import '../domain/services/metrics.dart';
import 'activities_controller.dart';
import 'segment_indexer.dart';

class ImportResult {
  const ImportResult({required this.imported, required this.duplicates, required this.invalid, this.library = 0});
  final int imported;
  final int duplicates;
  final int invalid;

  /// Gear, routes, segments and goals added.
  final int library;
}

/// Backup, restore and wipe of the whole on-device library.
class BackupService {
  BackupService({
    required this._activities,
    required this._gear,
    required this._routes,
    required this._segments,
    required this._plans,
    this._intervals,
    required this._indexer,
    required this._photos,
  });

  final ActivityRepository _activities;
  final GearRepository _gear;
  final RouteRepository _routes;
  final SegmentRepository _segments;
  final PlanRepository _plans;
  final IntervalRepository? _intervals;
  final SegmentIndexer _indexer;
  final PhotoStore _photos;

  Future<String> export() async {
    final full = [for (final a in await _activities.completed()) a.copyWith(points: await _activities.points(a.id!))];
    return BackupCodec.encode(
      BackupData(
        activities: full,
        gear: await _gear.all(),
        routes: await _routes.all(),
        segments: await _segments.all(),
        goals: await _plans.goals(),
        challengeJoins: await _plans.joinedChallenges(),
      ),
    );
  }

  /// Merges a backup into the library, skipping what already exists.
  Future<ImportResult> import(String json, {double? weightKg}) async {
    final decoded = BackupCodec.decode(json);
    var library = 0;

    // Gear first, so activities can point at the new local ids.
    final existingGear = await _gear.all();
    final gearIds = <int, int>{};
    for (final g in decoded.gear) {
      final same = existingGear.where((e) => e.kind == g.kind && e.name == g.name).firstOrNull;
      final id =
          same?.id ??
          await _gear.save(
            Gear(
              kind: g.kind,
              name: g.name,
              brand: g.brand,
              model: g.model,
              initialMeters: g.initialMeters,
              alertMeters: g.alertMeters,
              retired: g.retired,
              defaultFor: g.defaultFor,
              createdAt: g.createdAt,
            ),
          );
      if (same == null) library++;
      if (g.id != null) gearIds[g.id!] = id;
    }

    final existing = {for (final a in await _activities.completed()) ActivitiesController.duplicateKey(a)};
    final newActivities = <int>[];
    var duplicates = 0;
    for (final a in decoded.activities) {
      if (!existing.add(ActivitiesController.duplicateKey(a))) {
        duplicates++;
        continue;
      }
      var restored = a.copyWith(gearId: gearIds[a.gearId], clearGear: gearIds[a.gearId] == null);
      if (restored.caloriesKcal == null && weightKg != null) {
        restored = restored.copyWith(
          caloriesKcal: estimateCalories(
            sport: a.sport,
            distanceMeters: a.distanceMeters,
            activeSeconds: a.activeSeconds,
            weightKg: weightKg,
          ),
        );
      }
      newActivities.add(await _activities.insertCompleted(restored));
    }

    final routes = await _routes.all();
    for (final r in decoded.routes) {
      if (routes.any((e) => e.name == r.name && (e.distanceMeters - r.distanceMeters).abs() < 1)) continue;
      await _routes.insert(r);
      library++;
    }

    final segments = await _segments.all();
    final newSegments = <int>[];
    for (final s in decoded.segments) {
      if (segments.any((e) => e.name == s.name && (e.distanceMeters - s.distanceMeters).abs() < 1)) continue;
      newSegments.add(await _segments.insert(s));
      library++;
    }

    final goals = await _plans.goals();
    for (final g in decoded.goals) {
      if (goals.any((e) => e.metric == g.metric && e.period == g.period && e.sport == g.sport)) continue;
      await _plans.saveGoal(
        Goal(sport: g.sport, metric: g.metric, period: g.period, target: g.target, createdAt: g.createdAt),
      );
      library++;
    }
    for (final e in decoded.challengeJoins.entries) {
      await _plans.restoreJoin(e.key, e.value);
    }

    // Segment efforts are derived data: new segments against the history,
    // then new activities against every segment.
    for (final id in newSegments) {
      final s = await _segments.byId(id);
      if (s != null) await _indexer.indexSegment(s);
    }
    for (final id in newActivities) {
      await _indexer.indexActivity(id);
    }
    return ImportResult(
      imported: newActivities.length,
      duplicates: duplicates,
      invalid: decoded.invalid,
      library: library,
    );
  }

  /// Deletes every activity, photo, gear, route, segment, goal and challenge.
  Future<void> clearAll() async {
    final files = await _activities.clearAll();
    await _photos.delete(files);
    await _segments.clearAll();
    await _routes.clearAll();
    await _gear.clearAll();
    await _plans.clearAll();
    await _intervals?.clearAll();
  }
}
