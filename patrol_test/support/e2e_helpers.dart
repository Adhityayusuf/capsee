import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:capsee/main.dart';
import 'package:capsee/screens/auth/lengkapi_identitas_screen.dart';
import 'package:capsee/screens/auth/login_screen.dart';
import 'package:capsee/screens/auth/register_screen.dart';
import 'package:capsee/services/api_client.dart';
import 'package:capsee/services/feature_tour_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'e2e_reporter.dart';

/// Konfigurasi Patrol untuk semua test E2E Capsee.
///
/// `trySettle` dengan batas pendek: beberapa layar punya
/// CircularProgressIndicator yang berputar terus, jadi menunggu "settle"
/// penuh hanya membuang waktu dan mengacaukan ukuran durasi langkah.
const e2eConfig = PatrolTesterConfig(
  existsTimeout: Duration(seconds: 20),
  visibleTimeout: Duration(seconds: 20),
  settleTimeout: Duration(seconds: 3),
  settlePolicy: SettlePolicy.trySettle,
  printLogs: true,
);

/// Folder data uji di perangkat. Diisi oleh `tool/e2e/run_e2e.py`
/// (config.json + gambar scan). Folder internal dipakai bila `run-as`
/// tersedia; folder eksternal milik aplikasi dipakai sebagai cadangan.
const _folderData = [
  '/data/user/0/id.capsee.app/files/e2e',
  '/storage/emulated/0/Android/data/id.capsee.app/files/e2e',
];

/// Data yang dibagi antar test: akun uji, nama lahan, dan alamat backend.
class E2EConfig {
  E2EConfig({
    required this.folder,
    required this.runId,
    required this.email,
    required this.password,
    required this.nama,
    required this.namaLahan,
    required this.noHp,
    required this.provinsi,
    required this.kota,
    required this.kecamatan,
    this.baseUrl,
  });

  final String folder;
  final String runId;
  final String email;
  final String password;
  final String nama;
  final String namaLahan;
  final String noHp;
  final String provinsi;
  final String kota;
  final String kecamatan;
  final String? baseUrl;

  String get gambarScan => '$folder/scan_buah_antraknosa.jpg';

  /// Lahan kedua, dibuat dan dihapus lewat tab Lahan (E2E-03, E2E-04).
  String get namaLahan2 => '$namaLahan B';

  static Future<E2EConfig> load() async {
    for (final folder in _folderData) {
      final file = File('$folder/config.json');
      if (!file.existsSync()) continue;
      final m = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      String s(String k, String d) {
        final v = m[k];
        return (v == null || v.toString().trim().isEmpty) ? d : v.toString();
      }

      final runId = s('runId', 'lokal');
      final base = (m['baseUrl'] ?? '').toString().trim();
      return E2EConfig(
        folder: folder,
        runId: runId,
        email: s('email', 'e2e.$runId@capsee.test'),
        password: s('password', 'CapseeE2E#2026'),
        nama: s('nama', 'Petani E2E'),
        namaLahan: s('namaLahan', 'Lahan E2E $runId'),
        noHp: s('noHp', '081234567890'),
        provinsi: s('provinsi', 'JAWA TIMUR'),
        kota: s('kota', 'KOTA MALANG'),
        kecamatan: s('kecamatan', 'LOWOKWARU'),
        baseUrl: base.isEmpty ? null : base,
      );
    }
    throw StateError(
      'config.json E2E tidak ditemukan di ${_folderData.join(' / ')}. '
      'Jalankan test lewat: python tool/e2e/run_e2e.py',
    );
  }
}

/// Semua halaman yang punya tur fitur (showcaseview). Tur ditandai selesai
/// sebelum aplikasi dibuka, karena overlay tur menghalangi ketukan.
const _halamanTur = [
  'dashboard',
  'tambah_lahan',
  'detail_lahan',
  'jadwal',
  'riwayat_scan',
  'lahan',
  'notifikasi',
  'akun',
  'bantuan_faq',
];

