import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/services/progress.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/common.dart';
import '../history/activity_detail_page.dart';

/// Rekap tahunan ("year in sport"), generated on the device.
class YearInSportPage extends StatefulWidget {
  const YearInSportPage({super.key});

  @override
  State<YearInSportPage> createState() => _YearInSportPageState();
}

class _YearInSportPageState extends State<YearInSportPage> {
  int _year = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final activities = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final years = {DateTime.now().year, for (final a in activities) a.startedAt.year}.toList()..sort();
    final y = yearSummary(activities, _year);
    final months = [for (var m = 1; m <= 12; m++) DateFormat.MMM(appLocale).format(DateTime(2000, m))];
    return Scaffold(
      appBar: AppBar(title: const Text('Rekap tahunan')),
      body: ListView(
        padding: pagePadding,
        children: [
          PillChips<int>(
            options: years.reversed.toList(),
            selected: _year,
            label: (v) => '$v',
            onSelected: (v) => setState(() => _year = v),
          ),
          const SizedBox(height: 14),
          if (y.isEmpty)
            EmptyState(icon: Icons.calendar_month_outlined, message: 'Belum ada aktivitas di tahun $_year.')
          else ...[
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Eyebrow('Tahun $_year dalam olahraga'),
                  const SizedBox(height: 8),
                  BigMetric(formatDistance(y.totals.distanceMeters, unit, decimals: 0), unit: unit.symbol, size: 52),
                  const SizedBox(height: 14),
                  MetricGrid(
                    tiles: [
                      MetricTile(label: 'Aktivitas', value: '${y.totals.count}'),
                      MetricTile(label: 'Waktu aktif', value: formatDurationShort(y.totals.activeSeconds)),
                      MetricTile(label: 'Elevasi', value: y.totals.elevationMeters.round().toString(), unit: 'm'),
                      MetricTile(label: 'Hari aktif', value: '${y.activeDays}'),
                      MetricTile(label: 'Streak terpanjang', value: '${y.longestStreakDays}', unit: 'hari'),
                      MetricTile(label: 'Favorit', value: y.favoriteSport?.shortLabel ?? placeholder),
                    ],
                  ),
                ],
              ),
            ),
            const SectionTitle('Jarak per bulan'),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DistanceBarChart(
                    values: y.monthlyDistance,
                    labels: [for (final m in months) m.substring(0, 1)],
                    highlight: y.busiestMonth,
                    tooltip: (i) => '${months[i]}: ${formatDistance(y.monthlyDistance[i], unit)} ${unit.symbol}',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bulan tersibuk: ${DateFormat.MMMM(appLocale).format(DateTime(2000, y.busiestMonth + 1))}',
                    style: TextStyle(color: p.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SectionTitle('Per olahraga'),
            SettingsGroup(
              children: [
                for (final e in y.bySport.entries)
                  SettingsTile(
                    leading: Icon(sportIcon(e.key), color: p.accent),
                    title: e.key.label,
                    subtitle: '${e.value.count} aktivitas · ${formatDurationShort(e.value.activeSeconds)}',
                    trailing: TrailingText(
                      '${formatDistance(e.value.distanceMeters, unit, decimals: 0)} ${unit.symbol}',
                    ),
                  ),
              ],
            ),
            const SectionTitle('Sorotan'),
            if (y.longest != null)
              ActivityTile(
                activity: y.longest!,
                unit: unit,
                onTap: () => openPage<void>(context, ActivityDetailPage(activityId: y.longest!.id!)),
              ),
            if (y.mostElevation != null && y.mostElevation!.id != y.longest?.id)
              ActivityTile(
                activity: y.mostElevation!,
                unit: unit,
                onTap: () => openPage<void>(context, ActivityDetailPage(activityId: y.mostElevation!.id!)),
              ),
            const Footnote('Sorotan: aktivitas terjauh dan tanjakan terbesar tahun ini.'),
          ],
        ],
      ),
    );
  }
}
