import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../app/shell_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/goal.dart';
import '../../domain/services/progress.dart';
import '../../domain/services/stats.dart';
import '../../domain/services/training.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import '../../widgets/feed_card.dart';
import '../history/activity_detail_page.dart';
import '../record/gpx_import.dart';
import '../record/manual_entry_page.dart';
import '../tracking/tracker_controller.dart';
import '../you/goals_page.dart';

enum _AddAction { manual, gpx }

/// Beranda: weekly snapshot, streak and the feed of the athlete's own
/// activities (there is no social feed: everything stays on the device).
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActivitiesController>();
    final settings = context.watch<SettingsController>().value;
    final trackerActive = context.select<TrackerController, bool>((t) => t.isActive);
    final shell = context.read<ShellController>();
    final list = controller.activities;

    final header = <Widget>[
      if (controller.error != null) ...[
        SectionCard(color: AppColors.errorTint, child: Text(controller.error!)),
        const SizedBox(height: 12),
      ],
      _WeekSnapshot(activities: list, unit: settings.unit),
      const SizedBox(height: 14),
      PrimaryButton(
        label: trackerActive ? 'Lanjutkan aktivitas' : 'Mulai aktivitas',
        icon: trackerActive ? Icons.fiber_manual_record : Icons.play_arrow_rounded,
        onPressed: () => shell.select(AppTab.record),
      ),
      const SectionTitle('Aktivitasmu'),
      if (list.isEmpty)
        EmptyState(
          icon: Icons.directions_run_rounded,
          message: 'Belum ada aktivitas. Rekam sesi pertamamu, tambahkan secara manual, atau impor file GPX.',
          action: 'Tambah manual',
          onAction: () => openPage<void>(context, const ManualEntryPage()),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Semantics(
          label: 'MY TRACK',
          child: Image.asset('assets/images/wordmark.png', height: 26, fit: BoxFit.contain),
        ),
        actions: [
          PopupMenuButton<_AddAction>(
            tooltip: 'Tambah aktivitas',
            icon: const Icon(Icons.add_circle_outline_rounded),
            color: AppColors.surfaceHigh,
            onSelected: (a) => switch (a) {
              _AddAction.manual => openPage<void>(context, const ManualEntryPage()),
              _AddAction.gpx => importGpxFlow(context),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: _AddAction.manual, child: Text('Tambah aktivitas manual')),
              PopupMenuItem(value: _AddAction.gpx, child: Text('Impor file GPX')),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: controller.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppColors.lime,
              onRefresh: controller.load,
              child: ListView.builder(
                padding: pagePadding,
                itemCount: header.length + list.length,
                itemBuilder: (context, i) {
                  if (i < header.length) return header[i];
                  final a = list[i - header.length];
                  return ActivityFeedCard(
                    key: ValueKey(a.id),
                    activity: a,
                    unit: settings.unit,
                    athlete: settings.profileName,
                    achievements: controller.achievementCount(a.id!),
                    cover: controller.coverOf(a.id!),
                    onTap: () => openPage<void>(context, ActivityDetailPage(activityId: a.id!)),
                  );
                },
              ),
            ),
    );
  }
}

class _WeekSnapshot extends StatelessWidget {
  const _WeekSnapshot({required this.activities, required this.unit});

  final List<Activity> activities;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final week = summarize(activities, StatsPeriod.week, now);
    final totals = totalsOf(activities, from: week.range.start, to: week.range.end);
    final streak = streaks(activities, now);
    final goals = context.watch<GoalsController>().goals.where((g) => g.period == GoalPeriod.week).toList();
    final goal = goals.isEmpty ? null : goalProgress(goals.first, activities, now);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Eyebrow('Minggu ini')),
              _StreakChip(weeks: streak.currentWeeks, activeThisWeek: streak.activeThisWeek),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: StatColumn(
                  label: 'Jarak',
                  value: '${formatDistance(totals.distanceMeters, unit)} ${unit.symbol}',
                ),
              ),
              Expanded(
                child: StatColumn(label: 'Waktu', value: formatDurationShort(totals.activeSeconds)),
              ),
              Expanded(
                child: StatColumn(label: 'Elevasi', value: '${totals.elevationMeters.round()} m'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DistanceBarChart(
            values: week.buckets,
            labels: week.labels,
            highlight: now.weekday - 1,
            height: 90,
            tooltip: (i) => '${formatDistance(week.buckets[i], unit)} ${unit.symbol}',
          ),
          if (goal != null) ...[
            const SizedBox(height: 14),
            InkWell(
              onTap: () => openPage<void>(context, const GoalsPage()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Target ${goal.goal.metric.label.toLowerCase()} mingguan',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                      ),
                      Text(
                        '${formatGoalValue(goal.goal.metric, goal.value, unit)} / '
                        '${formatGoalValue(goal.goal.metric, goal.goal.target, unit)}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ProgressBar(goal.fraction, color: goal.onTrack ? AppColors.lime : AppColors.warning),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.weeks, required this.activeThisWeek});
  final int weeks;
  final bool activeThisWeek;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: activeThisWeek ? 'Streak mingguan' : 'Bergerak minggu ini untuk menjaga streak',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.local_fire_department_rounded,
          size: 18,
          color: activeThisWeek ? AppColors.warning : AppColors.muted,
        ),
        const SizedBox(width: 4),
        Text(
          '$weeks minggu',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: activeThisWeek ? AppColors.text : AppColors.muted,
          ),
        ),
      ],
    ),
  );
}
