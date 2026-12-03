# MY TRACK

**Own your journey.** Pelacak olahraga GPS pribadi untuk lari, jalan kaki, dan bersepeda. Data tersimpan
di perangkat (SQLite): tanpa akun, tanpa server, tanpa unggahan otomatis.

<table>
  <tr>
    <td><img src="docs/screenshots/01_home.png" width="160" alt="Beranda: feed dan ringkasan minggu"></td>
    <td><img src="docs/screenshots/03_recording.png" width="160" alt="Sedang merekam"></td>
    <td><img src="docs/screenshots/07_detail_analysis.png" width="160" alt="Analisis aktivitas"></td>
    <td><img src="docs/screenshots/16_segments.png" width="160" alt="Segmen"></td>
    <td><img src="docs/screenshots/09_fitness.png" width="160" alt="Kebugaran dan kesegaran"></td>
  </tr>
</table>

> Screenshot di atas di-render dari kode aplikasi ini (bukan mockup) dengan data contoh dan tanpa API key
> Google Maps, sehingga peta tampil sebagai pratinjau rute. Semua 20 layar ada di
> [`docs/screenshots/`](docs/screenshots); desain acuan ada di [`docs/design/`](docs/design).

## Navigasi

| Tab | Isi |
| --- | --- |
| **Beranda** | Feed aktivitasmu (kartu dengan peta mini, foto sampul, pencapaian), ringkasan minggu ini, streak, target mingguan, tambah aktivitas manual, impor GPX |
| **Peta** | Rute tersimpan (ikuti saat merekam), segmen dengan papan peringkat pribadi, heatmap pribadi per olahraga |
| **Rekam** | Pilih olahraga dan rute, petunjuk suara, peta live, pace saat ini, panduan rute; simpan dengan foto, jenis latihan, tingkat usaha, perlengkapan |
| **Tantangan** | Tantangan bulanan yang dibuat di perangkat, progres otomatis dari aktivitasmu, lemari trofi |
| **Kamu** | Profil, progres 12 minggu, statistik, log latihan, kebugaran & kesegaran, upaya terbaik, target, perlengkapan, rekap tahunan, daftar aktivitas |

## Fitur

| Area | Isi |
| --- | --- |
| **Rekam** | Lari / jalan kaki / hiking / sepeda, status GPS dan akurasi, mulai · jeda · lanjut · selesai, simpan atau buang |
| **Akurasi** | Filter akurasi > 30 m, abaikan gerak < 3 m (jitter), tolak lonjakan sesuai batas kecepatan per olahraga, segmen baru setelah jeda / GPS putus > 30 s (tidak ada garis lurus palsu) |
| **Petunjuk suara** | Text-to-speech tiap km/mil (jarak, waktu, pace atau kecepatan rata-rata) plus jeda/lanjut; bisa dibisukan dari layar rekam |
| **Ikuti rute** | Garis panduan putus-putus, sisa jarak, peringatan bila keluar jalur > 50 m |
| **Analisis** | Grafik pace/kecepatan dan elevasi, split per km/mi dengan elevasi, kecepatan maks, upaya terbaik 400 m–marathon (sepeda 5–100 km), pencapaian "rekor pribadi / tercepat ke-2 / ke-3" yang dihitung saat itu, aktivitas serupa |
| **Usaha relatif** | Session-RPE (RPE × menit aktif). RPE dari pengguna, atau diperkirakan dari jenis latihan dan kecepatan dibanding kebiasaan 90 hari |
| **Kebugaran & kesegaran** | Model Banister: kebugaran 42 hari, kelelahan 7 hari, bentuk = selisihnya |
| **Segmen** | Dibuat dari potongan aktivitas mana pun, dicocokkan otomatis ke seluruh riwayat dan setiap aktivitas baru, papan peringkat pribadi, podium, bintang |
| **Target & tantangan** | Target mingguan/bulanan/tahunan untuk jarak, waktu, elevasi atau jumlah aktivitas, per olahraga; tantangan bulanan; trofi |
| **Perlengkapan** | Sepatu & sepeda, jarak total, default per olahraga, pengingat ganti |
| **Aktivitas** | Judul, catatan, foto (kamera/galeri, disalin ke penyimpanan aplikasi), jenis latihan (umum, lomba, jarak jauh, latihan intensif), aktivitas manual tanpa GPS |
| **Data** | Impor GPX (sebagai aktivitas atau rute), ekspor GPX 1.1 dengan penyembunyian awal/akhir rute, backup/restore JSON v3 seluruh pustaka (dengan deduplikasi) |
| **Privasi** | Tidak ada akun, server, atau fitur sosial. Data hanya keluar lewat share sheet atas perintah pengguna; Android: `allowBackup=false` + aturan ekstraksi data mengecualikan semua file |

