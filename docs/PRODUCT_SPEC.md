# MY TRACK — Product specification (draft v1.0)

## Tujuan
Aplikasi olahraga pribadi dengan tracking GPS, Google Maps, riwayat dan statistik lokal. Nama dan Electric Lime telah dipilih; platform final belum dikonfirmasi. Tagline, struktur menu, font dan fitur rinci adalah usulan.

## MVP
- Home: ringkasan minggu, target, aktivitas terakhir, tombol mulai.
- Record: pilih lari, jalan kaki atau sepeda; izin lokasi; status GPS; peta dan rute live; start/pause/resume/stop; simpan atau buang.
- History: daftar aktivitas dan detail rute, durasi aktif, jarak, pace/speed, split dan elevasi jika data valid.
- Stats: total per minggu/bulan, tren dan PR.
- Settings: km, preferensi peta, berat badan opsional, privasi, penghapusan data.

## Arsitektur usulan
Flutter/Dart, google_maps_flutter, geolocator, SQLite, FL Chart. Tanpa login/server untuk MVP. Konfigurasi Google Cloud dan izin lokasi/background perlu implementasi dan pengujian per OS; cek kebijakan serta billing terkini. API key tidak disertakan. Restriksi key ke aplikasi.

## Model data
Activity(id, type, startedAt, endedAt, activeSeconds, distanceMeters, status).
TrackPoint(id, activityId, timestamp, latitude, longitude, accuracy, altitude?, segmentId).
Settings(unit, mapType, weightKg?).

## Logika
State: idle -> recording -> paused -> recording -> finished -> saved/discarded. Pisahkan segmen saat resume. Persist checkpoint. Jarak akumulasi antarkoordinat valid per segmen (geodesik). Tolak titik tidak akurat dan lonjakan yang tidak masuk akal; ambang ditentukan saat uji lapangan. Pace = activeSeconds / 60 / distanceKm; speed = distanceKm / activeHours. Hindari pembagian nol. Elevasi/kalori hanya bila input mendukung dan labeli sebagai estimasi.

## Acceptance criteria
- Izin ditolak/GPS mati: tampilkan pesan jelas dan tidak menghasilkan sesi palsu.
- Jeda: waktu aktif dan jarak tidak bertambah; resume tidak menjembatani perpindahan saat jeda.
- Simpan: sesi dan rute dapat dibuka setelah restart.
- Layar terkunci/background: rekaman berlanjut bila izin dan OS mendukung; uji pada HP nyata.
- Putus GPS: tampilkan gap, jangan mengarang koordinat.
- Privasi: tidak ada upload rute pada MVP; pengguna dapat hapus data.
- UI: kontras teks, tombol mudah disentuh, atribusi Maps tidak tertutup.

## Tahap pengembangan
1. Scaffold Flutter, tema, navigasi dan database.
2. Google Maps dan permission flow.
3. GPS tracker dan session state machine.
4. Riwayat, detail dan statistik.
5. Pengujian lapangan, optimasi baterai, konfigurasi launcher/splash, build.

## Di luar MVP
Sinkronisasi cloud, sosial, segmen kompetitif, smartwatch, ekspor GPX, publikasi store. Belum ada APK atau integrasi aktual dalam paket branding ini.

---

## v2.0 — Modul ala Strava, sepenuhnya lokal (diimplementasikan)

Keputusan: fitur, konten, dan modul dibuat semirip mungkin dengan aplikasi pelacak olahraga populer,
**tanpa** akun, server, atau fitur sosial (feed teman, kudos, komentar, klub, leaderboard antarpengguna,
berbagi lokasi live). Identitas visual tetap MY TRACK (Electric Lime).

| Modul | Isi |
| --- | --- |
| Navigasi | Beranda · Peta · Rekam · Tantangan · Kamu |
| Beranda | Feed aktivitas sendiri, ringkasan & streak minggu ini, target mingguan, aktivitas manual, impor GPX |
| Rekam | Pilih olahraga (lari, jalan, hiking, sepeda) dan rute, petunjuk suara, pace saat ini, panduan rute; simpan dengan judul, catatan, foto, jenis latihan, RPE, perlengkapan |
| Detail aktivitas | Peta, foto, metrik, usaha relatif, pencapaian, grafik pace & elevasi, split, upaya terbaik, segmen, aktivitas serupa, ubah, buat segmen, simpan rute, ekspor GPX |
| Peta | Rute tersimpan, segmen + papan peringkat pribadi, heatmap pribadi |
| Tantangan | Tantangan bulanan lokal, lemari trofi |
| Kamu | Profil, progres 12 minggu, statistik (4 minggu, tahun ini, sepanjang waktu), log latihan, kebugaran & kesegaran, upaya terbaik, target, perlengkapan, rekap tahunan, daftar aktivitas |
| Pengaturan | Satuan, peta, berat, jeda otomatis, petunjuk suara, nama profil, penyembunyian awal/akhir rute, backup/restore, hapus data |

Di luar cakupan v2: sinkronisasi cloud, fitur sosial, sensor Bluetooth (detak jantung, daya), smartwatch,
rute dari peta jalan (route builder), publikasi store.
