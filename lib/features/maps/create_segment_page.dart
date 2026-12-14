import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../domain/models/activity.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/route_tools.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import 'segment_detail_page.dart';

/// Picks part of an activity route to become a segment.
class CreateSegmentPage extends StatefulWidget {
  const CreateSegmentPage({super.key, required this.activity});
  final Activity activity;

  @override
  State<CreateSegmentPage> createState() => _CreateSegmentPageState();
}

class _CreateSegmentPageState extends State<CreateSegmentPage> {
  late final points = widget.activity.points;
  late final cumulative = cumulativeDistances(points);
  late RangeValues _range = RangeValues(0, (points.length - 1).toDouble());
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  (int, int) get _indices => (_range.start.round(), _range.end.round());

  Future<void> _save() async {
    final (start, end) = _indices;
    final name = _name.text.trim();
    if (name.isEmpty) {
      showMessage(context, 'Beri nama segmen.');
      return;
    }
    final controller = context.read<SegmentsController>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      final id = await controller.create(widget.activity, startIndex: start, endIndex: end, name: name);
      if (!mounted) return;
      showMessage(context, 'Segmen dibuat dan dicocokkan dengan riwayatmu.');
      await navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => SegmentDetailPage(segmentId: id)));
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, 'Gagal membuat segmen: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;
    final (start, end) = _indices;
    final distance = cumulative[end] - cumulative[start];
    final seconds = points[end].elapsedSeconds - points[start].elapsedSeconds;
    final sameSegment = points[start].segment == points[end].segment;
    final climb = climbOf(points.sublist(start, end + 1));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Buat segmen'),
        actions: const [
          TutorialHelpButton(topic: TutorialTopic.createSegment),
          SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          const FeatureTutorialBanner(topic: TutorialTopic.createSegment, compact: true),
          RouteMap(
            points: points,
            revision: widget.activity.id ?? 0,
            style: settings.mapStyle,
            height: 260,
            highlight: (start, end),
            interactive: false,
          ),
          const SizedBox(height: 10),
          RangeSlider(
            values: _range,
            max: (points.length - 1).toDouble(),
            divisions: points.length - 1,
            onChanged: (v) => setState(() => _range = v),
          ),
          SectionCard(
            child: MetricGrid(
              tiles: [
                MetricTile(label: 'Jarak segmen', value: formatDistance(distance, unit), unit: unit.symbol),
                MetricTile(label: 'Waktumu', value: formatDuration(seconds)),
                MetricTile(
                  label: 'Kemiringan',
                  value: climb.grade == null ? placeholder : climb.grade!.toStringAsFixed(1),
                  unit: '%',
                ),
                MetricTile(label: 'Elevasi naik', value: formatOptional(climb.gain), unit: 'm'),
              ],
            ),
          ),
          if (distance < 100)
            const Footnote('Segmen minimal 100 m.')
          else if (!sameSegment)
            const Footnote('Bagian ini melewati jeda; segmen tetap dibuat, tetapi waktu aktivitas ini tidak dihitung.'),
          const FieldLabel('Nama segmen'),
          TextField(
            controller: _name,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Tanjakan taman', counterText: ''),
          ),
          const SizedBox(height: 12),
          PrimaryButton(label: 'Buat segmen', loading: _saving, onPressed: distance < 100 ? null : _save),
          const Footnote(
            'Geser titik awal dan akhir untuk memilih bagian rute (garis kuning). Segmen dicocokkan dengan semua '
            'aktivitas dengan olahraga yang sama, termasuk yang akan datang.',
          ),
        ],
      ),
    );
  }
}
