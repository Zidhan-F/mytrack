import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/metrics.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/common.dart';
import '../history/activity_detail_page.dart';

/// Adds an activity without GPS (treadmill, forgotten recording, …).
class ManualEntryPage extends StatefulWidget {
  const ManualEntryPage({super.key});

  @override
  State<ManualEntryPage> createState() => _ManualEntryPageState();
}

class _ManualEntryPageState extends State<ManualEntryPage> {
  Sport _sport = Sport.run;
  late DateTime _start = DateTime.now().subtract(const Duration(hours: 1));
  final _title = TextEditingController();
  final _notes = TextEditingController();
  final _distance = TextEditingController();
  final _hours = TextEditingController(text: '0');
  final _minutes = TextEditingController(text: '30');
  final _seconds = TextEditingController(text: '0');
  final _elevation = TextEditingController();
  WorkoutType _type = WorkoutType.none;
  int? _rpe;
  ActivityMood? _mood;
  ActivityWeather? _weather;
  int? _gearId;
  bool _gearTouched = false;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _notes, _distance, _hours, _minutes, _seconds, _elevation]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, initialDate: _start, firstDate: DateTime(2000), lastDate: now);
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (!mounted) return;
    setState(() {
      _start = DateTime(date.year, date.month, date.day, time?.hour ?? _start.hour, time?.minute ?? _start.minute);
    });
  }

  Future<void> _save() async {
    final settings = context.read<SettingsController>().value;
    final unit = settings.unit;
    final h = int.tryParse(_hours.text.trim()) ?? -1;
    final m = int.tryParse(_minutes.text.trim()) ?? -1;
    final s = int.tryParse(_seconds.text.trim()) ?? -1;
    final distanceValue = _distance.text.trim().isEmpty ? 0.0 : parseDecimal(_distance.text);
    final elevation = _elevation.text.trim().isEmpty ? null : parseDecimal(_elevation.text);
    final seconds = h * 3600 + m * 60 + s;
    String? error;
    if (h < 0 || m < 0 || m > 59 || s < 0 || s > 59 || seconds <= 0) {
      error = 'Isi durasi yang valid (menit dan detik 0–59).';
    } else if (distanceValue == null || distanceValue < 0 || distanceValue > 1000) {
      error = 'Jarak tidak valid.';
    } else if (distanceValue * unit.meters / seconds > _sport.maxPlausibleSpeed) {
      error = 'Kecepatan rata-rata terlalu tinggi untuk ${_sport.label.toLowerCase()}. Periksa jarak dan durasi.';
    } else if (elevation != null && (elevation < 0 || elevation > 10000)) {
      error = 'Elevasi tidak valid.';
    } else if (_start.isAfter(DateTime.now())) {
      error = 'Waktu mulai tidak boleh di masa depan.';
    }
    setState(() => _error = error);
    if (error != null) return;

    final meters = distanceValue! * unit.meters;
    final gear = context.read<GearController>();
    final activities = context.read<ActivitiesController>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      final id = await activities.addManual(
        Activity(
          sport: _sport,
          title: _title.text.trim().isEmpty ? defaultTitle(_sport.label, _start) : _title.text.trim(),
          notes: _notes.text.trim(),
          startedAt: _start,
          endedAt: _start.add(Duration(seconds: seconds)),
          activeSeconds: seconds,
          distanceMeters: meters,
          elevationGainMeters: elevation,
          caloriesKcal: estimateCalories(
            sport: _sport,
            distanceMeters: meters,
            activeSeconds: seconds,
            weightKg: settings.weightKg,
          ),
          workoutType: _type,
          perceivedExertion: _rpe,
          mood: _mood,
          weather: _weather,
          gearId: _gearTouched ? _gearId : gear.defaultFor(_sport)?.id,
          manual: true,
        ),
      );
      if (!mounted) return;
      showMessage(context, 'Aktivitas manual disimpan.');
      await navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => ActivityDetailPage(activityId: id)));
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, 'Gagal menyimpan: $e');
      }
    }
  }

  Widget _numberField(TextEditingController c, String suffix) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      decoration: InputDecoration(suffixText: suffix),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unit = context.watch<SettingsController>().value.unit;
    final gear = context.watch<GearController>();
    final gearValue = _gearTouched ? _gearId : gear.defaultFor(_sport)?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Aktivitas manual')),
      body: ListView(
        padding: pagePadding,
        children: [
          const Eyebrow('Jenis olahraga'),
          const SizedBox(height: 10),
          PillChips<Sport>(
            options: Sport.values,
            selected: _sport,
            label: (s) => s.label,
            onSelected: (s) => setState(() {
              _sport = s;
              if (!(gear.byId(_gearId)?.kind.sports.contains(s) ?? true)) _gearId = null;
            }),
          ),
          const FieldLabel('Judul'),
          TextField(
            controller: _title,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: defaultTitle(_sport.label, _start), counterText: ''),
          ),
          const FieldLabel('Tanggal & waktu mulai'),
          SettingsGroup(
            children: [
              SettingsTile(
                title: DateFormat('EEEE, d MMMM y · HH:mm', appLocale).format(_start),
                trailing: Icon(Icons.edit_calendar_outlined, color: p.muted),
                onTap: _pickDate,
              ),
            ],
          ),
          const FieldLabel('Durasi'),
          Row(
            children: [
              _numberField(_hours, 'j'),
              const SizedBox(width: 10),
              _numberField(_minutes, 'm'),
              const SizedBox(width: 10),
              _numberField(_seconds, 'd'),
            ],
          ),
          const FieldLabel('Jarak & elevasi'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _distance,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Jarak', suffixText: unit.symbol),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _elevation,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Elevasi (opsional)', suffixText: 'm'),
                ),
              ),
            ],
          ),
          const FieldLabel('Jenis latihan'),
          WorkoutTypeChips(value: _type, onChanged: (t) => setState(() => _type = t)),
          const FieldLabel('Tingkat usaha'),
          ExertionField(value: _rpe, onChanged: (v) => setState(() => _rpe = v)),
          const FieldLabel('Perasaan (opsional)'),
          MoodChips(value: _mood, onChanged: (v) => setState(() => _mood = v)),
          const FieldLabel('Cuaca (opsional)'),
          WeatherChips(value: _weather, onChanged: (v) => setState(() => _weather = v)),
          const FieldLabel('Perlengkapan'),
          GearDropdown(
            sport: _sport,
            value: gearValue,
            onChanged: (id) => setState(() {
              _gearTouched = true;
              _gearId = id;
            }),
          ),
          const FieldLabel('Catatan'),
          TextField(
            controller: _notes,
            maxLines: 3,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Bagaimana aktivitasmu?'),
          ),
          if (_error != null) ...[const SizedBox(height: 4), Text(_error!, style: TextStyle(color: p.error))],
          const SizedBox(height: 12),
          PrimaryButton(label: 'Simpan aktivitas', loading: _saving, onPressed: _save),
          const Footnote(
            'Aktivitas manual tidak memiliki rute GPS, jadi tidak dihitung untuk segmen dan upaya terbaik.',
          ),
        ],
      ),
    );
  }
}
