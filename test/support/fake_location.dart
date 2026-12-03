import 'dart:async';

import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/features/tracking/location_service.dart';

import 'fixtures.dart';

class FakeLocationService implements LocationService {
  LocationAccess access = LocationAccess.granted;
  StreamController<LocationFix>? _controller;
  int streams = 0;
  int requests = 0;

  bool get listening => _controller != null && !_controller!.isClosed && _controller!.hasListener;

  @override
  Future<LocationAccess> checkAccess() async => access;

  @override
  Future<LocationAccess> requestAccess() async {
    requests++;
    return access;
  }

  @override
  Future<LocationFix> currentFix() async => fix(0, 0);

  @override
  Stream<LocationFix> fixes(Sport sport) {
    streams++;
    _controller = StreamController<LocationFix>(onCancel: () => _controller?.close());
    return _controller!.stream;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;

  /// A fix [eastMeters] east of the origin on the equator.
  static LocationFix fix(
    double eastMeters,
    double northMeters, {
    double accuracy = 5,
    double? speed,
    double? altitude,
  }) => LocationFix(
    latitude: northMeters / metersPerDegree,
    longitude: eastMeters / metersPerDegree,
    accuracy: accuracy,
    timestamp: DateTime.now(),
    speed: speed,
    altitude: altitude,
  );
}

/// Manually advanced clock.
class FakeClock {
  FakeClock([DateTime? start]) : now = start ?? DateTime(2026, 12, 3, 6);
  DateTime now;
  void advance(int seconds) => now = now.add(Duration(seconds: seconds));
  DateTime call() => now;
}
