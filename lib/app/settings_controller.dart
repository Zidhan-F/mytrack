import 'package:flutter/foundation.dart';

import '../data/repositories/settings_repository.dart';
import '../domain/models/app_settings.dart';

class SettingsController extends ChangeNotifier {
  SettingsController(this._repository)
    : _value = _repository.load(),
      _onboarded = _repository.onboarded,
      _seenTutorials = _repository.seenTutorials;

  final SettingsRepository _repository;
  AppSettings _value;
  bool _onboarded;
  Set<String> _seenTutorials;

  AppSettings get value => _value;
  bool get onboarded => _onboarded;
  Set<String> get seenTutorials => Set.unmodifiable(_seenTutorials);
  bool isTutorialSeen(String id) => _seenTutorials.contains(id);

  Future<void> completeOnboarding() async {
    if (_onboarded) return;
    _onboarded = true;
    notifyListeners();
    await _repository.setOnboarded(true);
  }

  Future<void> resetOnboarding() async {
    _onboarded = false;
    notifyListeners();
    await _repository.setOnboarded(false);
  }

  Future<void> markTutorialSeen(String id) async {
    if (_seenTutorials.contains(id)) return;
    _seenTutorials = {..._seenTutorials, id};
    notifyListeners();
    await _repository.saveSeenTutorials(_seenTutorials);
  }

  Future<void> markAllTutorialsSeen(Iterable<String> ids) async {
    final next = {..._seenTutorials, ...ids};
    if (next.length == _seenTutorials.length) return;
    _seenTutorials = next;
    notifyListeners();
    await _repository.saveSeenTutorials(_seenTutorials);
  }

  Future<void> resetAllTutorials() async {
    if (_seenTutorials.isEmpty) return;
    _seenTutorials = const {};
    notifyListeners();
    await _repository.saveSeenTutorials(_seenTutorials);
  }

  Future<void> update(AppSettings next) async {
    _value = next;
    notifyListeners();
    await _repository.save(next);
  }

  Future<void> setUnit(DistanceUnit unit) => update(_value.copyWith(unit: unit));
  Future<void> setMapStyle(MapStyle style) => update(_value.copyWith(mapStyle: style));
  Future<void> setThemeMode(AppThemeMode mode) => update(_value.copyWith(themeMode: mode));
  Future<void> setAutoPause(bool enabled) => update(_value.copyWith(autoPause: enabled));

  Future<void> setAudioCues(bool enabled) => update(_value.copyWith(audioCues: enabled));
  Future<void> setPrivacyMeters(int meters) => update(_value.copyWith(privacyMeters: meters));
  Future<void> setCountdownEnabled(bool enabled) => update(_value.copyWith(countdownEnabled: enabled));
  Future<void> setThresholdPace(int? secondsPerKm) {
    if (secondsPerKm != null && !AppSettings.isValidThresholdPace(secondsPerKm)) {
      throw ArgumentError.value(secondsPerKm, 'secondsPerKm');
    }
    return update(_value.copyWith(thresholdPaceSecPerKm: secondsPerKm, clearThresholdPace: secondsPerKm == null));
  }

  Future<void> recordBackup([DateTime? at]) => update(_value.copyWith(lastBackupAt: at ?? DateTime.now()));
  Future<void> setDisplayName(String name) => update(_value.copyWith(displayName: name.trim()));

  bool get weeklyGoalMigrated => _repository.weeklyGoalMigrated;
  Future<void> markWeeklyGoalMigrated() => _repository.setWeeklyGoalMigrated();

  Future<void> setWeeklyGoal(double km) {
    if (!AppSettings.isValidGoal(km)) throw ArgumentError.value(km, 'km');
    return update(_value.copyWith(weeklyGoalKm: km));
  }

  Future<void> setWeight(double? kg) {
    if (kg != null && !AppSettings.isValidWeight(kg)) throw ArgumentError.value(kg, 'kg');
    return update(_value.copyWith(weightKg: kg, clearWeight: kg == null));
  }

  Future<void> reset() async {
    await _repository.clear();
    _value = const AppSettings();
    notifyListeners();
  }
}
