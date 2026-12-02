# Backend REST API Node.js & MySQL (Tracking Sales CV Maju Bersama)

Backend ini dibangun menggunakan **Node.js (Express)** dan terhubung langsung ke basis data **MySQL / MariaDB (`db_tracking_sales`)**.

## 📌 Fitur Backend
1. **Autentikasi Email & Password (`POST /api/auth/login`)**:
   - Mendukung enkripsi password `bcrypt` dan plaintext dev (`password123`).
   - Validasi hak akses (`superadmin`/`owner`, `administrator`/`admin`, `sales`).
   - Pengecekan status akun aktif (`is_active = 1` dan `deleted_at IS NULL`).
   - Pencatatan otomatis token sesi ke tabel `user_tokens` dan riwayat ke `activity_logs`.
2. **Autentikasi Google (Gmail) (`POST /api/auth/google-login`)**:
   - Sinkronisasi `google_id`, `google_email`, dan `photo_url` pada tabel `users`.
   - Pencatatan otomatis token sesi ke tabel `user_tokens` dan riwayat ke `activity_logs`.
   - **Aturan Keamanan**: Sales tidak bisa mendaftar mandiri via Google; akun yang belum terdaftar akan ditolak dengan pesan instruksi.
3. **Registrasi Akun Sales Manajerial (`POST /api/auth/register-sales`)**:
   - Khusus dapat dipanggil oleh Admin atau Owner (`manager_id` tercatat di `users.created_by`).
   - Mencegah duplikasi email.
4. **Logout & Revoke Token (`POST /api/auth/logout`)**:
   - Mencabut token aktif di tabel `user_tokens` (`revoked_at = NOW()`).
5. **Manajemen Pengguna (`/api/users`)**:
   - `GET /api/users`: Daftar seluruh anggota tim.
   - `POST /api/users/link-google`: Menautkan akun Google dari profil.
   - `POST /api/users/unlink-google`: Memutuskan tautan akun Google.
   - `POST /api/users/change-password`: Memperbarui kata sandi pengguna.
   - `POST /api/users/update-profile`: Memperbarui nama, nomor telepon, dan foto profil.

---

## Deploy dengan Docker Compose

Gunakan Docker Engine dengan Docker Compose v2 atau lebih baru. Di root proyek, salin `.env.docker.example` menjadi `.env.docker` dengan `cp` atau `Copy-Item`. Isi `MYSQL_ROOT_PASSWORD` dan `MYSQL_APP_PASSWORD` dengan dua kata sandi yang berbeda. Gunakan tanda petik tunggal di file env agar karakter khusus seperti `$` dipertahankan. Jalankan perintah Compose dari folder `backend`.

```bash
cd backend
docker compose --env-file ../.env.docker up --build -d --wait
docker compose --env-file ../.env.docker ps
curl http://127.0.0.1:8000/api/health
```

Saat MySQL pertama kali membuat volume, Compose memasang skema `db_tracking_sales` tanpa seed akun demo. Buat akun Owner dengan email yang akan dipakai untuk login. Simpan kata sandi acak yang ditampilkan oleh perintah ini.

```bash
docker compose --env-file ../.env.docker run --rm --no-deps backend node scripts/create-owner.js owner@example.com "Nama Owner"
```

API dipublikasikan di `127.0.0.1:8000` secara bawaan. Untuk akses publik, arahkan reverse proxy HTTPS ke alamat tersebut dan gunakan URL HTTPS dengan akhiran `/api` untuk `API_BASE_URL` pada build Flutter. Untuk pengujian LAN, setel `BACKEND_BIND_IP` ke alamat IP server. `BACKEND_PORT` mengatur port di sisi host.

MySQL menggunakan volume `mysql_data` dan hanya dapat diakses melalui jaringan Compose. Nama proyek Compose `proyek_it_k2` mempertahankan volume dari konfigurasi sebelumnya di root proyek. `docker compose --env-file ../.env.docker down` menghentikan stack dan mempertahankan data. Hindari opsi `-v` bila ingin menyimpan data. Variabel kata sandi pada image MySQL berlaku pada inisialisasi pertama. Untuk merotasi kata sandi pada volume yang sudah ada, ubah juga akun di MySQL sebelum menerapkan nilai baru di file env.

```bash
docker compose --env-file ../.env.docker logs --tail=100 backend mysql
```

## Reverse proxy Nginx

[Konfigurasi Nginx](nginx/tracking-sales.conf) dipasang pada host yang menjalankan Docker Compose. Konfigurasi ini meneruskan `/api/` ke `127.0.0.1:8000`. Jika `BACKEND_PORT` diubah, samakan port pada `proxy_pass`.

Pada server Linux dengan Nginx yang memuat `/etc/nginx/conf.d/*.conf`, salin file dari root proyek. Atur `server_name` ke domain API atau alamat IP server sebelum memuat ulang Nginx.

```bash
sudo install -m 0644 backend/nginx/tracking-sales.conf /etc/nginx/conf.d/tracking-sales.conf
sudoedit /etc/nginx/conf.d/tracking-sales.conf
sudo nginx -t
sudo systemctl reload nginx
curl -H 'Host: api.example.com' http://127.0.0.1/api/health
```

Ganti `api.example.com` pada perintah uji dengan nilai `server_name`. Untuk akses publik, gunakan sertifikat TLS domain tersebut dan arahkan `API_BASE_URL` Flutter ke `https://domain-api/api`.

## Menjalankan Backend

Ikuti [panduan setup proyek](../README.md) untuk mengimpor skema pada database baru dan menjalankan Android.

Dari folder ini, salin `.env.example` menjadi `.env` saat setup pertama, lalu jalankan `npm ci` dan `npm start`. Pada PowerShell Windows, gunakan `npm.cmd ci` dan `npm.cmd start` bila eksekusi skrip dibatasi. Gunakan Node.js 22 atau lebih baru.

Backend memuat `backend/.env` secara otomatis. Pengaturan dari environment shell tetap berlaku jika variabel yang sama juga ada di file. Secara default, server mendengarkan di `127.0.0.1:8000` dan menggunakan database `db_tracking_sales` di `127.0.0.1:3306`.

`GET /api/health` mengembalikan HTTP 200 saat database dapat diakses dan HTTP 503 jika koneksi terputus. Baca keluaran terminal jika koneksi atau migrasi database gagal saat startup.
