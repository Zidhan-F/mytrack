import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/sport.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import '../record/gpx_import.dart';
import '../record/map_style_sheet.dart';
import 'route_detail_page.dart';
import 'segment_detail_page.dart';

/// Peta: saved routes, segments and the personal heatmap.
class MapsPage extends StatelessWidget {
  const MapsPage({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: _MapsAppBar(),
      body: Column(
        children: [
          FeatureTutorialBanner(topic: TutorialTopic.maps, compact: true, margin: EdgeInsets.fromLTRB(16, 10, 16, 2)),
          Expanded(child: TabBarView(children: [_RoutesTab(), _SegmentsTab(), _HeatmapTab()])),
        ],
      ),
    ),
  );
}

class _MapsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _MapsAppBar();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + kTextTabBarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
    title: const Text('Peta'),
    centerTitle: false,
    actions: [
      const TutorialHelpButton(topic: TutorialTopic.maps),
      IconButton(
        tooltip: 'Impor rute GPX',
        icon: const Icon(Icons.file_upload_outlined),
        onPressed: () => importGpxFlow(context, prefer: GpxTarget.route),
      ),
      const SizedBox(width: 4),
    ],
    bottom: const TabBar(
      tabs: [
        Tab(text: 'Rute'),
        Tab(text: 'Segmen'),
        Tab(text: 'Heatmap'),
      ],
    ),
  );
}

class _RoutesTab extends StatelessWidget {
  const _RoutesTab();

  @override
  Widget build(BuildContext context) {
    final routes = context.watch<RoutesController>().routes;
    final unit = context.watch<SettingsController>().value.unit;
    if (routes.isEmpty) {
      return ListView(
        padding: pagePadding,
        children: [
          EmptyState(
            icon: Icons.route_rounded,
            message:
                'Belum ada rute. Simpan rute dari menu detail aktivitas, atau impor file GPX '
                '(misalnya rute lomba) lalu ikuti saat merekam.',
            action: 'Impor GPX',
            onAction: () => importGpxFlow(context, prefer: GpxTarget.route),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: pagePadding.copyWith(top: 14),
      itemCount: routes.length,
      itemBuilder: (context, i) {
        final p = context.palette;
        final r = routes[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SectionCard(
            padding: const EdgeInsets.all(8),
            onTap: () => openPage<void>(context, RouteDetailPage(routeId: r.id!)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinesMap(lines: [r.points], preview: true, height: 130),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                  child: Row(
                    children: [
                      Icon(sportIcon(r.sport), color: p.accent, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      Text(
                        '${formatDistance(r.distanceMeters, unit)} ${unit.symbol}'
                        '${r.elevationGainMeters == null ? '' : ' · ↑${r.elevationGainMeters!.round()} m'}',
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SegmentsTab extends StatelessWidget {
  const _SegmentsTab();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SegmentsController>();
    final unit = context.watch<SettingsController>().value.unit;
    final segments = controller.segments;
    if (segments.isEmpty) {
      return ListView(
        padding: pagePadding,
        children: const [
          EmptyState(
            icon: Icons.timeline_rounded,
            message:
                'Segmen adalah potongan rute favoritmu (tanjakan, satu putaran taman) yang waktunya dibandingkan '
                'setiap kali kamu melewatinya. Buat segmen dari menu detail aktivitas.',
          ),
        ],
      );
    }
    return ListView.separated(
      padding: pagePadding.copyWith(top: 14),
      itemCount: segments.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final p = context.palette;
        final s = segments[i];
        final best = controller.bestOf(s.id!);
        return SectionCard(
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
          onTap: () => openPage<void>(context, SegmentDetailPage(segmentId: s.id!)),
          child: Row(
            children: [
              SizedBox(width: 86, child: LinesMap(lines: [s.points], preview: true, height: 64)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (s.starred) ...[
                          Icon(Icons.star_rounded, size: 16, color: p.warning),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        '${formatDistance(s.distanceMeters, unit)} ${unit.symbol}',
                        if (s.averageGradePercent != null) '${s.averageGradePercent!.toStringAsFixed(1)}%',
                        s.sport.shortLabel,
                      ].join(' · '),
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    best == null ? placeholder : formatDuration(best.elapsedSeconds),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  Text('${controller.effortCount(s.id!)}× dilewati', style: TextStyle(color: p.muted, fontSize: 12)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeatmapTab extends StatefulWidget {
  const _HeatmapTab();

  @override
  State<_HeatmapTab> createState() => _HeatmapTabState();
}

class _HeatmapTabState extends State<_HeatmapTab> {
  Sport? _sport;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final activities = context.watch<ActivitiesController>().activities;
    final settings = context.watch<SettingsController>().value;
    final style = settings.mapStyle;
    final unit = settings.unit;
    final matching = [
      for (final a in activities)
        if ((_sport == null || a.sport == _sport) && a.summary.length > 1) a,
    ];
    final lines = [for (final a in matching) a.summary];
    final totalMeters = matching.fold<double>(0, (sum, a) => sum + a.distanceMeters);
    return ListView(
      padding: pagePadding.copyWith(top: 14),
      children: [
        PillChips<Sport?>(
          options: const [null, ...Sport.values],
          selected: _sport,
          label: (s) => s?.shortLabel ?? 'Semua',
          onSelected: (s) => setState(() => _sport = s),
        ),
        const SizedBox(height: 12),
        Stack(
          children: [
            LinesMap(
              lines: lines,
              heat: true,
              style: style,
              height: 420,
              emptyText: 'Heatmap pribadi muncul setelah kamu merekam aktivitas GPS.',
            ),
            if (lines.isNotEmpty)
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: p.navBar.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    '${lines.length} aktivitas · ${formatDistance(totalMeters, unit)} ${unit.symbol}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            Positioned(
              top: 10,
              right: 10,
              child: Material(
                color: p.navBar.withValues(alpha: 0.9),
                shape: CircleBorder(side: BorderSide(color: p.border)),
                child: IconButton(
                  tooltip: 'Gaya peta',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.layers_outlined, size: 19, color: p.text),
                  onPressed: () => showMapStyleSheet(context),
                ),
              ),
            ),
          ],
        ),
        Footnote(
          '${lines.length} aktivitas. Jalur yang sering kamu lewati tampak lebih terang. '
          'Heatmap dibuat di perangkat dari rute ringkas setiap aktivitas.',
        ),
      ],
    );
  }
}
