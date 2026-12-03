import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _unit = 'unit';
  static const _mapStyle = 'mapStyle';
  static const _weight = 'weightKg';
  static const _goal = 'goal';
  static const _autoPause = 'autoPause';
  static const _onboarded = 'onboarded';

  AppSettings load() {
    final goal = _prefs.getDouble(_goal);
    final weight = _prefs.getDouble(_weight);
    return AppSettings(
      unit: DistanceUnit.fromName(_prefs.getString(_unit)),
      // v1 stored Google's MapType name under `mapType`.
      mapStyle: MapStyle.fromName(_prefs.getString(_mapStyle) ?? _prefs.getString('mapType')),
      weightKg: weight != null && AppSettings.isValidWeight(weight) ? weight : null,
      weeklyGoalKm: goal != null && AppSettings.isValidGoal(goal) ? goal : 20,
      autoPause: _prefs.getBool(_autoPause) ?? false,
    );
  }

  Future<void> save(AppSettings s) async {
    await _prefs.setString(_unit, s.unit.name);
    await _prefs.setString(_mapStyle, s.mapStyle.name);
    await _prefs.setDouble(_goal, s.weeklyGoalKm);
    await _prefs.setBool(_autoPause, s.autoPause);
    if (s.weightKg == null) {
      await _prefs.remove(_weight);
    } else {
      await _prefs.setDouble(_weight, s.weightKg!);
    }
  }

  bool get onboarded => _prefs.getBool(_onboarded) ?? false;
  Future<void> setOnboarded() => _prefs.setBool(_onboarded, true);

  Future<void> clear() async {
    for (final key in [_unit, _mapStyle, _weight, _goal, _autoPause, 'mapType']) {
      await _prefs.remove(key);
    }
  }
}
