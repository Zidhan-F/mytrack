import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/library_controllers.dart';
import '../core/theme.dart';
import '../domain/models/activity.dart';
import '../domain/models/sport.dart';
import 'common.dart';

/// Workout type selector (Umum, Lomba, Jarak jauh, Latihan intensif).
class WorkoutTypeChips extends StatelessWidget {
  const WorkoutTypeChips({super.key, required this.value, required this.onChanged});
  final WorkoutType value;
  final ValueChanged<WorkoutType> onChanged;

  @override
  Widget build(BuildContext context) => PillChips<WorkoutType>(
    options: WorkoutType.values,
    selected: value,
    label: (w) => w.label,
    onSelected: onChanged,
  );
}

/// Optional personal feeling selector (Segar, Normal, Lelah).
class MoodChips extends StatelessWidget {
  const MoodChips({super.key, required this.value, required this.onChanged});
  final ActivityMood? value;
  final ValueChanged<ActivityMood?> onChanged;

  @override
  Widget build(BuildContext context) => PillChips<ActivityMood?>(
    options: const [null, ...ActivityMood.values],
    selected: value,
    label: (m) => m == null ? 'Lewati' : m.label,
    onSelected: onChanged,
  );
}

/// Optional weather condition selector (Cerah, Mendung, Hujan, Panas).
class WeatherChips extends StatelessWidget {
  const WeatherChips({super.key, required this.value, required this.onChanged});
  final ActivityWeather? value;
  final ValueChanged<ActivityWeather?> onChanged;

  @override
  Widget build(BuildContext context) => PillChips<ActivityWeather?>(
    options: const [null, ...ActivityWeather.values],
    selected: value,
    label: (w) => w == null ? 'Lewati' : w.label,
    onSelected: onChanged,
  );
}

/// Perceived exertion (RPE 1–10). Optional: `null` until the athlete rates
/// it, in which case training load is estimated.
class ExertionField extends StatelessWidget {
  const ExertionField({super.key, required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                v == null ? 'Belum dinilai' : '$v/10 · ${exertionLabel(v)}',
                style: TextStyle(color: v == null ? p.muted : p.text, fontWeight: FontWeight.w700),
              ),
            ),
            if (v != null)
              TextButton(
                onPressed: () => onChanged(null),
                style: TextButton.styleFrom(foregroundColor: p.muted),
                child: const Text('Hapus'),
              ),
          ],
        ),
        Slider(
          value: (v ?? 5).toDouble(),
          min: 1,
          max: 10,
          divisions: 9,
          label: v == null ? null : '$v',
          activeColor: v == null ? p.muted : p.chartAccent,
          onChanged: (x) => onChanged(x.round()),
        ),
        Row(
          children: [
            Text('Mudah', style: TextStyle(color: p.muted, fontSize: 11)),
            const Spacer(),
            Text('Maksimal', style: TextStyle(color: p.muted, fontSize: 11)),
          ],
        ),
      ],
    );
  }
}

/// Shoes or bike used, filtered to gear that fits [sport].
class GearDropdown extends StatelessWidget {
  const GearDropdown({super.key, required this.sport, required this.value, required this.onChanged});
  final Sport sport;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final options = context.watch<GearController>().forSport(sport);
    if (options.isEmpty) {
      return Text(
        'Belum ada perlengkapan untuk olahraga ini. Tambahkan di Kamu → Perlengkapan.',
        style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
      );
    }
    final selected = options.any((g) => g.id == value) ? value : null;
    return DropdownButtonFormField<int?>(
      initialValue: selected,
      isExpanded: true,
      dropdownColor: p.isDark ? p.surfaceHigh : p.surface,
      items: [
        const DropdownMenuItem<int?>(child: Text('Tanpa perlengkapan')),
        for (final g in options)
          DropdownMenuItem<int?>(
            value: g.id,
            child: Text(g.subtitle.isEmpty ? g.name : '${g.name} · ${g.subtitle}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// Horizontal strip of photo thumbnails with an add button.
class PhotoStrip extends StatelessWidget {
  const PhotoStrip({super.key, required this.paths, required this.onAdd, this.onRemove, this.onOpen});
  final List<String> paths;
  final VoidCallback onAdd;
  final ValueChanged<int>? onRemove;
  final ValueChanged<int>? onOpen;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 84,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: paths.length + 1,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, i) {
        final p = context.palette;
        if (i == paths.length) {
          return InkWell(
            onTap: onAdd,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 84,
              decoration: BoxDecoration(
                color: p.isDark ? null : p.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.inputBorder, width: 1.5),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo_outlined, color: p.accent),
                  const SizedBox(height: 4),
                  const Text('Foto', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          );
        }
        return Stack(
          children: [
            GestureDetector(
              onTap: onOpen == null ? null : () => onOpen!(i),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(paths[i]),
                  width: 84,
                  height: 84,
                  fit: BoxFit.cover,
                  cacheWidth: 250,
                  errorBuilder: (_, _, _) => Container(
                    width: 84,
                    height: 84,
                    color: p.surfaceHigh,
                    child: Icon(Icons.broken_image_outlined, color: p.muted),
                  ),
                ),
              ),
            ),
            if (onRemove != null)
              Positioned(
                right: 2,
                top: 2,
                child: InkWell(
                  onTap: () => onRemove!(i),
                  child: Container(
                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    padding: const EdgeInsets.all(3),
                    child: const Icon(Icons.close_rounded, size: 16, color: Colors.white, semanticLabel: 'Hapus foto'),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Asks whether to take a photo or choose from the gallery.
Future<bool?> askPhotoSource(BuildContext context) => showModalBottomSheet<bool>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Ambil foto'),
          onTap: () => Navigator.pop(c, true),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Pilih dari galeri'),
          onTap: () => Navigator.pop(c, false),
        ),
        const SizedBox(height: 8),
      ],
    ),
  ),
);

/// Bold field label used on forms.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
  );
}
