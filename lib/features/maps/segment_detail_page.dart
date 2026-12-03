import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/segment.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../history/activity_detail_page.dart';

enum _SegmentMenu { rename, delete }

/// One segment with the athlete's own leaderboard on it.
class SegmentDetailPage extends StatefulWidget {
  const SegmentDetailPage({super.key, required this.segmentId});
  final int segmentId;

  @override
  State<SegmentDetailPage> createState() => _SegmentDetailPageState();
}

class _SegmentDetailPageState extends State<SegmentDetailPage> {
  late Future<List<SegmentEffort>> _efforts = _load();

  Future<List<SegmentEffort>> _load() => context.read<SegmentsController>().effortsFor(widget.segmentId);

  Future<void> _menu(_SegmentMenu m, Segment s) async {
    final controller = context.read<SegmentsController>();
    switch (m) {
      case _SegmentMenu.rename:
        final name = await promptText(context, title: 'Ubah nama segmen', initial: s.name);
        if (name != null) await controller.rename(s, name);
      case _SegmentMenu.delete:
        final ok = await confirmAction(
          context,
          title: 'Hapus segmen?',
          message: '"${s.name}" dan semua catatan waktunya akan dihapus.',
          confirm: 'Hapus',
          destructive: true,
        );
        if (!ok || !mounted) return;
        final navigator = Navigator.of(context);
        await controller.delete(s.id!);
        navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SegmentsController>();
    final s = controller.segments.where((s) => s.id == widget.segmentId).firstOrNull;
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;
    if (s == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Segmen tidak ditemukan.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Segmen'),
        actions: [
          IconButton(
            tooltip: s.starred ? 'Hapus bintang' : 'Beri bintang',
            icon: Icon(s.starred ? Icons.star_rounded : Icons.star_outline_rounded, color: AppColors.warning),
            onPressed: () => controller.toggleStar(s),
          ),
          PopupMenuButton<_SegmentMenu>(
            tooltip: 'Opsi',
            color: AppColors.surfaceHigh,
            onSelected: (m) => _menu(m, s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _SegmentMenu.rename, child: Text('Ubah nama')),
              PopupMenuItem(value: _SegmentMenu.delete, child: Text('Hapus segmen')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.lime,
        onRefresh: () async {
          final next = _load();
          setState(() {
            _efforts = next;
          });
          await next;
        },
        child: ListView(
          padding: pagePadding,
          children: [
            Eyebrow(s.sport.label),
            const SizedBox(height: 6),
            Text(s.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            LinesMap(lines: [s.points], style: settings.mapStyle, height: 240),
            const SizedBox(height: 14),
            SectionCard(
              child: MetricGrid(
                tiles: [
                  MetricTile(label: 'Jarak', value: formatDistance(s.distanceMeters, unit), unit: unit.symbol),
                  MetricTile(
                    label: 'Rata-rata kemiringan',
                    value: s.averageGradePercent == null ? placeholder : s.averageGradePercent!.toStringAsFixed(1),
                    unit: '%',
                  ),
                  MetricTile(label: 'Elevasi naik', value: formatOptional(s.elevationGainMeters), unit: 'm'),
                  MetricTile(label: 'Dilewati', value: '${controller.effortCount(s.id!)}', unit: '×'),
                ],
              ),
            ),
            const SectionTitle('Papan peringkat pribadi'),
            FutureBuilder<List<SegmentEffort>>(
              future: _efforts,
              builder: (context, snapshot) {
                final efforts = snapshot.data;
                if (efforts == null) return const Center(child: CircularProgressIndicator());
                if (efforts.isEmpty) {
                  return const Text(
                    'Belum ada aktivitas yang melewati segmen ini.',
                    style: TextStyle(color: AppColors.muted),
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < efforts.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SectionCard(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          onTap: () => openPage<void>(context, ActivityDetailPage(activityId: efforts[i].activityId)),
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
                                    Text(efforts[i].activityTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text(
                                      formatDate(efforts[i].startedAt),
                                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatDuration(efforts[i].elapsedSeconds),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  Text(
                                    s.sport.prefersSpeed
                                        ? '${formatSpeed(s.distanceMeters, efforts[i].elapsedSeconds, unit)} ${unit.speedSymbol}'
                                        : '${formatPace(s.distanceMeters, efforts[i].elapsedSeconds, unit)} ${unit.paceSymbol}',
                                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const Footnote(
              'Waktu segmen dihitung dari aktivitasmu sendiri saat melewati seluruh segmen searah, tanpa jeda.',
            ),
          ],
        ),
      ),
    );
  }
}
