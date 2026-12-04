import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/share_summary.dart';
import '../core/theme.dart';
import '../domain/models/activity.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/track_point.dart';
import '../domain/services/geo.dart';
import '../domain/services/metrics.dart';
import '../domain/services/pace_coloring.dart';
import 'activity_tile.dart';
import 'route_map.dart';

/// Visual template for the shareable activity card.
enum ShareCardStyle {
  dark('Kartu Gelap'),
  map('Peta'),
  photo('Foto'),
  transparent('Transparan');

  const ShareCardStyle(this.label);
  final String label;
}

/// Output aspect ratio for feed/chat (4:5) or Stories/Status (9:16).
enum ShareCardAspect {
  feed('4:5', 4 / 5),
  story('9:16', 9 / 16);

  const ShareCardAspect(this.label, this.ratio);
  final String label;
  final double ratio;
}

/// Accent colour preset for route, pace highlight, and badge on the share card.
enum ShareAccent {
  lime('Electric Lime', AppColors.lime),
  white('Putih', Colors.white),
  orange('Oranye', Color(0xFFFF7A2F));

  const ShareAccent(this.label, this.color);
  final String label;
  final Color color;
}

/// Strava-style personal activity share card displaying route track, distance,
/// pace/speed, duration, elevation, and optional splits.
///
/// Wrap in a [RepaintBoundary] to export crisp HD PNGs — including true alpha
/// transparency when [style] is [ShareCardStyle.transparent].
class ActivityShareCard extends StatelessWidget {
  const ActivityShareCard({
    super.key,
    required this.activity,
    required this.routePoints,
    required this.unit,
    required this.style,
    required this.aspect,
    this.mapStyle = MapStyle.normal,
    this.photoPath,
    this.showRoute = true,
    this.showSplits = false,
    this.colorByPace = false,
    this.accent = ShareAccent.lime,
    this.athleteName,
  });

  final Activity activity;

  /// Track points to render (already privacy-trimmed when requested).
  final List<TrackPoint> routePoints;
  final DistanceUnit unit;
  final ShareCardStyle style;
  final ShareCardAspect aspect;
  final MapStyle mapStyle;
  final String? photoPath;
  final bool showRoute;
  final bool showSplits;
  final bool colorByPace;
  final ShareAccent accent;
  final String? athleteName;

  @override
  Widget build(BuildContext context) {
    final isTransparent = style == ShareCardStyle.transparent;
    final hasRoute = showRoute && routePoints.length > 1;
    final hasPhoto = style == ShareCardStyle.photo && photoPath != null && photoPath!.isNotEmpty;
    final splits = activity.points.length > 1
        ? computeSplits(activity.points, unitMeters: unit.meters)
        : const <SplitTime>[];
    final fastestSplit = _fastestFullSplit(splits);
    final paceStat = activityPaceStat(activity, unit);
    final isStory = aspect == ShareCardAspect.story;

    final cardContent = Padding(
      padding: EdgeInsets.fromLTRB(20, isStory ? 26 : 20, 20, isStory ? 28 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(activity: activity, isTransparent: isTransparent, accent: accent.color),
          Expanded(
            child: hasRoute && style != ShareCardStyle.map
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: isStory ? 24 : 14),
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _ShareTrackPainter(
                        points: routePoints,
                        strokeColor: accent.color,
                        colorByPace: colorByPace,
                        withShadow: isTransparent || hasPhoto,
                      ),
                    ),
                  )
                : const SizedBox.expand(),
          ),
          _StatsBlock(
            activity: activity,
            unit: unit,
            paceStat: paceStat,
            fastestSplit: fastestSplit,
            splits: showSplits ? splits : const [],
            athleteName: athleteName,
            accent: accent.color,
            isTransparent: isTransparent,
            isPhotoOrMap: hasPhoto || style == ShareCardStyle.map,
          ),
        ],
      ),
    );

    if (isTransparent) {
      return AspectRatio(aspectRatio: aspect.ratio, child: cardContent);
    }

    return AspectRatio(
      aspectRatio: aspect.ratio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (style == ShareCardStyle.map)
              _MapBackground(
                points: routePoints,
                revision: activity.id ?? 0,
                mapStyle: mapStyle,
                colorByPace: colorByPace,
              )
            else if (hasPhoto)
              _PhotoBackground(path: photoPath!)
            else
              _DarkBackground(accent: accent.color),
            if (style == ShareCardStyle.map || hasPhoto) const _ReadabilityScrim(),
            cardContent,
          ],
        ),
      ),
    );
  }

  SplitTime? _fastestFullSplit(List<SplitTime> splits) {
    SplitTime? best;
    for (final s in splits) {
      if (s.isPartial || s.seconds <= 0) continue;
      if (best == null || s.paceSeconds < best.paceSeconds) best = s;
    }
    return best;
  }
}

