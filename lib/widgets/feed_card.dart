import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../domain/models/activity.dart';
import '../domain/models/app_settings.dart';
import 'activity_tile.dart';
import 'common.dart';
import 'route_map.dart';

/// Large activity card for the home feed: title, key stats, achievements,
/// the route and the cover photo.
class ActivityFeedCard extends StatelessWidget {
  const ActivityFeedCard({
    super.key,
    required this.activity,
    required this.unit,
    required this.athlete,
    required this.onTap,
    this.achievements = 0,
    this.cover,
  });

  final Activity activity;
  final DistanceUnit unit;
  final String athlete;
  final VoidCallback onTap;
  final int achievements;
  final String? cover;

  @override
  Widget build(BuildContext context) {
    final a = activity;
    final second = a.sport.prefersElevation
        ? ('Elevasi', '${formatOptional(a.elevationGainMeters)} m')
        : a.sport.prefersSpeed
        ? ('Kecepatan', '${formatSpeed(a.distanceMeters, a.activeSeconds, unit)} ${unit.speedSymbol}')
        : ('Pace', '${formatPace(a.distanceMeters, a.activeSeconds, unit)} ${unit.paceSymbol}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SectionCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              child: Row(
                children: [
                  InitialsAvatar(athlete, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(athlete, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(sportIcon(a.sport), size: 14, color: AppColors.muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                [formatDateTime(a.startedAt), if (a.manual) 'Manual'].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.muted, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (a.workoutType != WorkoutType.none)
                    StatusPill(label: a.workoutType.label.toUpperCase(), color: AppColors.warning),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Text(
                a.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.2),
              ),
            ),
            if (a.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Text(
                  a.notes,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: StatColumn(
                      label: 'Jarak',
                      value: '${formatDistance(a.distanceMeters, unit)} ${unit.symbol}',
                    ),
                  ),
                  Expanded(
                    child: StatColumn(label: second.$1, value: second.$2),
                  ),
                  Expanded(
                    child: StatColumn(label: 'Waktu', value: formatDurationShort(a.activeSeconds)),
                  ),
                ],
              ),
            ),
            if (achievements > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, size: 18, color: medalColor(1)),
                    const SizedBox(width: 6),
                    Text('$achievements pencapaian', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            if (a.summary.length > 1 || cover != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: SizedBox(
                  height: 170,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (a.summary.length > 1)
                        LinesMap(lines: [a.summary], preview: true, height: 170)
                      else
                        _Photo(cover!, radius: 10),
                      if (a.summary.length > 1 && cover != null)
                        Positioned(
                          right: 8,
                          bottom: 8,
                          width: 72,
                          height: 72,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.surface, width: 2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: _Photo(cover!, radius: 8),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo(this.path, {required this.radius});
  final String path;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Image.file(
      File(path),
      fit: BoxFit.cover,
      cacheWidth: 600,
      errorBuilder: (_, _, _) => Container(
        color: AppColors.surfaceHigh,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, color: AppColors.muted),
      ),
    ),
  );
}
