import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/tile_cache.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/geo_point.dart';
import '../domain/models/track_point.dart';
import '../domain/services/geo.dart';
import '../domain/services/pace_coloring.dart';

const _indonesiaCenter = LatLng(-2.5, 118.0);
const _userAgentPackageName = 'com.zidhan.mytrack';

/// Desaturated, hue-preserving charcoal dark-mode matrix tuned for Esri World
/// Street Map: renders deep charcoal land (#202123), muted slate-blue water
/// (#2F4353), subtle dark sage parks (#2A3522), and crisp light street labels
/// (#B9BDC7) matching MY TRACK's dark theme without garish inversion artifacts.
const _darkStreetMatrix = <double>[
  0.0962, -0.8325, -0.0837, 0, 227.1, //
  -0.2512, -0.4940, -0.0848, 0, 231.65,
  -0.2603, -0.8731, 0.2734, 0, 243.3,
  0, 0, 0, 1, 0,
];

/// Free raster tile source configuration for non-Google map styles.
class OsmTileSpec {
  const OsmTileSpec({
    required this.urlTemplate,
    this.subdomains = const [],
    this.maxNativeZoom = 18,
    this.supportsRetina = false,
    this.darkFilter = false,
  });

  final String urlTemplate;
  final List<String> subdomains;
  final int maxNativeZoom;
  final bool supportsRetina;
  final bool darkFilter;
}

/// Maps each [MapStyle] to one or more free Esri ArcGIS tile layers (no API key
/// required) with crisp street, topographic, satellite, and hybrid cartography.
List<OsmTileSpec> osmTileLayersFor(MapStyle style, {Brightness brightness = Brightness.dark}) => switch (style) {
  MapStyle.normal => [
    OsmTileSpec(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
      maxNativeZoom: 18,
      darkFilter: brightness == Brightness.dark,
    ),
  ],
  MapStyle.satellite => const [
    OsmTileSpec(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
      maxNativeZoom: 18,
    ),
  ],
  MapStyle.terrain => const [
    OsmTileSpec(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}',
      maxNativeZoom: 18,
    ),
  ],
  MapStyle.hybrid => const [
    OsmTileSpec(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
      maxNativeZoom: 18,
    ),
    OsmTileSpec(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
      maxNativeZoom: 18,
    ),
    OsmTileSpec(
      urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
      maxNativeZoom: 18,
    ),
  ],
};

String osmAttributionFor(MapStyle style) => switch (style) {
  MapStyle.normal => '© Esri · Street Map',
  MapStyle.satellite => '© Esri · World Imagery',
  MapStyle.terrain => '© Esri · Topo Map',
  MapStyle.hybrid => '© Esri · World Imagery',
};

LatLngBounds? _osmBounds(Iterable<(double, double)> coordinates) {
  final b = GeoBounds.ofCoordinates(coordinates);
  if (b == null || b.isPoint) return null;
  return LatLngBounds(LatLng(b.minLat, b.minLng), LatLng(b.maxLat, b.maxLng));
}

List<Widget> _buildTileLayers(BuildContext context, MapStyle style, Brightness brightness, TileProvider? tileProvider) {
  final specs = osmTileLayersFor(style, brightness: brightness);
  final retina = RetinaMode.isHighDensity(context);
  final effectiveProvider = tileProvider ?? DiskCachedTileProvider.shared;
  return [
    for (var i = 0; i < specs.length; i++)
      TileLayer(
        key: ValueKey('osm_${style.name}_${brightness.name}_$i'),
        urlTemplate: specs[i].urlTemplate,
        subdomains: specs[i].subdomains,
        maxNativeZoom: specs[i].maxNativeZoom,
        retinaMode: specs[i].supportsRetina && retina,
        panBuffer: 1,
        keepBuffer: 2,
        tileDisplay: const TileDisplay.fadeIn(duration: Duration(milliseconds: 160)),
        evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
        userAgentPackageName: _userAgentPackageName,
        tileProvider: effectiveProvider,
        tileBuilder: specs[i].darkFilter
            ? (context, tileWidget, tile) =>
                  ColorFiltered(colorFilter: const ColorFilter.matrix(_darkStreetMatrix), child: tileWidget)
            : null,
      ),
  ];
}