class _DarkBackground extends StatelessWidget {
  const _DarkBackground({this.accent = AppColors.lime});
  final Color accent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF17181B), Color(0xFF0E0F10)],
      ),
      border: Border.all(color: AppColors.surfaceHigh, width: 1),
      borderRadius: BorderRadius.circular(20),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: RadialGradient(
          center: const Alignment(0.85, -0.8),
          radius: 0.9,
          colors: [accent.withValues(alpha: 0.1), Colors.transparent],
        ),
      ),
    ),
  );
}

class _MapBackground extends StatelessWidget {
  const _MapBackground({
    required this.points,
    required this.revision,
    required this.mapStyle,
    this.colorByPace = false,
  });
  final List<TrackPoint> points;
  final int revision;
  final MapStyle mapStyle;
  final bool colorByPace;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => RouteMap(
      points: points,
      revision: revision,
      style: mapStyle,
      height: constraints.maxHeight,
      interactive: false,
      colorByPace: colorByPace,
    ),
  );
}

class _PhotoBackground extends StatelessWidget {
  const _PhotoBackground({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) =>
      Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, _, _) => const _DarkBackground());
}

class _ReadabilityScrim extends StatelessWidget {
  const _ReadabilityScrim();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0.0, 0.25, 0.52, 1.0],
        colors: [Color(0x99000000), Color(0x18000000), Color(0x33000000), Color(0xE60B0C0D)],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.activity, required this.isTransparent, required this.accent});
  final Activity activity;
  final bool isTransparent;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final shadows = isTransparent ? _textShadows : null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 3,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      letterSpacing: 0.6,
                      shadows: shadows,
                    ),
                    children: [
                      TextSpan(
                        text: 'MY ',
                        style: TextStyle(color: accent),
                      ),
                      const TextSpan(
                        text: 'TRACK',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: isTransparent ? Colors.black.withValues(alpha: 0.45) : accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(sportIcon(activity.sport), size: 12, color: accent),
                      const SizedBox(width: 4),
                      Text(
                        activity.sport.shortLabel.toUpperCase(),
                        style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Text(
            formatDate(activity.startedAt),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              shadows: shadows,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatsBlock extends StatelessWidget {
  const _StatsBlock({
    required this.activity,
    required this.unit,
    required this.paceStat,
    required this.fastestSplit,
    required this.splits,
    required this.athleteName,
    required this.accent,
    required this.isTransparent,
    required this.isPhotoOrMap,
  });

  final Activity activity;
  final DistanceUnit unit;
  final ({String label, String value}) paceStat;
  final SplitTime? fastestSplit;
  final List<SplitTime> splits;
  final String? athleteName;
  final Color accent;
  final bool isTransparent;
  final bool isPhotoOrMap;

  @override
  Widget build(BuildContext context) {
    final shadows = isTransparent || isPhotoOrMap ? _textShadows : null;
    final secondaryItems = <String>[
      if (activity.elevationGainMeters != null) '↑${formatOptional(activity.elevationGainMeters)} m',
      if (fastestSplit != null && !activity.sport.prefersSpeed)
        'Tercepat ${formatPaceValue(fastestSplit!.paceSeconds)} ${unit.paceSymbol}',
      if (activity.caloriesKcal != null) '${formatOptional(activity.caloriesKcal)} kkal',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          activity.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            shadows: shadows,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _HeroMetric(
                label: 'JARAK',
                value: formatDistance(activity.distanceMeters, unit),
                unit: unit.symbol,
                highlight: false,
                shadows: shadows,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _HeroMetric(
                label: paceStat.label.toUpperCase(),
                value: activity.sport.prefersSpeed
                    ? formatSpeed(activity.distanceMeters, activity.activeSeconds, unit)
                    : formatPace(activity.distanceMeters, activity.activeSeconds, unit),
                unit: activity.sport.prefersSpeed ? unit.speedSymbol : unit.paceSymbol,
                highlightColor: accent,
                shadows: shadows,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _HeroMetric(
                label: 'WAKTU',
                value: formatDuration(activity.activeSeconds),
                highlight: false,
                shadows: shadows,
              ),
            ),
          ],
        ),
        if (splits.isNotEmpty) ...[
          const SizedBox(height: 12),
          _CompactSplitsBar(
            splits: splits,
            unit: unit,
            prefersSpeed: activity.sport.prefersSpeed,
            isTransparent: isTransparent,
          ),
        ],
        if (secondaryItems.isNotEmpty || (athleteName != null && athleteName!.trim().isNotEmpty)) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (secondaryItems.isNotEmpty)
                Expanded(
                  child: Text(
                    secondaryItems.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      shadows: shadows,
                    ),
                  ),
                ),
              if (athleteName != null && athleteName!.trim().isNotEmpty)
                Text(
                  athleteName!.trim(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    shadows: shadows,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.label,
    required this.value,
    this.unit,
    this.highlight = false,
    this.highlightColor,
    this.shadows,
  });

  final String label;
  final String value;
  final String? unit;
  final bool highlight;
  final Color? highlightColor;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final activeColor = highlightColor ?? (highlight ? AppColors.lime : Colors.white);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            shadows: shadows,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: activeColor,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  height: 1.05,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  shadows: shadows,
                ),
              ),
              if (unit != null && value != placeholder) ...[
                const SizedBox(width: 3),
                Text(
                  unit!,
                  style: TextStyle(
                    color: highlightColor != null || highlight
                        ? activeColor.withValues(alpha: 0.85)
                        : Colors.white.withValues(alpha: 0.72),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    shadows: shadows,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactSplitsBar extends StatelessWidget {
  const _CompactSplitsBar({
    required this.splits,
    required this.unit,
    required this.prefersSpeed,
    required this.isTransparent,
  });

  final List<SplitTime> splits;
  final DistanceUnit unit;
  final bool prefersSpeed;
  final bool isTransparent;

  @override
  Widget build(BuildContext context) {
    final shown = splits.take(5).toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isTransparent ? Colors.black.withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    shown[i].isPartial
                        ? '${formatDistance(shown[i].distanceMeters, unit)}${unit.symbol}'
                        : '${unit.symbol} ${shown[i].index}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      prefersSpeed
                          ? formatSpeed(shown[i].distanceMeters, shown[i].seconds, unit)
                          : formatPaceValue(shown[i].paceSeconds),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShareTrackPainter extends CustomPainter {
  const _ShareTrackPainter({
    required this.points,
    required this.strokeColor,
    required this.colorByPace,
    required this.withShadow,
  });

  final List<TrackPoint> points;
  final Color strokeColor;
  final bool colorByPace;
  final bool withShadow;

  @override
  void paint(Canvas canvas, Size size) {
    final coords = [for (final p in points) (p.latitude, p.longitude)];
    final b = GeoBounds.ofCoordinates(coords);
    if (b == null) return;

    const minSpan = 0.0008;
    const pad = 18.0;
    final cosLat = math.cos(b.centerLat * math.pi / 180);
    final spanX = math.max((b.maxLng - b.minLng) * cosLat, minSpan);
    final spanY = math.max(b.maxLat - b.minLat, minSpan);
    final availW = math.max(1.0, size.width - pad * 2);
    final availH = math.max(1.0, size.height - pad * 2);
    final scale = math.min(availW / spanX, availH / spanY);
    final mid = Offset(size.width / 2, size.height / 2);

    Offset project(double lat, double lng) =>
        mid + Offset((lng - b.centerLng) * cosLat * scale, -(lat - b.centerLat) * scale);

    Paint linePaint(Color color, double width, {MaskFilter? mask}) => Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = mask;

    final outline = linePaint(Colors.black.withValues(alpha: withShadow ? 0.72 : 0.45), 6.5);
    if (colorByPace) {
      for (final slice in computePaceColoredSlices(points)) {
        if (slice.points.length < 2) continue;
        final path = Path();
        for (var i = 0; i < slice.points.length; i++) {
          final o = project(slice.points[i].latitude, slice.points[i].longitude);
          i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        final c = paceColorForRatio(slice.speedRatio);
        canvas
          ..drawPath(path, linePaint(c.withValues(alpha: 0.25), 10, mask: const MaskFilter.blur(BlurStyle.normal, 4)))
          ..drawPath(path, outline)
          ..drawPath(path, linePaint(c, 4.0));
      }
    } else {
      final glow = linePaint(strokeColor.withValues(alpha: 0.28), 11, mask: const MaskFilter.blur(BlurStyle.normal, 4));
      final core = linePaint(strokeColor, 3.8);
      for (final seg in segmentsOf(points)) {
        if (seg.length < 2) continue;
        final path = Path();
        for (var i = 0; i < seg.length; i++) {
          final o = project(seg[i].latitude, seg[i].longitude);
          i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        canvas
          ..drawPath(path, glow)
          ..drawPath(path, outline)
          ..drawPath(path, core);
      }
    }

    final start = project(points.first.latitude, points.first.longitude);
    final end = project(points.last.latitude, points.last.longitude);
    canvas
      ..drawCircle(start, 6, Paint()..color = strokeColor)
      ..drawCircle(start, 3, Paint()..color = AppColors.brandDark)
      ..drawCircle(end, 6, Paint()..color = Colors.white)
      ..drawCircle(end, 3, Paint()..color = AppColors.brandDark);
  }

  @override
  bool shouldRepaint(covariant _ShareTrackPainter old) =>
      old.points != points ||
      old.strokeColor != strokeColor ||
      old.colorByPace != colorByPace ||
      old.withShadow != withShadow;
}

const _textShadows = [
  Shadow(color: Color(0xCC000000), blurRadius: 8, offset: Offset(0, 1)),
  Shadow(color: Color(0x80000000), blurRadius: 16, offset: Offset(0, 2)),
];
