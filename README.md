<p align="center">
  <img src="assets/branding/capsee_logo.png" alt="Logo Capsee" width="120">
</p>

<h1 align="center">Capsee</h1>

<p align="center">
  Pantau kebun cabai, kenali penyakit tanaman, dan atur jadwal perawatan
  dari satu aplikasi di HP Anda.
</p>

<p align="center">
  <a href="https://github.com/Adhityayusuf/capsee/releases/latest/download/app-release.apk"><b>Unduh untuk Android</b></a> ·
  <a href="#fitur-lengkap">Lihat Fitur</a> ·
  <a href="#hubungi-kami">Hubungi Kami</a>
</p>

---

## Kenapa Capsee

Gejala penyakit cabai sering mirip satu sama lain, dan penanganan yang
terlambat bisa menurunkan hasil panen. Mengingat jadwal siram dan pupuk untuk
beberapa lahan sekaligus juga tidak mudah. Capsee membantu petani mengenali
penyakit lebih awal, mengetahui cara menanganinya, dan menjaga perawatan kebun
tetap teratur.

**Hasil langsung disertai cara penanganan.** Setiap diagnosis dilengkapi
ciri-ciri gejala, langkah tindakan, dan pilihan penanganan secara budidaya,
mekanis, hayati, organik, maupun kimia.

**Jadwal perawatan otomatis.** Atur interval penyiraman dan pemupukan sekali,
lalu Capsee menyusun jadwal dan mengingatkan Anda setiap hari.

**Cuaca per lahan.** Prakiraan cuaca ditampilkan sesuai lokasi setiap lahan,
sehingga Anda bisa merencanakan kegiatan kebun.

**Semua catatan kebun di satu tempat.** Riwayat scan, penyiraman, pemupukan,
dan kegiatan lain tersimpan per lahan dan bisa diekspor ke PDF.

**Nyaman dipakai siapa saja.** Tersedia empat pilihan ukuran teks, mode gelap,
dan panduan interaktif di setiap halaman.

## Cara Kerja

1. **Daftarkan lahan.** Isi nama lahan, lokasi, dan umur tanaman.
2. **Foto tanaman.** Arahkan kamera ke daun atau buah cabai. Capsee memeriksa
   kualitas foto lebih dulu agar hasilnya lebih akurat.
3. **Ikuti rekomendasi.** Lihat diagnosis dan cara penanganannya, lalu simpan
   hasilnya ke riwayat lahan.

## Penyakit dan Gangguan yang Dikenali

| Bagian Tanaman | Yang Dapat Dikenali |
| --- | --- |
| Daun | Bercak bakteri, bercak daun Cercospora (mata kodok), keriting daun, bercak putih, kekurangan nutrisi, daun sehat |
| Buah | Antraknosa (patek), busuk buah, serangan lalat buah, buah sehat |

## Fitur Lengkap

| Modul | Yang Bisa Anda Lakukan |
| --- | --- |
| Dashboard | Melihat ringkasan lahan dan hasil scan, cuaca sesuai lokasi, serta jadwal hari ini |
| Data Lahan | Menambah dan mengelola beberapa lahan, memilih wilayah hingga tingkat kecamatan, mengatur umur tanaman, interval perawatan, dan foto lahan |
| Scan Tanaman | Memotret dari kamera atau galeri, memilih area yang ingin diperiksa, dan melihat penanda lokasi penyakit pada foto |
| Rekomendasi | Membaca gejala, tingkat keparahan, langkah tindakan, serta pilihan penanganan dan pencegahan |
| Jadwal dan Cuaca | Melihat jadwal penyiraman dan pemupukan, menandai yang sudah dikerjakan, menambah kegiatan lain, dan melihat prakiraan cuaca |
| Riwayat | Melihat kronologi kegiatan per lahan, memfilter jenis kegiatan, dan mengekspornya ke PDF |
| Notifikasi | Menerima pengingat jadwal dan peringatan cuaca |
| Akun | Mengelola profil, foto profil, dan kata sandi, serta mengatur tema dan ukuran teks |

## Keamanan dan Privasi Data

- Foto tanaman dianalisis di HP. Foto baru dikirim ke server setelah dikompres,
  dan hanya saat Anda menyimpan hasil scan.
- Kata sandi tidak disimpan dalam bentuk asli, melainkan sebagai hash bcrypt.
- Semua komunikasi dengan server memakai HTTPS, dan setiap lahan hanya dapat
  diakses oleh pemiliknya.
- Ketentuan lengkap tersedia di halaman Kebijakan Privasi serta Syarat dan
  Ketentuan di dalam aplikasi.

## Mulai Menggunakan

1. [Unduh Capsee untuk Android](https://github.com/Adhityayusuf/capsee/releases/latest/download/app-release.apk).
2. Buka file `app-release.apk`, lalu izinkan instalasi dari sumber ini bila diminta.
3. Daftar dengan email, lalu izinkan akses kamera dan notifikasi.

**Persyaratan**

- HP Android dengan kamera
- Koneksi internet untuk login, sinkronisasi lahan, cuaca, dan penyimpanan hasil scan

## Pertanyaan Umum

**Apakah Capsee butuh internet?**
Pemeriksaan foto tidak membutuhkan internet. Login, sinkronisasi data lahan,
cuaca, dan penyimpanan riwayat membutuhkan koneksi.

**Apakah hasil diagnosis pasti benar?**
Hasil scan adalah perkiraan berdasarkan foto. Jika gejala meragukan atau
serangan meluas, konsultasikan dengan penyuluh pertanian setempat.

**Bisakah saya mengelola lebih dari satu lahan?**
Bisa. Setiap lahan memiliki jadwal, cuaca, dan riwayatnya sendiri.

**Apakah tersedia untuk iPhone?**
Saat ini Capsee baru tersedia untuk Android.

## Hubungi Kami

- Email: <email-tim>
- WhatsApp: <nomor-whatsapp>
- Laporan masalah: [GitHub Issues](https://github.com/Adhityayusuf/capsee/issues)

---

## Untuk Pengembang

Capsee dibangun dengan Flutter untuk aplikasi Android, model YOLOv5n
(TensorFlow Lite) untuk deteksi di perangkat, dan FastAPI dengan PostgreSQL
(Neon) serta Cloudinary untuk backend di VM Azure.

```
flutter pub get
flutter run --dart-define=BASE_URL=https://70-153-146-139.sslip.io
```

Build APK rilis:

```
flutter build apk --release --dart-define=BASE_URL=https://70-153-146-139.sslip.io
```

| Dokumen | Isi |
| --- | --- |
| [backend/README.md](backend/README.md) | Menjalankan backend, skema dan seed database |
| [deploy/README.md](deploy/README.md) | Menyiapkan dan memperbarui server |
| [docs/fitur.md](docs/fitur.md) | Rincian fitur dan endpoint API |
| [docs/test-case.md](docs/test-case.md) | Skenario pengujian |
| [design/README.md](design/README.md) | Desain antarmuka dan link Figma |

## Hak Cipta

Hak cipta © 2026 Tim Capsee. Seluruh hak dilindungi.
