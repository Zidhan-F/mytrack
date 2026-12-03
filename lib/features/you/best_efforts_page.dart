import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/best_efforts.dart';
import '../../widgets/common.dart';
import '../history/activity_detail_page.dart';

/// Upaya terbaik: fastest time over standard distances, computed from every
/// GPS activity (also from the middle of a longer one).
class BestEffortsPage extends StatefulWidget {
  const BestEffortsPage({super.key, this.sport = Sport.run});
  final Sport sport;

  @override
  State<BestEffortsPage> createState() => _BestEffortsPageState();
}

class _BestEffortsPageState extends State<BestEffortsPage> {
  late Sport _sport = widget.sport;

  @override
  Widget build(BuildContext context) {
    final activities = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final distances = effortDistancesFor(_sport);
    return Scaffold(
      appBar: AppBar(title: const Text('Upaya terbaik')),
      body: ListView(
        padding: pagePadding,
        children: [
          PillChips<Sport>(
            options: Sport.values,
            selected: _sport,
            label: (s) => s.shortLabel,
            onSelected: (s) => setState(() => _sport = s),
          ),
          const SizedBox(height: 14),
          SettingsGroup(
            children: [
              for (final d in distances)
                () {
                  final board = effortLeaderboard(activities, _sport, d.meters);
                  final best = board.firstOrNull;
                  return SettingsTile(
                    leading: best == null ? null : const Medal(1, size: 26),
                    title: d.label,
                    subtitle: best == null
                        ? 'Belum ada'
                        : '${formatDate(best.activity.startedAt)} · ${board.length} upaya',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          best == null ? placeholder : formatDuration(best.seconds),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (best != null) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                        ],
                      ],
                    ),
                    onTap: best == null
                        ? null
                        : () => openPage<void>(context, EffortLeaderboardPage(sport: _sport, distance: d)),
                  );
                }(),
            ],
          ),
          Footnote(
            'Upaya terbaik dihitung dari jendela tercepat di dalam setiap aktivitas GPS, '
            'termasuk bagian dari aktivitas yang lebih panjang. Pace ditampilkan per ${unit.symbol}.',
          ),
        ],
      ),
    );
  }
}

/// All efforts at one distance, fastest first.
class EffortLeaderboardPage extends StatelessWidget {
  const EffortLeaderboardPage({super.key, required this.sport, required this.distance});
  final Sport sport;
  final EffortDistance distance;

  @override
  Widget build(BuildContext context) {
    final activities = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final board = effortLeaderboard(activities, sport, distance.meters);
    return Scaffold(
      appBar: AppBar(title: Text('${distance.label} · ${sport.shortLabel}')),
      body: ListView.separated(
        padding: pagePadding,
        itemCount: board.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final e = board[i];
          final pace = formatPaceValue(e.seconds / (distance.meters / unit.meters));
          return SectionCard(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            onTap: () => openPage<void>(context, ActivityDetailPage(activityId: e.activity.id!)),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: i < 3
                      ? Medal(i + 1, size: 26)
                      : Text(
                          '${i + 1}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.activity.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        formatDate(e.activity.startedAt),
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatDuration(e.seconds),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                    Text('$pace ${unit.paceSymbol}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
