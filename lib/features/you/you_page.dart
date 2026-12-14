import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/gear.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/progress.dart';
import '../../domain/services/training.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import '../settings/settings_page.dart';
import 'activity_list.dart';
import 'best_efforts_page.dart';
import 'fitness_page.dart';
import 'gear_page.dart';
import 'goals_page.dart';
import 'training_log_page.dart';
import 'year_in_sport_page.dart';

/// Kamu: the athlete profile with progress and the activity list.
class YouPage extends StatelessWidget {
  const YouPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Kamu'),
        centerTitle: false,
        actions: [
          const TutorialHelpButton(topic: TutorialTopic.you),
          IconButton(
            tooltip: 'Pengaturan',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => openPage<void>(context, const SettingsPage()),
          ),
          const SizedBox(width: 4),
        ],
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Progres'),
            Tab(text: 'Aktivitas'),
          ],
        ),
      ),
      body: const TabBarView(children: [_ProgressTab(), ActivityList()]),
    ),
  );
}

class _ProgressTab extends StatefulWidget {
  const _ProgressTab();

  @override
  State<_ProgressTab> createState() => _ProgressTabState();
}

enum _ProgressMetric {
  distance('Jarak'),
  time('Waktu'),
  elevation('Elevasi');

  const _ProgressMetric(this.label);
  final String label;
}

class _ProgressTabState extends State<_ProgressTab> {
  Sport _sport = Sport.run;
  _ProgressMetric _metric = _ProgressMetric.distance;
  bool _picked = false;

