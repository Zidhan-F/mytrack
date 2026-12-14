import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/services/challenges.dart';
import '../../widgets/common.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';

IconData challengeIcon(ChallengeBadge badge) => switch (badge) {
  ChallengeBadge.distance => Icons.directions_run_rounded,
  ChallengeBadge.fiveK => Icons.timer_outlined,
  ChallengeBadge.half => Icons.military_tech_rounded,
  ChallengeBadge.climb => Icons.terrain_rounded,
  ChallengeBadge.ride => Icons.directions_bike_rounded,
  ChallengeBadge.days => Icons.event_available_rounded,
  ChallengeBadge.walk => Icons.hiking_rounded,
};

String formatChallengeValue(Challenge c, double value, DistanceUnit unit) => switch (c.metric) {
  ChallengeMetric.totalDistance ||
  ChallengeMetric.singleDistance => '${formatDistance(value, unit, decimals: 1)} ${unit.symbol}',
  ChallengeMetric.elevation => '${value.round()} m',
  ChallengeMetric.activeDays => '${value.round()} hari',
  ChallengeMetric.totalTime => formatDurationShort(value.round()),
};

/// Tantangan: monthly challenges generated on the device. Joining one is a
/// personal commitment; progress comes from the athlete's own activities.
class ChallengesPage extends StatelessWidget {
  const ChallengesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final goals = context.watch<GoalsController>();
    final activities = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final now = DateTime.now();
    final current = monthlyChallenges(now);
    final joined = [
      for (final c in current)
        if (goals.isJoined(c.id)) challengeProgress(c, activities),
    ];
    final available = [
      for (final c in current)
        if (!goals.isJoined(c.id)) challengeProgress(c, activities),
    ];

    final trophies = <ChallengeProgress>[];
    for (final id in goals.joined.keys) {
      final month = challengeMonth(id);
      if (month == null) continue;
      final c = monthlyChallenges(month).where((c) => c.id == id).firstOrNull;
      if (c == null) continue;
      final p = challengeProgress(c, activities);
      if (p.completed) trophies.add(p);
    }
    trophies.sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tantangan'),
        centerTitle: false,
        actions: const [
          TutorialHelpButton(topic: TutorialTopic.challenges),
          SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          const FeatureTutorialBanner(topic: TutorialTopic.challenges, compact: true),
          Text('Tantangan ${formatMonthYear(now)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Sisa ${current.first.daysLeft(now)} hari · progres dihitung dari aktivitasmu bulan ini',
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          if (joined.isNotEmpty) ...[
            const SectionTitle('Kamu ikuti'),
            for (final p in joined)
              _ChallengeCard(
                progress: p,
                unit: unit,
                joined: true,
                onToggle: () => _leave(context, goals, p.challenge),
              ),
          ],
          const SectionTitle('Tersedia'),
          if (available.isEmpty)
            Text('Kamu sudah mengikuti semua tantangan bulan ini.', style: TextStyle(color: p.muted)),
          for (final item in available)
            _ChallengeCard(progress: item, unit: unit, joined: false, onToggle: () => goals.join(item.challenge.id)),
          const SectionTitle('Lemari trofi'),
          if (trophies.isEmpty)
            SectionCard(
              child: Row(
                children: [
                  const IconBox(Icons.emoji_events_outlined),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Trofi muncul di sini saat kamu menuntaskan tantangan yang kamu ikuti.',
                      style: TextStyle(color: p.muted, height: 1.4),
                    ),
                  ),
                ],
              ),
            )
          else
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.8,
              children: [for (final t in trophies) _Trophy(progress: t)],
            ),
        ],
      ),
    );
  }

  Future<void> _leave(BuildContext context, GoalsController goals, Challenge c) async {
    final ok = await confirmAction(
      context,
      title: 'Keluar dari tantangan?',
      message: 'Progresmu tetap dihitung jika kamu bergabung lagi bulan ini.',
      confirm: 'Keluar',
    );
    if (ok) await goals.leave(c.id);
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.progress, required this.unit, required this.joined, required this.onToggle});

  final ChallengeProgress progress;
  final DistanceUnit unit;
  final bool joined;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = progress.challenge;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: progress.completed ? p.brandLime : p.limeTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(challengeIcon(c.badge), color: progress.completed ? p.onBrandLime : p.accent),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(c.description, style: TextStyle(color: p.muted, fontSize: 13, height: 1.35)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ProgressBar(progress.fraction, height: 8),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    progress.completed
                        ? 'Selesai ${formatDayMonth(progress.completedAt!)}'
                        : '${formatChallengeValue(c, progress.value, unit)} / ${formatChallengeValue(c, c.target, unit)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: progress.completed ? p.accent : p.text,
                    ),
                  ),
                ),
                joined
                    ? TextButton(
                        onPressed: onToggle,
                        style: TextButton.styleFrom(foregroundColor: p.muted),
                        child: const Text('Keluar'),
                      )
                    : FilledButton(
                        onPressed: onToggle,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(88, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Ikuti'),
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Trophy extends StatelessWidget {
  const _Trophy({required this.progress});
  final ChallengeProgress progress;

  @override
  Widget build(BuildContext context) {
    final c = progress.challenge;
    return Tooltip(
      message: '${c.title}\nSelesai ${formatDate(progress.completedAt!)}',
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [medalColor(1), AppColors.lime]),
            ),
            child: Icon(challengeIcon(c.badge), color: AppColors.brandDark, size: 30),
          ),
          const SizedBox(height: 8),
          Text(
            c.title,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, height: 1.25),
          ),
        ],
      ),
    );
  }
}
