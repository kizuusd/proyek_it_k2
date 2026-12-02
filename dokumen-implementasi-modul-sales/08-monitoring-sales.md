# 08 — Modul Monitoring Posisi Sales

Admin dan owner dapat melihat posisi terakhir setiap sales terdaftar pada peta [OpenStreetMap](https://www.openstreetmap.org/copyright). Marker membuka nama sales, sumber koordinat, dan waktu pencatatan. Daftar menampilkan juga sales yang belum memiliki koordinat.

Peta menggunakan tile vektor [OpenStreetMap Shortbread](https://vector.openstreetmap.org/shortbread_v1/tilejson.json) dengan gaya jalan terang dari [aset style peta](../assets/maps/osm_streets.json).

Sales dapat membuka **Monitoring Posisi** dan mengaktifkan **Bagikan posisi**. Setelah akses lokasi perangkat diizinkan, aplikasi mengirim sampel GPS setiap 30 detik selama halaman terbuka dan aplikasi aktif. Posisi terakhir tetap tersedia setelah berbagi dihentikan. Peta mengambil data terbaru setiap 15 detik dan dapat disegarkan dari tombol pada bilah judul.

## Penyimpanan dan akses

- `POST /api/monitoring/positions` menyimpan koordinat, akurasi, dan waktu server di tabel MySQL `location_tracks`. ID sales diambil dari sesi yang aktif. Backend membuat tabel jika belum tersedia saat startup.
- `GET /api/monitoring/positions` membandingkan sampel GPS, koordinat check-in, dan koordinat check-out, lalu mengembalikan lokasi terbaru untuk setiap sales dalam cakupan akun. Data absensi lama dapat langsung ditampilkan apabila memiliki koordinat.
- Kedua endpoint menggunakan token sesi backend. Admin dan owner dapat membaca posisi semua sales. Sales dapat membaca serta mengirim posisinya sendiri.
- Di browser, gunakan localhost atau HTTPS agar browser dapat memberikan akses GPS.
