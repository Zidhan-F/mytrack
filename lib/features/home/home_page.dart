import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../app/shell_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/services/stats.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import '../history/activity_detail_page.dart';
import '../tracking/tracker_controller.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final activities = context.watch<ActivitiesController>();
    final settings = context.watch<SettingsController>().value;
    final trackerActive = context.select<TrackerController, bool>((t) => t.isActive);
    final shell = context.read<ShellController>();
    final unit = settings.unit;
    final now = DateTime.now();
    final week = summarize(activities.activities, StatsPeriod.week, now);
    final change = distanceChangePercent(activities.activities, StatsPeriod.week, now);
    final goalMeters = settings.weeklyGoalKm * 1000;
    final progress = (week.distanceMeters / goalMeters).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Semantics(
          label: 'MY TRACK',
          child: Image.asset('assets/images/wordmark.png', height: 26, fit: BoxFit.contain),
        ),
        actions: [
          IconButton(
            tooltip: 'Pengaturan',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => shell.select(AppTab.settings),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: activities.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppColors.lime,
              onRefresh: activities.load,
              child: ListView(
                padding: pagePadding,
                children: [
                  if (activities.error != null) ...[
                    SectionCard(color: AppColors.errorTint, child: Text(activities.error!)),
                    const SizedBox(height: 12),
                  ],
                  const Eyebrow('Own your journey'),
                  const SizedBox(height: 6),
                  const Text('Siap bergerak?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 16),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(child: Eyebrow('Jarak minggu ini')),
                            if (change != null) _ChangeBadge(change),
                          ],
                        ),
                        const SizedBox(height: 10),
                        BigMetric(formatDistance(week.distanceMeters, unit), unit: unit.symbol, size: 48),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Target mingguan', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                            ),
                            Text(
                              '${formatDistance(week.distanceMeters, unit)} / '
                              '${formatDistance(goalMeters, unit, decimals: 0)} ${unit.symbol}',
                              style: const TextStyle(color: AppColors.muted, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(value: progress, minHeight: 6),
                        ),
                        const SizedBox(height: 18),
                        DistanceBarChart(
                          values: week.buckets,
                          labels: week.labels,
                          highlight: now.weekday - 1,
                          tooltip: (i) => '${formatDistance(week.buckets[i], unit)} ${unit.symbol}',
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${week.count} aktivitas',
                                style: const TextStyle(color: AppColors.muted, fontSize: 12),
                              ),
                            ),
                            Text(
                              '${formatDurationShort(week.activeSeconds)} aktif',
                              style: const TextStyle(color: AppColors.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  PrimaryButton(
                    label: trackerActive ? 'Lanjutkan aktivitas' : 'Mulai aktivitas',
                    icon: trackerActive ? Icons.fiber_manual_record : Icons.play_arrow_rounded,
                    onPressed: () => shell.select(AppTab.record),
                  ),
                  SectionTitle(
                    'Aktivitas terbaru',
                    action: activities.activities.isEmpty ? null : 'Lihat semua',
                    onAction: () => shell.select(AppTab.history),
                  ),
                  if (activities.activities.isEmpty)
                    const _EmptyState()
                  else
                    for (final a in activities.activities.take(3))
                      ActivityTile(
                        activity: a,
                        unit: unit,
                        onTap: () =>
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => ActivityDetailPage(activityId: a.id!))),
                      ),
                ],
              ),
            ),
    );
  }
}

class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge(this.percent);
  final double percent;

  @override
  Widget build(BuildContext context) {
    final up = percent >= 0;
    final color = up ? AppColors.lime : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
      child: Text(
        '${up ? '↗' : '↘'} ${percent.abs().round()}%',
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => const SectionCard(
    child: Row(
      children: [
        IconBox(Icons.directions_run_rounded),
        SizedBox(width: 14),
        Expanded(
          child: Text(
            'Belum ada aktivitas. Mulai sesi pertamamu dan rutemu akan tersimpan di sini.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
        ),
      ],
    ),
  );
}
