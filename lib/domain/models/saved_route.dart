import 'geo_point.dart';
import 'sport.dart';

/// A route to follow while recording, created from an activity or a GPX file.
class SavedRoute {
  const SavedRoute({
    this.id,
    required this.name,
    required this.sport,
    required this.points,
    required this.distanceMeters,
    this.elevationGainMeters,
    required this.createdAt,
    this.sourceActivityId,
  });

  final int? id;
  final String name;
  final Sport sport;
  final List<GeoPoint> points;
  final double distanceMeters;
  final double? elevationGainMeters;
  final DateTime createdAt;
  final int? sourceActivityId;

  SavedRoute copyWith({int? id, String? name, Sport? sport}) => SavedRoute(
    id: id ?? this.id,
    name: name ?? this.name,
    sport: sport ?? this.sport,
    points: points,
    distanceMeters: distanceMeters,
    elevationGainMeters: elevationGainMeters,
    createdAt: createdAt,
    sourceActivityId: sourceActivityId,
  );
}
