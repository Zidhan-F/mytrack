import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/progress.dart';
import '../../domain/services/training.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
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
          IconButton(
            tooltip: 'Pengaturan',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => openPage<void>(context, const SettingsPage()),
          ),
          const SizedBox(width: 4),
        ],
        bottom: const TabBar(
          indicatorColor: AppColors.lime,
          labelColor: AppColors.text,
          unselectedLabelColor: AppColors.muted,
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

class _ProgressTabState extends State<_ProgressTab> {
  Sport _sport = Sport.run;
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
    final controller = context.watch<ActivitiesController>();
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
    final streak = streaks(list, now);
    final stats = profileStats(list, _sport, now);
    final first = list.isEmpty ? null : list.last.startedAt;

    return ListView(
      padding: pagePadding.copyWith(top: 16),
      children: [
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
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ubah nama',
              icon: const Icon(Icons.edit_outlined, color: AppColors.muted),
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
              const Eyebrow('Minggu ini'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: StatColumn(
                      label: 'Jarak',
                      value: '${formatDistance(thisWeek.distanceMeters, unit)} ${unit.symbol}',
                    ),
                  ),
                  Expanded(
                    child: StatColumn(label: 'Waktu', value: formatDurationShort(thisWeek.activeSeconds)),
                  ),
                  Expanded(
                    child: StatColumn(label: 'Elevasi', value: '${thisWeek.elevationMeters.round()} m'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DistanceBarChart(
                values: [for (final w in weeks) w.totals.distanceMeters],
                labels: [
                  for (var i = 0; i < weeks.length; i++)
                    i % 3 == 2 || i == weeks.length - 1 ? formatDayMonth(weeks[i].weekStart).split(' ').first : '',
                ],
                highlight: weeks.length - 1,
                height: 90,
                tooltip: (i) =>
                    'Minggu ${formatDayMonth(weeks[i].weekStart)}: '
                    '${formatDistance(weeks[i].totals.distanceMeters, unit)} ${unit.symbol}',
              ),
              const SizedBox(height: 6),
              const Text('12 minggu terakhir', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Row(
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 34,
                color: streak.activeThisWeek ? AppColors.warning : AppColors.muted,
              ),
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
        const SectionTitle('Statistik'),
        SectionCard(
          child: Column(
            children: [
              _TotalsRow(title: 'Rata-rata 4 minggu', totals: stats.recentWeeklyAverage, unit: unit, perWeek: true),
              const Divider(height: 22, color: AppColors.surfaceHigh),
              _TotalsRow(title: 'Tahun ini', totals: stats.yearToDate, unit: unit),
              const Divider(height: 22, color: AppColors.surfaceHigh),
              _TotalsRow(title: 'Sepanjang waktu', totals: stats.allTime, unit: unit),
              if (stats.longest != null) ...[
                const Divider(height: 22, color: AppColors.surfaceHigh),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Terjauh', style: TextStyle(color: AppColors.muted, fontSize: 13)),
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

  Widget _link(BuildContext context, IconData icon, String title, String subtitle, Widget page) => SettingsTile(
    leading: Icon(icon, color: AppColors.lime),
    title: title,
    subtitle: subtitle,
    trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    onTap: () => openPage<void>(context, page),
  );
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
      Text(title, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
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
