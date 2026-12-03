import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/goal.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/progress.dart';
import '../../widgets/common.dart';

/// Target: weekly, monthly or yearly goals for distance, time, elevation or
/// number of activities, per sport or for every sport.
class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key});

  Future<void> _edit(BuildContext context, [Goal? goal]) async {
    final controller = context.read<GoalsController>();
    final unit = context.read<SettingsController>().value.unit;
    final result = await showModalBottomSheet<Goal>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GoalEditor(goal: goal, unit: unit),
    );
    if (result != null) await controller.saveGoal(result);
  }

  Future<void> _delete(BuildContext context, Goal goal) async {
    final controller = context.read<GoalsController>();
    final ok = await confirmAction(
      context,
      title: 'Hapus target?',
      message: 'Target ${goal.metric.label.toLowerCase()} ${goal.period.label.toLowerCase()} akan dihapus.',
      confirm: 'Hapus',
      destructive: true,
    );
    if (ok) await controller.deleteGoal(goal.id!);
  }

  @override
  Widget build(BuildContext context) {
    final goals = context.watch<GoalsController>().goals;
    final activities = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Target')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah target'),
      ),
      body: ListView(
        padding: pagePadding.copyWith(bottom: 96),
        children: [
          if (goals.isEmpty)
            const EmptyState(
              icon: Icons.flag_outlined,
              message: 'Belum ada target. Tetapkan target mingguan, bulanan, atau tahunan agar tetap konsisten.',
            ),
          for (final g in goals) ...[
            _GoalCard(
              progress: goalProgress(g, activities, now),
              previous: goalProgress(g, activities, now, offset: -1),
              unit: unit,
              onEdit: () => _edit(context, g),
              onDelete: () => _delete(context, g),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.progress,
    required this.previous,
    required this.unit,
    required this.onEdit,
    required this.onDelete,
  });

  final GoalProgress progress;
  final GoalProgress previous;
  final DistanceUnit unit;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final g = progress.goal;
    final remaining = (g.target - progress.value).clamp(0.0, double.infinity);
    final status = progress.reached
        ? 'Target tercapai!'
        : progress.onTrack
        ? 'Sesuai jalur · sisa ${formatGoalValue(g.metric, remaining, unit)}'
        : 'Tertinggal · sisa ${formatGoalValue(g.metric, remaining, unit)}';
    return SectionCard(
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow('${g.period.label} · ${g.sport?.label ?? 'Semua olahraga'}')),
              IconButton(
                tooltip: 'Hapus target',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.muted),
                onPressed: onDelete,
              ),
            ],
          ),
          Text(
            '${g.metric.label} ${g.period.phrase}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  formatGoalValue(g.metric, progress.value, unit),
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.lime),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'dari ${formatGoalValue(g.metric, g.target, unit)}',
                  style: const TextStyle(color: AppColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ProgressBar(progress.fraction, color: progress.onTrack ? AppColors.lime : AppColors.warning, height: 8),
          const SizedBox(height: 8),
          Text(status, style: TextStyle(color: progress.onTrack ? AppColors.text : AppColors.warning, fontSize: 13)),
          Footnote(
            'Periode lalu: ${formatGoalValue(g.metric, previous.value, unit)}'
            '${previous.reached ? ' · tercapai' : ''}',
          ),
        ],
      ),
    );
  }
}

class _GoalEditor extends StatefulWidget {
  const _GoalEditor({required this.goal, required this.unit});
  final Goal? goal;
  final DistanceUnit unit;

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late GoalMetric _metric = widget.goal?.metric ?? GoalMetric.distance;
  late GoalPeriod _period = widget.goal?.period ?? GoalPeriod.week;
  late Sport? _sport = widget.goal?.sport;
  late final _target = TextEditingController(text: widget.goal == null ? '' : _toInput(widget.goal!.target));
  String? _error;

  String _toInput(double value) {
    final v = switch (_metric) {
      GoalMetric.distance => value / widget.unit.meters,
      GoalMetric.time => value / 3600,
      GoalMetric.elevation || GoalMetric.count => value,
    };
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  }

  String get _suffix => switch (_metric) {
    GoalMetric.distance => widget.unit.symbol,
    GoalMetric.time => 'jam',
    GoalMetric.elevation => 'm',
    GoalMetric.count => 'aktivitas',
  };

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseDecimal(_target.text);
    final stored = v == null
        ? null
        : switch (_metric) {
            GoalMetric.distance => v * widget.unit.meters,
            GoalMetric.time => v * 3600,
            GoalMetric.elevation || GoalMetric.count => v,
          };
    final max = switch (_metric) {
      GoalMetric.distance => 100000e3,
      GoalMetric.time => 5000 * 3600.0,
      GoalMetric.elevation => 1e6,
      GoalMetric.count => 1000.0,
    };
    if (stored == null || stored <= 0 || stored > max) {
      setState(() => _error = 'Masukkan target yang valid.');
      return;
    }
    Navigator.pop(
      context,
      Goal(
        id: widget.goal?.id,
        sport: _sport,
        metric: _metric,
        period: _period,
        target: _metric == GoalMetric.count ? stored.roundToDouble() : stored,
        createdAt: widget.goal?.createdAt ?? DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.goal == null ? 'Target baru' : 'Ubah target',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          const Eyebrow('Ukuran'),
          const SizedBox(height: 8),
          PillChips<GoalMetric>(
            options: GoalMetric.values,
            selected: _metric,
            label: (m) => m.label,
            onSelected: (m) => setState(() {
              _metric = m;
              _target.clear();
            }),
          ),
          const SizedBox(height: 14),
          const Eyebrow('Periode'),
          const SizedBox(height: 8),
          PillChips<GoalPeriod>(
            options: GoalPeriod.values,
            selected: _period,
            label: (p) => p.label,
            onSelected: (p) => setState(() => _period = p),
          ),
          const SizedBox(height: 14),
          const Eyebrow('Olahraga'),
          const SizedBox(height: 8),
          PillChips<Sport?>(
            options: const [null, ...Sport.values],
            selected: _sport,
            label: (s) => s?.shortLabel ?? 'Semua',
            onSelected: (s) => setState(() => _sport = s),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _target,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Target', suffixText: _suffix, errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: 'Simpan target', onPressed: _submit),
        ],
      ),
    ),
  );
}
