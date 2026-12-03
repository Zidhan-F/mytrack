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