/// Menyalakan aplikasi seperti `main()` dan menunggu layar pertama.
///
/// Mencatat dua metrik: waktu sampai frame pertama, dan waktu sampai
/// layar pertama yang bisa dipakai (register/login/identitas/dashboard).
Future<E2EConfig> bukaAplikasi(
  PatrolIntegrationTester $,
  E2EReporter r, {
  Duration tungguIzin = const Duration(seconds: 2),
}) async {
  final cfg = await E2EConfig.load();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(FeatureTourService.completedPagesKey, _halamanTur);
  if (cfg.baseUrl != null) await setCustomBaseUrl(cfg.baseUrl);

  final sw = Stopwatch()..start();
  await r.langkah('Buka aplikasi sampai layar pertama', () async {
    await $.pumpWidget(await createApp());
    r.metrik('Waktu sampai frame pertama', sw.elapsedMilliseconds);

    // main.dart meminta izin notifikasi saat start (Android 13+).
    if (await $.platform.mobile.isPermissionDialogVisible(timeout: tungguIzin)) {
      await $.platform.mobile.grantPermissionWhenInUse();
    }
    await tungguSalahSatu($, [
      find.byType(RegisterScreen),
      find.byType(LoginScreen),
      find.byType(LengkapiIdentitasScreen),
      find.text('Lahan terdaftar'),
    ], timeout: const Duration(seconds: 40), konteks: 'layar pertama');
  }, batasMs: 8000);
  r.metrik(
    'Waktu buka aplikasi sampai layar pertama',
    sw.elapsedMilliseconds,
    catatan: 'Termasuk splash 2,2 detik',
  );
  return cfg;
}

/// Menunggu dashboard selesai memuat data, lalu menutup dialog
/// "Jadwal Hari Ini" bila muncul.
Future<void> tungguDashboard(PatrolIntegrationTester $) async {
  await tungguAtauGagal(
    $,
    find.text('Lahan terdaftar'),
    timeout: const Duration(seconds: 40),
    konteks: 'dashboard',
  );
  await tenangkanDashboard($);
}

/// Dialog jadwal muncul ~0,9 detik setelah data dashboard dimuat.
/// Tunggu sebentar agar dialog tidak menutupi ketukan berikutnya.
Future<void> tenangkanDashboard(PatrolIntegrationTester $) async {
  for (var i = 0; i < 25; i++) {
    await $.tester.pump(const Duration(milliseconds: 100));
    if (find.text('Jadwal Hari Ini').evaluate().isNotEmpty) {
      await $('Nanti').tap();
      return;
    }
  }
}

/// Menunggu salah satu [finders] tampil. Gagal lebih cepat dengan pesan
/// jelas jika popup error aplikasi ("Terjadi Kesalahan") muncul.
Future<int> tungguSalahSatu(
  PatrolIntegrationTester $,
  List<Finder> finders, {
  Duration timeout = const Duration(seconds: 20),
  String konteks = '',
  bool abaikanError = false,
}) async {
  final batas = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(batas)) {
    for (var i = 0; i < finders.length; i++) {
      if (_ada(finders[i].hitTestable())) return i;
    }
    if (!abaikanError) _gagalJikaPopupError(konteks);
    await $.tester.pump(const Duration(milliseconds: 100));
  }
  throw TimeoutException(
    'Menunggu $konteks lebih dari ${timeout.inSeconds} detik: '
    '${finders.map((f) => f.describeMatch(Plurality.one)).join(' / ')}',
  );
}

Future<void> tungguAtauGagal(
  PatrolIntegrationTester $,
  Finder target, {
  Duration timeout = const Duration(seconds: 20),
  String konteks = '',
  bool abaikanError = false,
}) => tungguSalahSatu(
  $,
  [target],
  timeout: timeout,
  konteks: konteks,
  abaikanError: abaikanError,
);

void _gagalJikaPopupError(String konteks) {
  final judul = find.text('Terjadi Kesalahan');
  if (judul.evaluate().isEmpty) return;
  final dialog = find.ancestor(of: judul, matching: find.byType(AlertDialog));
  final pesan = find
      .descendant(of: dialog, matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data ?? '')
      .where((t) => t.isNotEmpty && t != 'Terjadi Kesalahan' && t != 'Mengerti')
      .join(' ');
  throw StateError('Aplikasi menampilkan error saat $konteks: $pesan');
}

