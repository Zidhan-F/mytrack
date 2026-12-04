import 'package:flutter/services.dart';

/// Active map rendering backend.
///
/// In production builds without a Google Maps API key, the app defaults to
/// [openStreetMap] (free tiles, no key required) and automatically switches to
/// [google] when a Google Maps key is injected at build time.
/// [preview] renders the offline canvas preview (used in tests and thumbnails).
enum MapBackend {
  google,
  openStreetMap,
  preview;

  String get label => switch (this) {
    MapBackend.google => 'Google Maps',
    MapBackend.openStreetMap => 'OpenStreetMap',
    MapBackend.preview => 'Pratinjau rute',
  };
}

/// Detects which map backend to use at runtime.
///
/// The native side reports if a Google Maps API key was injected at build time:
/// - key present → [MapBackend.google]
/// - key absent → [MapBackend.openStreetMap]
///
/// Build-time overrides:
/// - `--dart-define=MAP_BACKEND=google|osm|preview`
/// - `--dart-define=MAPS_ENABLED=true|false` (legacy override: `true` forces
///   Google Maps, `false` forces offline preview)
abstract final class MapsConfig {
  static const _channel = MethodChannel('mytrack/config');
  static const _backendOverride = String.fromEnvironment('MAP_BACKEND');
  static const _legacyOverride = String.fromEnvironment('MAPS_ENABLED');

  /// Pure resolution helper for tests and runtime detection.
  static MapBackend resolveBackend({
    required bool hasGoogleKey,
    String backendOverride = '',
    String legacyOverride = '',
  }) {
    switch (backendOverride.trim().toLowerCase()) {
      case 'google':
        return MapBackend.google;
      case 'osm':
      case 'openstreetmap':
        return MapBackend.openStreetMap;
      case 'preview':
      case 'none':
        return MapBackend.preview;
    }
    if (legacyOverride == 'true') return MapBackend.google;
    if (legacyOverride == 'false') return MapBackend.preview;
    return hasGoogleKey ? MapBackend.google : MapBackend.openStreetMap;
  }

  static Future<MapBackend> detectBackend() async {
    var hasGoogleKey = false;
    try {
      hasGoogleKey = await _channel.invokeMethod<bool>('isMapsConfigured') ?? false;
    } on MissingPluginException {
      hasGoogleKey = false;
    } on PlatformException {
      hasGoogleKey = false;
    }
    return resolveBackend(
      hasGoogleKey: hasGoogleKey,
      backendOverride: _backendOverride,
      legacyOverride: _legacyOverride,
    );
  }

  static Future<bool> detect() async => (await detectBackend()) == MapBackend.google;
}
