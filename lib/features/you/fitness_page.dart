import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/services/analysis.dart';
import '../../domain/services/stats.dart';
import '../../domain/services/training.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';

/// Kebugaran & kesegaran: fitness (42-day load), fatigue (7-day load) and
/// form, from relative effort. No heart-rate sensor needed.
class FitnessPage extends StatefulWidget {
  const FitnessPage({super.key});

  @override
  State<FitnessPage> createState() => _FitnessPageState();
}

class _FitnessPageState extends State<FitnessPage> {
  int _days = 90;

  static (String, Color) _formLabel(double form) {
    if (form > 5) return ('Segar', AppColors.gps);
    if (form >= -10) return ('Seimbang', AppColors.lime);
    if (form >= -30) return ('Produktif', AppColors.warning);
    return ('Risiko kelelahan', AppColors.error);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActivitiesController>();
    final activities = controller.activities;
    final now = DateTime.now();
    final series = fitnessSeries(activities, now, days: _days);
    final today = series.last;
    final (label, color) = _formLabel(today.form);
    final dayFormat = DateFormat('d MMM', appLocale);
    final origin = series.first.day;
    double x(DateTime d) => d.difference(origin).inHours / 24;

    final chart = [
      ChartSeries([for (final d in series) ChartSample(x(d.day), d.fitness)], fill: true, label: 'Kebugaran'),
      ChartSeries(
        [for (final d in series) ChartSample(x(d.day), d.fatigue)],
        color: AppColors.warning,
        label: 'Kelelahan',
      ),
      ChartSeries([for (final d in series) ChartSample(x(d.day), d.form)], color: AppColors.gps, label: 'Bentuk'),
    ];

    // Weekly relative effort against the three weeks before.
    final week = rangeFor(StatsPeriod.week, now);
    int weekLoad(int offset) {
      final r = rangeFor(StatsPeriod.week, now, offset: offset);
      return [
        for (final a in activities)
          if (r.contains(a.startedAt)) controller.relativeEffortOf(a).score,
      ].fold(0, (s, v) => s + v);
    }

    final thisWeek = weekLoad(0);
    final average = (weekLoad(-1) + weekLoad(-2) + weekLoad(-3)) / 3;
    final thisWeekActivities = activities.where((a) => week.contains(a.startedAt)).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Kebugaran & kesegaran')),
      body: ListView(
        padding: pagePadding,
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Hari ini'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: StatColumn(label: 'Kebugaran', value: today.fitness.round().toString()),
                    ),
                    Expanded(
                      child: StatColumn(label: 'Kelelahan', value: today.fatigue.round().toString()),
                    ),
                    Expanded(
                      child: StatColumn(label: 'Bentuk', value: today.form.round().toString()),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StatusPill(label: label.toUpperCase(), color: color),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PillChips<int>(
            options: const [30, 90, 180],
            selected: _days,
            label: (d) => '$d hari',
            onSelected: (d) => setState(() => _days = d),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              children: [
                LineChart(
                  series: chart,
                  height: 180,
                  yLabel: (y) => y.round().toString(),
                  xLabel: (v) => dayFormat.format(origin.add(Duration(days: v.round()))),
                  semanticLabel: 'Grafik kebugaran, kelelahan, dan bentuk',
                ),
                const SizedBox(height: 10),
                ChartLegend(series: chart),
              ],
            ),
          ),
          const SectionTitle('Usaha relatif minggu ini'),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    BigMetric('$thisWeek', size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'rata-rata 3 minggu: ${average.round()}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ProgressBar(
                  average <= 0 ? (thisWeek > 0 ? 1 : 0) : thisWeek / (average * 1.5),
                  color: average > 0 && thisWeek > average * 1.3 ? AppColors.warning : AppColors.lime,
                ),
                const SizedBox(height: 8),
                Text(_weekVerdict(thisWeek, average), style: const TextStyle(fontSize: 13, height: 1.4)),
                if (thisWeekActivities.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final a in thisWeekActivities) _EffortRow(activity: a),
                ],
              ],
            ),
          ),
          const Footnote(
            'Usaha relatif = tingkat usaha (RPE 1–10) × menit aktif. Jika RPE tidak diisi, MY TRACK '
            'memperkirakannya dari jenis latihan dan kecepatanmu dibanding kebiasaan 90 hari terakhir. '
            'Kebugaran adalah rata-rata tertimbang 42 hari, kelelahan 7 hari, bentuk = kebugaran − kelelahan.',
          ),
        ],
      ),
    );
  }

  static String _weekVerdict(int week, double average) {
    if (average <= 0) return week == 0 ? 'Belum ada aktivitas minggu ini.' : 'Minggu pertama: terus konsisten!';
    final ratio = week / average;
    if (ratio < 0.7) return 'Lebih ringan dari biasanya: cocok untuk pemulihan.';
    if (ratio <= 1.3) return 'Sesuai kebiasaanmu: beban latihan stabil.';
    return 'Jauh di atas biasanya: perhatikan pemulihan agar tidak cedera.';
  }
}

class _EffortRow extends StatelessWidget {
  const _EffortRow({required this.activity});
  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final effort = context.read<ActivitiesController>().relativeEffortOf(activity);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${DateFormat.E(appLocale).format(activity.startedAt)} · ${activity.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Text('${effort.score}${effort.estimated ? '*' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