Widget _attributionBadge(MapStyle style, AppPalette p) => Positioned(
  right: 8,
  bottom: 8,
  child: IgnorePointer(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: p.isDark ? Colors.black54 : const Color(0xE8FFFFFF),
        borderRadius: BorderRadius.circular(5),
        border: p.isDark ? null : Border.all(color: p.border),
      ),
      child: Text(osmAttributionFor(style), style: TextStyle(color: p.muted, fontSize: 9.5)),
    ),
  ),
);

Widget _dotMarker({required Color fill, required Color inner, double size = 16}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: fill,
    shape: BoxShape.circle,
    border: Border.all(color: Colors.black54, width: 1.5),
    boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 1.5))],
  ),
  child: Center(
    child: Container(
      width: size * 0.45,
      height: size * 0.45,
      decoration: BoxDecoration(color: inner, shape: BoxShape.circle),
    ),
  ),
);

Widget _gpsMarker(AppPalette p) => Container(
  width: 34,
  height: 34,
  decoration: BoxDecoration(color: p.gps.withValues(alpha: 0.24), shape: BoxShape.circle),
  child: Center(
    child: Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        color: p.gps,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 1))],
      ),
    ),
  ),
);

/// Interactive OpenStreetMap-based route map with live follow, guide route,
/// segment highlight, and full support for all [MapStyle] modes.
class OsmRouteMap extends StatefulWidget {
  const OsmRouteMap({
    super.key,
    required this.points,
    required this.revision,
    required this.style,
    this.current,
    this.follow = false,
    this.interactive = true,
    this.guide,
    this.highlight,
    this.colorByPace = false,
    this.tileProvider,
  });

  final List<TrackPoint> points;
  final int revision;
  final MapStyle style;
  final ({double latitude, double longitude})? current;
  final bool follow;
  final bool interactive;
  final List<GeoPoint>? guide;
  final (int, int)? highlight;
  final bool colorByPace;
  final TileProvider? tileProvider;

  @override
  State<OsmRouteMap> createState() => _OsmRouteMapState();
}

class _OsmRouteMapState extends State<OsmRouteMap> {
  final MapController _controller = MapController();
  bool _mapReady = false;
  LatLng? _lastCamera;
  List<Polyline> _polylines = const [];
  Object? _builtKey;

  LatLng? get _center {
    final c = widget.current;
    if (c != null) return LatLng(c.latitude, c.longitude);
    if (widget.points.isNotEmpty) return LatLng(widget.points.last.latitude, widget.points.last.longitude);
    final g = widget.guide;
    if (g != null && g.isNotEmpty) return LatLng(g.first.latitude, g.first.longitude);
    return null;
  }

  LatLngBounds? get _routeBounds => _osmBounds([
    for (final p in widget.points) (p.latitude, p.longitude),
    for (final p in widget.guide ?? const <GeoPoint>[]) (p.latitude, p.longitude),
  ]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OsmRouteMap old) {
    super.didUpdateWidget(old);
    if (!_mapReady) return;
    final center = _center;
    if (widget.follow && center != null && center != _lastCamera) {
      final zoom = _lastCamera == null || _controller.camera.zoom < 10 ? 16.0 : _controller.camera.zoom;
      _lastCamera = center;
      _controller.move(center, zoom);
    } else if (!widget.follow && (old.revision != widget.revision || old.guide != widget.guide)) {
      _fitRoute();
    }
  }

