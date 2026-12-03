/// Activity types supported by MY TRACK.
///
/// Thresholds are deliberately conservative defaults; they are the values to
/// tune after field testing (see docs/QA.md).
enum Sport {
  run(
    id: 'run',
    label: 'Lari',
    shortLabel: 'Lari',
    maxPlausibleSpeed: 12.5, // m/s ≈ 45 km/h: faster jumps are GPS spikes.
    autoPauseSpeed: 0.8,
  ),
  walk(
    id: 'walk',
    label: 'Jalan kaki',
    shortLabel: 'Jalan',
    maxPlausibleSpeed: 7, // m/s ≈ 25 km/h.
    autoPauseSpeed: 0.4,
  ),
  hike(
    id: 'hike',
    label: 'Mendaki',
    shortLabel: 'Hiking',
    maxPlausibleSpeed: 6, // m/s ≈ 22 km/h on a trail.
    autoPauseSpeed: 0.3,
  ),
  ride(
    id: 'ride',
    label: 'Sepeda',
    shortLabel: 'Sepeda',
    maxPlausibleSpeed: 33, // m/s ≈ 120 km/h.
    autoPauseSpeed: 1.4,
  );

  const Sport({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.maxPlausibleSpeed,
    required this.autoPauseSpeed,
  });

  /// Stable identifier stored in the database and backups.
  final String id;

  /// Indonesian label shown in the UI.
  final String label;
  final String shortLabel;

  /// Movement faster than this between two fixes is treated as a GPS spike.
  final double maxPlausibleSpeed;

  /// Below this speed (m/s) the athlete is considered stationary for auto-pause.
  final double autoPauseSpeed;

  /// Cycling is usually read as speed (km/h); running and walking as pace.
  bool get prefersSpeed => this == Sport.ride;

  /// Hiking is judged by climbing more than by pace.
  bool get prefersElevation => this == Sport.hike;

  static Sport fromId(String? id) {
    for (final sport in Sport.values) {
      if (sport.id == id) return sport;
    }
    // Legacy v1 data stored the Indonesian label instead of an id.
    for (final sport in Sport.values) {
      if (sport.label == id) return sport;
    }
    throw FormatException('Jenis olahraga tidak dikenal: $id');
  }
}
