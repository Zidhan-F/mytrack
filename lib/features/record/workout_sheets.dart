import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/library_controllers.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/workout_plan.dart';
import '../../widgets/common.dart';
import '../tracking/tracker_controller.dart';

/// Bottom sheet to configure a Virtual Pacer target (by pace or distance+time).
Future<void> showPaceTargetSheet(
  BuildContext context, {
  required TrackerController tracker,
  required DistanceUnit unit,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (c) => _PaceTargetSheet(tracker: tracker, unit: unit),
);

class _PaceTargetSheet extends StatefulWidget {
  const _PaceTargetSheet({required this.tracker, required this.unit});
  final TrackerController tracker;
  final DistanceUnit unit;

  @override
  State<_PaceTargetSheet> createState() => _PaceTargetSheetState();
}

class _PaceTargetSheetState extends State<_PaceTargetSheet> {
  static const _quickPacesSec = [270, 300, 330, 360, 390, 420];

  bool _byGoal = false;
  late final TextEditingController _min;
  late final TextEditingController _sec;
  final _dist = TextEditingController(text: '5');
  final _goalMin = TextEditingController(text: '28');
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = widget.tracker.paceTarget;
    final totalSec = current == null ? 330 : current.secondsPerUnit.round();
    _min = TextEditingController(text: '${totalSec ~/ 60}');
    _sec = TextEditingController(text: (totalSec % 60).toString().padLeft(2, '0'));
    if (current?.targetDistanceMeters != null) {
      _dist.text = (current!.targetDistanceMeters! / widget.unit.meters).toStringAsFixed(1);
    }
  }

  @override
  void dispose() {
    _min.dispose();
    _sec.dispose();
    _dist.dispose();
    _goalMin.dispose();
    super.dispose();
  }

  void _apply() {
    if (_byGoal) {
      final d = parseDecimal(_dist.text);
      final gm = parseDecimal(_goalMin.text);
      if (d == null || d <= 0 || gm == null || gm <= 0) {
        setState(() => _error = 'Masukkan jarak dan target waktu yang valid.');
        return;
      }
      widget.tracker.setPaceTarget(
        PaceTarget.fromGoal(
          distanceMeters: d * widget.unit.meters,
          targetSeconds: (gm * 60).round(),
          unitMeters: widget.unit.meters,
        ),
      );
      Navigator.pop(context);
      return;
    }

    final m = int.tryParse(_min.text.trim()) ?? -1;
    final s = int.tryParse(_sec.text.trim()) ?? -1;
    final total = m * 60 + s;
    if (m < 1 || s < 0 || s > 59 || total < 90 || total > 1800) {
      setState(() => _error = 'Masukkan pace antara 1:30 hingga 30:00 ${widget.unit.paceSymbol}.');
      return;
    }
    widget.tracker.setPaceTarget(PaceTarget(secondsPerUnit: total.toDouble(), unitMeters: widget.unit.meters));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unit = widget.unit;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Virtual Pacer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  if (widget.tracker.paceTarget != null)
                    TextButton(
                      onPressed: () {
                        widget.tracker.setPaceTarget(null);
                        Navigator.pop(context);
                      },
                      style: TextButton.styleFrom(foregroundColor: p.error),
                      child: const Text('Matikan'),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Pantau selisih waktu real-time di depan atau di belakang targetmu.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              PillChips<bool>(
                options: const [false, true],
                selected: _byGoal,
                label: (v) => v ? 'Target jarak & waktu' : 'Target pace',
                onSelected: (v) => setState(() {
                  _byGoal = v;
                  _error = null;
                }),
              ),
              const SizedBox(height: 14),
              if (!_byGoal) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sec in _quickPacesSec)
                      ActionChip(
                        label: Text('${formatPaceValue(sec.toDouble())} ${unit.paceSymbol}'),
                        onPressed: () {
                          widget.tracker.setPaceTarget(
                            PaceTarget(secondsPerUnit: sec.toDouble(), unitMeters: unit.meters),
                          );
                          Navigator.pop(context);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _min,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Menit'),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(':', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _sec,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'Detik (${unit.paceSymbol})'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _dist,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: 'Jarak (${unit.symbol})'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _goalMin,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Target (menit)'),
                      ),
                    ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: p.error, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: 'Aktifkan pacer', onPressed: _apply),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet to choose or create a local structured interval workout.
Future<void> showIntervalPickerSheet(BuildContext context, {required TrackerController tracker}) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => _IntervalPickerSheet(tracker: tracker),
    );

