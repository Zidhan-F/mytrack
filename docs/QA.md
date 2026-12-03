# QA MY TRACK

## 1. Cakupan otomatis (berjalan di CI)

| Acceptance criteria (PRODUCT_SPEC) | Bukti otomatis |
| --- | --- |
| Izin ditolak / GPS mati: pesan jelas, tidak ada sesi palsu | `tracker_controller_test`: *permission denied does not create a session*; `app_flow_test`: *denied permission explains how to fix it* |
| Izin tidak diminta tanpa aksi pengguna | `tracker_controller_test`: *automatic GPS checks never show the permission dialog* |
| Jeda: waktu dan jarak tidak bertambah; resume tidak menjembatani perpindahan | `tracker_controller_test`: *pause freezes time and distance, resume never bridges the gap*; `metrics_test`: *distance is never bridged across segments*, *pause time is excluded* |
| Titik tidak akurat dan lonjakan ditolak | `tracker_controller_test`: *records distance and active time, filtering bad fixes* |
| Putus GPS: tampilkan gap, jangan mengarang koordinat | `tracker_controller_test`: *a long GPS gap starts a new segment instead of inventing a path*, *GPS lost status after silence* |
| Simpan: sesi dan rute dapat dibuka setelah restart | `activity_repository_test` (round trip SQLite), `app_flow_test`: *records, pauses and saves an activity* |
| Crash / force close tidak menghilangkan sesi | `tracker_controller_test`: *recovers an unfinished session after the app is killed*; `activity_repository_test`: *session lifecycle* |
| Data lama MVP tidak hilang | `activity_repository_test`: *migrates the v1 MVP workouts table*; `codecs_test`: *imports the v1 MVP export format* |
| Ekspor GPX / backup JSON benar, data rusak tidak menggagalkan impor | `codecs_test`: *round trip…*, *skips invalid entries…*, *writes one trkseg per segment…* |
| Jeda otomatis saat diam | `tracker_controller_test`: *auto-pause stops the clock when standing still and resumes on movement* |
| Statistik, target, rekor dari data tersimpan | `stats_test`, `app_flow_test` |
| Elevasi/kalori hanya bila data mendukung, dilabeli estimasi | `metrics_test` (null tanpa altitude/berat), label "(est.)" diperiksa di `app_flow_test` |
| UI tidak overflow di layar 390 × 844 | `app_flow_test` (`takeException`), render visual `test_screenshots` |

## 2. Checklist manual (perangkat nyata)

Hal-hal berikut bergantung pada hardware GPS, OS, dan layanan Google sehingga **tidak bisa** dibuktikan
oleh test otomatis.

- [ ] GitHub Actions: dependencies, test, analyzer, APK build berhasil.
- [ ] Instal APK Android, app icon/splash sesuai brand, tidak crash.
- [ ] GPS mati dan izin ditolak/permanen: pesan jelas, aplikasi tidak crash. Setelah mengizinkan di
      Pengaturan sistem lalu kembali, status GPS diperbarui otomatis.
- [ ] Mulai aktivitas luar ruangan; titik dan rute muncul pada Google Maps setelah key valid.
- [ ] Bandingkan rute 1–2 km dengan referensi independen; catat perbedaan jarak dan waktu.
- [ ] Pause, pindah lokasi, resume; tidak ada jarak garis lurus di antara segmen.
- [ ] Jeda otomatis aktif: berhenti di lampu merah ±20 detik; waktu aktif berhenti dan lanjut sendiri.
- [ ] Kunci layar 10–20 menit; verifikasi foreground notification dan titik setelah membuka layar. Ulangi
      dengan penghemat baterai.
- [ ] Tutup paksa aplikasi saat merekam, buka lagi: sesi dipulihkan dalam keadaan dijeda.
- [ ] Stop, simpan judul dan catatan, restart aplikasi; data tetap ada.
- [ ] Filter riwayat dan detail peta; statistik, target, rekor berasal dari data tersimpan.
- [ ] Export GPX/JSON; buka GPX di aplikasi lain (mis. Google Earth); impor JSON ke instalasi baru.
- [ ] Hapus aktivitas tunggal dan seluruh riwayat; verifikasi setelah restart.
- [ ] Build tanpa key tidak berpura-pura menampilkan Google Maps.
- [ ] Periksa pembatasan API key, SHA-1 dan package, tidak ada key dalam Git.
- [ ] Uji Android versi yang digunakan pengguna; iOS adalah fase validasi terpisah.

## 3. Catatan kalibrasi lapangan

Isi setelah uji luar ruangan untuk menyetel `TrackerConfig`:

| Tanggal | Perangkat | Olahraga | Jarak referensi | Jarak MY TRACK | Selisih | Catatan (gedung, pepohonan, cuaca) |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | | | |
