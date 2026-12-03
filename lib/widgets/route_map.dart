import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../domain/models/app_settings.dart';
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
              )
            : RoutePreview(points: points, revision: revision, current: current),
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
  });

  final List<TrackPoint> points;
  final int revision;
  final MapStyle style;
  final GeoPosition? current;
  final bool follow;
  final bool interactive;

  @override
  State<_GoogleRouteMap> createState() => _GoogleRouteMapState();
}

class _GoogleRouteMapState extends State<_GoogleRouteMap> {
  static Future<Map<String, BitmapDescriptor>>? _icons;

  GoogleMapController? _controller;
  Map<String, BitmapDescriptor> _markerIcons = const {};
  Set<Polyline> _polylines = const {};
  int? _builtRevision;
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
    if (_builtRevision == widget.revision) return _polylines;
    _builtRevision = widget.revision;
    final lines = <Polyline>{};
    final segments = segmentsOf(widget.points);
    for (var i = 0; i < segments.length; i++) {
      final path = [for (final p in segments[i]) LatLng(p.latitude, p.longitude)];
      if (path.length < 2) continue;
      lines
        ..add(Polyline(polylineId: PolylineId('o$i'), points: path, color: AppColors.brandDark, width: 9, zIndex: 1))
        ..add(Polyline(polylineId: PolylineId('r$i'), points: path, color: AppColors.lime, width: 5, zIndex: 2));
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
    final bounds = GeoBounds.of(widget.points);
    if (widget.follow || bounds == null || bounds.isPoint) return;
    c.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: LatLng(bounds.minLat, bounds.minLng), northeast: LatLng(bounds.maxLat, bounds.maxLng)),
        36,
      ),
    );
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
      mapType: switch (widget.style) {
        MapStyle.normal => MapType.normal,
        MapStyle.satellite => MapType.satellite,
        MapStyle.terrain => MapType.terrain,
        MapStyle.hybrid => MapType.hybrid,
      },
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

/// Drawn route preview used when Google Maps is not configured.
class RoutePreview extends StatelessWidget {
  const RoutePreview({super.key, required this.points, required this.revision, this.current});

  final List<TrackPoint> points;
  final int revision;
  final GeoPosition? current;

  @override
  Widget build(BuildContext context) {
    final empty = points.isEmpty && current == null;
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _RoutePainter(points, revision, current)),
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
        Positioned(
          left: 10,
          bottom: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
            child: const Text(
              'Pratinjau rute · Google Maps belum dikonfigurasi',
              style: TextStyle(color: AppColors.text, fontSize: 10),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.points, this.revision, this.current);

  final List<TrackPoint> points;
  final int revision;
  final GeoPosition? current;

  @override
  void paint(Canvas canvas, Size size) {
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

    final all = [for (final p in points) (latitude: p.latitude, longitude: p.longitude), ?current];
    if (all.isEmpty) return;

    var minLat = all.first.latitude, maxLat = minLat, minLng = all.first.longitude, maxLng = minLng;
    for (final p in all) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    // Equirectangular projection around the route centre; latitude
    // correction keeps the shape. A minimum span of ~100 m stops a single
    // fix or a brand-new route from being zoomed in absurdly, and the bottom
    // inset keeps the route clear of the caption.
    const minSpan = 0.0009, padX = 26.0, padTop = 26.0, padBottom = 46.0;
    final centerLat = (minLat + maxLat) / 2, centerLng = (minLng + maxLng) / 2;
    final cosLat = math.cos(centerLat * math.pi / 180);
    final spanX = math.max((maxLng - minLng) * cosLat, minSpan);
    final spanY = math.max(maxLat - minLat, minSpan);
    final scale = math.min((size.width - 2 * padX) / spanX, (size.height - padTop - padBottom) / spanY);
    final mid = Offset(size.width / 2, padTop + (size.height - padTop - padBottom) / 2);
    Offset project(double lat, double lng) =>
        mid + Offset((lng - centerLng) * cosLat * scale, -(lat - centerLat) * scale);

    final outline = Paint()
      ..color = Colors.black
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final line = Paint()
      ..color = AppColors.lime
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final segment in segmentsOf(points)) {
      final path = Path();
      for (var i = 0; i < segment.length; i++) {
        final o = project(segment[i].latitude, segment[i].longitude);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas
        ..drawPath(path, outline)
        ..drawPath(path, line);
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
  bool shouldRepaint(covariant _RoutePainter old) => old.revision != revision || old.current != current;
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
