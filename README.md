# MY TRACK

**Own your journey.** Pelacak olahraga GPS pribadi untuk lari, jalan kaki, dan bersepeda. Data tersimpan
di perangkat (SQLite): tanpa akun, tanpa server, tanpa unggahan otomatis.

<table>
  <tr>
    <td><img src="docs/screenshots/01_home.png" width="180" alt="Home"></td>
    <td><img src="docs/screenshots/03_recording.png" width="180" alt="Sedang merekam"></td>
    <td><img src="docs/screenshots/07_detail.png" width="180" alt="Detail aktivitas"></td>
    <td><img src="docs/screenshots/08_stats.png" width="180" alt="Statistik"></td>
  </tr>
</table>

> Screenshot di atas di-render dari kode aplikasi ini (bukan mockup) dengan data contoh dan tanpa API key
> Google Maps, sehingga peta tampil sebagai pratinjau rute. Semua 13 layar ada di
> [`docs/screenshots/`](docs/screenshots); desain acuan ada di [`docs/design/`](docs/design).

## Fitur

| Area | Isi |
| --- | --- |
| **Rekam** | Lari / jalan kaki / sepeda, status GPS dan akurasi, mulai · jeda · lanjut · selesai, simpan atau buang |
| **Akurasi** | Filter akurasi > 30 m, abaikan gerak < 3 m (jitter), tolak lonjakan sesuai batas kecepatan per olahraga, segmen baru setelah jeda / GPS putus > 30 s (tidak ada garis lurus palsu) |
| **Jeda otomatis** | Opsional; waktu berhenti setelah diam 10 s, lanjut sendiri saat bergerak lagi |
| **Layar terkunci** | Android: foreground service dengan notifikasi "MY TRACK sedang merekam"; iOS: background location |
| **Tahan crash** | Checkpoint ke SQLite tiap 10 titik / 15 s; sesi dipulihkan setelah aplikasi ditutup paksa |
| **Metrik** | Jarak geodesik per segmen, durasi aktif, pace/kecepatan, split per km/mi, best effort 1/5/10 km, elevasi (est.) dan kalori (est.) |
| **Riwayat & statistik** | Filter per olahraga, grup per bulan, statistik minggu/bulan/tahun, rekor pribadi, target mingguan |
| **Data** | Ekspor GPX 1.1 per aktivitas, backup/restore JSON (dengan deduplikasi), hapus satu atau semua aktivitas |
| **Privasi** | Data hanya keluar lewat share sheet atas perintah pengguna; Android: `allowBackup=false` + aturan ekstraksi data mengecualikan semua file (tidak ikut backup cloud/transfer perangkat) |

## Status

| Sudah diverifikasi otomatis | Perlu diuji di perangkat nyata |
| --- | --- |
| 48 test lulus (domain, database & migrasi, codec, tracker, alur UI end-to-end) | Akurasi rute di luar ruangan vs referensi independen |
| `flutter analyze` bersih, `dart format` konsisten | Rekaman saat layar terkunci 10–20 menit, termasuk mode hemat baterai |
| 13 layar di-render dan diperiksa visual (tanpa overflow) | Google Maps dengan API key asli |
| CI: analyze → test → APK debug (+ release bertanda tangan) | iOS (proyek disiapkan, belum divalidasi) |

Checklist lengkap ada di [`docs/QA.md`](docs/QA.md).

## Menjalankan

**Prasyarat:** Flutter **3.50.1** (Dart 3.14), Android SDK 36, JDK 17+ (CI memakai 21).

```bash
flutter pub get
flutter run            # perangkat Android tersambung / emulator
flutter test           # 48 test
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
  app/            bootstrap, DI (Provider), shell tab + navigator per tab, controller aplikasi
  core/           tema, format angka/tanggal (id_ID), deteksi Maps, berbagi file
  domain/         model murni + layanan (geo, metrik, statistik) — tanpa Flutter
  data/           SQLite (skema + migrasi), repository, codec GPX & backup JSON
  features/
    tracking/     LocationService (geolocator) + TrackerController (state machine)
    home/ record/ history/ stats/ settings/
  widgets/        komponen UI bersama (kartu, metrik, peta, grafik)
test/             unit, data (SQLite ffi in-memory), tracker, widget end-to-end
test_screenshots/ render seluruh layar ke docs/screenshots
docs/             arsitektur, QA, spesifikasi produk, brand guide, desain
```

Penjelasan keputusan teknis beserta pro/kontranya: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Lisensi aset

Font Inter dilisensikan di bawah SIL Open Font License ([`assets/fonts/OFL.txt`](assets/fonts/OFL.txt)).
