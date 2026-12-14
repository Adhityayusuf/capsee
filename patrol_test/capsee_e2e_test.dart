import 'package:capsee/screens/akun/akun_screen.dart';
import 'package:capsee/screens/akun/edit_profil_screen.dart';
import 'package:capsee/screens/auth/login_screen.dart';
import 'package:capsee/screens/auth/register_screen.dart';
import 'package:capsee/screens/lahan/detail_lahan_screen.dart';
import 'package:capsee/screens/lahan/lahan_page.dart';
import 'package:capsee/screens/lahan/tab_jadwal.dart';
import 'package:capsee/screens/lahan/tambah_lahan_page.dart';
import 'package:capsee/screens/notifikasi/notifikasi_screen.dart';
import 'package:capsee/screens/scan/riwayat_scan_screen.dart';
import 'package:capsee/screens/scan/scan_buah_result_screen.dart';
import 'package:capsee/screens/scan/scan_daun_result_screen.dart';
import 'package:capsee/screens/scan/scan_detail_screen.dart';
import 'package:capsee/screens/scan/scan_validasi_gagal_screen.dart';
import 'package:capsee/screens/scan/treatment_recommendation_screen.dart';
import 'package:capsee/widgets/in_app_scan_camera.dart';
import 'package:capsee/widgets/scan_crop_screen.dart';
import 'package:capsee/widgets/ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'support/e2e_helpers.dart';
import 'support/e2e_reporter.dart';
import 'support/fake_gallery.dart';

/// Pengujian E2E fitur utama Capsee sebagai SATU alur berkelanjutan.
///
/// Urutan test penting: setiap test melanjutkan kondisi dari test
/// sebelumnya (akun, login, lahan, hasil scan). Data aplikasi tidak direset
/// di antara test, hanya sekali di awal oleh runner.
///
/// Jalankan lewat runner (build sekali, lalu jalan tanpa build ulang):
///   python tool/e2e/run_e2e.py --build     (pertama kali / setelah ubah kode)
///   python tool/e2e/run_e2e.py             (run berikutnya)
///
/// Setiap test mencatat durasi langkah dan statistik frame lewat
/// [E2EReporter]; runner mengolahnya menjadi laporan Excel.
const _timeout = Timeout(Duration(minutes: 6));

