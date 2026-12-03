/// One accepted GPS fix of an activity.
///
/// [elapsedSeconds] is the *active* time (pauses excluded) at the moment the
/// fix was recorded, so splits and best efforts ignore pauses. [segment]
/// increases on every resume or GPS gap: consecutive points of different
/// segments are never joined, neither on the map nor in the distance.
class TrackPoint {
  const TrackPoint({
    required this.timestamp,
    required this.elapsedSeconds,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.segment,
    this.altitude,
    this.speed,
  });

  final DateTime timestamp;
  final int elapsedSeconds;
  final double latitude;
  final double longitude;

  /// Horizontal accuracy radius in metres.
  final double accuracy;
  final int segment;

  /// Altitude in metres, `null` when the device did not report one.
  final double? altitude;

  /// Instantaneous speed reported by the device in m/s, if any.
  final double? speed;

  Map<String, Object?> toJson() => {
        't': timestamp.toUtc().toIso8601String(),
        'e': elapsedSeconds,
        'lat': latitude,
        'lng': longitude,
        'acc': accuracy,
        'seg': segment,
        if (altitude != null) 'alt': altitude,
        if (speed != null) 'spd': speed,
      };

  factory TrackPoint.fromJson(Map<String, Object?> json) => TrackPoint(
        timestamp: DateTime.parse(json['t']! as String),
        elapsedSeconds: (json['e']! as num).toInt(),
        latitude: _coordinate(json['lat'], 90),
        longitude: _coordinate(json['lng'], 180),
        accuracy: (json['acc'] as num?)?.toDouble() ?? 0,
        segment: (json['seg'] as num?)?.toInt() ?? 0,
        altitude: (json['alt'] as num?)?.toDouble(),
        speed: (json['spd'] as num?)?.toDouble(),
      );

  static double _coordinate(Object? value, double limit) {
    final v = (value! as num).toDouble();
    if (!v.isFinite || v.abs() > limit) {
      throw FormatException('Koordinat tidak valid: $v');
    }
    return v;
  }

  @override
  String toString() => 'TrackPoint($latitude, $longitude, seg $segment, ${elapsedSeconds}s)';
}
