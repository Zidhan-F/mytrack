import 'sport.dart';

enum GearKind {
  shoes('shoes', 'Sepatu'),
  bike('bike', 'Sepeda');

  const GearKind(this.id, this.label);
  final String id;
  final String label;

  static GearKind fromId(String? id) => GearKind.values.firstWhere((k) => k.id == id, orElse: () => GearKind.shoes);

  /// Sports this kind of gear is normally used for.
  Set<Sport> get sports => this == GearKind.bike ? {Sport.ride} : {Sport.run, Sport.walk, Sport.hike};
}

/// Shoes or a bike whose distance is tracked across activities.
class Gear {
  const Gear({
    this.id,
    required this.kind,
    required this.name,
    this.brand = '',
    this.model = '',
    this.initialMeters = 0,
    this.alertMeters,
    this.retired = false,
    this.defaultFor = const {},
    required this.createdAt,
  });

  final int? id;
  final GearKind kind;
  final String name;
  final String brand;
  final String model;

  /// Distance already on the gear before it was added to MY TRACK.
  final double initialMeters;

  /// Remind the athlete to replace the gear after this distance.
  final double? alertMeters;
  final bool retired;

  /// New activities of these sports use this gear by default.
  final Set<Sport> defaultFor;
  final DateTime createdAt;

  String get subtitle => [brand, model].where((s) => s.trim().isNotEmpty).join(' ');

  Gear copyWith({
    int? id,
    String? name,
    String? brand,
    String? model,
    double? initialMeters,
    double? alertMeters,
    bool clearAlert = false,
    bool? retired,
    Set<Sport>? defaultFor,
  }) => Gear(
    id: id ?? this.id,
    kind: kind,
    name: name ?? this.name,
    brand: brand ?? this.brand,
    model: model ?? this.model,
    initialMeters: initialMeters ?? this.initialMeters,
    alertMeters: clearAlert ? null : alertMeters ?? this.alertMeters,
    retired: retired ?? this.retired,
    defaultFor: defaultFor ?? this.defaultFor,
    createdAt: createdAt,
  );
}

/// [gear] together with how much it has been used.
class GearUsage {
  const GearUsage(this.gear, {required this.activityMeters, required this.activities, this.lastUsed});

  final Gear gear;
  final double activityMeters;
  final int activities;
  final DateTime? lastUsed;

  double get totalMeters => gear.initialMeters + activityMeters;

  /// 0–1 towards [Gear.alertMeters], `null` without an alert.
  double? get wear => gear.alertMeters == null || gear.alertMeters! <= 0 ? null : totalMeters / gear.alertMeters!;
  bool get needsReplacement => (wear ?? 0) >= 1;
}