  void _fitRoute() {
    if (widget.follow || !_mapReady) return;
    final bounds = _routeBounds;
    if (bounds != null) {
      _controller.fitCamera(CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(36), maxZoom: 17));
    } else if (_center != null) {
      _controller.move(_center!, 16);
    }
  }

  List<Polyline> _buildPolylines(AppPalette p) {
    final key = (widget.revision, widget.guide, widget.highlight, widget.colorByPace, p.brightness);
    if (_builtKey == key) return _polylines;
    _builtKey = key;
    final lines = <Polyline>[];
    final guide = widget.guide;
    if (guide != null && guide.length > 1) {
      lines.add(
        Polyline(
          points: [for (final pt in guide) LatLng(pt.latitude, pt.longitude)],
          color: p.mapGuide,
          strokeWidth: 4.5,
          pattern: StrokePattern.dashed(segments: const [12, 8]),
        ),
      );
    }
    if (widget.colorByPace) {
      for (final slice in computePaceColoredSlices(widget.points)) {
        lines.add(
          Polyline(
            points: [for (final pt in slice.points) LatLng(pt.latitude, pt.longitude)],
            color: paceColorForRatio(slice.speedRatio),
            strokeWidth: 4.8,
            borderStrokeWidth: 2.6,
            borderColor: AppColors.brandDark,
          ),
        );
      }
    } else {
      for (final segment in segmentsOf(widget.points)) {
        if (segment.length < 2) continue;
        lines.add(
          Polyline(
            points: [for (final pt in segment) LatLng(pt.latitude, pt.longitude)],
            color: AppColors.lime,
            strokeWidth: 4.6,
            borderStrokeWidth: 2.8,
            borderColor: AppColors.brandDark,
          ),
        );
      }
    }
    final h = widget.highlight;
    if (h != null && h.$2 > h.$1 && h.$2 < widget.points.length) {
      lines.add(
        Polyline(
          points: [for (var i = h.$1; i <= h.$2; i++) LatLng(widget.points[i].latitude, widget.points[i].longitude)],
          color: p.warning,
          strokeWidth: 5.5,
        ),
      );
    }
    return _polylines = lines;
  }

  List<Marker> _buildMarkers(AppPalette p) {
    final markers = <Marker>[];
    final pts = widget.points;
    if (pts.isNotEmpty) {
      markers.add(
        Marker(
          point: LatLng(pts.first.latitude, pts.first.longitude),
          width: 18,
          height: 18,
          child: _dotMarker(fill: AppColors.lime, inner: AppColors.brandDark, size: 18),
        ),
      );
      if (!widget.follow && pts.length > 1) {
        markers.add(
          Marker(
            point: LatLng(pts.last.latitude, pts.last.longitude),
            width: 18,
            height: 18,
            child: _dotMarker(fill: p.mapEndMarker, inner: p.mapEndMarkerInner, size: 18),
          ),
        );
      }
    }
    final c = widget.current;
    if (widget.follow && c != null) {
      markers.add(Marker(point: LatLng(c.latitude, c.longitude), width: 34, height: 34, child: _gpsMarker(p)));
    }
    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final center = _center;
    final bounds = widget.follow ? null : _routeBounds;
    final polylines = _buildPolylines(p);
    final markers = _buildMarkers(p);
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            backgroundColor: p.mapBackdrop,
            initialCenter: center ?? _indonesiaCenter,
            initialZoom: center == null ? 4.5 : 16.0,
            initialCameraFit: bounds != null
                ? CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(36), maxZoom: 17)
                : null,
            minZoom: 2,
            maxZoom: 19,
            interactionOptions: InteractionOptions(
              flags: widget.interactive ? (InteractiveFlag.all & ~InteractiveFlag.rotate) : InteractiveFlag.none,
            ),
            onMapReady: () {
              _mapReady = true;
              if (widget.follow && center != null) {
                _lastCamera = center;
              } else if (bounds != null) {
                _fitRoute();
              }
            },
          ),
          children: [
            ..._buildTileLayers(context, widget.style, p.brightness, widget.tileProvider),
            if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
            if (markers.isNotEmpty) MarkerLayer(markers: markers),
          ],
        ),
        _attributionBadge(widget.style, p),
      ],
    );
  }
}

