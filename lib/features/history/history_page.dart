import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/sport.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/common.dart';
import 'activity_detail_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  Sport? _filter;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ActivitiesController>();
    final unit = context.watch<SettingsController>().value.unit;
    final list = controller.activities.where((a) => _filter == null || a.sport == _filter).toList();
    final now = DateTime.now();
    final thisMonth = list.where((a) => a.startedAt.year == now.year && a.startedAt.month == now.month).toList();
    final monthMeters = thisMonth.fold<double>(0, (s, a) => s + a.distanceMeters);

    // Group by month, newest first (list is already sorted).
    final groups = <DateTime, List<Activity>>{};
    for (final a in list) {
      groups.putIfAbsent(DateTime(a.startedAt.year, a.startedAt.month), () => []).add(a);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat'), centerTitle: false),
      body: RefreshIndicator(
        color: AppColors.lime,
        onRefresh: controller.load,
        child: ListView(
          padding: pagePadding,
          children: [
            PillChips<Sport?>(
              options: const [null, ...Sport.values],
              selected: _filter,
              label: (s) => s?.shortLabel ?? 'Semua',
              onSelected: (s) => setState(() => _filter = s),
            ),
            const SizedBox(height: 14),
            SectionCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(formatMonthYear(now)),
                        const SizedBox(height: 6),
                        BigMetric(formatDistance(monthMeters, unit), unit: unit.symbol, size: 34),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${thisMonth.length} aktivitas', style: const TextStyle(color: AppColors.muted)),
                  ),
                ],
              ),
            ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Column(
                  children: [
                    const Icon(Icons.route_rounded, size: 48, color: AppColors.surfaceHigh),
                    const SizedBox(height: 12),
                    Text(
                      _filter == null
                          ? 'Belum ada aktivitas tersimpan.'
                          : 'Belum ada aktivitas ${_filter!.label.toLowerCase()}.',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              )
            else
              for (final entry in groups.entries) ...[
                _MonthHeader(
                  month: entry.key,
                  meters: entry.value.fold(0, (s, a) => s + a.distanceMeters),
                  count: entry.value.length,
                  unitSymbol: unit.symbol,
                  format: (m) => formatDistance(m, unit),
                ),
                for (final a in entry.value)
                  ActivityTile(
                    activity: a,
                    unit: unit,
                    onTap: () =>
                        Navigator.of(context)
                            .push(MaterialPageRoute<void>(builder: (_) => ActivityDetailPage(activityId: a.id!))),
                  ),
              ],
          ],
        ),
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.meters,
    required this.count,
    required this.unitSymbol,
    required this.format,
  });

  final DateTime month;
  final double meters;
  final int count;
  final String unitSymbol;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(formatMonthYear(month), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        Text('$count · ${format(meters)} $unitSymbol', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ],
    ),
  );
}
