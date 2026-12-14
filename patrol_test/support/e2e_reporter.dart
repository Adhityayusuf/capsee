// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:flutter/scheduler.dart';

/// Mencatat hasil langkah dan metrik performa selama satu test E2E.
///
/// Setiap catatan dicetak ke log sebagai satu baris `CAPSEE_E2E {json}`.
/// Baris ini dibaca dari logcat oleh `tool/e2e/run_e2e.py`, lalu diolah
/// menjadi laporan Excel. Jadi jangan ubah awalan [_prefix] tanpa mengubah
/// script tersebut.
class E2EReporter {
  E2EReporter._(this.caseId);

  static const _prefix = 'CAPSEE_E2E';

  /// Frame lebih lama dari ini dihitung "jank" (patokan layar 60 Hz).
  static const jankThresholdMs = 16.7;

  final String caseId;
  final List<FrameTiming> _frames = [];
  bool _listening = false;

  /// Mulai mencatat untuk satu test case. Dipanggil di awal setiap test.
  static E2EReporter start({
    required String id,
    required String fitur,
    required String skenario,
    required List<String> langkah,
    required String harapan,
  }) {
    final r = E2EReporter._(id);
    r._emit({
      'type': 'case',
      'id': id,
      'fitur': fitur,
      'skenario': skenario,
      'langkah': langkah,
      'harapan': harapan,
    });
    r._startFrames();
    return r;
  }

  void _startFrames() {
    if (_listening) return;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _listening = true;
  }

  void _onTimings(List<FrameTiming> timings) => _frames.addAll(timings);

  /// Menjalankan satu langkah test dan mencatat durasi serta hasilnya.
  ///
  /// [batasMs] adalah target waktu. Langkah yang lebih lama tetap lulus
  /// secara fungsional, tetapi ditandai "Lambat" di laporan.
  Future<T> langkah<T>(
    String nama,
    Future<T> Function() aksi, {
    int? batasMs,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final hasil = await aksi();
      sw.stop();
      _emit({
        'type': 'step',
        'id': caseId,
        'nama': nama,
        'ms': sw.elapsedMilliseconds,
        'batas_ms': batasMs,
        'ok': true,
      });
      return hasil;
    } catch (e) {
      sw.stop();
      _emit({
        'type': 'step',
        'id': caseId,
        'nama': nama,
        'ms': sw.elapsedMilliseconds,
        'batas_ms': batasMs,
        'ok': false,
        'error': _potong(e.toString(), 500),
      });
      rethrow;
    }
  }

  /// Mencatat satu angka performa, misalnya waktu analisis scan.
  void metrik(String nama, num nilai, {String satuan = 'ms', String? catatan}) {
    _emit({
      'type': 'metric',
      'id': caseId,
      'nama': nama,
      'nilai': nilai,
      'satuan': satuan,
      'catatan': ?catatan,
    });
  }

  /// Mengirim ringkasan frame (build + raster) selama test. Dipanggil di
  /// akhir test, juga saat test gagal.
  Future<void> selesai() async {
    // FrameTiming dikirim engine per batch, beri jeda agar batch terakhir masuk.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (_listening) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      _listening = false;
    }
    if (_frames.isEmpty) {
      _emit({'type': 'frames', 'id': caseId, 'jumlah': 0});
      return;
    }
    double ms(Duration d) => d.inMicroseconds / 1000.0;
    final build = _frames.map((f) => ms(f.buildDuration)).toList();
    final raster = _frames.map((f) => ms(f.rasterDuration)).toList();
    final total = _frames.map((f) => ms(f.totalSpan)).toList()..sort();
    final jank = total.where((t) => t > jankThresholdMs).length;
    _emit({
      'type': 'frames',
      'id': caseId,
      'jumlah': _frames.length,
      'build_avg_ms': _bulat(_rata(build)),
      'raster_avg_ms': _bulat(_rata(raster)),
      'total_avg_ms': _bulat(_rata(total)),
      'total_p90_ms': _bulat(_persentil(total, 0.90)),
      'total_max_ms': _bulat(total.last),
      'jank': jank,
      'jank_pct': _bulat(jank * 100 / _frames.length),
    });
  }

  void _emit(Map<String, Object?> data) {
    print('$_prefix ${jsonEncode(data)}');
  }

  static double _rata(List<double> xs) =>
      xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;

  static double _persentil(List<double> sorted, double p) {
    if (sorted.isEmpty) return 0;
    final i = ((sorted.length - 1) * p).round();
    return sorted[i];
  }

  static double _bulat(double v) => (v * 100).roundToDouble() / 100;

  static String _potong(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max)}…';
}
