import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'tutorial_catalog.dart';

class _OnboardingSlideData {
  const _OnboardingSlideData({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
    required this.highlights,
    this.useBrandLogo = false,
  });

  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;
  final List<({IconData icon, String title, String detail})> highlights;
  final bool useBrandLogo;
}

const _slides = <_OnboardingSlideData>[
  _OnboardingSlideData(
    eyebrow: 'Selamat datang',
    title: 'Lacak olahraga secara pribadi di HP-mu',
    description:
        'MY TRACK merekam lari, sepeda, jalan, dan mendaki dengan tampilan ala atlet, '
        'tetap 100% lokal di perangkat tanpa akun dan tanpa server.',
    icon: Icons.directions_run_rounded,
    useBrandLogo: true,
    highlights: [
      (
        icon: Icons.shield_outlined,
        title: 'Privasi penuh di perangkat',
        detail: 'Semua rute, foto, dan catatan tersimpan di SQLite HP tanpa unggahan otomatis.',
      ),
      (
        icon: Icons.map_outlined,
        title: 'Peta gratis + cache offline',
        detail: 'Peta Esri Street, Topo & Satelit siap pakai tanpa API key dan otomatis disimpan agar bisa dilihat saat offline.',
      ),
      (
        icon: Icons.palette_outlined,
        title: 'Tema Gelap & Terang',
        detail: 'Sesuaikan tema, satuan km/mil, berat badan, dan privasi ujung rute di Pengaturan.',
      ),
    ],
  ),
  _OnboardingSlideData(
    eyebrow: 'Tab Rekam',
    title: 'Kokpit GPS layar penuh siap lari',
    description: 'Pilih olahraga, pasang rute atau target latihan, lalu tekan tombol bulat MULAI untuk mulai merekam.',
    icon: Icons.radio_button_checked_rounded,
    highlights: [
      (
        icon: Icons.speed_rounded,
        title: 'Virtual Pacer & Interval',
        detail: 'Kejar target pace dengan selisih waktu real-time atau ikuti jadwal interval terstruktur bersuara.',
      ),
      (
        icon: Icons.swap_horiz_rounded,
        title: 'Toggle Metrik dan Peta penuh',
        detail: 'Beralih cepat antara angka besar dan peta live, plus tombol Lap manual kapan saja.',
      ),
      (
        icon: Icons.lock_outline_rounded,
        title: 'Pocket Lock & hitung mundur 3-2-1',
        detail: 'Kunci layar sentuh agar rekaman tidak terhenti di saku; tahan tombol untuk membuka kunci.',
      ),
    ],
  ),
  _OnboardingSlideData(
    eyebrow: 'Tab Peta',
    title: 'Rute, Segmen pribadi & Heatmap',
    description: 'Simpan jalur favoritmu, bandingkan waktu tiap kali melintas, dan lihat jejak seluruh aktivitasmu.',
    icon: Icons.route_rounded,
    highlights: [
      (
        icon: Icons.file_upload_outlined,
        title: 'Ikuti rute & impor GPX',
        detail: 'Impor rute lomba GPX atau simpan dari aktivitas lalu ikuti panduannya saat merekam.',
      ),
      (
        icon: Icons.timeline_rounded,
        title: 'Segmen & papan peringkat pribadi',
        detail: 'Potong tanjakan atau putaran taman favorit dari detail aktivitas untuk membandingkan waktumu sendiri.',
      ),
      (
        icon: Icons.layers_rounded,
        title: 'Heatmap pribadi',
        detail: 'Tumpuk semua jejak GPS dalam satu peta interaktif untuk melihat area latihan paling sering.',
      ),
    ],
  ),
  _OnboardingSlideData(
    eyebrow: 'Analisis & Tab Kamu',
    title: 'Bedah performa & progres 12 minggu',
    description: 'Setiap sesi dilengkapi analisis lengkap untuk membantu latihanmu makin terukur.',
    icon: Icons.analytics_outlined,
    highlights: [
      (
        icon: Icons.gradient_rounded,
        title: 'Warna pace, Split & Zona Z1-Z5',
        detail: 'Lihat gradasi cepat-lambat di rute, split per km, dan distribusi waktu di 5 zona intensitas.',
      ),
      (
        icon: Icons.show_chart_rounded,
        title: 'Tren 12 minggu & Usaha Relatif',
        detail: 'Pindah grafik Jarak, Waktu, atau Elevasi, pantau Usaha Relatif mingguan, dan Kebugaran.',
      ),
      (
        icon: Icons.ice_skating_outlined,
        title: 'Log latihan, Rekor & Perlengkapan',
        detail: 'Kalender gelembung, rekor 400 m sampai marathon, serta pengingat batas jarak sepatu dan sepeda.',
      ),
    ],
  ),
  _OnboardingSlideData(
    eyebrow: 'Bagikan & Backup',
    title: 'Kartu share siap Story & data aman',
    description: 'Bagikan pencapaianmu dengan gaya yang rapi dan simpan cadangan lokal kapan saja.',
    icon: Icons.share_rounded,
    highlights: [
      (
        icon: Icons.style_outlined,
        title: 'Kartu Gelap, Peta, Foto & Stiker Transparan',
        detail: 'Simpan langsung ke Galeri (Pictures/MY TRACK) atau kirim ke IG Story dan WhatsApp.',
      ),
      (
        icon: Icons.save_alt_rounded,
        title: 'Backup JSON & CSV lokal',
        detail: 'Cadangkan seluruh riwayat atau tabel Excel ke folder Downloads/MY TRACK di HP.',
      ),
    ],
  ),
];

