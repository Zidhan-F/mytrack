import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/stats.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import 'goals_page.dart';
import 'records_page.dart';

/// 08 · Statistik.
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  StatsPeriod _period = StatsPeriod.week;

  int? _highlight(DateTime now) => switch (_period) {
    StatsPeriod.week => now.weekday - 1,
    StatsPeriod.month => (now.day - 1) ~/ 7,
    StatsPeriod.year => now.month - 1,
  };

  @override
  Widget build(BuildContext context) {
    final all = context.watch<ActivitiesController>().activities;
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;
    final now = DateTime.now();
    final summary = summarize(all, _period, now);
    final week = summarize(all, StatsPeriod.week, now);
    final goalPercent = (week.distanceMeters / (settings.weeklyGoalKm * 1000) * 100).round();

    return Scaffold(
      appBar: AppBar(title: const Text('Statistik'), centerTitle: false),
      body: ListView(
        padding: pagePadding,
        children: [
          PillChips<StatsPeriod>(
            options: StatsPeriod.values,
            selected: _period,
            label: (p) => p.label,
            onSelected: (p) => setState(() => _period = p),
          ),
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow('Total jarak · ${_period.label}'),
                const SizedBox(height: 8),
                BigMetric(formatDistance(summary.distanceMeters, unit), unit: unit.symbol, size: 44),
                const SizedBox(height: 16),
                DistanceBarChart(
                  values: summary.buckets,
                  labels: summary.labels,
                  highlight: _highlight(now),
                  tooltip: (i) => '${formatDistance(summary.buckets[i], unit)} ${unit.symbol}',
                ),
                const SizedBox(height: 16),
                MetricGrid(
                  tiles: [
                    MetricTile(label: 'Aktivitas', value: '${summary.count}'),
                    MetricTile(label: 'Waktu aktif', value: formatDurationShort(summary.activeSeconds)),
                  ],
                ),
              ],
            ),
          ),
          if (summary.count > 0) ...[
            const SectionTitle('Per olahraga'),
            SettingsGroup(
              children: [
                for (final sport in Sport.values)
                  if (summary.activities.any((a) => a.sport == sport))
                    _SportRow(
                      sport: sport,
                      count: summary.activities.where((a) => a.sport == sport).length,
                      distance:
                          '${formatDistance(summary.activities.where((a) => a.sport == sport).fold(0.0, (s, a) => s + a.distanceMeters), unit)} ${unit.symbol}',
                    ),
              ],
            ),
          ],
          const SectionTitle('Performa pribadi'),
          _LinkCard(
            icon: Icons.track_changes_rounded,
            title: 'Target latihan',
            subtitle: '$goalPercent% dari target mingguan',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GoalsPage())),
          ),
          const SizedBox(height: 10),
          _LinkCard(
            icon: Icons.emoji_events_outlined,
            title: 'Rekor pribadi',
            subtitle: 'Jarak & waktu terbaik',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RecordsPage())),
          ),
        ],
      ),
    );
  }
}

class _SportRow extends StatelessWidget {
  const _SportRow({required this.sport, required this.count, required this.distance});
  final Sport sport;
  final int count;
  final String distance;

  @override
  Widget build(BuildContext context) => SettingsTile(
    leading: Icon(sportIcon(sport), color: AppColors.lime),
    title: sport.label,
    subtitle: '$count aktivitas',
    trailing: Text(distance, style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SectionCard(
    onTap: onTap,
    child: Row(
      children: [
        IconBox(icon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 3),
              Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
      ],
    ),
  );
}
