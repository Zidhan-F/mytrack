import 'dart:async';
import 'dart:io';

import 'package:geolocator/geolocator.dart';

import '../../domain/models/sport.dart';

enum LocationAccess { granted, serviceDisabled, denied, deniedForever }

/// A raw position from the device, before MY TRACK's filters.
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
    this.altitude,
    this.speed,
  });

  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime timestamp;
  final double? altitude;
  final double? speed;
}

/// Device location abstraction so the tracker can be tested without GPS.
abstract interface class LocationService {
  /// Current permission/service state without prompting the user.
  Future<LocationAccess> checkAccess();

  /// Asks for permission when needed.
  Future<LocationAccess> requestAccess();

  Future<LocationFix> currentFix();

  /// Continuous fixes. On Android this runs a foreground service with a
  /// notification so recording continues while the screen is locked.
  Stream<LocationFix> fixes(Sport sport);

  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationAccess> checkAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    return _map(await Geolocator.checkPermission());
  }

  @override
  Future<LocationAccess> requestAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return _map(permission);
  }

  LocationAccess _map(LocationPermission p) => switch (p) {
    LocationPermission.always || LocationPermission.whileInUse => LocationAccess.granted,
    LocationPermission.deniedForever => LocationAccess.deniedForever,
    _ => LocationAccess.denied,
  };

  @override
  Future<LocationFix> currentFix() async {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 20)),
    );
    return _fix(p);
  }

  @override
  Stream<LocationFix> fixes(Sport sport) {
    final LocationSettings settings;
    if (Platform.isAndroid) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'MY TRACK sedang merekam',
          notificationText: 'GPS aktif untuk merekam aktivitasmu.',
          notificationChannelName: 'Perekaman aktivitas',
          enableWakeLock: true,
          setOngoing: true,
          notificationIcon: AndroidResource(name: 'ic_launcher', defType: 'mipmap'),
        ),
      );
    } else if (Platform.isIOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        activityType: sport == Sport.ride ? ActivityType.otherNavigation : ActivityType.fitness,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    } else {
      settings = const LocationSettings(accuracy: LocationAccuracy.best);
    }
    return Geolocator.getPositionStream(locationSettings: settings).map(_fix);
  }

  LocationFix _fix(Position p) => LocationFix(
    latitude: p.latitude,
    longitude: p.longitude,
    accuracy: p.accuracy,
    timestamp: p.timestamp,
    // Geolocator reports 0 when altitude is unavailable.
    altitude: p.altitude == 0 && p.altitudeAccuracy == 0 ? null : p.altitude,
    speed: p.speed.isFinite && p.speed >= 0 && (p.speed > 0 || p.speedAccuracy > 0) ? p.speed : null,
  );

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
