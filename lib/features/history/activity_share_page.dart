import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/local_storage.dart';
import '../../core/share_summary.dart';
import '../../core/theme.dart';
import '../../data/repositories/activity_repository.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/metrics.dart';
import '../../domain/services/route_tools.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/activity_share_card.dart';
import '../../widgets/common.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';

typedef ShareImageCallback = Future<void> Function({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
  String? subject,
  String? text,
});

typedef ShareTextCallback = Future<void> Function({required String text, String? subject});

typedef SaveGalleryCallback = Future<String> Function({
  required String fileName,
  required Uint8List bytes,
  String mimeType,
});

/// Interactive share studio: customize and export a track & pace PNG card
/// (dark card, dark map, photo overlay, or transparent sticker) or plain text.
class ActivitySharePage extends StatefulWidget {
  const ActivitySharePage({
    super.key,
    required this.activity,
    this.photos = const [],
    this.achievementsCount = 0,
    this.onShareImage = FileTransfer.shareBytes,
    this.onShareText = FileTransfer.sharePlainText,
    this.onSaveToGallery = LocalDeviceStorage.saveImageToGallery,
  });

  final Activity activity;
  final List<ActivityPhoto> photos;
  final int achievementsCount;
  final ShareImageCallback onShareImage;
  final ShareTextCallback onShareText;
  final SaveGalleryCallback onSaveToGallery;

  @override
  State<ActivitySharePage> createState() => _ActivitySharePageState();
}

class _ActivitySharePageState extends State<ActivitySharePage> {
  final GlobalKey _cardKey = GlobalKey();

