import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/geo_point.dart';
import '../domain/models/track_point.dart';
import '../domain/services/geo.dart';

/// Provided at the app root: whether a Google Maps key is configured.
class MapsAvailability {
  const MapsAvailability(this.enabled);
  final bool enabled;
}

typedef GeoPosition = ({double latitude, double longitude});

/// Shows a route on Google Maps, or an honest drawn preview when no Maps key
/// is configured. The preview never pretends to be a map.
///
/// [guide] is a saved route drawn under the recording (route following) and
/// [highlight] marks a part of the route by point index (segments).
class RouteMap extends StatelessWidget {
  const RouteMap({
    super.key,
    required this.points,
    required this.revision,
    required this.style,
    this.current,
    this.follow = false,
    this.height = 220,
    this.interactive = true,
    this.guide,
    this.highlight,
  });

  final List<TrackPoint> points;

  /// Changes whenever [points] change (cheap change detection).
  final int revision;
  final MapStyle style;
  final GeoPosition? current;

  /// Keep the camera on [current] (live recording).
  final bool follow;
  final double height;
  final bool interactive;
  final List<GeoPoint>? guide;
  final (int, int)? highlight;

  @override
  Widget build(BuildContext context) {
    final maps = context.watch<MapsAvailability?>()?.enabled ?? false;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: maps
            ? _GoogleRouteMap(
                points: points,
                revision: revision,
                style: style,
                current: current,
                follow: follow,
                interactive: interactive,
                guide: guide,
                highlight: highlight,
              )
            : RoutePreview(points: points, revision: revision, current: current, guide: guide, highlight: highlight),
      ),
    );
  }
}

class _GoogleRouteMap extends StatefulWidget {
  const _GoogleRouteMap({
    required this.points,
    required this.revision,
    required this.style,
    required this.current,
    required this.follow,
    required this.interactive,
    required this.guide,
    required this.highlight,
  });

  final List<TrackPoint> points;
  final int revision;
  final MapStyle style;
  final GeoPosition? current;
  final bool follow;
  final bool interactive;
  final List<GeoPoint>? guide;
  final (int, int)? highlight;

  @override
  State<_GoogleRouteMap> createState() => _GoogleRouteMapState();
}

MapType _mapType(MapStyle style) => switch (style) {
  MapStyle.normal => MapType.normal,
  MapStyle.satellite => MapType.satellite,
  MapStyle.terrain => MapType.terrain,
  MapStyle.hybrid => MapType.hybrid,
};

LatLngBounds? _latLngBounds(Iterable<(double, double)> coordinates) {
  final b = GeoBounds.ofCoordinates(coordinates);
  if (b == null || b.isPoint) return null;
  return LatLngBounds(southwest: LatLng(b.minLat, b.minLng), northeast: LatLng(b.maxLat, b.maxLng));
}

class _GoogleRouteMapState extends State<_GoogleRouteMap> {
  static Future<Map<String, BitmapDescriptor>>? _icons;

  GoogleMapController? _controller;
  Map<String, BitmapDescriptor> _markerIcons = const {};
  Set<Polyline> _polylines = const {};
  Object? _builtKey;
  LatLng? _lastCamera;

  static Future<Map<String, BitmapDescriptor>> _loadIcons() async {
    const config = ImageConfiguration(size: Size(33, 36));
    final entries = await Future.wait([
      for (final name in ['start', 'finish', 'current'])
        BitmapDescriptor.asset(
          config,
          'assets/markers/marker_$name.png',
          width: 33,
          height: 36,
        ).then((icon) => MapEntry(name, icon)),
    ]);
    return Map.fromEntries(entries);
  }

  @override
  void initState() {
    super.initState();
    _icons ??= _loadIcons();
    _icons!
        .then((icons) {
          if (mounted) setState(() => _markerIcons = icons);
        })
        .catchError((Object _) {});
  }

  LatLng? get _center {
    final c = widget.current;
    if (c != null) return LatLng(c.latitude, c.longitude);
    if (widget.points.isNotEmpty) return LatLng(widget.points.last.latitude, widget.points.last.longitude);
    final g = widget.guide;
    if (g != null && g.isNotEmpty) return LatLng(g.first.latitude, g.first.longitude);
    return null;
  }

  @override
  void didUpdateWidget(covariant _GoogleRouteMap old) {
    super.didUpdateWidget(old);
    final center = _center;
    if (widget.follow && center != null && center != _lastCamera) {
      _lastCamera = center;
      _controller?.animateCamera(CameraUpdate.newLatLng(center));
    }
  }

