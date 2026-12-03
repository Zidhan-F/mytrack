import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../app/shell_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/io/gpx_codec.dart';
import '../../domain/models/saved_route.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../history/activity_detail_page.dart';
import '../tracking/tracker_controller.dart';

enum _RouteMenu { rename, gpx, delete }

class RouteDetailPage extends StatelessWidget {
  const RouteDetailPage({super.key, required this.routeId});
  final int routeId;

  Future<void> _use(BuildContext context, SavedRoute r) async {
    final tracker = context.read<TrackerController>();
    if (tracker.phase != TrackerPhase.idle) {
      showMessage(context, 'Selesaikan aktivitas yang sedang direkam terlebih dahulu.');
      return;
    }
    tracker.selectRoute(r);
    context.read<ShellController>().select(AppTab.record, popToRoot: true);
  }

  Future<void> _menu(BuildContext context, _RouteMenu m, SavedRoute r) async {
    final routes = context.read<RoutesController>();
    switch (m) {
      case _RouteMenu.rename:
        final name = await promptText(context, title: 'Ubah nama rute', initial: r.name);
        if (name != null) await routes.rename(r.id!, name);
      case _RouteMenu.gpx:
        try {
          await FileTransfer.shareText(
            fileName: 'rute-${FileTransfer.slug(r.name)}.gpx',
            content: GpxCodec.encodeRoute(r.name, r.sport, r.points),
            mimeType: 'application/gpx+xml',
            subject: r.name,
          );
        } catch (e) {
          if (context.mounted) showMessage(context, 'Ekspor gagal: $e');
        }
      case _RouteMenu.delete:
        final ok = await confirmAction(
          context,
          title: 'Hapus rute?',
          message: '"${r.name}" akan dihapus. Aktivitas tidak terpengaruh.',
          confirm: 'Hapus',
          destructive: true,
        );
        if (!ok || !context.mounted) return;
        final navigator = Navigator.of(context);
        await routes.delete(r.id!);
        navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.watch<RoutesController>().routes.where((r) => r.id == routeId).firstOrNull;
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Rute tidak ditemukan.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rute'),
        actions: [
          PopupMenuButton<_RouteMenu>(
            tooltip: 'Opsi',
            color: AppColors.surfaceHigh,
            onSelected: (m) => _menu(context, m, r),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _RouteMenu.rename, child: Text('Ubah nama')),
              PopupMenuItem(value: _RouteMenu.gpx, child: Text('Ekspor GPX')),
              PopupMenuItem(value: _RouteMenu.delete, child: Text('Hapus rute')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          Eyebrow('${r.sport.label} · dibuat ${formatDate(r.createdAt)}'),
          const SizedBox(height: 6),
          Text(r.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          LinesMap(lines: [r.points], style: settings.mapStyle, height: 300),
          const SizedBox(height: 14),
          SectionCard(
            child: MetricGrid(
              tiles: [
                MetricTile(label: 'Jarak', value: formatDistance(r.distanceMeters, unit), unit: unit.symbol),
                MetricTile(label: 'Elevasi', value: formatOptional(r.elevationGainMeters), unit: 'm'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: 'Ikuti rute ini', icon: Icons.navigation_rounded, onPressed: () => _use(context, r)),
          if (r.sourceActivityId != null) ...[
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Lihat aktivitas asal',
              onPressed: () => openPage<void>(context, ActivityDetailPage(activityId: r.sourceActivityId!)),
            ),
          ],
          const Footnote(
            'Saat merekam, rute tampil sebagai garis putus-putus beserta sisa jarak dan peringatan jika kamu keluar rute.',
          ),
        ],
      ),
    );
  }
}