  late List<ActivityPhoto> _photos = List.of(widget.photos);
  late ShareCardStyle _style = widget.photos.isNotEmpty ? ShareCardStyle.photo : ShareCardStyle.dark;
  ShareCardAspect _aspect = ShareCardAspect.feed;
  ShareAccent _accent = ShareAccent.lime;
  int _photoIndex = 0;
  bool _showRoute = true;
  bool _showSplits = false;
  bool _colorByPace = false;
  bool _privacyTrim = false;
  bool _privacyInitialized = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_privacyInitialized) return;
    _privacyInitialized = true;
    final privacy = context.read<SettingsController>().value.privacyMeters;
    if (privacy > 0 && trimEnds(widget.activity.points, privacy.toDouble()).length > 1) {
      _privacyTrim = true;
    }
  }

  List<TrackPoint> _effectiveRoutePoints(int privacyMeters) {
    final pts = widget.activity.points;
    if (!_privacyTrim || privacyMeters <= 0) return pts;
    final trimmed = trimEnds(pts, privacyMeters.toDouble());
    return trimmed.length > 1 ? trimmed : pts;
  }

  String? get _selectedPhotoPath => _photos.isEmpty ? null : _photos[_photoIndex.clamp(0, _photos.length - 1)].path;

  Future<void> _addBackgroundPhoto() async {
    final id = widget.activity.id;
    if (id == null) return;
    final camera = await askPhotoSource(context);
    if (camera == null || !mounted) return;
    try {
      final activities = context.read<ActivitiesController>();
      final added = await activities.addPhotos(id, camera: camera);
      if (added > 0 && mounted) {
        final refreshed = await activities.photos(id);
        if (!mounted) return;
        setState(() {
          _photos = refreshed;
          _photoIndex = _photos.length - 1;
          _style = ShareCardStyle.photo;
        });
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Foto tidak dapat ditambahkan: $e');
    }
  }

  Future<({Uint8List bytes, String fileName})?> _renderPng() async {
    final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      if (mounted) showMessage(context, 'Kartu belum siap dirender.');
      return null;
    }
    final image = await boundary.toImage(pixelRatio: 3);
    final ByteData? byteData;
    try {
      byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    } finally {
      image.dispose();
    }
    if (byteData == null) {
      if (mounted) showMessage(context, 'Gagal merender gambar.');
      return null;
    }
    final stamp = DateFormat('yyyyMMdd-HHmm').format(widget.activity.startedAt);
    final suffix = _style == ShareCardStyle.transparent ? 'sticker' : 'card';
    final fileName = 'mytrack-$stamp-${FileTransfer.slug(widget.activity.title)}-$suffix.png';
    return (bytes: byteData.buffer.asUint8List(), fileName: fileName);
  }

  Future<void> _shareImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final rendered = await _renderPng();
      if (rendered == null || !mounted) return;
      final unit = context.read<SettingsController>().value.unit;
      await widget.onShareImage(
        fileName: rendered.fileName,
        bytes: rendered.bytes,
        mimeType: 'image/png',
        subject: widget.activity.title,
        text: formatActivityShareCaption(widget.activity, unit),
      );
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal membagikan gambar: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveToGallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final rendered = await _renderPng();
      if (rendered == null || !mounted) return;
      final dest = await widget.onSaveToGallery(fileName: rendered.fileName, bytes: rendered.bytes);
      if (mounted) showMessage(context, 'Disimpan ke Galeri ($dest).');
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal menyimpan ke galeri: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareText() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final unit = context.read<SettingsController>().value.unit;
      await widget.onShareText(
        text: formatActivityShareText(widget.activity, unit, includeSplits: true),
        subject: widget.activity.title,
      );
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal membagikan ringkasan: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settings = context.watch<SettingsController>().value;
    final hasRawRoute = widget.activity.points.length > 1;
    final canPrivacyTrim =
        hasRawRoute &&
        settings.privacyMeters > 0 &&
        trimEnds(widget.activity.points, settings.privacyMeters.toDouble()).length > 1;
    final routePoints = _effectiveRoutePoints(settings.privacyMeters);
    final hasSplits =
        widget.activity.points.length > 1 &&
        computeSplits(widget.activity.points, unitMeters: settings.unit.meters).isNotEmpty;

    final cardWidget = ActivityShareCard(
      activity: widget.activity,
      routePoints: routePoints,
      unit: settings.unit,
      style: _style,
      aspect: _aspect,
      mapStyle: settings.mapStyle,
      photoPath: _selectedPhotoPath,
      showRoute: _showRoute,
      showSplits: _showSplits,
      colorByPace: _colorByPace,
      accent: _accent,
      athleteName: settings.displayName.trim().isEmpty ? null : settings.profileName,
      achievementsCount: widget.achievementsCount,
    );

    final availableStyles = [
      for (final s in ShareCardStyle.values)
        if (s != ShareCardStyle.map || hasRawRoute) s,
    ];
    final toggles = <Widget>[
      if (hasRawRoute && _style != ShareCardStyle.map)
        SettingsTile(
          title: 'Tampilkan garis rute',
          subtitle: 'Jejak lintasan GPS pada kartu',
          trailing: Switch(value: _showRoute, onChanged: (v) => setState(() => _showRoute = v)),
          onTap: () => setState(() => _showRoute = !_showRoute),
        ),
      if (hasRawRoute && (_showRoute || _style == ShareCardStyle.map))
        SettingsTile(
          title: 'Warna rute sesuai pace',
          subtitle: 'Gradasi cepat (lime) hingga lambat (merah)',
          trailing: Switch(value: _colorByPace, onChanged: (v) => setState(() => _colorByPace = v)),
          onTap: () => setState(() => _colorByPace = !_colorByPace),
        ),
      if (canPrivacyTrim && (_showRoute || _style == ShareCardStyle.map))
        SettingsTile(
          title: 'Sembunyikan awal & akhir',
          subtitle: 'Potong ${settings.privacyMeters} m ujung rute demi privasi',
          trailing: Switch(value: _privacyTrim, onChanged: (v) => setState(() => _privacyTrim = v)),
          onTap: () => setState(() => _privacyTrim = !_privacyTrim),
        ),
      if (hasSplits)
        SettingsTile(
          title: 'Tampilkan split per ${settings.unit.symbol}',
          subtitle: 'Ringkasan pace tiap ${settings.unit.label.toLowerCase()} pada kartu',
          trailing: Switch(value: _showSplits, onChanged: (v) => setState(() => _showSplits = v)),
          onTap: () => setState(() => _showSplits = !_showSplits),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bagikan aktivitas'),
        centerTitle: false,
        actions: const [
          TutorialHelpButton(topic: TutorialTopic.shareStudio),
          SizedBox(width: 4),
        ],
      ),
      body: SingleChildScrollView(
        padding: pagePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FeatureTutorialBanner(topic: TutorialTopic.shareStudio, compact: true),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: _aspect == ShareCardAspect.story ? 260 : 340),
                child: _style == ShareCardStyle.transparent
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: CustomPaint(
                          painter: _CheckerboardPainter(lightColor: p.checkerLight, darkColor: p.checkerDark),
                          child: RepaintBoundary(key: _cardKey, child: cardWidget),
                        ),
                      )
                    : RepaintBoundary(key: _cardKey, child: cardWidget),
              ),
            ),
            if (_style == ShareCardStyle.transparent)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'PNG latar transparan, cocok ditempel ke IG Story atau WhatsApp Status.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 18),
            const Eyebrow('Gaya kartu'),
            const SizedBox(height: 8),
            PillChips<ShareCardStyle>(
              options: availableStyles,
              selected: _style,
              label: (s) => s.label,
              onSelected: (s) => setState(() => _style = s),
            ),
            if (_style == ShareCardStyle.photo) ...[
              const SizedBox(height: 12),
              _PhotoPickerStrip(
                photos: _photos,
                selectedIndex: _photoIndex,
                onSelect: (i) => setState(() => _photoIndex = i),
                onAdd: widget.activity.id != null ? _addBackgroundPhoto : null,
              ),
            ],
            const SizedBox(height: 16),
            const Eyebrow('Warna aksen'),
            const SizedBox(height: 8),
            PillChips<ShareAccent>(
              options: ShareAccent.values,
              selected: _accent,
              label: (a) => a.label,
              onSelected: (a) => setState(() => _accent = a),
            ),
            const SizedBox(height: 16),
            const Eyebrow('Rasio'),
            const SizedBox(height: 8),
            PillChips<ShareCardAspect>(
              options: ShareCardAspect.values,
              selected: _aspect,
              label: (a) => '${a.label} · ${a == ShareCardAspect.feed ? 'Feed / WA' : 'Story'}',
              onSelected: (a) => setState(() => _aspect = a),
            ),
            if (toggles.isNotEmpty) ...[const SizedBox(height: 16), SettingsGroup(children: toggles)],
            const SizedBox(height: 18),
            PrimaryButton(
              label: _style == ShareCardStyle.transparent ? 'Bagikan stiker' : 'Bagikan gambar',
              icon: Icons.share_rounded,
              loading: _busy,
              onPressed: _shareImage,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _saveToGallery,
                      icon: const Icon(Icons.save_alt_rounded, size: 18),
                      label: const Text('Simpan galeri'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _shareText,
                      icon: const Icon(Icons.notes_rounded, size: 18),
                      label: const Text('Bagikan teks'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _PhotoPickerStrip extends StatelessWidget {
  const _PhotoPickerStrip({required this.photos, required this.selectedIndex, required this.onSelect, this.onAdd});

  final List<ActivityPhoto> photos;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (photos.isEmpty) {
      return SectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.photo_library_outlined, color: p.muted, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Belum ada foto untuk aktivitas ini.', style: TextStyle(color: p.muted, fontSize: 13)),
            ),
            if (onAdd != null) TextButton(onPressed: onAdd, child: const Text('Pilih foto')),
          ],
        ),
      );
    }
    return SizedBox(
      height: 64,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < photos.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => onSelect(i),
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: i == selectedIndex ? p.accent : p.border,
                      width: i == selectedIndex ? 2.5 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(photos[i].path),
                      fit: BoxFit.cover,
                      cacheWidth: 160,
                      errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: p.muted),
                    ),
                  ),
                ),
              ),
            ),
          if (onAdd != null)
            InkWell(
              onTap: onAdd,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.inputBorder),
                ),
                child: Icon(Icons.add_photo_alternate_outlined, color: p.accent),
              ),
            ),
        ],
      ),
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter({required this.lightColor, required this.darkColor});

  final Color lightColor;
  final Color darkColor;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 14.0;
    final light = Paint()..color = lightColor;
    final dark = Paint()..color = darkColor;
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final even = ((x ~/ cell) + (y ~/ cell)).isEven;
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), even ? light : dark);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter old) => old.lightColor != lightColor || old.darkColor != darkColor;
}