  Set<Polyline> _buildPolylines() {
    final key = (widget.revision, widget.guide, widget.highlight);
    if (_builtKey == key) return _polylines;
    _builtKey = key;
    final lines = <Polyline>{};
    final guide = widget.guide;
    if (guide != null && guide.length > 1) {
      lines.add(
        Polyline(
          polylineId: const PolylineId('guide'),
          points: [for (final p in guide) LatLng(p.latitude, p.longitude)],
          color: AppColors.text.withValues(alpha: 0.55),
          width: 6,
          patterns: [PatternItem.dash(18), PatternItem.gap(10)],
        ),
      );
    }
    final segments = segmentsOf(widget.points);
    for (var i = 0; i < segments.length; i++) {
      final path = [for (final p in segments[i]) LatLng(p.latitude, p.longitude)];
      if (path.length < 2) continue;
      lines
        ..add(Polyline(polylineId: PolylineId('o$i'), points: path, color: AppColors.brandDark, width: 9, zIndex: 1))
        ..add(Polyline(polylineId: PolylineId('r$i'), points: path, color: AppColors.lime, width: 5, zIndex: 2));
    }
    final h = widget.highlight;
    if (h != null && h.$2 > h.$1 && h.$2 < widget.points.length) {
      lines.add(
        Polyline(
          polylineId: const PolylineId('highlight'),
          points: [for (var i = h.$1; i <= h.$2; i++) LatLng(widget.points[i].latitude, widget.points[i].longitude)],
          color: AppColors.warning,
          width: 6,
          zIndex: 3,
        ),
      );
    }
    return _polylines = lines;
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};
    final pts = widget.points;
    if (pts.isNotEmpty) {
      markers.add(
        Marker(
          markerId: const MarkerId('start'),
          position: LatLng(pts.first.latitude, pts.first.longitude),
          icon: _markerIcons['start'] ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          anchor: const Offset(0.5, 1),
          infoWindow: const InfoWindow(title: 'Start'),
        ),
      );
      if (!widget.follow && pts.length > 1) {
        markers.add(
          Marker(
            markerId: const MarkerId('finish'),
            position: LatLng(pts.last.latitude, pts.last.longitude),
            icon: _markerIcons['finish'] ?? BitmapDescriptor.defaultMarker,
            anchor: const Offset(0.5, 1),
            infoWindow: const InfoWindow(title: 'Finish'),
          ),
        );
      }
    }
    final c = widget.current;
    if (widget.follow && c != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('current'),
          position: LatLng(c.latitude, c.longitude),
          icon: _markerIcons['current'] ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 3,
        ),
      );
    }
    return markers;
  }

  void _fitRoute(GoogleMapController c) {
    if (widget.follow) return;
    final bounds = _latLngBounds([
      for (final p in widget.points) (p.latitude, p.longitude),
      for (final p in widget.guide ?? const <GeoPoint>[]) (p.latitude, p.longitude),
    ]);
    if (bounds != null) c.animateCamera(CameraUpdate.newLatLngBounds(bounds, 36));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = _center;
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: center ?? const LatLng(-2.5, 118), // Indonesia overview
        zoom: center == null ? 4 : 16,
      ),
      mapType: _mapType(widget.style),
      style: widget.style == MapStyle.normal ? darkMapStyle : null,
      polylines: _buildPolylines(),
      markers: _buildMarkers(),
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      rotateGesturesEnabled: widget.interactive,
      scrollGesturesEnabled: widget.interactive,
      zoomGesturesEnabled: widget.interactive,
      tiltGesturesEnabled: false,
      gestureRecognizers: widget.interactive
          ? {const Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
      onMapCreated: (c) {
        _controller = c;
        _fitRoute(c);
      },
    );
  }
}

/// Fits coordinates into a canvas: equirectangular projection around the
/// centre with latitude correction. A minimum span of ~100 m stops a single
/// fix from being zoomed in absurdly; the bottom inset keeps lines clear of
/// the caption.
class _Projector {
  factory _Projector(Size size, Iterable<(double, double)> coordinates, {double padBottom = 46}) {
    final b = GeoBounds.ofCoordinates(coordinates)!;
    const minSpan = 0.0009, padX = 26.0, padTop = 26.0;
    final cosLat = math.cos(b.centerLat * math.pi / 180);
    final spanX = math.max((b.maxLng - b.minLng) * cosLat, minSpan);
    final spanY = math.max(b.maxLat - b.minLat, minSpan);
    final scale = math.min((size.width - 2 * padX) / spanX, (size.height - padTop - padBottom) / spanY);
    final mid = Offset(size.width / 2, padTop + (size.height - padTop - padBottom) / 2);
    return _Projector._(b.centerLat, b.centerLng, cosLat, scale, mid);
  }

