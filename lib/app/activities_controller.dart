import 'package:flutter/foundation.dart';

import '../data/io/backup_codec.dart';
import '../data/repositories/activity_repository.dart';
import '../domain/models/activity.dart';
import '../domain/services/metrics.dart';

class ImportResult {
  const ImportResult({required this.imported, required this.duplicates, required this.invalid});
  final int imported;
  final int duplicates;
  final int invalid;
}

/// Saved history shared by Home, History and Stats.
class ActivitiesController extends ChangeNotifier {
  ActivitiesController(this._repository);

  final ActivityRepository _repository;

  List<Activity> _activities = const [];
  bool _loading = true;
  String? _error;

  List<Activity> get activities => _activities;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    try {
      _activities = await _repository.completed();
      _error = null;
    } catch (e) {
      _error = 'Gagal membuka penyimpanan: $e';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Full activity including its route.
  Future<Activity?> detail(int id) => _repository.byId(id);

  Future<void> delete(int id) async {
    await _repository.delete(id);
    await load();
  }

  Future<void> updateDetails(int id, {required String title, required String notes}) async {
    await _repository.updateDetails(id, title: title, notes: notes);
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

  Future<String> exportBackup() async {
    final full = <Activity>[];
    for (final a in await _repository.completed()) {
      full.add(a.copyWith(points: await _repository.points(a.id!)));
    }
    return BackupCodec.encode(full);
  }

  /// Imports a backup, skipping activities that already exist.
  Future<ImportResult> importBackup(String json, {double? weightKg}) async {
    final decoded = BackupCodec.decode(json);
    final existing = {for (final a in await _repository.completed()) _key(a)};
    var imported = 0, duplicates = 0;
    for (final a in decoded.activities) {
      if (!existing.add(_key(a))) {
        duplicates++;
        continue;
      }
      final withCalories = a.caloriesKcal != null || weightKg == null
          ? a
          : a.copyWith(
              caloriesKcal: estimateCalories(
                sport: a.sport,
                distanceMeters: a.distanceMeters,
                activeSeconds: a.activeSeconds,
                weightKg: weightKg,
              ),
            );
      await _repository.insertCompleted(withCalories);
      imported++;
    }
    await load();
    return ImportResult(imported: imported, duplicates: duplicates, invalid: decoded.invalid);
  }

  Future<void> clearAll() async {
    await _repository.clearAll();
    await load();
  }

  Future<StorageInfo> storageInfo() => _repository.storageInfo();

  static String _key(Activity a) =>
      '${a.sport.id}|${a.startedAt.millisecondsSinceEpoch ~/ 1000}|${a.distanceMeters.round()}';
}