/// First-time interactive welcome tour with Skip on every slide and optional
/// quick setup on the final slide. Also reusable for replay from Settings.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.isReplay = false});

  final bool isReplay;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _controller = PageController();
  late final TextEditingController _name = TextEditingController(
    text: context.read<SettingsController>().value.displayName,
  );
  int _page = 0;
  bool _showFeatureTips = true;
  bool _finishing = false;

  bool get _isLast => _page == _slides.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _skip() async {
    if (_finishing) return;
    _finishing = true;
    final settings = context.read<SettingsController>();
    if (!widget.isReplay) {
      await settings.completeOnboarding();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    final settings = context.read<SettingsController>();
    final trimmed = _name.text.trim();
    if (trimmed != settings.value.displayName) {
      await settings.setDisplayName(trimmed);
    }
    if (!_showFeatureTips) {
      await settings.markAllTutorialsSeen(TutorialTopic.allIds);
    } else if (widget.isReplay) {
      await settings.resetAllTutorials();
    }
    if (!widget.isReplay) {
      await settings.completeOnboarding();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    _controller.nextPage(duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
  }

  void _back() {
    if (_page <= 0) return;
    _controller.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panduan awal · ${_page + 1}/${_slides.length}',
                          style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        ProgressBar((_page + 1) / _slides.length, color: p.brandLime),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _skip,
                    style: TextButton.styleFrom(foregroundColor: p.muted),
                    child: const Text('Lewati'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => _OnboardingSlideView(
                  slide: _slides[i],
                  isFinal: i == _slides.length - 1,
                  nameController: _name,
                  showFeatureTips: _showFeatureTips,
                  onToggleFeatureTips: (v) => setState(() => _showFeatureTips = v),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.symmetric(horizontal: 3.5),
                          width: i == _page ? 22 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _page ? p.brandLime : p.surfaceHigh,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (_page > 0) ...[
                        Expanded(
                          child: SecondaryButton(label: 'Kembali', onPressed: _back),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: PrimaryButton(
                          label: _isLast ? (widget.isReplay ? 'Selesai' : 'Mulai gunakan') : 'Lanjut',
                          icon: _isLast ? Icons.check_rounded : Icons.arrow_forward_rounded,
                          onPressed: _next,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingSlideView extends StatelessWidget {
  const _OnboardingSlideView({
    required this.slide,
    required this.isFinal,
    required this.nameController,
    required this.showFeatureTips,
    required this.onToggleFeatureTips,
  });

  final _OnboardingSlideData slide;
  final bool isFinal;
  final TextEditingController nameController;
  final bool showFeatureTips;
  final ValueChanged<bool> onToggleFeatureTips;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 68,
            height: 68,
            padding: slide.useBrandLogo ? const EdgeInsets.all(12) : EdgeInsets.zero,
            decoration: BoxDecoration(
              color: slide.useBrandLogo ? AppColors.brandDark : p.limeTint,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.border),
            ),
            child: slide.useBrandLogo
                ? Image.asset('assets/images/symbol.png', fit: BoxFit.contain)
                : Icon(slide.icon, size: 32, color: p.accent),
          ),
          const SizedBox(height: 18),
          Eyebrow(slide.eyebrow, color: p.accent),
          const SizedBox(height: 6),
          Text(
            slide.title,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, height: 1.15, letterSpacing: -0.4),
          ),
          const SizedBox(height: 10),
          Text(slide.description, style: TextStyle(color: p.muted, fontSize: 14, height: 1.45)),
          const SizedBox(height: 20),
          for (var i = 0; i < slide.highlights.length; i++) ...[
            SectionCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBox(slide.highlights[i].icon, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slide.highlights[i].title,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          slide.highlights[i].detail,
                          style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.38),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (i < slide.highlights.length - 1) const SizedBox(height: 10),
          ],
          if (isFinal) ...[
            const SizedBox(height: 16),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pengaturan cepat (opsional)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameController,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama profil',
                      hintText: 'Contoh: Zidhan',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Panduan singkat per menu',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Tampilkan tips saat pertama kali membuka tiap fitur',
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Switch(value: showFeatureTips, onChanged: onToggleFeatureTips),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