  _Projector._(this._lat, this._lng, this._cos, this._scale, this._mid);

  final double _lat, _lng, _cos, _scale;
  final Offset _mid;

  Offset call(double lat, double lng) => _mid + Offset((lng - _lng) * _cos * _scale, -(lat - _lat) * _scale);

  Path path(Iterable<(double, double)> coordinates) {
    final path = Path();
    var first = true;
    for (final (lat, lng) in coordinates) {
      final o = this(lat, lng);
      first ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      first = false;
    }
    return path;
  }
}

void _paintBackdrop(Canvas canvas, Size size) {
  canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.brandDark);
  final grid = Paint()
    ..color = AppColors.surface
    ..strokeWidth = 1;
  for (var x = 0.0; x < size.width; x += 28) {
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
  }
  for (var y = 0.0; y < size.height; y += 28) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
  }
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..strokeWidth = width
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Widget _previewCaption(String text) => Positioned(
  left: 10,
  bottom: 10,
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
    child: Text(text, style: const TextStyle(color: AppColors.text, fontSize: 10)),
  ),
);

/// Drawn route preview used when Google Maps is not configured.
class RoutePreview extends StatelessWidget {
  const RoutePreview({
    super.key,
    required this.points,
    required this.revision,
    this.current,
    this.guide,
    this.highlight,
    this.caption = true,
  });

  final List<TrackPoint> points;
  final int revision;
  final GeoPosition? current;
  final List<GeoPoint>? guide;
  final (int, int)? highlight;
  final bool caption;

  @override
  Widget build(BuildContext context) {
    final empty = points.isEmpty && current == null && (guide?.isEmpty ?? true);
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _RoutePainter(points, revision, current, guide, highlight, caption)),
        if (empty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Rute akan tergambar di sini saat GPS merekam.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            ),
          ),
        if (caption) _previewCaption('Pratinjau rute · Google Maps belum dikonfigurasi'),
      ],
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.points, this.revision, this.current, this.guide, this.highlight, this.caption);

  final List<TrackPoint> points;
  final int revision;
  final GeoPosition? current;
  final List<GeoPoint>? guide;
  final (int, int)? highlight;
  final bool caption;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBackdrop(canvas, size);
    final guide = this.guide ?? const <GeoPoint>[];
    final all = [
      for (final p in points) (p.latitude, p.longitude),
      for (final p in guide) (p.latitude, p.longitude),
      if (current != null) (current!.latitude, current!.longitude),
    ];
    if (all.isEmpty) return;
    final project = _Projector(size, all, padBottom: caption ? 46 : 26);

    if (guide.length > 1) {
      final path = project.path([for (final p in guide) (p.latitude, p.longitude)]);
      final dashed = Path();
      for (final metric in path.computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 16) {
          dashed.addPath(metric.extractPath(d, math.min(d + 9, metric.length)), Offset.zero);
        }
      }
      canvas.drawPath(dashed, _stroke(AppColors.text.withValues(alpha: 0.55), 4));
    }

    final outline = _stroke(Colors.black, 8);
    final line = _stroke(AppColors.lime, 4.5);
    for (final segment in segmentsOf(points)) {
      final path = project.path([for (final p in segment) (p.latitude, p.longitude)]);
      canvas
        ..drawPath(path, outline)
        ..drawPath(path, line);
    }
    final h = highlight;
    if (h != null && h.$2 > h.$1 && h.$2 < points.length) {
      final path = project.path([for (var i = h.$1; i <= h.$2; i++) (points[i].latitude, points[i].longitude)]);
      canvas.drawPath(path, _stroke(AppColors.warning, 5.5));
    }

    if (points.isNotEmpty) {
      final start = project(points.first.latitude, points.first.longitude);
      canvas
        ..drawCircle(start, 7, Paint()..color = AppColors.lime)
        ..drawCircle(start, 3.5, Paint()..color = AppColors.brandDark);
      if (current == null && points.length > 1) {
        final end = project(points.last.latitude, points.last.longitude);
        canvas
          ..drawCircle(end, 7, Paint()..color = AppColors.text)
          ..drawCircle(end, 3.5, Paint()..color = AppColors.brandDark);
      }
    }
    final c = current;
    if (c != null) {
      final o = project(c.latitude, c.longitude);
      canvas
        ..drawCircle(o, 16, Paint()..color = AppColors.gps.withValues(alpha: 0.25))
        ..drawCircle(o, 8, Paint()..color = Colors.white)
        ..drawCircle(o, 6, Paint()..color = AppColors.gps);
    }
  }

  @override
  bool shouldRepaint(covariant _RoutePainter old) =>
      old.revision != revision || old.current != current || old.guide != guide || old.highlight != highlight;
}

