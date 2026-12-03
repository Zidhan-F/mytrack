import 'package:flutter/services.dart';

/// Whether Google Maps can be shown.
///
/// The native side reports if a Maps API key was injected at build time, so
/// a build without a key falls back to an honest route preview instead of a
/// blank or failing map. `--dart-define=MAPS_ENABLED=true|false` overrides.
abstract final class MapsConfig {
  static const _channel = MethodChannel('mytrack/config');
  static const _override = String.fromEnvironment('MAPS_ENABLED');

  static Future<bool> detect() async {
    if (_override == 'true') return true;
    if (_override == 'false') return false;
    try {
      return await _channel.invokeMethod<bool>('isMapsConfigured') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
