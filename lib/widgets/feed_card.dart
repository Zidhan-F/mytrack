import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../domain/models/activity.dart';
import '../domain/models/app_settings.dart';
import 'activity_tile.dart';
import 'common.dart';
import 'route_map.dart';

/// Strava-style activity card for the home feed: athlete header, title,
/// 3-column metrics with hairline dividers, live map preview, achievements,
/// and quick personal actions (Share, Analysis, Edit).
class ActivityFeedCard extends StatelessWidget {
  const ActivityFeedCard({
    super.key,
    required this.activity,
    required this.unit,
    required this.athlete,
    required this.onTap,
    this.mapStyle = MapStyle.normal,
    this.achievements = 0,
    this.cover,
    this.onShare,
    this.onEdit,
  });

  final Activity activity;
  final DistanceUnit unit;
  final String athlete;
  final VoidCallback onTap;
  final MapStyle mapStyle;
  final int achievements;
  final String? cover;
  final VoidCallback? onShare;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = activity;
    final second = a.sport.prefersElevation
        ? ('Elevasi', '${formatOptional(a.elevationGainMeters)} m')
        : a.sport.prefersSpeed
        ? ('Kecepatan', '${formatSpeed(a.distanceMeters, a.activeSeconds, unit)} ${unit.speedSymbol}')
        : ('Pace', '${formatPace(a.distanceMeters, a.activeSeconds, unit)} ${unit.paceSymbol}');
    final meta = [
      formatDateTime(a.startedAt),
      if (a.manual) 'Manual',
      if (a.mood != null) a.mood!.label,
      if (a.weather != null) a.weather!.label,
    ].join(' · ');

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
                        Text(athlete, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(sportIcon(a.sport), size: 14, color: p.accent),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.muted, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (a.workoutType != WorkoutType.none)
                    StatusPill(label: a.workoutType.label.toUpperCase(), color: p.warning),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Text(
                a.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -0.3),
              ),
            ),
            if (a.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Text(
                  a.notes,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: StatColumn(
                        label: 'Jarak',
                        value: '${formatDistance(a.distanceMeters, unit)} ${unit.symbol}',
                      ),
                    ),
                    VerticalDivider(width: 16, thickness: 1, color: p.border),
                    Expanded(
                      child: StatColumn(label: second.$1, value: second.$2),
                    ),
                    VerticalDivider(width: 16, thickness: 1, color: p.border),
                    Expanded(
                      child: StatColumn(label: 'Waktu', value: formatDurationShort(a.activeSeconds)),
                    ),
                  ],
                ),
              ),
            ),
            if (a.summary.length > 1 || cover != null)
              SizedBox(
                height: 190,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (a.summary.length > 1)
                      LinesMap(lines: [a.summary], style: mapStyle, interactive: false, height: 190, borderRadius: 0)
                    else
                      _Photo(cover!, radius: 0),
                    if (a.summary.length > 1 && cover != null)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        width: 72,
                        height: 72,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: p.surface, width: 2.5),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [BoxShadow(color: p.isDark ? Colors.black54 : Colors.black26, blurRadius: 8)],
                          ),
                          child: _Photo(cover!, radius: 8),
                        ),
                      ),
                  ],
                ),
              ),
            if (a.summary.length > 1 || cover != null)
              SizedBox(
                height: 190,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (a.summary.length > 1)
                      LinesMap(lines: [a.summary], style: mapStyle, interactive: false, height: 190, borderRadius: 0)
                    else
                      _Photo(cover!, radius: 0),
                    if (a.summary.length > 1 && cover != null)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        width: 72,
                        height: 72,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: p.surface, width: 2.5),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
                          ),
                          child: _Photo(cover!, radius: 8),
                        ),
                      ),
                  ],
                ),
              ),
            if (achievements > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, size: 17, color: medalColor(1)),
                    const SizedBox(width: 6),
                    Text('$achievements pencapaian', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            Divider(height: 1, color: p.border),
            Row(
              children: [
                if (onShare != null)
                  Expanded(
                    child: _CardAction(icon: Icons.share_outlined, label: 'Bagikan', onTap: onShare!),
                  ),
                Expanded(
                  child: _CardAction(icon: Icons.bar_chart_rounded, label: 'Analisis', onTap: onTap),
                ),
                if (onEdit != null)
                  Expanded(
                    child: _CardAction(icon: Icons.edit_outlined, label: 'Ubah', onTap: onEdit!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: p.muted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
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
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.file(
        File(path),
        fit: BoxFit.cover,
        cacheWidth: 600,
        errorBuilder: (_, _, _) => Container(
          color: p.surfaceHigh,
          alignment: Alignment.center,
          child: Icon(Icons.broken_image_outlined, color: p.muted),
        ),
      ),
    );
  }
}