/// Interactive OpenStreetMap-based multi-polyline map (saved routes, segments,
/// personal heatmap).
class OsmLinesMap extends StatefulWidget {
  const OsmLinesMap({
    super.key,
    required this.lines,
    required this.style,
    required this.heat,
    required this.interactive,
    this.emptyText,
    this.tileProvider,
  });

  final List<List<GeoPoint>> lines;
  final MapStyle style;
  final bool heat;
  final bool interactive;
  final String? emptyText;
  final TileProvider? tileProvider;

  @override
  State<OsmLinesMap> createState() => _OsmLinesMapState();
}

class _OsmLinesMapState extends State<OsmLinesMap> {
  final MapController _controller = MapController();
  bool _mapReady = false;

  LatLngBounds? get _bounds => _osmBounds([
    for (final l in widget.lines)
      for (final p in l) (p.latitude, p.longitude),
  ]);

  LatLng? get _firstPoint =>
      widget.lines.isEmpty ? null : LatLng(widget.lines.first.first.latitude, widget.lines.first.first.longitude);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OsmLinesMap old) {
    super.didUpdateWidget(old);
    if (!_mapReady) return;
    if (old.lines != widget.lines) {
      final bounds = _bounds;
      if (bounds != null) {
        _controller.fitCamera(CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(32), maxZoom: 17));
      } else if (_firstPoint != null) {
        _controller.move(_firstPoint!, 14);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bounds = _bounds;
    final first = _firstPoint;
    final heatColor = p.isDark ? AppColors.lime.withValues(alpha: 0.35) : p.accent.withValues(alpha: 0.35);
    final polylines = [
      for (final l in widget.lines)
        Polyline(
          points: [for (final pt in l) LatLng(pt.latitude, pt.longitude)],
          color: widget.heat ? heatColor : AppColors.lime,
          strokeWidth: widget.heat ? 3.5 : 4.6,
          borderStrokeWidth: widget.heat ? 0 : 2.8,
          borderColor: AppColors.brandDark,
        ),
    ];
    final markers = [
      if (!widget.heat && widget.lines.length == 1) ...[
        Marker(
          point: LatLng(widget.lines.single.first.latitude, widget.lines.single.first.longitude),
          width: 16,
          height: 16,
          child: _dotMarker(fill: AppColors.lime, inner: AppColors.brandDark, size: 16),
        ),
        Marker(
          point: LatLng(widget.lines.single.last.latitude, widget.lines.single.last.longitude),
          width: 16,
          height: 16,
          child: _dotMarker(fill: p.mapEndMarker, inner: p.mapEndMarkerInner, size: 16),
        ),
      ],
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            backgroundColor: p.mapBackdrop,
            initialCenter: first ?? _indonesiaCenter,
            initialZoom: first == null ? 4.5 : 13.0,
            initialCameraFit: bounds != null
                ? CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(32), maxZoom: 17)
                : null,
            minZoom: 2,
            maxZoom: 19,
            interactionOptions: InteractionOptions(
              flags: widget.interactive ? (InteractiveFlag.all & ~InteractiveFlag.rotate) : InteractiveFlag.none,
            ),
            onMapReady: () {
              _mapReady = true;
            },
          ),
          children: [
            ..._buildTileLayers(context, widget.style, p.brightness, widget.tileProvider),
            if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
            if (markers.isNotEmpty) MarkerLayer(markers: markers),
          ],
        ),
        if (widget.lines.isEmpty && widget.emptyText != null)
          Positioned(
            left: 14,
            right: 14,
            top: 14,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.border),
                ),
                child: Text(
                  widget.emptyText!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.text, fontSize: 12),
                ),
              ),
            ),
          ),
        _attributionBadge(widget.style, p),
      ],
    );
  }
}
