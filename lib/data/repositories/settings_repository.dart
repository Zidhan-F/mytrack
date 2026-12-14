import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _unit = 'unit';
  static const _mapStyle = 'mapStyle';
  static const _themeMode = 'themeMode';
  static const _weight = 'weightKg';
  static const _goal = 'goal';
  static const _autoPause = 'autoPause';
  static const _onboarded = 'onboarded';
  static const _name = 'displayName';
  static const _audio = 'audioCues';
  static const _privacy = 'privacyMeters';
  static const _countdown = 'countdownEnabled';
  static const _thresholdPace = 'thresholdPaceSecPerKm';
  static const _lastBackupAt = 'lastBackupAt';
  static const _goalMigrated = 'weeklyGoalMigrated';
  static const _seenTutorials = 'seenTutorials';

  AppSettings load() {
    final goal = _prefs.getDouble(_goal);
    final weight = _prefs.getDouble(_weight);
    final privacy = _prefs.getInt(_privacy);
    final threshold = _prefs.getInt(_thresholdPace);
    final backupMs = _prefs.getInt(_lastBackupAt);
    return AppSettings(
      unit: DistanceUnit.fromName(_prefs.getString(_unit)),
      // v1 stored Google's MapType name under `mapType`.
      mapStyle: MapStyle.fromName(_prefs.getString(_mapStyle) ?? _prefs.getString('mapType')),
      themeMode: AppThemeMode.fromName(_prefs.getString(_themeMode)),
      weightKg: weight != null && AppSettings.isValidWeight(weight) ? weight : null,
      weeklyGoalKm: goal != null && AppSettings.isValidGoal(goal) ? goal : 20,
      autoPause: _prefs.getBool(_autoPause) ?? false,
      displayName: _prefs.getString(_name) ?? '',
      audioCues: _prefs.getBool(_audio) ?? true,
      privacyMeters: AppSettings.privacyChoices.contains(privacy) ? privacy! : 200,
      countdownEnabled: _prefs.getBool(_countdown) ?? true,
      thresholdPaceSecPerKm: threshold != null && AppSettings.isValidThresholdPace(threshold) ? threshold : null,
      lastBackupAt: backupMs == null ? null : DateTime.fromMillisecondsSinceEpoch(backupMs),
    );
  }

  Future<void> save(AppSettings s) async {
    await _prefs.setString(_unit, s.unit.name);
    await _prefs.setString(_mapStyle, s.mapStyle.name);
    await _prefs.setString(_themeMode, s.themeMode.name);
    await _prefs.setDouble(_goal, s.weeklyGoalKm);
    await _prefs.setBool(_autoPause, s.autoPause);
    await _prefs.setString(_name, s.displayName);
    await _prefs.setBool(_audio, s.audioCues);
    await _prefs.setInt(_privacy, s.privacyMeters);
    await _prefs.setBool(_countdown, s.countdownEnabled);
    if (s.thresholdPaceSecPerKm == null) {
      await _prefs.remove(_thresholdPace);
    } else {
      await _prefs.setInt(_thresholdPace, s.thresholdPaceSecPerKm!);
    }
    if (s.lastBackupAt == null) {
      await _prefs.remove(_lastBackupAt);
    } else {
      await _prefs.setInt(_lastBackupAt, s.lastBackupAt!.millisecondsSinceEpoch);
    }
    if (s.weightKg == null) {
      await _prefs.remove(_weight);
    } else {
      await _prefs.setDouble(_weight, s.weightKg!);
    }
  }

  bool get onboarded => _prefs.getBool(_onboarded) ?? false;
  Future<void> setOnboarded([bool done = true]) => _prefs.setBool(_onboarded, done);

  Set<String> get seenTutorials => (_prefs.getStringList(_seenTutorials) ?? const <String>[]).toSet();

  Future<void> saveSeenTutorials(Set<String> ids) => _prefs.setStringList(_seenTutorials, ids.toList()..sort());

  /// Whether the v1 weekly distance target was turned into a goal.
  bool get weeklyGoalMigrated => _prefs.getBool(_goalMigrated) ?? false;
  Future<void> setWeeklyGoalMigrated() => _prefs.setBool(_goalMigrated, true);

  Future<void> clear() async {
    for (final key in [
      _unit,
      _mapStyle,
      _themeMode,
      _weight,
      _goal,
      _autoPause,
      _name,
      _audio,
      _privacy,
      _countdown,
      _thresholdPace,
      _lastBackupAt,
      'mapType',
    ]) {
      await _prefs.remove(key);
    }
  }
}
