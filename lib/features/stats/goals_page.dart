import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/services/stats.dart';
import '../../widgets/common.dart';

/// 09 · Target latihan.
class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key});

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  late final TextEditingController _input;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = context.read<SettingsController>().value;
    _input = TextEditingController(text: _trim(s.weeklyGoalKm * 1000 / s.unit.meters));
  }

  static String _trim(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings = context.read<SettingsController>();
    final unit = settings.value.unit;
    final value = parseDecimal(_input.text);
    final km = value == null ? null : value * unit.meters / 1000;
    if (km == null || !AppSettings.isValidGoal(km)) {
      setState(
        () => _error =
            'Masukkan angka antara ${_trim(AppSettings.minGoalKm * 1000 / unit.meters)} '
            'dan ${_trim(AppSettings.maxGoalKm * 1000 / unit.meters)} ${unit.symbol}.',
      );
      return;
    }
    setState(() => _error = null);
    await settings.setWeeklyGoal(km);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    showMessage(context, 'Target disimpan.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().value;
    final all = context.watch<ActivitiesController>().activities;
    final unit = settings.unit;
    final now = DateTime.now();
    final goalMeters = settings.weeklyGoalKm * 1000;
    final week = summarize(all, StatsPeriod.week, now);
    final ratio = week.distanceMeters / goalMeters;

    return Scaffold(
      appBar: AppBar(title: const Text('Target latihan')),
      body: ListView(
        padding: pagePadding,
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Target jarak mingguan'),
                const SizedBox(height: 8),
                BigMetric(formatDistance(goalMeters, unit, decimals: 0), unit: unit.symbol, size: 44),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 6),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${formatDistance(week.distanceMeters, unit)} ${unit.symbol} tercapai',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ),
                    Text('${(ratio * 100).round()}%', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          const SectionTitle('Atur target'),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Jarak per minggu (${unit.symbol})', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                TextField(
                  controller: _input,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(errorText: _error, suffixText: unit.symbol),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 14),
                PrimaryButton(label: 'Simpan target', onPressed: _save),
              ],
            ),
          ),
          const SectionTitle('4 minggu terakhir'),
          SettingsGroup(
            children: [
              for (var offset = 0; offset >= -3; offset--)
                _WeekRow(
                  summary: summarize(all, StatsPeriod.week, now, offset: offset),
                  goalMeters: goalMeters,
                  label: offset == 0
                      ? 'Minggu ini'
                      : 'Mulai ${formatDayMonth(rangeFor(StatsPeriod.week, now, offset: offset).start)}',
                  format: (m) => '${formatDistance(m, unit)} ${unit.symbol}',
                ),
            ],
          ),
          const Footnote('Target membantu memantau konsistensi, bukan kewajiban untuk berlatih melebihi kemampuan.'),
        ],
      ),
    );
  }
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({required this.summary, required this.goalMeters, required this.label, required this.format});
  final PeriodSummary summary;
  final double goalMeters;
  final String label;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final reached = summary.distanceMeters >= goalMeters;
    return SettingsTile(
      leading: Icon(
        reached ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
        color: reached ? AppColors.lime : AppColors.muted,
      ),
      title: label,
      subtitle: '${summary.count} aktivitas',
      trailing: Text(format(summary.distanceMeters), style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}
