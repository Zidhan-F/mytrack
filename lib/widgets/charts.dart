import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../domain/services/analysis.dart';

/// One line of a [LineChart].
class ChartSeries {
  const ChartSeries(this.samples, {this.color, this.fill = false, this.label});
  final List<ChartSample> samples;
  final Color? color;
  final bool fill;
  final String? label;
}

/// Minimal line/area chart with min/max labels, drawn with a painter so it
/// stays light and themable.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.series,
    required this.yLabel,
    required this.xLabel,
    this.height = 150,
    this.invertY = false,
    this.zeroBased = false,
    this.semanticLabel,
  });

  final List<ChartSeries> series;
  final String Function(double y) yLabel;
  final String Function(double x) xLabel;
  final double height;

  /// Draw larger values lower (pace charts: faster is higher).
  final bool invertY;
  final bool zeroBased;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final all = [for (final s in series) ...s.samples];
    if (all.length < 2) return SizedBox(height: height);
    var minY = all.map((s) => s.y).reduce(math.min);
    var maxY = all.map((s) => s.y).reduce(math.max);
    if (zeroBased) minY = math.min(0, minY);
    if ((maxY - minY).abs() < 1e-6) {
      maxY += 1;
      minY -= zeroBased ? 0 : 1;
    }
    final p = context.palette;
    final minX = all.map((s) => s.x).reduce(math.min);
    final maxX = all.map((s) => s.x).reduce(math.max);
    final labelStyle = TextStyle(color: p.muted, fontSize: 10);
    return Semantics(
      label: semanticLabel,
      child: Column(
        children: [
          SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: CustomPaint(
                    painter: _LinePainter(series, minX, maxX, minY, maxY, invertY, p.border, p.chartAccent),
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(yLabel(invertY ? minY : maxY), style: labelStyle),
                    Text(yLabel(invertY ? maxY : minY), style: labelStyle),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(xLabel(minX), style: labelStyle),
              const Spacer(),
              Text(xLabel((minX + maxX) / 2), style: labelStyle),
              const Spacer(),
              Text(xLabel(maxX), style: labelStyle),
              const SizedBox(width: 30),
            ],
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.series, this.minX, this.maxX, this.minY, this.maxY, this.invert, this.gridColor, this.defaultColor);

  final List<ChartSeries> series;
  final double minX, maxX, minY, maxY;
  final bool invert;
  final Color gridColor;
  final Color defaultColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    Offset at(ChartSample s) {
      final fx = maxX == minX ? 0.0 : (s.x - minX) / (maxX - minX);
      var fy = (s.y - minY) / (maxY - minY);
      if (invert) fy = 1 - fy;
      return Offset(fx * size.width, size.height - fy * size.height);
    }

    for (final s in series) {
      if (s.samples.length < 2) continue;
      final seriesColor = s.color ?? defaultColor;
      final path = Path();
      for (var i = 0; i < s.samples.length; i++) {
        final o = at(s.samples[i]);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      if (s.fill) {
        final area = Path.from(path)
          ..lineTo(at(s.samples.last).dx, size.height)
          ..lineTo(at(s.samples.first).dx, size.height)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [seriesColor.withValues(alpha: 0.30), seriesColor.withValues(alpha: 0.02)],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = seriesColor
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.series != series || old.gridColor != gridColor || old.defaultColor != defaultColor;
}

/// Legend row for multi-series charts.
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.series});
  final List<ChartSeries> series;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final s in series)
          if (s.label != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: s.color ?? p.chartAccent, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(s.label!, style: TextStyle(color: p.muted, fontSize: 12)),
                ),
              ],
            ),
      ],
    );
  }
}
