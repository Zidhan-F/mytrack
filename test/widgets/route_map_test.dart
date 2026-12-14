import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/core/maps_config.dart';
import 'package:mytrack/core/theme.dart';
import 'package:mytrack/domain/models/app_settings.dart';
import 'package:mytrack/domain/models/geo_point.dart';
import 'package:mytrack/domain/models/track_point.dart';
import 'package:mytrack/widgets/osm_route_map.dart';
import 'package:mytrack/widgets/route_map.dart';
import 'package:provider/provider.dart';

/// 1x1 transparent PNG for deterministic offline FlutterMap widget tests.
final _transparentTile = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _MemoryTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(_transparentTile);
}

TrackPoint _tp(double lat, double lng, int sec, {int seg = 0}) => TrackPoint(
  latitude: lat,
  longitude: lng,
  accuracy: 5,
  timestamp: DateTime.utc(2026, 1, 1).add(Duration(seconds: sec)),
  elapsedSeconds: sec,
  segment: seg,
);

Widget _wrap(Widget child, {MapBackend backend = MapBackend.openStreetMap}) => Provider<MapsAvailability>.value(
  value: MapsAvailability(backend, tileProvider: _MemoryTileProvider()),
  child: MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('MapsConfig.resolveBackend (hybrid)', () {
    test('defaults to OpenStreetMap when Google Maps API key is absent', () {
      expect(MapsConfig.resolveBackend(hasGoogleKey: false), MapBackend.openStreetMap);
    });

    test('automatically selects Google Maps when API key is configured', () {
      expect(MapsConfig.resolveBackend(hasGoogleKey: true), MapBackend.google);
    });

    test('honors explicit MAP_BACKEND and legacy MAPS_ENABLED overrides', () {
      expect(MapsConfig.resolveBackend(hasGoogleKey: true, backendOverride: 'osm'), MapBackend.openStreetMap);
      expect(MapsConfig.resolveBackend(hasGoogleKey: false, backendOverride: 'google'), MapBackend.google);
      expect(MapsConfig.resolveBackend(hasGoogleKey: true, backendOverride: 'preview'), MapBackend.preview);
      expect(MapsConfig.resolveBackend(hasGoogleKey: false, legacyOverride: 'true'), MapBackend.google);
      expect(MapsConfig.resolveBackend(hasGoogleKey: true, legacyOverride: 'false'), MapBackend.preview);
    });
  });

  group('osmTileLayersFor', () {
    test('configures valid HTTPS tile layers and attributions for every MapStyle', () {
      for (final style in MapStyle.values) {
        final specs = osmTileLayersFor(style);
        expect(specs, isNotEmpty);
        for (final s in specs) {
          expect(s.urlTemplate, startsWith('https://'));
        }
        expect(osmAttributionFor(style), isNotEmpty);
      }
      expect(osmTileLayersFor(MapStyle.normal).single.urlTemplate, contains('World_Street_Map'));
      expect(osmTileLayersFor(MapStyle.terrain).single.urlTemplate, contains('World_Topo_Map'));
      expect(osmTileLayersFor(MapStyle.hybrid).length, 3, reason: 'hybrid stacks imagery + roads + labels');
      expect(osmTileLayersFor(MapStyle.normal, brightness: Brightness.dark).single.darkFilter, isTrue);
      expect(osmTileLayersFor(MapStyle.normal, brightness: Brightness.light).single.darkFilter, isFalse);
    });
  });

  group('RouteMap widget', () {
    testWidgets('renders FlutterMap with polylines, markers and attribution in OSM mode', (tester) async {
      final points = [_tp(-6.200, 106.816, 0), _tp(-6.202, 106.818, 30), _tp(-6.205, 106.820, 60)];
      await tester.pumpWidget(
        _wrap(
          RouteMap(
            points: points,
            revision: 1,
            style: MapStyle.normal,
            guide: const [GeoPoint(-6.200, 106.816), GeoPoint(-6.206, 106.821)],
            highlight: (0, 1),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byType(TileLayer), findsOneWidget);
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(find.byType(MarkerLayer), findsOneWidget);
      expect(find.text('© Esri · Street Map'), findsOneWidget);
      expect(find.byType(RoutePreview), findsNothing);
    });

    testWidgets('switches style to Hybrid with 3 TileLayers and follows live GPS', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const RouteMap(
            points: [],
            revision: 0,
            style: MapStyle.hybrid,
            current: (latitude: -6.2, longitude: 106.816),
            follow: true,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(TileLayer), findsNWidgets(3));
      expect(find.text('© Esri · World Imagery'), findsOneWidget);
      expect(find.byType(MarkerLayer), findsOneWidget);

      // Update live GPS position without throwing.
      await tester.pumpWidget(
        _wrap(
          const RouteMap(
            points: [],
            revision: 1,
            style: MapStyle.hybrid,
            current: (latitude: -6.201, longitude: 106.817),
            follow: true,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('falls back to RoutePreview when backend is preview', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const RouteMap(points: [], revision: 0, style: MapStyle.normal),
          backend: MapBackend.preview,
        ),
      );
      await tester.pump();

      expect(find.byType(RoutePreview), findsOneWidget);
      expect(find.byType(FlutterMap), findsNothing);
    });
  });

  group('LinesMap widget', () {
    testWidgets('renders FlutterMap for interactive heatmap and shows emptyText banner', (tester) async {
      await tester.pumpWidget(_wrap(const LinesMap(lines: [], heat: true, emptyText: 'Belum ada heatmap')));
      await tester.pump();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Belum ada heatmap'), findsOneWidget);
    });

    testWidgets('uses lightweight canvas preview when preview is true even in OSM mode', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const LinesMap(
            lines: [
              [GeoPoint(-6.2, 106.81), GeoPoint(-6.21, 106.82)],
            ],
            preview: true,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FlutterMap), findsNothing);
    });
  });
}
