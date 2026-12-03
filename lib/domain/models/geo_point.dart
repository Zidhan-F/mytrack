/// A plain coordinate used by routes and segments (no timing information).
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude, [this.altitude]);

  final double latitude;
  final double longitude;
  final double? altitude;

  /// Compact `[lat, lng, alt?]` form used for storage and backups.
  List<num> toJson() => [
    double.parse(latitude.toStringAsFixed(6)),
    double.parse(longitude.toStringAsFixed(6)),
    if (altitude != null) double.parse(altitude!.toStringAsFixed(1)),
  ];

  factory GeoPoint.fromJson(Object? raw) {
    if (raw is! List || raw.length < 2) throw const FormatException('Koordinat tidak valid');
    final lat = (raw[0] as num).toDouble(), lng = (raw[1] as num).toDouble();
    if (lat.abs() > 90 || lng.abs() > 180) throw const FormatException('Koordinat di luar jangkauan');
    return GeoPoint(lat, lng, raw.length > 2 ? (raw[2] as num?)?.toDouble() : null);
  }

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}