/// Several polylines on one map: saved routes, segments, or the personal
/// heatmap ([heat] draws translucent lines so frequent paths glow brighter).
/// [preview] forces the drawn preview (list thumbnails).
class LinesMap extends StatelessWidget {
  const LinesMap({
    super.key,
    required this.lines,
    this.style = MapStyle.normal,
    this.height = 220,
    this.heat = false,
    this.preview = false,
    this.interactive = true,
    this.emptyText = 'Belum ada rute untuk ditampilkan.',
  });

  final List<List<GeoPoint>> lines;
  final MapStyle style;
  final double height;
  final bool heat;
  final bool preview;
  final bool interactive;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final maps = !preview && (context.watch<MapsAvailability?>()?.enabled ?? false);
    final usable = [
      for (final l in lines)
        if (l.length > 1) l,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(preview ? 10 : AppRadius.card),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: maps
            ? _GoogleLinesMap(lines: usable, style: style, heat: heat, interactive: interactive)
            : Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: _LinesPainter(usable, heat, caption: !preview)),
                  if (usable.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          emptyText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                  if (!preview) _previewCaption('Pratinjau · Google Maps belum dikonfigurasi'),
                ],
              ),
      ),
    );
  }
}

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.lines, this.heat, {required this.caption});

  final List<List<GeoPoint>> lines;
  final bool heat;
  final bool caption;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBackdrop(canvas, size);
    if (lines.isEmpty) return;
    final project = _Projector(size, [
      for (final l in lines)
        for (final p in l) (p.latitude, p.longitude),
    ], padBottom: caption ? 46 : 14);
    final paths = [
      for (final l in lines) project.path([for (final p in l) (p.latitude, p.longitude)]),
    ];
    if (heat) {
      final glow = _stroke(AppColors.lime.withValues(alpha: 0.22), 3);
      for (final path in paths) {
        canvas.drawPath(path, glow);
      }
      return;
    }
    for (final path in paths) {
      canvas
        ..drawPath(path, _stroke(Colors.black, caption ? 7 : 5))
        ..drawPath(path, _stroke(AppColors.lime, caption ? 4 : 2.5));
    }
    if (lines.length == 1) {
      final start = project(lines.single.first.latitude, lines.single.first.longitude);
      final end = project(lines.single.last.latitude, lines.single.last.longitude);
      canvas
        ..drawCircle(start, caption ? 6 : 4, Paint()..color = AppColors.lime)
        ..drawCircle(end, caption ? 6 : 4, Paint()..color = AppColors.text);
    }
  }

  @override
  bool shouldRepaint(covariant _LinesPainter old) => old.lines != lines || old.heat != heat;
}

class _GoogleLinesMap extends StatelessWidget {
  const _GoogleLinesMap({required this.lines, required this.style, required this.heat, required this.interactive});

  final List<List<GeoPoint>> lines;
  final MapStyle style;
  final bool heat;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final bounds = _latLngBounds([
      for (final l in lines)
        for (final p in l) (p.latitude, p.longitude),
    ]);
    final first = lines.isEmpty ? null : lines.first.first;
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: first == null ? const LatLng(-2.5, 118) : LatLng(first.latitude, first.longitude),
        zoom: first == null ? 4 : 13,
      ),
      mapType: _mapType(style),
      style: style == MapStyle.normal ? darkMapStyle : null,
      polylines: {
        for (var i = 0; i < lines.length; i++)
          Polyline(
            polylineId: PolylineId('l$i'),
            points: [for (final p in lines[i]) LatLng(p.latitude, p.longitude)],
            color: heat ? AppColors.lime.withValues(alpha: 0.3) : AppColors.lime,
            width: heat ? 3 : 5,
          ),
      },
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      rotateGesturesEnabled: false,
      scrollGesturesEnabled: interactive,
      zoomGesturesEnabled: interactive,
      tiltGesturesEnabled: false,
      gestureRecognizers: interactive
          ? {const Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
      onMapCreated: (c) {
        if (bounds != null) c.animateCamera(CameraUpdate.newLatLngBounds(bounds, 32));
      },
    );
  }
}

/// Dark Google Maps style matching the Electric Lime theme.
const darkMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#1d1f21"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#8a8f98"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#1d1f21"}]},
  {"featureType":"administrative","elementType":"geometry","stylers":[{"color":"#3a3d42"}]},
  {"featureType":"poi","elementType":"geometry","stylers":[{"color":"#24272a"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1f2b22"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#33363b"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#1a1c1e"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#44484e"}]},
  {"featureType":"transit","elementType":"geometry","stylers":[{"color":"#26292d"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#10202b"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#4b6878"}]}
]
''';