class _IntervalPickerSheet extends StatelessWidget {
  const _IntervalPickerSheet({required this.tracker});
  final TrackerController tracker;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final intervals = context.watch<IntervalsController>();
    final all = intervals.all;
    final selected = tracker.intervalWorkout;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Latihan interval', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final created = await _showCreateIntervalDialog(context, tracker.sport);
                      if (created != null && context.mounted) {
                        tracker.selectInterval(created);
                        Navigator.pop(context);
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Buat baru'),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.not_interested_rounded),
              title: const Text('Tanpa interval'),
              trailing: selected == null ? Icon(Icons.check_rounded, color: p.accent) : null,
              onTap: () {
                tracker.selectInterval(null);
                Navigator.pop(context);
              },
            ),
            for (final w in all)
              ListTile(
                leading: Icon(Icons.timer_outlined, color: w.builtIn ? p.muted : p.accent),
                title: Text(w.name),
                subtitle: Text('${w.sport.label} · ${w.steps.length} fase${w.builtIn ? '' : ' · Tersimpan lokal'}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!w.builtIn && w.id != null)
                      IconButton(
                        tooltip: 'Hapus preset',
                        icon: Icon(Icons.delete_outline_rounded, size: 20, color: p.muted),
                        onPressed: () => intervals.delete(w.id!),
                      ),
                    if (selected?.name == w.name && selected?.id == w.id) Icon(Icons.check_rounded, color: p.accent),
                  ],
                ),
                onTap: () {
                  tracker.selectInterval(w);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

Future<IntervalWorkout?> _showCreateIntervalDialog(BuildContext context, Sport initialSport) async {
  final name = TextEditingController(text: 'Interval Kustom');
  final repeats = TextEditingController(text: '6');
  final work = TextEditingController(text: '60');
  final rest = TextEditingController(text: '60');
  final warmup = TextEditingController(text: '3');
  final sport = initialSport;
  var measure = IntervalMeasure.duration;
  String? error;

  final saved = await showDialog<IntervalWorkout>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setDialog) => AlertDialog(
        title: const Text('Buat latihan interval'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nama preset'),
              ),
              const SizedBox(height: 12),
              PillChips<IntervalMeasure>(
                options: IntervalMeasure.values,
                selected: measure,
                label: (m) => m == IntervalMeasure.duration ? 'Detik' : 'Meter',
                onSelected: (m) => setDialog(() {
                  measure = m;
                  work.text = m == IntervalMeasure.duration ? '60' : '400';
                  rest.text = m == IntervalMeasure.duration ? '60' : '200';
                }),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: repeats,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Pengulangan'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: warmup,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Pemanasan (mnt)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: work,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: measure == IntervalMeasure.duration ? 'Cepat (dtk)' : 'Cepat (m)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: rest,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: measure == IntervalMeasure.duration ? 'Istirahat (dtk)' : 'Istirahat (m)',
                      ),
                    ),
                  ),
                ],
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: TextStyle(color: c.palette.error, fontSize: 12)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final r = int.tryParse(repeats.text.trim()) ?? 0;
              final wv = double.tryParse(work.text.trim()) ?? 0;
              final rv = double.tryParse(rest.text.trim()) ?? 0;
              final wu = int.tryParse(warmup.text.trim()) ?? 0;
              if (name.text.trim().isEmpty || r < 1 || r > 30 || wv <= 0 || rv < 0 || wu < 0) {
                setDialog(() => error = 'Periksa angka pengulangan (1–30) dan durasi/jarak.');
                return;
              }
              final workout = IntervalWorkout.repeats(
                name: name.text.trim(),
                sport: sport,
                repeats: r,
                measure: measure,
                workValue: wv,
                recoveryValue: rv,
                warmupSeconds: wu * 60,
                cooldownSeconds: wu > 0 ? 180 : 0,
              );
              final added = await context.read<IntervalsController>().add(workout);
              if (c.mounted) Navigator.pop(c, added);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  name.dispose();
  repeats.dispose();
  work.dispose();
  rest.dispose();
  warmup.dispose();
  return saved;
}