void main() {
  patrolTest(
    'E2E-01 Registrasi akun baru dan lengkapi identitas',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-01',
        fitur: 'Autentikasi',
        skenario: 'Registrasi akun baru dan lengkapi identitas',
        langkah: [
          'Buka aplikasi (data bersih), izinkan notifikasi',
          'Tekan "Daftar Sekarang" dengan form kosong',
          'Isi nama, email, kata sandi, centang syarat, kirim',
          'Isi nomor HP dan wilayah (manual), simpan',
        ],
        harapan:
            'Validasi tampil saat form kosong; akun terbuat lalu dashboard tampil',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r, tungguIzin: const Duration(seconds: 8));

        await r.langkah('Validasi form register kosong', () async {
          await tungguAtauGagal($, find.byType(RegisterScreen), konteks: 'halaman register');
          await ketuk($, find.text('Daftar Sekarang'));
          await tungguAtauGagal($, find.text('Nama lengkap wajib diisi'), konteks: 'validasi nama');
          await tungguAtauGagal(
            $,
            find.text('Anda harus menyetujui syarat & ketentuan'),
            konteks: 'validasi syarat',
          );
        });

        await r.langkah('Isi form register lalu kirim', () async {
          await isi($, 'Nama lengkap Anda', cfg.nama);
          await isi($, 'nama@gmail.com', cfg.email);
          await isi($, 'Minimal 8 karakter', cfg.password);
          await isi($, 'Ulangi kata sandi', cfg.password);
          final teksSyarat = find.textContaining('Saya menyetujui', findRichText: true);
          final baris = find.ancestor(of: teksSyarat, matching: find.byType(Row)).first;
          await ketuk($, find.descendant(of: baris, matching: find.byType(GestureDetector)));
        });

        await r.langkah('Kirim pendaftaran sampai halaman identitas', () async {
          await ketuk($, find.text('Daftar Sekarang'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal(
            $,
            find.text('Lengkapi Identitas Diri'),
            timeout: const Duration(seconds: 30),
            konteks: 'pendaftaran',
          );
        }, batasMs: 4000);

        await r.langkah('Isi identitas & wilayah', () async {
          // Tunggu kolomnya (TextField), bukan teks hint-nya: hint berada di
          // bawah area input sehingga tidak pernah "hit-testable".
          await tungguAtauGagal(
            $,
            kolom('08xx-xxxx-xxxx'),
            timeout: const Duration(seconds: 30),
            konteks: 'form identitas',
          );
          await isi($, '08xx-xxxx-xxxx', cfg.noHp);
          await isiWilayahManual($, cfg);
        });

        await r.langkah('Simpan identitas sampai dashboard', () async {
          await ketuk($, find.text('Simpan & Lanjut'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup(
            $,
            pesan: 'Identitas tersimpan! Selamat datang di Capsee.',
            timeout: const Duration(seconds: 30),
          );
          await tungguDashboard($);
        }, batasMs: 6000);

        expect(find.text('Tambah Lahan Pertama'), findsOneWidget);
      });
    },
  );

  patrolTest(
    'E2E-02 Tambah lahan baru',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-02',
        fitur: 'Data Lahan',
        skenario: 'Tambah lahan baru (termasuk validasi nama kosong)',
        langkah: [
          'Buka aplikasi (sudah login), tunggu dashboard',
          'Tekan "Tambah Lahan Pertama"',
          'Simpan tanpa nama lahan',
          'Isi nama lahan dan wilayah, simpan',
        ],
        harapan:
            'Muncul pesan "Nama lahan tidak boleh kosong."; lahan tersimpan dan tampil di dashboard',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        await r.langkah('Buka form tambah lahan', () async {
          await ketuk($, find.text('Tambah Lahan Pertama'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.text('Tambah Data Lahan'), konteks: 'form tambah lahan');
        }, batasMs: 2000);

        await r.langkah('Validasi nama lahan kosong', () async {
          await ketuk($, find.text('Simpan Data Lahan'));
          await tutupPopup($, pesan: 'Nama lahan tidak boleh kosong.', popupError: true);
        });

        await r.langkah('Isi data lahan', () async {
          await isi($, 'Misal: Petak Cabai Rawit Blok A', cfg.namaLahan);
          await isiWilayahManual($, cfg);
        });

        await r.langkah('Simpan lahan sampai tampil di dashboard', () async {
          await ketuk($, find.text('Simpan Data Lahan'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup(
            $,
            pesan: 'Data kebun berhasil ditambahkan!',
            timeout: const Duration(seconds: 30),
          );
          await tungguAtauGagal($, find.text(cfg.namaLahan), konteks: 'lahan di dashboard');
        }, batasMs: 5000);

        expect(find.byType(TambahLahanPage), findsNothing);
      });
    },
  );

  patrolTest(
    'E2E-03 Tambah lahan kedua dari tab Lahan',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-03',
        fitur: 'Data Lahan',
        skenario: 'Tambah lahan kedua dari tab Lahan (termasuk validasi wilayah kosong)',
        langkah: [
          'Buka tab Lahan dari bottom navigation',
          'Tekan tombol tambah lahan',
          'Isi nama lahan saja, tekan "Simpan Data Lahan"',
          'Isi wilayah, simpan',
        ],
        harapan:
            'Muncul pesan "Lengkapi provinsi, kota, dan kecamatan dulu."; '
            'lahan kedua tersimpan dan kedua lahan tampil di tab Lahan',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        await r.langkah('Buka tab Lahan', () async {
          await ketuk($, find.text('Lahan').hitTestable().last, settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(LahanPage), konteks: 'tab lahan');
          await tungguAda($, find.text(cfg.namaLahan), timeout: const Duration(seconds: 30), konteks: 'daftar lahan');
        }, batasMs: 4000);

        await r.langkah('Buka form tambah lahan', () async {
          await ketuk($, find.byTooltip('Tambah lahan'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.text('Tambah Data Lahan'), konteks: 'form tambah lahan');
        }, batasMs: 2000);

        await r.langkah('Validasi wilayah kosong', () async {
          await isi($, 'Misal: Petak Cabai Rawit Blok A', cfg.namaLahan2);
          await ketuk($, find.text('Simpan Data Lahan'));
          await tutupPopup(
            $,
            pesan: 'Lengkapi provinsi, kota, dan kecamatan dulu.',
            popupError: true,
          );
        });

        await r.langkah('Isi wilayah lalu simpan sampai tampil di tab Lahan', () async {
          await isiWilayahManual($, cfg);
          await ketuk($, find.text('Simpan Data Lahan'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup(
            $,
            pesan: 'Data kebun berhasil ditambahkan!',
            timeout: const Duration(seconds: 30),
          );
          await tungguAtauGagal($, find.byType(LahanPage), konteks: 'kembali ke tab lahan');
          await tungguAda($, find.text(cfg.namaLahan2), timeout: const Duration(seconds: 30), konteks: 'lahan kedua di daftar');
        }, batasMs: 5000);

        expect(find.text(cfg.namaLahan), findsWidgets);
      });
    },
  );

  patrolTest(
    'E2E-04 Batal hapus lalu hapus lahan dari tab Lahan',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-04',
        fitur: 'Data Lahan',
        skenario: 'Hapus lahan dari tab Lahan (batal dulu, lalu hapus sungguhan)',
        langkah: [
          'Buka tab Lahan',
          'Tekan ikon hapus pada lahan kedua, pilih "Batal"',
          'Tekan ikon hapus lagi, pilih "Hapus"',
        ],
        harapan:
            'Saat batal lahan tetap ada; setelah hapus muncul "Lahan dihapus." '
            'dan hanya lahan kedua yang hilang',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        final tombolHapus = find.byTooltip('Hapus ${cfg.namaLahan2}');
        await r.langkah('Buka tab Lahan', () async {
          await ketuk($, find.text('Lahan').hitTestable().last, settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(LahanPage), konteks: 'tab lahan');
          await tungguAda($, tombolHapus, timeout: const Duration(seconds: 30), konteks: 'lahan kedua (dari E2E-03)');
        }, batasMs: 4000);

        await r.langkah('Batal hapus, lahan tetap ada', () async {
          await ketuk($, tombolHapus);
          await tungguAtauGagal($, find.text('Hapus Lahan?'), konteks: 'konfirmasi hapus');
          await ketuk($, find.text('Batal'));
          await $.tester.pump(const Duration(milliseconds: 800));
          expect(find.text('Hapus Lahan?'), findsNothing);
          expect(find.text(cfg.namaLahan2), findsWidgets);
        });

        await r.langkah('Hapus lahan kedua sampai hilang dari daftar', () async {
          await ketuk($, tombolHapus);
          await tungguAtauGagal($, find.text('Hapus Lahan?'), konteks: 'konfirmasi hapus');
          await ketuk($, find.text('Hapus'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup($, pesan: 'Lahan dihapus.', timeout: const Duration(seconds: 30));
          final batas = DateTime.now().add(const Duration(seconds: 20));
          while (find.text(cfg.namaLahan2).evaluate().isNotEmpty && DateTime.now().isBefore(batas)) {
            await $.tester.pump(const Duration(milliseconds: 200));
          }
        }, batasMs: 4000);

        expect(find.text(cfg.namaLahan2), findsNothing);
        expect(find.text(cfg.namaLahan), findsWidgets);
      });
    },
  );

  patrolTest(
    'E2E-05 Lihat jadwal lahan dan tandai selesai',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-05',
        fitur: 'Jadwal',
        skenario: 'Lihat jadwal perawatan lahan dan tandai satu jadwal selesai',
        langkah: [
          'Buka detail lahan dari dashboard',
          'Pilih tab Jadwal',
          'Tekan "Selesai" pada jadwal pertama',
        ],
        harapan: 'Jadwal penyiraman/pemupukan tampil; jadwal ditandai selesai',
      );
      await jalankanCase(r, () async {
        await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        await r.langkah('Buka detail lahan', () async {
          await ketuk($, find.byTooltip('Lihat detail lahan'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(LandDetailScreen), konteks: 'detail lahan');
        }, batasMs: 2000);

        final tombolSelesai = find.ancestor(
          of: find.text('Selesai'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        );
        await r.langkah('Muat tab Jadwal', () async {
          await ketuk(
            $,
            find.descendant(of: find.byType(LandDetailScreen), matching: find.text('Jadwal')),
            settlePolicy: SettlePolicy.noSettle,
          );
          await tungguAtauGagal($, find.byType(TabJadwal), konteks: 'tab jadwal');
          await tungguAda(
            $,
            tombolSelesai,
            timeout: const Duration(seconds: 60),
            konteks: 'jadwal yang bisa ditandai selesai',
          );
        }, batasMs: 8000);

        await r.langkah('Tandai jadwal selesai', () async {
          await ketuk($, tombolSelesai, settlePolicy: SettlePolicy.noSettle);
          // Pesan: "Jadwal siram ditandai selesai." atau "Jadwal pupuk ...".
          await tungguAtauGagal(
            $,
            find.textContaining('ditandai selesai.'),
            timeout: const Duration(seconds: 30),
            konteks: 'tandai jadwal selesai',
          );
          await tutupPopup($);
        }, batasMs: 4000);
      });
    },
  );

  patrolTest(
    'E2E-06 Scan buah cabai dan lihat rekomendasi',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-06',
        fitur: 'Scan & Rekomendasi',
        skenario: 'Scan foto buah cabai berpenyakit, lihat rekomendasi, simpan ke riwayat',
        langkah: [
          'Buka detail lahan, pilih tab Scan, izinkan kamera',
          'Pilih "Buah", ambil foto dari Galeri, gunakan area crop',
          'Tekan "Periksa"',
          'Buka "Rekomendasi Penanganan", kembali',
          'Tekan "Simpan ke Riwayat"',
        ],
        harapan:
            'Hasil scan menampilkan deteksi penyakit; rekomendasi tampil; hasil tersimpan ke riwayat',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        await r.langkah('Buka kamera scan', () async {
          await ketuk($, find.byTooltip('Lihat detail lahan'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(LandDetailScreen), konteks: 'detail lahan');
          await ketuk(
            $,
            find.descendant(of: find.byType(LandDetailScreen), matching: find.text('Scan')),
            settlePolicy: SettlePolicy.noSettle,
          );
          if (await $.platform.mobile.isPermissionDialogVisible(
            timeout: const Duration(seconds: 8),
          )) {
            await $.platform.mobile.grantPermissionWhenInUse();
          }
          await tungguAtauGagal(
            $,
            find.descendant(of: find.byType(InAppScanCamera), matching: find.text('Galeri')),
            konteks: 'kamera scan',
          );
        });

        await r.langkah('Pilih foto dari galeri dan crop', () async {
          await ketuk(
            $,
            find.descendant(of: find.byType(InAppScanCamera), matching: find.text('Buah')),
          );
          FakeGalleryPicker.pasang(cfg.gambarScan);
          await ketuk(
            $,
            find.descendant(of: find.byType(InAppScanCamera), matching: find.text('Galeri')),
            settlePolicy: SettlePolicy.noSettle,
          );
          await tungguAtauGagal($, find.byType(ScanCropScreen), konteks: 'layar crop');
          await ketukSampai($, find.text('Gunakan Area'), find.text('Gunakan Foto'));
          await ketukSampai($, find.text('Gunakan Foto'), find.text('Periksa'));
        });

        final hasilBuah = find.byType(ScanBuahResultScreen);
        final hasilDaun = find.byType(ScanDaunResultScreen);
        await r.langkah('Analisis scan on-device sampai hasil tampil', () async {
          final sw = Stopwatch()..start();
          await ketuk($, find.text('Periksa'), settlePolicy: SettlePolicy.noSettle);
          final i = await tungguSalahSatu(
            $,
            [hasilBuah, hasilDaun, find.byType(ScanValidasiGagalScreen)],
            timeout: const Duration(seconds: 90),
            konteks: 'hasil scan',
          );
          r.metrik('Waktu analisis scan (validasi + model TFLite)', sw.elapsedMilliseconds);
          if (i == 2) {
            throw StateError('Scan Gagal: model tidak menemukan objek pada gambar uji');
          }
        }, batasMs: 6000);

        final layarHasil = hasilBuah.evaluate().isNotEmpty ? hasilBuah : hasilDaun;
        await r.langkah('Buka rekomendasi penanganan', () async {
          final tombol = find.descendant(
            of: layarHasil,
            matching: find.text('Rekomendasi Penanganan'),
          );
          await tungguAda(
            $,
            tombol,
            timeout: const Duration(seconds: 30),
            konteks: 'tombol rekomendasi',
          );
          await ketuk($, tombol, settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal(
            $,
            find.byType(TreatmentRecommendationScreen),
            konteks: 'rekomendasi',
          );
          await ketuk(
            $,
            find.descendant(
              of: find.byType(TreatmentRecommendationScreen),
              matching: find.byTooltip('Kembali'),
            ),
          );
          await tungguAtauGagal($, layarHasil, konteks: 'kembali ke hasil scan');
        }, batasMs: 4000);

        await r.langkah('Simpan hasil scan ke riwayat (upload)', () async {
          await ketuk($, find.text('Simpan ke Riwayat'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup(
            $,
            pesan: 'Hasil scan disimpan ke riwayat.',
            timeout: const Duration(seconds: 90),
          );
        }, batasMs: 10000);
        FakeGalleryPicker.lepas();
      });
    },
  );

  patrolTest(
    'E2E-07 Lihat riwayat scan dan detailnya',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-07',
        fitur: 'Riwayat Scan',
        skenario: 'Buka riwayat scan dan detail hasil scan',
        langkah: [
          'Buka tab Riwayat dari bottom navigation',
          'Ketuk kartu hasil scan terbaru',
        ],
        harapan: 'Hasil scan dari E2E-06 tampil dan detailnya bisa dibuka',
      );
      await jalankanCase(r, () async {
        await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        final kartu = find.ancestor(
          of: find.descendant(
            of: find.byType(RiwayatScanScreen),
            matching: find.byType(ClipRRect),
          ),
          matching: find.byType(CapseeCard),
        );
        await r.langkah('Muat riwayat scan', () async {
          await ketuk($, find.text('Riwayat').hitTestable().last, settlePolicy: SettlePolicy.noSettle);
          final i = await tungguSalahSatu(
            $,
            [kartu, find.text('Riwayat masih kosong')],
            timeout: const Duration(seconds: 30),
            konteks: 'riwayat scan',
          );
          if (i == 1) throw StateError('Riwayat scan kosong, hasil E2E-06 tidak tersimpan');
        }, batasMs: 4000);

        await r.langkah('Buka detail hasil scan', () async {
          await ketuk($, kartu, settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(ScanDetailScreen), konteks: 'detail scan');
          await tungguAtauGagal(
            $,
            find.descendant(
              of: find.byType(ScanDetailScreen),
              matching: find.text('Rekomendasi Penanganan'),
            ),
            timeout: const Duration(seconds: 30),
            konteks: 'isi detail scan',
          );
        }, batasMs: 4000);
      });
    },
  );

  patrolTest(
    'E2E-08 Buka notifikasi dan tandai dibaca',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-08',
        fitur: 'Notifikasi',
        skenario: 'Buka halaman notifikasi dan tandai semua dibaca',
        langkah: [
          'Tekan ikon lonceng di header dashboard',
          'Tekan "Tandai semua dibaca" bila ada notifikasi belum dibaca',
        ],
        harapan: 'Halaman notifikasi tampil; status menjadi "Semua Sudah Dibaca"',
      );
      await jalankanCase(r, () async {
        await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        final kosong = find.text('Belum Ada Notifikasi');
        final semuaDibaca = find.text('Semua Sudah Dibaca');
        final adaBelumDibaca = find.textContaining('Belum Dibaca');
        await r.langkah('Muat halaman notifikasi', () async {
          await ketuk($, find.byTooltip('Buka notifikasi'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(NotifikasiScreen), konteks: 'notifikasi');
          await tungguSalahSatu(
            $,
            [kosong, semuaDibaca, adaBelumDibaca],
            timeout: const Duration(seconds: 30),
            konteks: 'daftar notifikasi',
          );
        }, batasMs: 4000);

        if (adaBelumDibaca.hitTestable().evaluate().isNotEmpty &&
            semuaDibaca.evaluate().isEmpty) {
          await r.langkah('Tandai semua dibaca', () async {
            await ketuk($, find.byTooltip('Tandai semua dibaca'), settlePolicy: SettlePolicy.noSettle);
            await tungguAtauGagal($, semuaDibaca, konteks: 'tandai semua dibaca');
          }, batasMs: 4000);
        }
      });
    },
  );

  patrolTest(
    'E2E-09 Edit profil lalu keluar akun',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-09',
        fitur: 'Akun',
        skenario: 'Ubah nama di Edit Profil, lalu keluar dari akun',
        langkah: [
          'Buka tab Akun, pilih "Edit Profil"',
          'Ubah nama lengkap, tekan "Simpan Perubahan"',
          'Tekan "Keluar dari Akun", konfirmasi "Keluar"',
        ],
        harapan: 'Profil tersimpan; setelah keluar, halaman login tampil',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        await r.langkah('Buka edit profil', () async {
          await ketuk($, find.text('Akun').hitTestable().last, settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(AkunScreen), konteks: 'akun');
          await ketuk($, find.text('Edit Profil'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.text('NAMA LENGKAP'), timeout: const Duration(seconds: 30), konteks: 'edit profil');
        }, batasMs: 4000);

        await r.langkah('Simpan perubahan profil', () async {
          final namaField = find
              .descendant(of: find.byType(EditProfileScreen), matching: find.byType(EditableText))
              .first;
          await $(namaField).enterText('${cfg.nama} Ubah');
          await ketuk($, find.text('Simpan Perubahan'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup($, pesan: 'Profil berhasil disimpan.', timeout: const Duration(seconds: 30));
          await tungguAtauGagal($, find.byType(AkunScreen), konteks: 'kembali ke akun');
        }, batasMs: 4000);

        await r.langkah('Keluar dari akun', () async {
          await ketuk($, find.text('Keluar dari Akun'));
          await ketuk($, find.text('Keluar'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(LoginScreen), timeout: const Duration(seconds: 30), konteks: 'logout');
        }, batasMs: 3000);
      });
    },
  );

  patrolTest(
    'E2E-10 Login dengan kata sandi salah lalu benar',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-10',
        fitur: 'Autentikasi',
        skenario: 'Login gagal dengan kata sandi salah, lalu login berhasil',
        langkah: [
          'Buka aplikasi (sudah keluar), pilih "Masuk"',
          'Isi email dan kata sandi salah, tekan "Masuk"',
          'Isi kata sandi benar, tekan "Masuk"',
        ],
        harapan: 'Muncul "Email atau password salah"; login benar membuka dashboard',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        final kolomLogin = find.descendant(
          of: find.byType(LoginScreen),
          matching: find.byType(EditableText),
        );

        await r.langkah('Buka halaman login', () async {
          if (find.byType(LoginScreen).evaluate().isEmpty) {
            await ketuk($, find.text('Masuk'), settlePolicy: SettlePolicy.noSettle);
          }
          await tungguAtauGagal($, find.byType(LoginScreen), konteks: 'login');
        });

        await r.langkah('Login dengan kata sandi salah', () async {
          await $(kolomLogin.at(0)).enterText(cfg.email);
          await $(kolomLogin.at(1)).enterText('SandiSalah123');
          await ketuk($, find.text('Masuk'), settlePolicy: SettlePolicy.noSettle);
          await tutupPopup(
            $,
            pesan: 'Email atau password salah',
            popupError: true,
            timeout: const Duration(seconds: 30),
          );
        }, batasMs: 4000);

        await r.langkah('Login berhasil sampai dashboard', () async {
          await $(kolomLogin.at(1)).enterText(cfg.password);
          await ketuk($, find.text('Masuk'), settlePolicy: SettlePolicy.noSettle);
          await tungguDashboard($);
        }, batasMs: 6000);

        expect(find.text(cfg.namaLahan), findsWidgets);
      });
    },
  );

  patrolTest(
    'E2E-11 Hapus lahan dari detail lahan',
    config: e2eConfig,
    timeout: _timeout,
    ($) async {
      final r = E2EReporter.start(
        id: 'E2E-11',
        fitur: 'Data Lahan',
        skenario: 'Hapus lahan terakhir dari halaman detail lahan (beserta jadwal dan riwayat scan)',
        langkah: [
          'Buka detail lahan dari dashboard',
          'Tekan ikon hapus, konfirmasi "Hapus"',
        ],
        harapan: 'Lahan hilang dari dashboard (data uji dibersihkan)',
      );
      await jalankanCase(r, () async {
        final cfg = await bukaAplikasi($, r);
        await r.langkah('Muat dashboard', () => tungguDashboard($), batasMs: 5000);

        await r.langkah('Hapus lahan sampai hilang dari dashboard', () async {
          await ketuk($, find.byTooltip('Lihat detail lahan'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal($, find.byType(LandDetailScreen), konteks: 'detail lahan');
          await ketuk($, find.byTooltip('Hapus lahan'));
          await tungguAtauGagal($, find.text('Hapus Lahan?'), konteks: 'konfirmasi hapus');
          await ketuk($, find.text('Hapus'), settlePolicy: SettlePolicy.noSettle);
          await tungguAtauGagal(
            $,
            find.text('Tambah Lahan Pertama'),
            timeout: const Duration(seconds: 30),
            konteks: 'dashboard tanpa lahan',
          );
        }, batasMs: 5000);

        expect(find.text(cfg.namaLahan), findsNothing);
      });
    },
  );
}

/// Mengetuk [tombol] sampai [tujuan] tampil. Dipakai untuk tombol yang
/// sebentar nonaktif saat gambar diproses (mis. "Gunakan Area").
Future<void> ketukSampai(
  PatrolIntegrationTester $,
  Finder tombol,
  Finder tujuan, {
  int percobaan = 4,
}) async {
  for (var i = 0; i < percobaan; i++) {
    await ketuk($, tombol, settlePolicy: SettlePolicy.noSettle);
    try {
      await tungguAtauGagal($, tujuan, timeout: const Duration(seconds: 5));
      return;
    } on Exception {
      if (i == percobaan - 1) rethrow;
    }
  }
}
