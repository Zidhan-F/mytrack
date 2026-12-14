import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'tutorial_catalog.dart';

/// AppBar help icon button that opens the step-by-step tutorial sheet for [topic].
class TutorialHelpButton extends StatelessWidget {
  const TutorialHelpButton({super.key, required this.topic});

  final TutorialTopic topic;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Panduan ${topic.guide.shortTitle}',
    icon: const Icon(Icons.help_outline_rounded),
    onPressed: () => showFeatureTutorialSheet(context, topic),
  );
}

/// First-time contextual coach banner for a feature/menu.
///
/// Automatically hides once [topic] is dismissed or all tutorials are skipped.
class FeatureTutorialBanner extends StatelessWidget {
  const FeatureTutorialBanner({
    super.key,
    required this.topic,
    this.margin = const EdgeInsets.only(bottom: 12),
    this.compact = false,
  });

  final TutorialTopic topic;
  final EdgeInsetsGeometry margin;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final seen = context.select<SettingsController, bool>((s) => s.isTutorialSeen(topic.name));
    if (seen) return const SizedBox.shrink();

    final p = context.palette;
    final guide = topic.guide;
    final settings = context.read<SettingsController>();

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: p.accent.withValues(alpha: 0.45)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, compact ? 10 : 12, 10, compact ? 8 : 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: compact ? 30 : 34,
                    height: compact ? 30 : 34,
                    decoration: BoxDecoration(color: p.limeTint, borderRadius: BorderRadius.circular(10)),
                    child: Icon(guide.icon, size: compact ? 17 : 19, color: p.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panduan cepat: ${guide.shortTitle}',
                          style: TextStyle(fontSize: compact ? 12.5 : 13.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          guide.summary,
                          maxLines: compact ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.muted, fontSize: 12, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup panduan',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                    onPressed: () => settings.markTutorialSeen(topic.name),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => showFeatureTutorialSheet(context, topic),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    icon: const Icon(Icons.menu_book_outlined, size: 16),
                    label: const Text('Lihat panduan', style: TextStyle(fontSize: 12.5)),
                  ),
                  TextButton(
                    onPressed: () => settings.markTutorialSeen(topic.name),
                    style: TextButton.styleFrom(
                      foregroundColor: p.text,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    child: const Text('Mengerti', style: TextStyle(fontSize: 12.5)),
                  ),
                  TextButton(
                    onPressed: () => settings.markAllTutorialsSeen(TutorialTopic.allIds),
                    style: TextButton.styleFrom(
                      foregroundColor: p.muted,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    child: const Text('Lewati semua', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a scrollable step-by-step tutorial sheet for [topic] and marks it seen.
Future<void> showFeatureTutorialSheet(BuildContext context, TutorialTopic topic) async {
  final settings = context.read<SettingsController>();
  final guide = topic.guide;
  final hasOtherUnseen = TutorialTopic.values.any((t) => t != topic && !settings.isTutorialSeen(t.name));

  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) {
      final p = c.palette;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.84),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          IconBox(guide.icon, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Eyebrow('Panduan fitur', color: p.accent),
                                const SizedBox(height: 2),
                                Text(
                                  guide.title,
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(guide.summary, style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.4)),
                      const SizedBox(height: 16),
                      for (var i = 0; i < guide.steps.length; i++) ...[
                        _TutorialStepTile(index: i + 1, step: guide.steps[i]),
                        if (i < guide.steps.length - 1) const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 14),
                      DecoratedBox(
                        decoration: BoxDecoration(color: p.limeTint, borderRadius: BorderRadius.circular(12)),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.lightbulb_outline_rounded, size: 18, color: p.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  guide.tip,
                                  style: TextStyle(
                                    color: p.text,
                                    fontSize: 12.5,
                                    height: 1.4,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: p.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrimaryButton(
                      label: 'Mengerti',
                      onPressed: () {
                        settings.markTutorialSeen(topic.name);
                        Navigator.pop(c);
                      },
                    ),
                    if (hasOtherUnseen) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () {
                          settings.markAllTutorialsSeen(TutorialTopic.allIds);
                          Navigator.pop(c);
                        },
                        style: TextButton.styleFrom(foregroundColor: p.muted),
                        child: const Text('Lewati semua panduan menu lain'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  await settings.markTutorialSeen(topic.name);
}

class _TutorialStepTile extends StatelessWidget {
  const _TutorialStepTile({required this.index, required this.step});

  final int index;
  final TutorialStepItem step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.brandLime, shape: BoxShape.circle),
              child: Text(
                '$index',
                style: TextStyle(color: p.onBrandLime, fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(step.icon, size: 16, color: p.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(step.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(step.description, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
