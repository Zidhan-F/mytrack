# Arsitektur MY TRACK

Dokumen ini menjelaskan bentuk sistem dan alasan di balik keputusan utamanya, termasuk kompromi yang
diambil. Tujuannya agar perubahan berikutnya dibuat dengan sadar, bukan karena kebetulan.

## Gambaran lapisan

```
┌───────────────────────────── features/ (UI) ─────────────────────────────┐
│ home · maps · record · challenges · you · history · settings             │
│ widgets/ (kartu feed, peta, grafik, field aktivitas)                     │
└───────────────▲───────────────────────────────▲──────────────────────────┘
                │ context.watch / read           │
┌───────────────┴──────────── app/ ─────────────┴──────────────────────────┐
│ SettingsController · ActivitiesController · ShellController              │
│ GearController · RoutesController · SegmentsController · GoalsController │
│ SegmentIndexer · BackupService                                           │
│ TrackerController (features/tracking) ── LocationService · VoiceCoach    │
└───────────────▲──────────────────────────────────────────────────────────┘
                │
┌───────────────┴──────────── data/ ───────────────────────────────────────┐
│ ActivityRepository · Gear/Route/Segment/PlanRepository · Settings        │
│ GpxCodec · BackupCodec (v3) · AppDatabase (sqflite, skema v3 + migrasi)  │
└───────────────▲──────────────────────────────────────────────────────────┘
                │
┌───────────────┴──────────── domain/ (Dart murni) ────────────────────────┐
│ models: Activity · TrackPoint · Sport · Gear · SavedRoute · Segment ·    │
│         Goal · AppSettings                                               │
│ services: geo · metrics · best_efforts · route_tools (segmen, simplify,  │
│           kemiripan rute) · training (usaha relatif, kebugaran, streak)  │
│           · progress · challenges · analysis (grafik) · audio_cues       │
└──────────────────────────────────────────────────────────────────────────┘
```

Aturan dependensi: panah hanya ke bawah. `domain/` tidak mengimpor Flutter sehingga seluruh perhitungan
dapat diuji cepat sebagai unit test biasa.

## Keputusan utama

### 1. State management: Provider + ChangeNotifier

| Pro | Kontra |
| --- | --- |
| Bawaan ekosistem, kurva belajar rendah, boilerplate minim | Tidak ada pemisahan event/state yang dipaksakan seperti BLoC |
| Mudah di-inject ulang di test (`AppDependencies`) | Rebuild bisa melebar bila `watch` dipakai sembarangan |
| Cukup untuk satu pengguna, satu perangkat, tanpa sinkronisasi | Untuk fitur realtime kompleks (sinkronisasi cloud) Riverpod/BLoC lebih rapi |

**Mitigasi:** `context.select` dipakai untuk bagian yang sering berubah (mis. `RecordPage` hanya rebuild saat
`phase` berubah), dan semua dependensi I/O di-inject sehingga tidak ada singleton global.

### 2. Penyimpanan: SQLite ternormalisasi (sqflite)

Tabel inti `activities` (ringkasan + metrik terhitung) dan `track_points` (FK `ON DELETE CASCADE`, indeks pada
`activity_id`). Skema v3 menambahkan `best_efforts`, `gear`, `routes`, `segments`, `segment_efforts`, `photos`,
`goals`, dan `challenge_joins`, serta kolom aktivitas baru (jenis latihan, RPE, perlengkapan, kecepatan maks,
`summary_polyline`). Migrasi v1→v2→v3 dijalankan bertahap dan diuji.

| Pro | Kontra |
| --- | --- |
| Checkpoint inkremental: hanya titik baru yang ditulis, bukan seluruh JSON aktivitas | Lebih banyak kode dibanding menyimpan satu blob JSON |
| Daftar riwayat dan statistik tidak perlu memuat ribuan titik | Migrasi skema harus ditulis dan diuji manual |
| Hapus aktivitas otomatis menghapus rutenya (cascade) | |

