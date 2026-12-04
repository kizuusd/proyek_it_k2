# Tracking Sales CV Maju Bersama

Aplikasi Flutter untuk Sales, Admin, dan Owner dengan backend Node.js dan MySQL. Mulai dari direktori yang berisi `pubspec.yaml`.

## 1. Siapkan alat

- Flutter 3.47 atau lebih baru dengan Dart 3.13 atau lebih baru. Versi yang dipakai saat verifikasi adalah Flutter 3.47.2.
- Node.js 22 atau lebih baru dan npm.
- MySQL atau MariaDB. Windows bisa memakai layanan MySQL dari XAMPP atau Laragon.
- Untuk Android, pasang Android SDK Platform 36, Platform-Tools (ADB), dan NDK 28.2.13676358 dari Android Studio. Jalankan `flutter doctor -v` untuk memeriksa toolchain dan `flutter doctor --android-licenses` jika lisensi Android belum diterima. Aktifkan Developer Mode di Windows jika Flutter meminta dukungan symlink plugin.

## 2. Siapkan database

Jalankan MySQL. Untuk **setup pertama pada database lokal baru**, impor [database/db_tracking_sales.sql](database/db_tracking_sales.sql). File ini membuat database `db_tracking_sales`, tabel, dan akun demo. **Impor ulang mengganti tabel dan data yang sudah ada.** Untuk database proyek yang sudah dipakai, buat cadangan dan jalankan backend agar migrasi skema yang tersedia diterapkan.

Dari PowerShell di root proyek:

```powershell
mysql.exe --default-character-set=utf8mb4 -u root -p -e "source database/db_tracking_sales.sql"
```

Jika MySQL lokal menggunakan password kosong, hapus opsi `-p`. Jika `mysql.exe` belum ada di PATH, gunakan lokasinya, misalnya `& 'C:/xampp/mysql/bin/mysql.exe'`, atau impor file lewat phpMyAdmin.

## 3. Jalankan backend

Untuk deployment dengan Docker, ikuti [panduan Docker Compose](backend/README.md#deploy-dengan-docker-compose). Compose menjalankan backend dan MySQL dalam satu stack.

Buka terminal PowerShell di root proyek:

```powershell
cd backend
Copy-Item .env.example .env
npm.cmd ci
npm.cmd start
```

Salin `.env.example` saat setup pertama. Bila `backend/.env` sudah ada, gunakan konfigurasi yang ada dan sesuaikan `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, serta `DB_NAME` dengan MySQL di komputer masing-masing. Di macOS atau Linux, gunakan `cp .env.example .env`, `npm ci`, dan `npm start`.

Cek backend dari komputer yang menjalankannya:

```powershell
Invoke-RestMethod http://127.0.0.1:8000/api/health
```

Respons `status: OK` berarti backend terhubung ke MySQL. Jika server berhenti saat startup, baca pesan terminal untuk mengetahui apakah port terpakai, koneksi ditolak, atau skema belum terpasang.

## 4. Jalankan Flutter

Android (ponsel dan emulator), web, dan desktop menggunakan `https://monsales.detectpadi.my.id/api` secara bawaan. Untuk menjalankan aplikasi dengan API produksi, cukup siapkan Flutter dan jalankan perintah berikut dari root proyek.

```powershell
flutter pub get
flutter devices
```

Pilih salah satu cara menjalankan aplikasi:

| Target | Perintah |
| --- | --- |
| Android lewat USB | Aktifkan USB debugging, setujui prompt di ponsel, lalu jalankan `flutter run -d ID_PERANGKAT`. Gunakan ID dari `flutter devices`. |
| Android Emulator bawaan Android Studio | Jalankan emulator, lalu `flutter run -d ID_EMULATOR`. |
| Chrome | Jalankan `flutter run -d chrome`. |

Untuk membuat APK yang memakai API produksi, jalankan perintah berikut.

```powershell
flutter build apk --release
```

Untuk memakai server pengujian, berikan URL lengkap dengan akhiran `/api` lewat `--dart-define=API_BASE_URL=...` saat menjalankan atau membangun aplikasi.

## Akun dan pengujian

Untuk API produksi, masuk dengan akun yang terdaftar di server. Database lokal yang diisi dengan seed menyediakan akun demo `owner@majubersama.com`, `admin@majubersama.com`, dan `sales@majubersama.com`. Kata sandi seed ada di [panduan database](database/README.md). Pengujian kamera dan lokasi dilakukan di Android setelah memberikan izin saat diminta.

```powershell
flutter test
```
