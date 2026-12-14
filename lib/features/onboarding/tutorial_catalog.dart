import 'package:material_ui/material_ui.dart';

/// One actionable step inside a feature tutorial.
class TutorialStepItem {
  const TutorialStepItem({required this.icon, required this.title, required this.description});

  final IconData icon;
  final String title;
  final String description;
}

/// Complete tutorial metadata for a menu or feature that benefits from guidance.
class TutorialGuide {
  const TutorialGuide({
    required this.topic,
    required this.icon,
    required this.title,
    required this.shortTitle,
    required this.summary,
    required this.steps,
    required this.tip,
  });

  final TutorialTopic topic;
  final IconData icon;
  final String title;
  final String shortTitle;
  final String summary;
  final List<TutorialStepItem> steps;
  final String tip;
}

/// Menus and features that provide a first-time contextual guide and on-demand help.
enum TutorialTopic {
  home,
  recordSetup,
  recordLive,
  maps,
  activityDetail,
  shareStudio,
  challenges,
  you,
  createSegment,
  privacyBackup;

  static List<String> get allIds => [for (final t in values) t.name];

  TutorialGuide get guide => _guides[this]!;
}

const Map<TutorialTopic, TutorialGuide> _guides = {
  TutorialTopic.home: TutorialGuide(
    topic: TutorialTopic.home,
    icon: Icons.home_rounded,
    title: 'Beranda & Ringkasan Mingguan',
    shortTitle: 'Beranda',
    summary: 'Pantau target minggu ini, strip 7 hari aktif, dan akses cepat tiap aktivitasmu.',
    steps: [
      TutorialStepItem(
        icon: Icons.calendar_today_rounded,
        title: 'Strip 7 hari & streak mingguan',
        description:
            'Lingkaran centang menandai hari aktifmu minggu ini. Ketuk target mingguan untuk mengatur target baru.',
      ),
      TutorialStepItem(
        icon: Icons.add_circle_outline_rounded,
        title: 'Tambah manual atau impor GPX',
        description:
            'Gunakan ikon + di pojok kanan atas untuk mencatat olahraga tanpa GPS atau mengimpor file rute GPX.',
      ),
      TutorialStepItem(
        icon: Icons.share_outlined,
        title: 'Aksi cepat di setiap kartu',
        description: 'Ketuk Bagikan untuk langsung membuat kartu track & pace, Analisis untuk detail lengkap, atau Ubah untuk mengedit.',
      ),
    ],
    tip: 'Tarik layar ke bawah kapan saja untuk menyegarkan daftar aktivitas dari database lokal.',
  ),
  TutorialTopic.recordSetup: TutorialGuide(
    topic: TutorialTopic.recordSetup,
    icon: Icons.radio_button_checked_rounded,
    title: 'Kokpit Rekam GPS',
    shortTitle: 'Rekam',
    summary: 'Atur olahraga, rute panduan, Virtual Pacer, atau latihan interval sebelum menekan MULAI.',
    steps: [
      TutorialStepItem(
        icon: Icons.gps_fixed_rounded,
        title: 'Status GPS & gaya peta',
        description: 'Ketuk pil GPS di kiri atas untuk memeriksa sinyal. Tombol kanan atas mengganti gaya peta (Normal, Satelit, Terrain, Hybrid) dan petunjuk suara.',
      ),
      TutorialStepItem(
        icon: Icons.tune_rounded,
        title: 'Rute, Target pace & Interval',
        description: 'Pilih rute tersimpan untuk diikuti, pasang Target pace (Virtual Pacer) agar tahu selisih waktumu, atau pilih latihan Interval terstruktur.',
      ),
      TutorialStepItem(
        icon: Icons.play_circle_filled_rounded,
        title: 'Tombol bulat MULAI & hitung mundur',
        description: 'Tekan MULAI untuk memulai rekaman dengan hitung mundur 3 detik (bisa diatur di Pengaturan).',
      ),
    ],
    tip: 'Tunggu pil GPS berstatus siap di area terbuka agar garis rute dan pace awal lebih akurat.',
  ),
  TutorialTopic.recordLive: TutorialGuide(
    topic: TutorialTopic.recordLive,
    icon: Icons.speed_rounded,
    title: 'Kontrol Saat Merekam',
    shortTitle: 'Merekam',
    summary: 'Ganti tampilan Metrik dan Peta penuh, catat Lap manual, atau kunci layar saat disimpan di saku.',
    steps: [
      TutorialStepItem(
        icon: Icons.map_outlined,
        title: 'Toggle Metrik dan Peta penuh',
        description: 'Ketuk tombol Peta di dock bawah atau pojok kanan atas untuk beralih antara angka metrik besar dan peta layar penuh.',
      ),
      TutorialStepItem(
        icon: Icons.flag_outlined,
        title: 'Catat Lap manual',
        description: 'Tekan Lap kapan saja untuk menandai putaran atau segmen latihan; ringkasan lap terbaru muncul langsung di atas metrik.',
      ),
      TutorialStepItem(
        icon: Icons.lock_outline_rounded,
        title: 'Kunci layar sentuh (Pocket Lock)',
        description: 'Ketuk ikon gembok di bilah atas agar layar tidak terhenti tak sengaja di saku. Tahan tombol buka kunci untuk membukanya kembali.',
      ),
      TutorialStepItem(
        icon: Icons.pause_circle_outline_rounded,
        title: 'Jeda lalu Selesai',
        description: 'Tekan Jeda untuk berhenti sejenak. Saat dijeda, pilih Lanjutkan untuk meneruskan atau Selesai untuk meninjau dan menyimpan.',
      ),
    ],
    tip: 'Jika layar dikunci, perekaman tetap berjalan di latar belakang melalui notifikasi MY TRACK.',
  ),
  TutorialTopic.maps: TutorialGuide(
    topic: TutorialTopic.maps,
    icon: Icons.map_rounded,
    title: 'Peta: Rute, Segmen & Heatmap',
    shortTitle: 'Peta',
    summary: 'Simpan rute favorit, bandingkan waktu di segmen yang sama, dan jelajahi Heatmap pribadimu.',
    steps: [
      TutorialStepItem(
        icon: Icons.route_rounded,
        title: 'Tab Rute & impor GPX',
        description: 'Ketuk ikon unggah di kanan atas untuk mengimpor file GPX, atau simpan rute dari menu detail aktivitas untuk diikuti saat merekam.',
      ),
      TutorialStepItem(
        icon: Icons.timeline_rounded,
        title: 'Tab Segmen pribadi',
        description: 'Segmen adalah potongan jalur favoritmu (misalnya satu putaran taman). Setiap kali kamu melewatinya, catatan waktumu otomatis dibandingkan.',
      ),
      TutorialStepItem(
        icon: Icons.layers_rounded,
        title: 'Tab Heatmap pribadi',
        description: 'Menumpuk seluruh jejak GPS aktivitasmu di satu peta agar terlihat jalur mana yang paling sering kamu lalui.',
      ),
    ],
    tip: 'Tile peta yang pernah dibuka otomatis disimpan di cache HP sehingga tetap tampil saat offline.',
  ),
  TutorialTopic.activityDetail: TutorialGuide(
    topic: TutorialTopic.activityDetail,
    icon: Icons.analytics_outlined,
    title: 'Analisis Detail Aktivitas',
    shortTitle: 'Detail',
    summary: 'Bedah performa sesi lewat peta warna pace, split per kilometer, distribusi zona pace, dan segmen.',
    steps: [
      TutorialStepItem(
        icon: Icons.gradient_rounded,
        title: 'Peta Warna pace',
        description: 'Aktifkan chip Warna pace di bawah peta untuk melihat bagian rute yang paling lambat (koral) hingga tercepat (lime).',
      ),
      TutorialStepItem(
        icon: Icons.bar_chart_rounded,
        title: 'Split & Distribusi pace (Z1-Z5)',
        description: 'Split tercepat disorot warna aksen. Distribusi pace membagi waktu bergerakmu ke 5 zona intensitas dari Pemulihan sampai Cepat.',
      ),
      TutorialStepItem(
        icon: Icons.more_vert_rounded,
        title: 'Aksi cepat & menu opsi',
        description: 'Gunakan tombol cepat di bawah peta untuk Bagikan kartu, Tambah foto, Simpan rute, atau Ekspor GPX. Menu titik tiga menyediakan Buat segmen dan Ubah.',
      ),
    ],
    tip: 'Tambahkan tingkat usaha (RPE) saat menyimpan atau mengedit aktivitas agar Usaha Relatif makin akurat.',
  ),
  TutorialTopic.shareStudio: TutorialGuide(
    topic: TutorialTopic.shareStudio,
    icon: Icons.share_rounded,
    title: 'Studio Bagikan Track & Pace',
    shortTitle: 'Bagikan',
    summary: 'Buat kartu visual atau stiker transparan siap tempel ke IG Story, WhatsApp Status, atau Galeri HP.',
    steps: [
      TutorialStepItem(
        icon: Icons.style_outlined,
        title: 'Pilih gaya kartu & warna aksen',
        description: 'Coba Kartu Gelap, Peta, Foto latar, atau Transparan (PNG tanpa latar untuk ditempel di atas fotomu). Atur warna aksen dan rasio 4:5 atau 9:16.',
      ),
      TutorialStepItem(
        icon: Icons.visibility_off_outlined,
        title: 'Privasi ujung rute & warna pace',
        description: 'Aktifkan Sembunyikan awal & akhir agar lokasi rumah terpotong, lalu aktifkan Warna rute sesuai pace atau Split jika ingin detail lebih lengkap.',
      ),
      TutorialStepItem(
        icon: Icons.save_alt_rounded,
        title: 'Bagikan, Simpan galeri, atau Teks',
        description: 'Ketuk Bagikan gambar/stiker untuk mengirim langsung, Simpan galeri untuk menyimpan ke Pictures/MY TRACK, atau Bagikan teks untuk ringkasan pesan.',
      ),
    ],
    tip: 'Gaya Transparan dengan rasio 9:16 paling pas dipakai sebagai stiker di Instagram Story.',
  ),
  TutorialTopic.challenges: TutorialGuide(
    topic: TutorialTopic.challenges,
    icon: Icons.emoji_events_outlined,
    title: 'Tantangan Bulanan Lokal',
    shortTitle: 'Tantangan',
    summary: 'Ikuti target bulanan pribadi untuk menjaga konsistensi dan kumpulkan trofi di perangkatmu.',
    steps: [
      TutorialStepItem(
        icon: Icons.flag_rounded,
        title: 'Ikuti tantangan yang sesuai',
        description: 'Ketuk Ikuti pada tantangan jarak, elevasi, atau hari aktif yang ingin kamu kejar bulan ini.',
      ),
      TutorialStepItem(
        icon: Icons.sync_rounded,
        title: 'Progres dihitung otomatis',
        description:
            'Setiap aktivitas yang kamu rekam atau tambahkan pada bulan berjalan otomatis menambah progres tantangan.',
      ),
      TutorialStepItem(
        icon: Icons.military_tech_outlined,
        title: 'Lemari trofi pribadi',
        description: 'Tantangan yang tuntas langsung masuk ke Lemari trofi di bagian bawah halaman.',
      ),
    ],
    tip: 'Kamu bisa berhenti dari tantangan kapan saja tanpa menghapus riwayat aktivitasmu.',
  ),
  TutorialTopic.you: TutorialGuide(
    topic: TutorialTopic.you,
    icon: Icons.person_rounded,
    title: 'Tab Kamu: Progres & Perlengkapan',
    shortTitle: 'Kamu',
    summary: 'Pantau tren 12 minggu, Usaha Relatif mingguan, log kalender latihan, rekor, dan keausan sepatu/sepeda.',
    steps: [
      TutorialStepItem(
        icon: Icons.show_chart_rounded,
        title: 'Filter olahraga & metrik 12 minggu',
        description: 'Pilih jenis olahraga, lalu ganti metrik Jarak, Waktu, atau Elevasi untuk melihat tren 12 minggu terakhir beserta selisih dari minggu lalu.',
      ),
      TutorialStepItem(
        icon: Icons.local_fire_department_rounded,
        title: 'Usaha Relatif & Kebugaran',
        description: 'Kartu Usaha relatif minggu ini membandingkan beban latihanmu dengan rentang normal 3 minggu terakhir. Ketuk untuk membuka grafik Kebugaran & kesegaran.',
      ),
      TutorialStepItem(
        icon: Icons.ice_skating_outlined,
        title: 'Log latihan, Rekor & Perlengkapan',
        description: 'Buka Log latihan untuk kalender gelembung, Upaya terbaik untuk rekor 400 m sampai marathon, serta Perlengkapan untuk memantau batas jarak sepatu atau sepeda.',
      ),
    ],
    tip: 'Pindah ke tab Aktivitas di bagian atas halaman Kamu untuk mencari dan memfilter seluruh riwayatmu.',
  ),
  TutorialTopic.createSegment: TutorialGuide(
    topic: TutorialTopic.createSegment,
    icon: Icons.content_cut_rounded,
    title: 'Membuat Segmen Rute',
    shortTitle: 'Buat Segmen',
    summary: 'Potong bagian rute favoritmu untuk membuat papan peringkat waktu pribadimu sendiri.',
    steps: [
      TutorialStepItem(
        icon: Icons.linear_scale_rounded,
        title: 'Geser batas awal dan akhir',
        description:
            'Gunakan dua pegangan slider di bawah peta hingga garis sorotan menutup tepat di jalur yang kamu inginkan.',
      ),
      TutorialStepItem(
        icon: Icons.edit_outlined,
        title: 'Beri nama yang mudah diingat',
        description: 'Contoh: Tanjakan Kebun Raya atau Putaran GBK. Setelah disimpan, seluruh riwayat lama yang melewati jalur ini ikut dicocokkan otomatis.',
      ),
    ],
    tip: 'Pastikan titik awal dan akhir berada pada segmen GPS yang sama tanpa jeda terputus.',
  ),
  TutorialTopic.privacyBackup: TutorialGuide(
    topic: TutorialTopic.privacyBackup,
    icon: Icons.shield_outlined,
    title: 'Privasi, Backup Lokal & Cache Offline',
    shortTitle: 'Privasi & Data',
    summary: 'Semua data tersimpan hanya di HP. Amankan riwayat dengan backup lokal dan kelola cache peta.',
    steps: [
      TutorialStepItem(
        icon: Icons.save_alt_rounded,
        title: 'Simpan backup ke HP (JSON)',
        description: 'Menyimpan seluruh aktivitas, rute, segmen, target, dan perlengkapan ke folder Downloads/MY TRACK agar aman jika ganti HP.',
      ),
      TutorialStepItem(
        icon: Icons.table_chart_outlined,
        title: 'Ekspor ringkasan CSV & Impor',
        description: 'Ekspor CSV membuat tabel riwayat siap buka di Excel/Sheets. Gunakan Impor dari backup untuk memulihkan file JSON tanpa duplikat.',
      ),
      TutorialStepItem(
        icon: Icons.map_outlined,
        title: 'Cache peta offline',
        description: 'Tile peta disimpan lokal (maksimal 100 MB) untuk hemat kuota dan akses offline. Ketuk Hapus kapan saja jika ingin mengosongkan ruang.',
      ),
    ],
    tip: 'Buat backup lokal minimal sebulan sekali sebelum mengganti perangkat atau menghapus aplikasi.',
  ),
};
