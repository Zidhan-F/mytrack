enum DistanceUnit {
  km('km', 'Kilometer', 1000),
  mi('mi', 'Mil', 1609.344);

  const DistanceUnit(this.symbol, this.label, this.meters);

  final String symbol;
  final String label;

  /// Metres in one unit.
  final double meters;

  String get paceSymbol => '/$symbol';
  String get speedSymbol => this == DistanceUnit.km ? 'km/j' : 'mph';

  /// Unit name for audio cues ("kilometer", "mil").
  String get spokenName => this == DistanceUnit.km ? 'kilometer' : 'mil';

  static DistanceUnit fromName(String? name) =>
      DistanceUnit.values.firstWhere((u) => u.name == name, orElse: () => DistanceUnit.km);
}

/// Map rendering style. Kept independent from the Google Maps SDK types.
enum MapStyle {
  normal('Normal'),
  satellite('Satelit'),
  terrain('Terrain'),
  hybrid('Hybrid');

  const MapStyle(this.label);
  final String label;

  static MapStyle fromName(String? name) =>
      MapStyle.values.firstWhere((s) => s.name == name, orElse: () => MapStyle.normal);
}

/// Visual theme preference. Kept independent from Flutter's ThemeMode so domain stays pure.
enum AppThemeMode {
  light('Terang', 'Electric Lime / Terang'),
  dark('Gelap', 'Electric Lime / Gelap'),
  system('Ikuti sistem', 'Otomatis ikuti perangkat');

  const AppThemeMode(this.label, this.subtitle);

  final String label;
  final String subtitle;

  static AppThemeMode fromName(String? name) =>
      AppThemeMode.values.firstWhere((m) => m.name == name, orElse: () => AppThemeMode.system);
}

class AppSettings {
  const AppSettings({
    this.unit = DistanceUnit.km,
    this.mapStyle = MapStyle.normal,
    this.themeMode = AppThemeMode.system,
    this.weightKg,
    this.weeklyGoalKm = 20,
    this.autoPause = false,
    this.displayName = '',
    this.audioCues = true,
    this.privacyMeters = 200,
    this.countdownEnabled = true,
    this.thresholdPaceSecPerKm,
    this.lastBackupAt,
  });

  static const minGoalKm = 1.0;
  static const maxGoalKm = 1000.0;
  static const minWeightKg = 20.0;
  static const maxWeightKg = 300.0;
  static const minThresholdPaceSec = 150; // 2:30 /km
  static const maxThresholdPaceSec = 720; // 12:00 /km

  /// Choices for hiding the start and end of exported routes.
  static const privacyChoices = [0, 200, 500, 1000];

  final DistanceUnit unit;
  final MapStyle mapStyle;
  final AppThemeMode themeMode;

  /// Optional, only used for the calorie estimate.
  final double? weightKg;

  /// Weekly distance target, always stored in kilometres.
  final double weeklyGoalKm;
  final bool autoPause;

  /// Shown on the profile; empty means "Atlet".
  final String displayName;

  /// Spoken feedback while recording (distance, time, pace).
  final bool audioCues;

  /// Metres removed from both ends of exported routes (0 = off).
  final int privacyMeters;

  /// Optional 3-2-1 countdown before recording begins.
  final bool countdownEnabled;

  /// Optional personal threshold running pace (seconds/km) for Strava-style Z1-Z6 zones.
  final int? thresholdPaceSecPerKm;

  /// Last time the user exported or saved a local JSON backup.
  final DateTime? lastBackupAt;

  String get profileName => displayName.trim().isEmpty ? 'Atlet' : displayName.trim();

  AppSettings copyWith({
    DistanceUnit? unit,
    MapStyle? mapStyle,
    AppThemeMode? themeMode,
    double? weightKg,
    bool clearWeight = false,
    double? weeklyGoalKm,
    bool? autoPause,
    String? displayName,
    bool? audioCues,
    int? privacyMeters,
    bool? countdownEnabled,
    int? thresholdPaceSecPerKm,
    bool clearThresholdPace = false,
    DateTime? lastBackupAt,
    bool clearLastBackup = false,
  }) => AppSettings(
    unit: unit ?? this.unit,
    mapStyle: mapStyle ?? this.mapStyle,
    themeMode: themeMode ?? this.themeMode,
    weightKg: clearWeight ? null : (weightKg ?? this.weightKg),
    weeklyGoalKm: weeklyGoalKm ?? this.weeklyGoalKm,
    autoPause: autoPause ?? this.autoPause,
    displayName: displayName ?? this.displayName,
    audioCues: audioCues ?? this.audioCues,
    privacyMeters: privacyMeters ?? this.privacyMeters,
    countdownEnabled: countdownEnabled ?? this.countdownEnabled,
    thresholdPaceSecPerKm: clearThresholdPace ? null : (thresholdPaceSecPerKm ?? this.thresholdPaceSecPerKm),
    lastBackupAt: clearLastBackup ? null : (lastBackupAt ?? this.lastBackupAt),
  );

  static bool isValidGoal(double km) => km.isFinite && km >= minGoalKm && km <= maxGoalKm;
  static bool isValidWeight(double kg) => kg.isFinite && kg >= minWeightKg && kg <= maxWeightKg;
  static bool isValidThresholdPace(int secPerKm) => secPerKm >= minThresholdPaceSec && secPerKm <= maxThresholdPaceSec;
}
