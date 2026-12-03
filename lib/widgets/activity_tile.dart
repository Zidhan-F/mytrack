import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../domain/models/activity.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/sport.dart';
import 'common.dart';

IconData sportIcon(Sport sport) => switch (sport) {
  Sport.run => Icons.directions_run_rounded,
  Sport.walk => Icons.directions_walk_rounded,
  Sport.hike => Icons.hiking_rounded,
  Sport.ride => Icons.directions_bike_rounded,
};

/// Pace (run/walk) or speed (ride) with its unit, for compact rows.
String paceOrSpeedLabel(Activity a, DistanceUnit unit) => a.sport.prefersSpeed
    ? '${formatSpeed(a.distanceMeters, a.activeSeconds, unit)} ${unit.speedSymbol}'
    : '${formatPace(a.distanceMeters, a.activeSeconds, unit)} ${unit.paceSymbol}';

class ActivityTile extends StatelessWidget {
  const ActivityTile({super.key, required this.activity, required this.unit, required this.onTap});

  final Activity activity;
  final DistanceUnit unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = activity;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
        child: Row(
          children: [
            IconBox(sportIcon(a.sport)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatDayMonth(a.startedAt)} · ${a.sport.shortLabel}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${formatDistance(a.distanceMeters, unit)} ${unit.symbol}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(paceOrSpeedLabel(a, unit), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