/// Menunggu [target] ada di widget tree (boleh di luar layar, mis. item list
/// yang perlu digulir).
Future<void> tungguAda(
  PatrolIntegrationTester $,
  Finder target, {
  Duration timeout = const Duration(seconds: 20),
  String konteks = '',
}) async {
  final batas = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(batas)) {
    if (_ada(target)) return;
    _gagalJikaPopupError(konteks);
    await $.tester.pump(const Duration(milliseconds: 100));
  }
  throw TimeoutException('Menunggu $konteks lebih dari ${timeout.inSeconds} detik');
}

/// Menutup popup sukses/info aplikasi (tombol "Mengerti").
///
/// Set [popupError] ke true untuk skenario negatif yang memang mengharapkan
/// popup "Terjadi Kesalahan".
Future<void> tutupPopup(
  PatrolIntegrationTester $, {
  String? pesan,
  Duration timeout = const Duration(seconds: 20),
  bool popupError = false,
}) async {
  if (pesan != null) {
    await tungguAtauGagal(
      $,
      find.text(pesan),
      timeout: timeout,
      konteks: pesan,
      abaikanError: popupError,
    );
  }
  await $('Mengerti').tap();
}

/// Kolom input berdasarkan teks petunjuk (hint) di dalamnya.
///
/// Sengaja tanpa `.first`: finder `.first` di flutter_test melempar
/// "Bad state: No element" bila belum ada elemen, sehingga tidak bisa
/// dipakai untuk menunggu.
Finder kolom(String hint) =>
    find.ancestor(of: find.text(hint), matching: find.byType(TextField));

/// Scrollable vertikal paling atas yang sedang terlihat.
Finder get _scrollAktif => find
    .byWidgetPredicate(
      (w) =>
          w is Scrollable &&
          (w.axisDirection == AxisDirection.down ||
              w.axisDirection == AxisDirection.up),
    )
    .hitTestable();

/// Menggulir sampai [target] terlihat, lalu mengetuknya.
Future<void> ketuk(
  PatrolIntegrationTester $,
  Finder target, {
  SettlePolicy? settlePolicy,
}) async {
  await _tampilkan($, target);
  await $(target).tap(settlePolicy: settlePolicy);
}

/// Mengisi kolom berdasarkan hint, menggulir dulu bila perlu.
Future<void> isi(PatrolIntegrationTester $, String hint, String teks) async {
  final f = kolom(hint);
  await _tampilkan($, f, gulirKe: find.text(hint));
  await $(f).enterText(teks);
}

/// Memastikan [target] terlihat di layar: bila sudah dibangun tapi di luar
/// layar, digulir dengan ensureVisible; bila belum dibangun (list lazy),
/// digulir oleh Patrol sampai muncul.
Future<void> _tampilkan(
  PatrolIntegrationTester $,
  Finder target, {
  Finder? gulirKe,
}) async {
  if (_ada(target.hitTestable())) return;
  if (_ada(target)) {
    await $.tester.ensureVisible(target.first);
    await $.tester.pump(const Duration(milliseconds: 300));
    return;
  }
  final scroll = _scrollAktif;
  if (_ada(scroll)) {
    await $(gulirKe ?? target).scrollTo(view: scroll.first);
  }
}

/// Aman untuk finder `.first` / `.last` yang belum punya elemen.
bool _ada(Finder f) {
  try {
    return f.evaluate().isNotEmpty;
  } on StateError {
    return false;
  }
}

/// Mengaktifkan input wilayah manual (tanpa API wilayah pihak ketiga) lalu
/// mengisinya. Dipakai di Lengkapi Identitas dan Tambah Lahan.
Future<void> isiWilayahManual(PatrolIntegrationTester $, E2EConfig cfg) async {
  final kolomProvinsi = find.text('Tulis provinsi (offline)');
  if (kolomProvinsi.evaluate().isEmpty) {
    await ketuk($, find.text('Isi manual (offline)'));
  }
  await isi($, 'Tulis provinsi (offline)', cfg.provinsi);
  await isi($, 'Tulis kota/kabupaten (offline)', cfg.kota);
  await isi($, 'Tulis kecamatan (offline)', cfg.kecamatan);
}

/// Menjalankan [body] dan memastikan ringkasan frame tetap terkirim
/// walaupun test gagal.
Future<void> jalankanCase(
  E2EReporter r,
  Future<void> Function() body,
) async {
  try {
    await body();
  } finally {
    await r.selesai();
  }
}