**Alternatif yang ditolak:** Hive/Isar (NoSQL) — cepat, tetapi query agregat dan relasi rute lebih canggung;
SharedPreferences + JSON (pendekatan MVP awal) — menulis ulang seluruh data di tiap checkpoint dan rawan
rusak saat crash. Migrasi v1→v2 mengonversi tabel `workouts` lama sehingga data MVP tidak hilang.

### 3. Tracking engine sebagai state machine murni

`idle → recording ⇄ paused → review → saved/discarded`. `TrackerController` menerima `LocationService`,
repository, dan `clock` lewat konstruktor.

| Pro | Kontra |
| --- | --- |
| Seluruh logika (filter, segmen, auto-pause, pemulihan) diuji tanpa GPS atau perangkat | Ambang filter adalah heuristik, bukan model statistik seperti Kalman filter |
| Waktu dapat dimajukan secara deterministik di test | Ambang awal belum dikalibrasi lewat uji lapangan |

Ambang (`TrackerConfig`): akurasi ≤ 30 m, gerak minimum 3 m, batas kecepatan per olahraga
(12,5 / 7 / 33 m/s), celah GPS > 30 s → segmen baru, 5 lonjakan beruntun → segmen baru (GPS benar-benar
pindah, bukan noise), auto-pause setelah 10 s diam. Semuanya terpusat agar mudah disetel setelah uji lapangan.

**Prinsip penting:** jarak tidak pernah dijembatani antarsegmen. Perpindahan saat jeda atau saat GPS hilang
tidak dihitung sebagai garis lurus — sesuai acceptance criteria "jangan mengarang koordinat".

### 4. Ketahanan crash: checkpoint + pemulihan

Sesi dibuat di database saat MULAI (`status = in_progress`). Titik ditulis tiap 10 titik atau 15 detik melalui
antrean tulis berurutan (tidak ada tulis paralel yang saling menimpa). Saat aplikasi dibuka lagi, sesi
`in_progress` dipulihkan dalam keadaan **dijeda**, dan pengguna memilih lanjut, selesai, atau buang.

| Pro | Kontra |
| --- | --- |
| Paling banyak ~15 detik data hilang bila OS mematikan aplikasi | Penulisan disk berkala (dampak baterai kecil) |
| Pengguna tetap memegang kendali setelah pemulihan | Waktu saat aplikasi mati tidak dihitung sebagai waktu aktif (disengaja) |

### 5. Izin lokasi: diminta saat aksi, bukan saat membuka layar

Pemeriksaan otomatis (membuka tab Record, kembali dari Pengaturan sistem) memakai `checkAccess()` yang tidak
pernah memunculkan dialog. Dialog izin hanya muncul saat pengguna menekan **MULAI** atau **Periksa GPS**.
Ini sesuai pedoman Android/iOS dan menghindari penolakan izin karena dialog muncul tanpa konteks.

### 6. Google Maps opsional dengan fallback yang jujur

Key disuntikkan saat build (manifest placeholder / xcconfig) dan dideteksi saat runtime melalui platform
channel `mytrack/config`. Tanpa key, aplikasi menggambar rute dengan `CustomPainter` dan menuliskan
"Google Maps belum dikonfigurasi".

| Pro | Kontra |
| --- | --- |
| Build dan test tidak bergantung pada secret | Dua jalur render peta yang harus dijaga |
| Tidak pernah menampilkan peta kosong/abu-abu yang menipu | Pratinjau tidak punya basemap jalan |
| Key tidak pernah berada di Git | |

### 7. Metrik dan estimasi

- **Jarak:** haversine (R = 6.371.008,8 m), dijumlah per segmen.
- **Split & best effort:** interpolasi linear pada waktu aktif, sehingga jeda tidak memengaruhi split.
  Best effort 1/5/10 km memakai two-pointer O(n).
