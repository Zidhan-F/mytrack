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
import '../../domain/models/sport.dart';
import '../../domain/services/progress.dart';
import '../../domain/services/stats.dart';
import '../../domain/services/training.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import '../../widgets/feed_card.dart';
import '../history/activity_detail_page.dart';
import '../history/activity_share_page.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import '../record/gpx_import.dart';
import '../record/manual_entry_page.dart';
import '../tracking/tracker_controller.dart';
import '../you/goals_page.dart';

enum _AddAction { manual, gpx }

/// Beranda: weekly snapshot, streak and the feed of the athlete's own
/// activities (there is no social feed: everything stays on the device).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Sport? _sportFilter;

  Future<void> _openShare(BuildContext context, int id) async {
    final controller = context.read<ActivitiesController>();
    final (activity, photos) = await (controller.detail(id), controller.photos(id)).wait;
    if (activity == null || !context.mounted) return;
    await openPage<void>(
      context,
      ActivitySharePage(activity: activity, photos: photos, achievementsCount: controller.achievementCount(id)),
    );
  }

  Future<void> _openEdit(BuildContext context, int id) async {
    final controller = context.read<ActivitiesController>();
    final activity = await controller.detail(id);
    if (activity == null || !context.mounted) return;
    await openPage<bool>(context, ActivityEditPage(activity: activity));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final controller = context.watch<ActivitiesController>();
    final settings = context.watch<SettingsController>().value;
    final trackerActive = context.select<TrackerController, bool>((t) => t.isActive);
    final shell = context.read<ShellController>();
    final all = controller.activities;
    final list = _sportFilter == null
        ? all
        : [
            for (final a in all)
              if (a.sport == _sportFilter) a,
          ];

    final header = <Widget>[
      const FeatureTutorialBanner(topic: TutorialTopic.home),
      if (controller.error != null) ...[
        SectionCard(color: p.errorTint, child: Text(controller.error!)),
        const SizedBox(height: 12),
      ],
      _WeekSnapshot(activities: all, unit: settings.unit),
      const SizedBox(height: 12),
      if (trackerActive)
        PrimaryButton(
          label: 'Lanjutkan aktivitas',
          icon: Icons.fiber_manual_record,
          onPressed: () => shell.select(AppTab.record),
        )
      else
        SectionCard(
          onTap: () => shell.select(AppTab.record),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const IconBox(Icons.play_arrow_rounded, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Mulai aktivitas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text('Rekam rute GPS dengan peta layar penuh', style: TextStyle(color: p.muted, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
        ),
      SectionTitle(_sportFilter == null ? 'Aktivitasmu' : 'Aktivitasmu (${list.length})'),
      if (all.isNotEmpty) ...[
        PillChips<Sport?>(
          options: const [null, ...Sport.values],
          selected: _sportFilter,
          label: (s) => s?.shortLabel ?? 'Semua',
          onSelected: (s) => setState(() => _sportFilter = s),
        ),
        const SizedBox(height: 12),
      ],
      if (all.isEmpty)
        EmptyState(
          icon: Icons.directions_run_rounded,
          message: 'Belum ada aktivitas. Rekam sesi pertamamu, tambahkan secara manual, atau impor file GPX.',
          action: 'Tambah manual',
          onAction: () => openPage<void>(context, const ManualEntryPage()),
        )
      else if (list.isEmpty)
        EmptyState(
          icon: sportIcon(_sportFilter!),
          message: 'Belum ada aktivitas ${_sportFilter!.label.toLowerCase()}.',
          action: 'Tampilkan semua',
          onAction: () => setState(() => _sportFilter = null),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const BrandWordmark(),
        actions: [
          const TutorialHelpButton(topic: TutorialTopic.home),
          PopupMenuButton<_AddAction>(
            tooltip: 'Tambah aktivitas',
            icon: const Icon(Icons.add_circle_outline_rounded),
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
              color: p.accent,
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
                    mapStyle: settings.mapStyle,
                    achievements: controller.achievementCount(a.id!),
                    effortScore: controller.relativeEffortOf(a).score,
                    cover: controller.coverOf(a.id!),
                    onTap: () => openPage<void>(context, ActivityDetailPage(activityId: a.id!)),
                    onShare: () => _openShare(context, a.id!),
                    onEdit: () => _openEdit(context, a.id!),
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
    final p = context.palette;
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
          const SizedBox(height: 12),
          _WeekDayStrip(activeDays: [for (final d in week.buckets) d > 0], todayIndex: now.weekday - 1),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: StatColumn(
                    label: 'Jarak',
                    value: '${formatDistance(totals.distanceMeters, unit)} ${unit.symbol}',
                  ),
                ),
                VerticalDivider(width: 14, thickness: 1, color: p.border),
                Expanded(
                  child: StatColumn(label: 'Waktu', value: formatDurationShort(totals.activeSeconds)),
                ),
                VerticalDivider(width: 14, thickness: 1, color: p.border),
                Expanded(
                  child: StatColumn(label: 'Elevasi', value: '${totals.elevationMeters.round()} m'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          DistanceBarChart(
            values: week.buckets,
            labels: week.labels,
            highlight: now.weekday - 1,
            height: 76,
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
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                      ),
                      Text(
                        '${formatGoalValue(goal.goal.metric, goal.value, unit)} / '
                        '${formatGoalValue(goal.goal.metric, goal.goal.target, unit)}',
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ProgressBar(goal.fraction, color: goal.onTrack ? p.chartAccent : p.warning),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeekDayStrip extends StatelessWidget {
  const _WeekDayStrip({required this.activeDays, required this.todayIndex});

  final List<bool> activeDays;
  final int todayIndex;

  static const _labels = ['S', 'S', 'R', 'K', 'J', 'S', 'M'];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _labels[i],
                style: TextStyle(
                  color: i == todayIndex ? p.text : p.muted,
                  fontSize: 10.5,
                  fontWeight: i == todayIndex ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 5),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < activeDays.length && activeDays[i] ? p.brandLime : p.background,
                  border: Border.all(
                    color: i == todayIndex
                        ? p.accent
                        : (i < activeDays.length && activeDays[i] ? p.chartAccent : p.border),
                    width: i == todayIndex ? 1.5 : 1,
                  ),
                ),
                child: i < activeDays.length && activeDays[i]
                    ? Icon(Icons.check_rounded, size: 14, color: p.onBrandLime)
                    : null,
              ),
            ],
          ),
      ],
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.weeks, required this.activeThisWeek});
  final int weeks;
  final bool activeThisWeek;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: activeThisWeek ? 'Streak mingguan' : 'Bergerak minggu ini untuk menjaga streak',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department_rounded, size: 18, color: activeThisWeek ? p.warning : p.muted),
          const SizedBox(width: 4),
          Text(
            '$weeks minggu',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: activeThisWeek ? p.text : p.muted),
          ),
        ],
      ),
    );
  }
}
