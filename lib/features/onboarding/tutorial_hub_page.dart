import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'onboarding_page.dart';
import 'tutorial_catalog.dart';
import 'tutorial_widgets.dart';

/// Directory of all app tutorials: replay the first-time tour, manage
/// contextual banners, or read step-by-step instructions for any feature.
class TutorialHubPage extends StatelessWidget {
  const TutorialHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settings = context.watch<SettingsController>();
    final total = TutorialTopic.values.length;
    final seenCount = TutorialTopic.values.where((t) => settings.isTutorialSeen(t.name)).length;
    final allSeen = seenCount >= total;

    return Scaffold(
      appBar: AppBar(title: const Text('Panduan & tutorial'), centerTitle: false),
      body: ListView(
        padding: pagePadding,
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow('Tur aplikasi', color: p.accent),
                const SizedBox(height: 6),
                const Text(
                  'Pelajari semua fitur MY TRACK',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '$seenCount dari $total panduan fitur sudah dibaca atau dilewati. '
                  'Kamu bisa membuka panduan tiap menu kapan saja lewat ikon tanda tanya di pojok kanan atas.',
                  style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 14),
                PrimaryButton(
                  label: 'Putar ulang tur awal',
                  icon: Icons.play_arrow_rounded,
                  onPressed: () => Navigator.of(
                    context,
                    rootNavigator: true,
                  ).push(MaterialPageRoute<void>(builder: (_) => const OnboardingPage(isReplay: true))),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: seenCount == 0
                              ? null
                              : () async {
                                  await settings.resetAllTutorials();
                                  if (context.mounted) showMessage(context, 'Semua tips fitur akan tampil lagi.');
                                },
                          child: const Text('Reset tips', maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: allSeen
                              ? null
                              : () async {
                                  await settings.markAllTutorialsSeen(TutorialTopic.allIds);
                                  if (context.mounted) showMessage(context, 'Semua tips fitur disembunyikan.');
                                },
                          child: const Text('Lewati semua', maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SectionTitle('Panduan per menu & fitur'),
          SettingsGroup(
            children: [
              for (final topic in TutorialTopic.values)
                _TutorialTopicRow(
                  topic: topic,
                  seen: settings.isTutorialSeen(topic.name),
                  onTap: () => showFeatureTutorialSheet(context, topic),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TutorialTopicRow extends StatelessWidget {
  const _TutorialTopicRow({required this.topic, required this.seen, required this.onTap});

  final TutorialTopic topic;
  final bool seen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final guide = topic.guide;
    return SettingsTile(
      leading: IconBox(guide.icon, size: 38),
      title: guide.title,
      subtitle: guide.summary,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (seen)
            Icon(Icons.check_circle_outline_rounded, size: 18, color: p.accent)
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: p.brandLime, shape: BoxShape.circle),
            ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
      onTap: onTap,
    );
  }
}
