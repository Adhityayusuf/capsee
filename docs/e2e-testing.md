# Pengujian E2E (Patrol) dan Laporan Excel

Pengujian end-to-end menjalankan aplikasi Capsee asli di HP Android dan menguji
fitur utama sebagai **satu alur pengguna berkelanjutan**. Hasilnya otomatis
menjadi laporan Excel, termasuk performa.

## Isi alur

| ID | Fitur | Skenario |
| --- | --- | --- |
| E2E-01 | Autentikasi | Registrasi akun baru (termasuk validasi form kosong) dan lengkapi identitas |
| E2E-02 | Data Lahan | Tambah lahan pertama dari dashboard (termasuk validasi nama kosong) |
| E2E-03 | Data Lahan | Tambah lahan kedua dari tab Lahan (termasuk validasi wilayah kosong) |
| E2E-04 | Data Lahan | Hapus lahan kedua dari tab Lahan: batal dulu, lalu hapus |
| E2E-05 | Jadwal | Lihat jadwal lahan dan tandai satu jadwal selesai |
| E2E-06 | Scan & Rekomendasi | Scan foto buah cabai berpenyakit, buka rekomendasi, simpan ke riwayat |
| E2E-07 | Riwayat Scan | Buka riwayat scan dan detail hasil scan |
| E2E-08 | Notifikasi | Buka notifikasi dan tandai semua dibaca |
| E2E-09 | Akun | Edit profil lalu keluar akun |
| E2E-10 | Autentikasi | Login dengan kata sandi salah, lalu benar |
| E2E-11 | Data Lahan | Hapus lahan terakhir dari detail lahan (membersihkan data uji) |

Setiap test melanjutkan kondisi test sebelumnya (akun, login, lahan, hasil
scan). Data aplikasi di HP hanya direset sekali di awal run.

## Persiapan (sekali)

1. Patrol CLI: `flutter pub global activate patrol_cli`
2. Library Excel: `python -m pip install --user -r tool/e2e/requirements.txt`
3. HP terhubung dengan USB debugging (`adb devices` menampilkan `device`).
4. Backend yang bisa dijangkau dari HP sedang berjalan.

## Menjalankan

Dari folder `capsee/`:

```powershell
# Pertama kali, atau setelah kode lib/ atau patrol_test/ berubah: build + install
python tool/e2e/run_e2e.py --build --base-url http://<ip-laptop>:8000

# Run berikutnya: TANPA build ulang (APK yang sudah terpasang dipakai lagi)
python tool/e2e/run_e2e.py
```

Opsi lain:

| Perintah | Kegunaan |
| --- | --- |
| `--from E2E-04` | Lanjutkan alur dari test tertentu, memakai akun run terakhir |
| `--only E2E-06,E2E-07` | Ulang test tertentu saja, tanpa reset data |
| `--startup-runs 10` | Jumlah pengukuran cold start (bawaan 5, `0` = lewati) |
| `--stop-on-fail` | Berhenti di test pertama yang gagal |
| `--serial <id>` | Pilih perangkat bila lebih dari satu |
| `--report-only <hasil.json>` | Buat ulang Excel dari hasil yang sudah ada |
| `--gdrive-dir "<folder>"` | Salin Excel ke folder Google Drive (lihat di bawah). Isi `""` untuk mematikan |

`--base-url` dan `--gdrive-dir` diingat, jadi run berikutnya cukup
`python tool/e2e/run_e2e.py`.

### Salin laporan ke Google Drive

Pakai [Google Drive for Desktop](https://www.google.com/drive/download/).
Setelah login, Drive muncul sebagai drive di Windows (biasanya `G:\My Drive`
atau `G:\Drive Saya`). Runner hanya menyalin file Excel ke folder itu, lalu
Drive for Desktop yang mengunggahnya.

```powershell
python tool/e2e/run_e2e.py --gdrive-dir "G:\My Drive\PBL Capsee\Laporan E2E"
```

Folder tujuan dibuat otomatis. Bisa juga diatur lewat variabel lingkungan
`CAPSEE_E2E_GDRIVE_DIR`. Kalau Drive for Desktop tidak berjalan, runner hanya
memberi peringatan; laporan tetap ada di `reports/e2e/`.

## Hasil

Tersimpan di `reports/e2e/<tanggal-jam>/`:

- `Laporan_E2E_Capsee_<waktu>.xlsx`
  - **Ringkasan**: info perangkat, jumlah lulus/gagal, persentase lulus, performa utama, grafik
  - **Test Case**: skenario, langkah, hasil yang diharapkan, hasil aktual, status, durasi
  - **Detail Langkah**: durasi tiap langkah dibanding target (Sesuai target / Lambat)
  - **Performa**: waktu proses penting, cold start per percobaan, memori, kelancaran frame (jank)
  - **Tren**: perbandingan semua run sebelumnya (`reports/e2e/riwayat.json`)
  - **Log Error**: pesan lengkap test yang gagal
- `hasil.json`: data mentah
- `log/E2E-xx.txt`: output instrumentasi dan metrik tiap test

## Cara kerja

- `patrol build android` membuat APK aplikasi dan APK test. Langkah ini yang
  lama dan hanya perlu diulang setelah kode berubah. Hasilnya disalin ke
  `build/e2e/`, karena `flutter run` atau tombol Run di IDE menimpa APK di
  `build/app/outputs/` dengan build biasa yang tidak berisi test.
- `run_e2e.py` menjalankan tiap test lewat `adb shell am instrument`
  (argumen `capseeIndex`, lihat `android/app/src/androidTest/.../MainActivityTest.java`),
  jadi tidak memanggil Gradle. Setiap test berjalan di proses baru, sehingga
  setiap test juga mengukur waktu buka aplikasi.
- Test mencetak baris `CAPSEE_E2E {json}` (durasi langkah, metrik, statistik
  frame) yang dibaca runner dari logcat.
- Foto scan diambil dari `patrol_test/fixtures/` lewat galeri tiruan, karena
  aplikasi galeri berbeda di tiap merek HP. Dialog izin notifikasi dan kamera
  tetap diuji dengan dialog Android asli.
- Wilayah diisi dengan mode manual (offline) agar test tidak bergantung pada
  API wilayah pihak ketiga.

## Catatan

- Angka performa diukur pada **build debug**, yang lebih lambat dari build
  rilis. Pakai untuk membandingkan antar-run, bukan sebagai performa akhir.
- Setiap run penuh membuat satu akun uji baru (`e2e.<waktu>@capsee.test`) di
  database backend. Backend belum punya endpoint hapus akun, jadi akun uji
  tetap tersimpan. Lahan uji dihapus oleh E2E-04 dan E2E-11.
- Run penuh menghapus data aplikasi Capsee di HP (login, pengaturan).
  Data di server tidak terhapus.
