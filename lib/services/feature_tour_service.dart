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

  static Future<void> markAllCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final completed = await _completedPages(prefs)
      ..addAll(_allPageKeys);
    await _saveCompletedPages(prefs, completed);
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

  static Future<Set<String>> _completedPages([
    SharedPreferences? prefs,
  ]) async {
    final storage = prefs ?? await SharedPreferences.getInstance();
    return {...?storage.getStringList(completedPagesKey)};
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
}