## Status

| Sudah diverifikasi otomatis | Perlu diuji di perangkat nyata |
| --- | --- |
| 84 test lulus (domain, database & migrasi v1→v3, codec, tracker, alur UI end-to-end) | Akurasi rute di luar ruangan vs referensi independen |
| `flutter analyze` bersih, `dart format` konsisten | Rekaman saat layar terkunci 10–20 menit, termasuk mode hemat baterai |
| 20 layar di-render dan diperiksa visual (tanpa overflow) | Google Maps dengan API key asli; suara TTS dan foto di perangkat |
| CI: analyze → test → APK debug (+ release bertanda tangan) | iOS (proyek disiapkan, belum divalidasi) |

Checklist lengkap ada di [`docs/QA.md`](docs/QA.md).

## Menjalankan

**Prasyarat:** Flutter **3.50.1** (Dart 3.14), Android SDK 36, JDK 17+ (CI memakai 21).

```bash
flutter pub get
flutter run            # perangkat Android tersambung / emulator
flutter test           # 84 test
flutter analyze
flutter build apk --release
```

Tanpa API key aplikasi tetap berjalan penuh; peta diganti pratinjau rute berlabel jujur
"Google Maps belum dikonfigurasi".

### Google Maps API key

Key **tidak pernah** di-commit. Semua file di bawah sudah di-`.gitignore`.

| Platform | Cara |
| --- | --- |
| Android (lokal) | Tambahkan `MAPS_API_KEY=...` ke `android/local.properties` |
| Android (CI) | Secret repositori `GOOGLE_MAPS_API_KEY` (dibaca sebagai env var oleh Gradle) |
| iOS | Salin `ios/Flutter/MapsKey.xcconfig.example` → `ios/Flutter/MapsKey.xcconfig`, isi `GOOGLE_MAPS_API_KEY=` |

Di Google Cloud Console: aktifkan *Maps SDK for Android/iOS*, lalu **batasi key** ke package
`com.zidhan.mytrack` + SHA-1 sertifikat (Android) dan bundle ID (iOS). Aplikasi mendeteksi keberadaan key saat
runtime lewat platform channel, jadi tidak ada flag build yang perlu diselaraskan.

### Release signing

```bash
keytool -genkey -v -keystore ~/mytrack-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias mytrack
cp android/key.properties.example android/key.properties   # lalu isi path & password
flutter build appbundle --release
```

Tanpa `key.properties`, build release memakai debug signing (cukup untuk uji pribadi, **tidak** untuk Play Store).

### CI (GitHub Actions)

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) berjalan di setiap push dan PR:

1. **verify** — format, analyze, test.
2. **android-debug** — `app-debug.apk` sebagai artifact (7 hari).
3. **android-release** — hanya untuk tag `v*` atau *Run workflow* dengan opsi `release`. Butuh secret
   `ANDROID_KEYSTORE_BASE64` (`base64 -w0 mytrack-release.jks`), `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Menghasilkan APK dan AAB.

### Screenshot

```bash
flutter test test_screenshots --update-goldens   # menulis ulang docs/screenshots/*.png
```

## Struktur

```
lib/
  app/            bootstrap, DI (Provider), shell 5 tab + navigator per tab, controller aplikasi,
                  pengindeks segmen, layanan backup
  core/           tema, format angka/tanggal (id_ID), deteksi Maps, berbagi/memilih file, foto
  domain/         model murni + layanan (geo, metrik, upaya terbaik, segmen, latihan, tantangan) — tanpa Flutter
  data/           SQLite (skema v3 + migrasi), repository, codec GPX & backup JSON
  features/
    tracking/     LocationService (geolocator), TrackerController (state machine), VoiceCoach (TTS)
    home/ maps/ record/ challenges/ you/ history/ settings/
  widgets/        komponen UI bersama (kartu feed, metrik, peta, grafik, field aktivitas)
test/             unit, data (SQLite ffi in-memory), tracker, widget end-to-end
test_screenshots/ render seluruh layar ke docs/screenshots
docs/             arsitektur, QA, spesifikasi produk, brand guide, desain
```

Penjelasan keputusan teknis beserta pro/kontranya: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Lisensi aset

Font Inter dilisensikan di bawah SIL Open Font License ([`assets/fonts/OFL.txt`](assets/fonts/OFL.txt)).
