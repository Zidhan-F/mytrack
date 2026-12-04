import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Minimal distance bar chart matching the design: lime bars for active
/// buckets, a short muted stub for empty ones, labels underneath.
class DistanceBarChart extends StatelessWidget {
  const DistanceBarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.tooltip,
    this.height = 96,
    this.highlight,
  });

  final List<double> values;
  final List<String> labels;
  final String Function(int index) tooltip;
  final double height;

  /// Bucket to emphasise (e.g. today); others stay lime but slightly dimmed.
  final int? highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxValue = values.fold<double>(0, math.max);
    return Semantics(
      label: 'Grafik jarak',
      child: SizedBox(
        height: height + 22,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Tooltip(
                  message: tooltip(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                        width: values.length > 8 ? 12 : 18,
                        height: values[i] <= 0 || maxValue <= 0 ? 3 : math.max(6, height * values[i] / maxValue),
                        decoration: BoxDecoration(
                          color: values[i] <= 0
                              ? p.surfaceHigh
                              : (highlight == null || highlight == i)
                              ? p.chartAccent
                              : p.chartAccent.withValues(alpha: p.isDark ? 0.75 : 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        labels[i],
                        style: TextStyle(
                          color: highlight == i ? p.text : p.muted,
                          fontSize: 11,
                          fontWeight: highlight == i ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
