import 'dart:math' as math;

import 'package:intl/intl.dart';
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
import '../../widgets/activity_tile.dart';
import '../../widgets/common.dart';
import '../history/activity_detail_page.dart';

/// Log latihan: week rows with one bubble per day, sized by distance.
class TrainingLogPage extends StatefulWidget {
  const TrainingLogPage({super.key});

  @override
  State<TrainingLogPage> createState() => _TrainingLogPageState();
}

class _TrainingLogPageState extends State<TrainingLogPage> {
  Sport? _sport;
  int _weeks = 12;

  @override
  Widget build(BuildContext context) {
    final activities = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final log = trainingLog(activities, DateTime.now(), weeks: _weeks, sport: _sport);
    final maxDay = maxDayDistance(log);
    return Scaffold(
      appBar: AppBar(title: const Text('Log latihan')),
      body: ListView(
        padding: pagePadding,
        children: [
          PillChips<Sport?>(
            options: const [null, ...Sport.values],
            selected: _sport,
            label: (s) => s?.shortLabel ?? 'Semua',
            onSelected: (s) => setState(() => _sport = s),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const SizedBox(width: 74),
              for (final d in ['S', 'S', 'R', 'K', 'J', 'S', 'M'])
                Expanded(
                  child: Text(
                    d,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.palette.muted, fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final w in log) _WeekRow(week: w, maxDay: maxDay, unit: unit),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: () => setState(() => _weeks += 12),
              child: const Text('Tampilkan minggu sebelumnya'),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({required this.week, required this.maxDay, required this.unit});
  final ({DateTime weekStart, List<List<Activity>> days, Totals totals}) week;
  final double maxDay;
  final DistanceUnit unit;

  Future<void> _openDay(BuildContext context, List<Activity> day) async {
    if (day.length == 1) {
      await openPage<void>(context, ActivityDetailPage(activityId: day.single.id!));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final a in day)
                ActivityTile(
                  activity: a,
                  unit: unit,
                  onTap: () {
                    Navigator.pop(c);
                    openPage<void>(context, ActivityDetailPage(activityId: a.id!));
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = week.totals;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 74,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('d MMM', appLocale).format(week.weekStart),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Text(
                  t.count == 0 ? '—' : '${formatDistance(t.distanceMeters, unit, decimals: 1)} ${unit.symbol}',
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          for (final day in week.days)
            Expanded(
              child: SizedBox(
                height: 40,
                child: Center(
                  child: day.isEmpty
                      ? Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(color: p.border, shape: BoxShape.circle),
                        )
                      : () {
                          final meters = day.fold(0.0, (s, a) => s + a.distanceMeters);
                          final size = 12 + 26 * math.sqrt(maxDay <= 0 ? 0 : meters / maxDay);
                          return Tooltip(
                            message: day.map((a) => a.title).join('\n'),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => _openDay(context, day),
                              child: Container(
                                width: size,
                                height: size,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: p.brandLime,
                                  shape: BoxShape.circle,
                                  border: p.isDark ? null : Border.all(color: p.chartAccent),
                                ),
                                child: size >= 22
                                    ? Icon(sportIcon(day.first.sport), size: size * 0.5, color: p.onBrandLime)
                                    : null,
                              ),
                            ),
                          );
                        }(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