- **Elevasi (est.):** moving average 5 titik + histeresis 3 m untuk meredam noise altimeter GPS.
- **Kalori (est.):** persamaan ACSM untuk lari/jalan, pita MET untuk sepeda; butuh berat badan, dihitung ulang
  saat berat diubah.

Elevasi dan kalori selalu diberi label "(est.)" dan disertai catatan bahwa itu bukan pengukuran medis.

### 8. Navigasi: Navigator per tab

Lima tab: **Beranda · Peta · Rekam · Tantangan · Kamu**. Setiap tab memiliki `Navigator` sendiri di dalam
`IndexedStack`. Pindah tab mempertahankan posisi gulir dan
halaman detail; tombol back menutup halaman di tab aktif dulu, lalu kembali ke Home, baru keluar aplikasi.
Ini lebih ringan daripada menambah paket router untuk aplikasi tanpa deep link.

## Modul ala Strava (100% lokal)

Fitur dan alur mengikuti aplikasi pelacak olahraga populer, tetapi tanpa akun, server, atau fitur sosial.
Identitas visual tetap MY TRACK (Electric Lime), tidak meniru merek lain.

### 9. Metrik turunan disimpan, bukan dihitung ulang di setiap layar

Upaya terbaik, kecepatan maks, elevasi, dan `summary_polyline` dihitung sekali saat aktivitas disimpan lalu
disimpan di SQLite. Kolom `derived_v` (versi saat ini 4) menandai baris lama; `backfillDerived()` menghitung
ulang hanya baris yang usang saat aplikasi dibuka.

| Pro | Kontra |
| --- | --- |
| Feed, leaderboard, dan heatmap tidak perlu memuat ribuan titik GPS | Data turunan bisa usang bila algoritma berubah tanpa menaikkan versi |
| Pencapaian "saat itu" cukup dibandingkan dengan baris sebelumnya | Sedikit tambahan ukuran database |

`summary_polyline` adalah rute yang disederhanakan Douglas–Peucker (15 m, toleransi digandakan hingga
≤ 400 titik, 5 desimal) dan dipakai untuk peta mini feed, heatmap, dan prefilter segmen.

### 10. Segmen: pencocokan geometris di perangkat

Segmen dibuat dari potongan aktivitas. `matchSegment` mencari lintasan searah yang dimulai dekat titik awal
(≤ 25 m), menempuh 80–150 % panjang segmen tanpa jeda/celah GPS, dan melewati semua checkpoint di sepanjang
segmen. `SegmentIndexer` mencocokkan segmen baru ke seluruh riwayat (dengan prefilter bounding box dan olahraga)
dan setiap aktivitas baru ke semua segmen.

| Pro | Kontra |
| --- | --- |
| Tidak butuh server atau peta jalan; deterministik dan teruji | Papan peringkat hanya berisi upaya sendiri (sesuai cakupan "tanpa sosial") |
| Prefilter membuat pengindeksan riwayat tetap ringan | GPS yang sangat melenceng (> 25–35 m) bisa membuat satu lintasan tidak terhitung |

### 11. Usaha relatif dan kebugaran tanpa sensor detak jantung

Usaha relatif memakai **session-RPE** (Foster dkk. 2001): RPE × menit aktif. Bila pengguna tidak menilai,
RPE diperkirakan dari jenis latihan dan kecepatan dibanding median 90 hari olahraga yang sama (ditandai `*`).
Kebugaran & kesegaran memakai model impuls–respons Banister (rata-rata eksponensial 42 dan 7 hari).

| Pro | Kontra |
| --- | --- |
| Bekerja di semua ponsel, tanpa perangkat tambahan | Kurang presisi dibanding model berbasis detak jantung/daya |
| Bisa dibandingkan antarolahraga | Estimasi RPE bergantung pada riwayat kecepatan yang cukup |

### 12. Tantangan dan target dibuat di perangkat