  /// Starts on the sport the athlete does most.
  Sport _initialSport(List<Activity> list) {
    final counts = <Sport, int>{};
    for (final a in list) {
      counts[a.sport] = (counts[a.sport] ?? 0) + 1;
    }
    if (counts.isEmpty) return Sport.run;
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  Future<void> _editName(SettingsController settings) async {
    final name = await promptText(
      context,
      title: 'Nama profil',
      initial: settings.value.displayName,
      label: 'Nama',
      maxLength: 40,
    );
    if (name != null) await settings.setDisplayName(name);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final controller = context.watch<ActivitiesController>();
    final gearUsage = context.watch<GearController>().usage.where((u) => !u.gear.retired).toList();
    final settingsController = context.watch<SettingsController>();
    final settings = settingsController.value;
    final unit = settings.unit;
    final list = controller.activities;
    if (!_picked && list.isNotEmpty) {
      _sport = _initialSport(list);
      _picked = true;
    }
    final now = DateTime.now();
    final weeks = weeklyTotals(list, now, sport: _sport);
    final thisWeek = weeks.last.totals;
    final prevWeek = weeks.length >= 2 ? weeks[weeks.length - 2].totals : null;
    final streak = streaks(list, now);
    final stats = profileStats(list, _sport, now);
    final effort = weeklyEffortSummary(list, now);
    final first = list.isEmpty ? null : list.last.startedAt;

    final chartValues = [
      for (final w in weeks)
        switch (_metric) {
          _ProgressMetric.distance => w.totals.distanceMeters,
          _ProgressMetric.time => w.totals.activeSeconds.toDouble(),
          _ProgressMetric.elevation => w.totals.elevationMeters,
        },
    ];
    String formatChartTooltip(int i) {
      final w = weeks[i];
      final val = switch (_metric) {
        _ProgressMetric.distance => '${formatDistance(w.totals.distanceMeters, unit)} ${unit.symbol}',
        _ProgressMetric.time => formatDurationShort(w.totals.activeSeconds),
        _ProgressMetric.elevation => '${w.totals.elevationMeters.round()} m',
      };
      return 'Minggu ${formatDayMonth(w.weekStart)}: $val';
    }

    String? deltaLabel;
    if (prevWeek != null) {
      switch (_metric) {
        case _ProgressMetric.distance:
          final diff = thisWeek.distanceMeters - prevWeek.distanceMeters;
          if (diff.abs() >= 10) {
            deltaLabel = '${diff >= 0 ? '+' : '-'}${formatDistance(diff.abs(), unit)} ${unit.symbol} vs minggu lalu';
          }
        case _ProgressMetric.time:
          final diff = thisWeek.activeSeconds - prevWeek.activeSeconds;
          if (diff.abs() >= 60) {
            deltaLabel = '${diff >= 0 ? '+' : '-'}${formatDurationShort(diff.abs())} vs minggu lalu';
          }
        case _ProgressMetric.elevation:
          final diff = (thisWeek.elevationMeters - prevWeek.elevationMeters).round();
          if (diff.abs() >= 1) {
            deltaLabel = '${diff >= 0 ? '+' : ''}$diff m vs minggu lalu';
          }
      }
    }

    return ListView(
      padding: pagePadding.copyWith(top: 16),
      children: [
        const FeatureTutorialBanner(topic: TutorialTopic.you),
        Row(
          children: [
            InitialsAvatar(settings.profileName, size: 60),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(settings.profileName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    first == null
                        ? 'Belum ada aktivitas'
                        : '${list.length} aktivitas · sejak ${formatMonthYear(first)}',
                    style: TextStyle(color: p.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ubah nama',
              icon: Icon(Icons.edit_outlined, color: p.muted),
              onPressed: () => _editName(settingsController),
            ),
          ],
        ),
        const SizedBox(height: 18),
        PillChips<Sport>(
          options: Sport.values,
          selected: _sport,
          label: (s) => s.shortLabel,
          onSelected: (s) => setState(() => _sport = s),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Eyebrow('Minggu ini')),
                  if (deltaLabel != null)
                    Flexible(
                      child: Text(
                        deltaLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: deltaLabel.startsWith('+') ? p.accent : p.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: StatColumn(
                        label: 'Jarak',
                        value: '${formatDistance(thisWeek.distanceMeters, unit)} ${unit.symbol}',
                      ),
                    ),
                    VerticalDivider(width: 14, thickness: 1, color: p.border),
                    Expanded(
                      child: StatColumn(label: 'Waktu', value: formatDurationShort(thisWeek.activeSeconds)),
                    ),
                    VerticalDivider(width: 14, thickness: 1, color: p.border),
                    Expanded(
                      child: StatColumn(label: 'Elevasi', value: '${thisWeek.elevationMeters.round()} m'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              PillChips<_ProgressMetric>(
                options: _ProgressMetric.values,
                selected: _metric,
                label: (m) => m.label,
                onSelected: (m) => setState(() => _metric = m),
              ),
              const SizedBox(height: 14),
              DistanceBarChart(
                values: chartValues,
                labels: [
                  for (var i = 0; i < weeks.length; i++)
                    i % 3 == 2 || i == weeks.length - 1 ? formatDayMonth(weeks[i].weekStart).split(' ').first : '',
                ],
                highlight: weeks.length - 1,
                height: 92,
                tooltip: formatChartTooltip,
              ),
              const SizedBox(height: 6),
              Text(
                '12 minggu terakhir · ${_metric.label.toLowerCase()}',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _WeeklyEffortCard(summary: effort, onTap: () => openPage<void>(context, const FitnessPage())),
        const SizedBox(height: 12),
        SectionCard(
          child: Row(
            children: [
              Icon(Icons.local_fire_department_rounded, size: 34, color: streak.activeThisWeek ? p.warning : p.muted),
              const SizedBox(width: 12),
              Expanded(
                child: StatColumn(label: 'Streak mingguan', value: '${streak.currentWeeks} minggu'),
              ),
              Expanded(
                child: StatColumn(label: 'Streak harian', value: '${streak.currentDays} hari'),
              ),
              Expanded(
                child: StatColumn(label: 'Terpanjang', value: '${streak.longestWeeks} mgg'),
              ),
            ],
          ),
        ),
        if (gearUsage.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ActiveGearPreview(usage: gearUsage.take(2).toList(), unit: unit),
        ],
        const SectionTitle('Statistik'),
        SectionCard(
          child: Column(
            children: [
              _TotalsRow(title: 'Rata-rata 4 minggu', totals: stats.recentWeeklyAverage, unit: unit, perWeek: true),
              Divider(height: 22, color: p.border),
              _TotalsRow(title: 'Tahun ini', totals: stats.yearToDate, unit: unit),
              Divider(height: 22, color: p.border),
              _TotalsRow(title: 'Sepanjang waktu', totals: stats.allTime, unit: unit),
              if (stats.longest != null) ...[
                Divider(height: 22, color: p.border),
                Row(
                  children: [
                    Expanded(
                      child: Text('Terjauh', style: TextStyle(color: p.muted, fontSize: 13)),
                    ),
                    Text(
                      '${formatDistance(stats.longest!.distanceMeters, unit)} ${unit.symbol}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SectionTitle('Analisis & perlengkapan'),
        SettingsGroup(
          children: [
            _link(
              context,
              Icons.calendar_view_week_rounded,
              'Log latihan',
              'Kalender aktivitas per minggu',
              const TrainingLogPage(),
            ),
            _link(
              context,
              Icons.show_chart_rounded,
              'Kebugaran & kesegaran',
              'Beban latihan, kelelahan, dan bentuk',
              const FitnessPage(),
            ),
            _link(
              context,
              Icons.emoji_events_outlined,
              'Upaya terbaik',
              'Rekor 400 m sampai marathon',
              BestEffortsPage(sport: _sport),
            ),
            _link(context, Icons.flag_outlined, 'Target', 'Mingguan, bulanan, tahunan', const GoalsPage()),
            _link(context, Icons.ice_skating_outlined, 'Perlengkapan', 'Sepatu & sepeda', const GearPage()),
            _link(
              context,
              Icons.auto_awesome_outlined,
              'Rekap tahunan',
              'Tahunmu dalam olahraga',
              const YearInSportPage(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _link(BuildContext context, IconData icon, String title, String subtitle, Widget page) {
    final p = context.palette;
    return SettingsTile(
      leading: Icon(icon, color: p.accent),
      title: title,
      subtitle: subtitle,
      trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
      onTap: () => openPage<void>(context, page),
    );
  }
}

class _WeeklyEffortCard extends StatelessWidget {
  const _WeeklyEffortCard({required this.summary, required this.onTap});

  final WeeklyEffortSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bandColor = switch (summary.band) {
      WeeklyEffortBand.below => p.muted,
      WeeklyEffortBand.onTarget => p.accent,
      WeeklyEffortBand.above => p.warning,
    };
    final maxScale = (summary.typicalMax * 1.35).clamp(60, 10000).toDouble();
    final progress = (summary.currentScore / maxScale).clamp(0.0, 1.0);
    return SectionCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Eyebrow('Usaha relatif minggu ini')),
              Icon(Icons.chevron_right_rounded, size: 18, color: p.muted),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${summary.currentScore}',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: bandColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summary.statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ProgressBar(progress, color: bandColor),
          const SizedBox(height: 6),
          Text(
            'Rentang normal 3 minggu terakhir: ${summary.typicalMin}–${summary.typicalMax}',
            style: TextStyle(color: p.muted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _ActiveGearPreview extends StatelessWidget {
  const _ActiveGearPreview({required this.usage, required this.unit});

  final List<GearUsage> usage;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SectionCard(
      onTap: () => openPage<void>(context, const GearPage()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Eyebrow('Perlengkapan aktif')),
              Icon(Icons.chevron_right_rounded, size: 18, color: p.muted),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < usage.length; i++) ...[
            if (i > 0) Divider(height: 18, color: p.border),
            Row(
              children: [
                Icon(
                  usage[i].gear.kind == GearKind.bike ? Icons.directions_bike_rounded : Icons.ice_skating_outlined,
                  size: 18,
                  color: p.accent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    usage[i].gear.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                Text(
                  '${formatDistance(usage[i].totalMeters, unit, decimals: 0)} ${unit.symbol}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (usage[i].wear != null) ...[
              const SizedBox(height: 6),
              ProgressBar(usage[i].wear!, color: usage[i].needsReplacement ? p.error : p.chartAccent),
            ],
          ],
        ],
      ),
    );
  }
}

class _TotalsRow extends StatelessWidget {
  const _TotalsRow({required this.title, required this.totals, required this.unit, this.perWeek = false});
  final String title;
  final Totals totals;
  final DistanceUnit unit;
  final bool perWeek;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(color: context.palette.muted, fontSize: 13)),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: StatColumn(label: perWeek ? 'Aktivitas/mgg' : 'Aktivitas', value: '${totals.count}'),
          ),
          Expanded(
            child: StatColumn(
              label: 'Jarak',
              value: '${formatDistance(totals.distanceMeters, unit, decimals: 1)} ${unit.symbol}',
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
    ],
  );
}
