import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan status tutorial coach mark pop-up per halaman.
///
/// Status disimpan **per akun** supaya:
/// - pengguna baru (akun baru) dan install/build baru → tutorial tampil;
/// - akun yang sudah pernah menyelesaikan atau melewati tutorial →
///   tidak tampil lagi, sampai aplikasi di-install ulang atau pengguna
///   memakai akun baru.
class FeatureTourService {
  FeatureTourService._();

  static const completedPagesKey = 'feature_tour_completed_pages';
  static const accountKey = 'feature_tour_account';

  /// Semua page key coach mark yang ada di aplikasi.
  ///
  /// Dipakai [skipAll] supaya satu tombol "Lewati Semua" langsung
  /// menutup seluruh tutorial tanpa perlu dilewati satu per satu.
  static const allPageKeys = [
    'dashboard',
    'riwayat_scan',
    'lahan',
    'notifikasi',
    'akun',
    'bantuan_faq',
    'detail_lahan',
    'jadwal',
    'tambah_lahan',
  ];

  /// Gabungkan nama key dasar dengan akun aktif.
  /// Sebelum ada akun (mis. tes atau sebelum login) memakai key lama
  /// tanpa akun agar status lama tetap terbaca.
  static String _kunci(String base, String akun) =>
      akun.isEmpty ? base : '$base::$akun';

  static String _akunAktif(SharedPreferences prefs) =>
      prefs.getString(accountKey) ?? '';

  // ─────────────────────────── Akun ───────────────────────────

  /// Ambil pengenal akun dari profil backend (utamakan id, fallback email).
  static String dariProfil(Map<String, dynamic>? profil) {
    if (profil == null) return '';
    final id = (profil['id'] ?? '').toString().trim();
    if (id.isNotEmpty) return id;
    return (profil['email'] ?? '').toString().trim();
  }

  /// Sinkronkan status tutorial dengan akun yang sedang aktif.
  ///
  /// Dipanggil setelah login dan saat dashboard memuat profil:
  /// - belum pernah menyimpan akun (install baru / update aplikasi) →
  ///   adopsi akun ini; bila ada status tutorial lama tanpa akun, status
  ///   itu diwariskan agar pengguna lama tidak melihat tutorial berulang;
  /// - akun berganti → pakai status milik akun tersebut (kosong bila belum
  ///   pernah, sehingga akun baru selalu melihat tutorial).
  static Future<void> syncAccount(String? accountId) async {
    final id = (accountId ?? '').trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final tersimpan = prefs.getString(accountKey);
    if (tersimpan == id) return;
    await prefs.setString(accountKey, id);
    if (tersimpan == null) await _warisiStatusLama(prefs, id);
  }

  /// Mulai status tutorial kosong untuk akun hasil registrasi baru.
  ///
  /// Dipanggil dari layar register: akun baru = tutorial tampil dari awal,
  /// tidak mewarisi status akun sebelumnya di perangkat yang sama.
  static Future<void> mulaiAkunBaru(String? accountId) async {
    final id = (accountId ?? '').trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(accountKey, id);
    await prefs.setStringList(_kunci(completedPagesKey, id), const <String>[]);
  }

  /// Wariskan status tutorial lama (format sebelum ada per-akun) ke akun
  /// pertama yang diketahui, agar pengguna lama tidak melihat tutorial
  /// berulang setelah update. Instalasi baru tidak punya status lama,
  /// sehingga tutorial tetap tampil.
  static Future<void> _warisiStatusLama(
    SharedPreferences prefs,
    String id,
  ) async {
    final halamanLama = prefs.getStringList(completedPagesKey);
    if (halamanLama == null) return;

    final halamanBaru = _kunci(completedPagesKey, id);
    if (!prefs.containsKey(halamanBaru)) {
      await prefs.setStringList(halamanBaru, halamanLama);
    }
  }

  // ─────────────────── Coach mark per halaman ───────────────────

  static Future<bool> shouldShow(String pageKey) async {
    final prefs = await SharedPreferences.getInstance();
    final akun = _akunAktif(prefs);
    return !_completedPages(prefs, akun).contains(pageKey);
  }

  static Future<void> markCompleted(String pageKey) async {
    final prefs = await SharedPreferences.getInstance();
    final akun = _akunAktif(prefs);
    final completed = _completedPages(prefs, akun);
    if (completed.add(pageKey)) {
      await _saveCompletedPages(prefs, akun, completed);
    }
  }

  static Future<void> resetPage(String pageKey) async {
    final prefs = await SharedPreferences.getInstance();
    final akun = _akunAktif(prefs);
    final completed = _completedPages(prefs, akun);
    if (completed.remove(pageKey)) {
      await _saveCompletedPages(prefs, akun, completed);
    }
  }

  /// Dipakai untuk pengujian manual atau mengulang semua tutorial
  /// milik akun yang sedang aktif.
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    final akun = _akunAktif(prefs);
    await prefs.remove(_kunci(completedPagesKey, akun));
  }

  static Set<String> _completedPages(SharedPreferences prefs, String akun) {
    return {...?prefs.getStringList(_kunci(completedPagesKey, akun))};
  }

  static Future<void> _saveCompletedPages(
    SharedPreferences prefs,
    String akun,
    Set<String> completed,
  ) async {
    await prefs.setStringList(
      _kunci(completedPagesKey, akun),
      completed.toList(),
    );
  }

  // ─────────────────────────── Lewati semua ───────────────────────────

  /// Lewati SEMUA tutorial sekaligus: seluruh coach mark per halaman
  /// ditandai selesai untuk akun aktif, sehingga tidak akan muncul
  /// otomatis lagi — kecuali aplikasi di-install ulang atau pengguna
  /// memakai akun baru.
  static Future<void> skipAll() async {
    final prefs = await SharedPreferences.getInstance();
    final akun = _akunAktif(prefs);
    final completed = _completedPages(prefs, akun);
    completed.addAll(allPageKeys);
    await _saveCompletedPages(prefs, akun, completed);
  }

  /// Alias [skipAll] dengan nama yang dipakai develop/test baru.
  /// Perilakunya sama: seluruh tutorial ditandai selesai untuk akun aktif.
  static Future<void> markAllCompleted() => skipAll();
}