Tantangan bulanan dihasilkan deterministik dari bulan berjalan (jarak total, satu aktivitas panjang, elevasi,
waktu total, jumlah hari aktif); progres dihitung dari aktivitas lokal. Target mendukung periode minggu/bulan/tahun dan metrik
jarak/waktu/elevasi/jumlah. Target mingguan v1 dimigrasikan sekali menjadi `Goal`.

### 13. Foto, suara, dan impor

- **Foto:** `image_picker`, disalin ke `<documents>/photos` agar tidak hilang bila galeri dibersihkan; dihapus
  bersama aktivitasnya. Antarmuka `PhotoStore` membuatnya dapat dipalsukan di test.
- **Suara:** `flutter_tts` di balik antarmuka `VoiceCoach`; `AudioCuePlanner` (domain murni) menentukan kapan
  dan apa yang diucapkan.
- **GPX:** impor sebagai aktivitas (dengan deduplikasi olahraga+waktu mulai+jarak) atau rute; ekspor memangkas 0/200/500/1000 m
  awal dan akhir sesuai pengaturan privasi.
- **Backup v3:** seluruh pustaka (aktivitas, perlengkapan dengan pemetaan id, rute, segmen, target, tantangan
  yang diikuti); segmen diindeks ulang setelah impor.

### 14. Controller pustaka: lazy, reaktif, teruji

`GearController` dan `SegmentsController` mendengarkan `ActivitiesController`, jadi jarak perlengkapan dan
papan peringkat segmen ikut diperbarui saat aktivitas ditambah, diedit, atau dihapus. Controller dibuat secara
lazy oleh Provider ketika layar pertama kali membutuhkannya.

| Pro | Kontra |
| --- | --- |
| Startup tetap cepat; tidak ada query untuk modul yang belum dibuka | Layar yang pertama kali dibuka bisa tampil kosong sesaat sebelum data termuat |
| Satu sumber kebenaran per modul | Ketergantungan antar-controller harus dijaga searah (aktivitas → pustaka) |

## Strategi pengujian

| Lapisan | Alat | Contoh yang dikunci |
| --- | --- | --- |
| Domain | `flutter_test` | haversine, split dengan jeda, upaya terbaik & pencapaian, pencocokan segmen, progres ikuti rute, usaha relatif, kebugaran, streak, target, tantangan, petunjuk suara |
| Data | sqflite ffi in-memory | CRUD, cascade, migrasi v1→v2→v3, backfill, codec GPX/backup v3, pustaka (gear, rute, segmen, target) |
| Tracker | fake GPS + fake clock + fake TTS | filter akurasi/jitter/lonjakan, jeda tanpa garis lurus, auto-pause, pemulihan, izin tanpa dialog, petunjuk suara per km dan mode bisu |
| Widget | app utuh + DB nyata + foto palsu | feed, profil & halaman analisis, peta/segmen/tantangan, rekam dengan RPE, aktivitas manual, izin ditolak |
| Visual | golden render | 20 layar dengan font asli, tanpa overflow |

## Pekerjaan lanjutan yang disarankan

1. **Uji lapangan** untuk mengkalibrasi `TrackerConfig` (lihat `docs/QA.md`).
2. **iOS:** validasi background location dan kecualikan file database dari iCloud backup
   (`NSURLIsExcludedFromBackupKey`) agar setara dengan perilaku privasi Android.
3. **Android 13+:** minta izin notifikasi agar notifikasi foreground service terlihat di laci notifikasi
   (rekaman tetap berjalan tanpa izin ini, hanya notifikasinya tersembunyi).
4. **Smoothing lanjutan** (Kalman filter) bila uji lapangan menunjukkan jitter di area gedung tinggi.
5. **Sensor:** detak jantung via Bluetooth LE (Heart Rate Profile) agar usaha relatif bisa berbasis HR.
6. **Heatmap skala besar:** bila riwayat sangat banyak (> 2.000 aktivitas), render heatmap ke gambar
   ber-cache alih-alih menggambar ulang semua polyline.
