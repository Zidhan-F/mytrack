# Arsitektur MY TRACK

Dokumen ini menjelaskan bentuk sistem dan alasan di balik keputusan utamanya, termasuk kompromi yang
diambil. Tujuannya agar perubahan berikutnya dibuat dengan sadar, bukan karena kebetulan.

## Gambaran lapisan

```
┌───────────────────────────── features/ (UI) ─────────────────────────────┐
│ home · record · history · stats · settings        widgets/ (komponen)    │
└───────────────▲───────────────────────────────▲──────────────────────────┘
                │ context.watch / read           │
┌───────────────┴──────────── app/ ─────────────┴──────────────────────────┐
│ SettingsController · ActivitiesController · ShellController              │
│ TrackerController (features/tracking) ── LocationService (geolocator)    │
└───────────────▲──────────────────────────────────────────────────────────┘
                │
┌───────────────┴──────────── data/ ───────────────────────────────────────┐
│ ActivityRepository · SettingsRepository · GpxCodec · BackupCodec         │
│ AppDatabase (sqflite, skema v2 + migrasi)                                │
└───────────────▲──────────────────────────────────────────────────────────┘
                │
┌───────────────┴──────────── domain/ (Dart murni) ────────────────────────┐
│ models: Activity · TrackPoint · Sport · AppSettings                      │
│ services: geo (haversine, segmen) · metrics · stats                      │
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

Tabel `activities` (ringkasan + metrik terhitung) dan `track_points` (FK `ON DELETE CASCADE`, indeks pada
`activity_id`).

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

Setiap tab memiliki `Navigator` sendiri di dalam `IndexedStack`. Pindah tab mempertahankan posisi gulir dan
halaman detail; tombol back menutup halaman di tab aktif dulu, lalu kembali ke Home, baru keluar aplikasi.
Ini lebih ringan daripada menambah paket router untuk aplikasi tanpa deep link.

## Strategi pengujian

| Lapisan | Alat | Contoh yang dikunci |
| --- | --- | --- |
| Domain | `flutter_test` | haversine, split dengan jeda, best effort, elevasi vs noise, kalori, statistik periode |
| Data | sqflite ffi in-memory | CRUD, cascade, migrasi v1→v2, codec GPX/backup, data rusak dilewati |
| Tracker | fake GPS + fake clock | filter akurasi/jitter/lonjakan, jeda tanpa garis lurus, auto-pause, pemulihan, izin tanpa dialog |
| Widget | app utuh + DB nyata | navigasi semua layar, rekam → jeda → simpan, izin ditolak permanen |
| Visual | golden render | 13 layar dengan font asli, tanpa overflow |

## Pekerjaan lanjutan yang disarankan

1. **Uji lapangan** untuk mengkalibrasi `TrackerConfig` (lihat `docs/QA.md`).
2. **iOS:** validasi background location dan kecualikan file database dari iCloud backup
   (`NSURLIsExcludedFromBackupKey`) agar setara dengan perilaku privasi Android.
3. **Android 13+:** minta izin notifikasi agar notifikasi foreground service terlihat di laci notifikasi
   (rekaman tetap berjalan tanpa izin ini, hanya notifikasinya tersembunyi).
4. **Smoothing lanjutan** (Kalman filter) bila uji lapangan menunjukkan jitter di area gedung tinggi.
