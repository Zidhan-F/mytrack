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

class AppSettings {
  const AppSettings({
    this.unit = DistanceUnit.km,
    this.mapStyle = MapStyle.normal,
    this.weightKg,
    this.weeklyGoalKm = 20,
    this.autoPause = false,
    this.displayName = '',
    this.audioCues = true,
    this.privacyMeters = 200,
  });

  static const minGoalKm = 1.0;
  static const maxGoalKm = 1000.0;
  static const minWeightKg = 20.0;
  static const maxWeightKg = 300.0;

  /// Choices for hiding the start and end of exported routes.
  static const privacyChoices = [0, 200, 500, 1000];

  final DistanceUnit unit;
  final MapStyle mapStyle;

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

  String get profileName => displayName.trim().isEmpty ? 'Atlet' : displayName.trim();

  AppSettings copyWith({
    DistanceUnit? unit,
    MapStyle? mapStyle,
    double? weightKg,
    bool clearWeight = false,
    double? weeklyGoalKm,
    bool? autoPause,
    String? displayName,
    bool? audioCues,
    int? privacyMeters,
  }) => AppSettings(
    unit: unit ?? this.unit,
    mapStyle: mapStyle ?? this.mapStyle,
    weightKg: clearWeight ? null : (weightKg ?? this.weightKg),
    weeklyGoalKm: weeklyGoalKm ?? this.weeklyGoalKm,
    autoPause: autoPause ?? this.autoPause,
    displayName: displayName ?? this.displayName,
    audioCues: audioCues ?? this.audioCues,
    privacyMeters: privacyMeters ?? this.privacyMeters,
  );

  static bool isValidGoal(double km) => km.isFinite && km >= minGoalKm && km <= maxGoalKm;
  static bool isValidWeight(double kg) => kg.isFinite && kg >= minWeightKg && kg <= maxWeightKg;
}
