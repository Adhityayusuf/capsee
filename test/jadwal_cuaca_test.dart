import 'dart:convert';

import 'package:capsee/core/app_theme.dart';
import 'package:capsee/screens/lahan/tab_jadwal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _tanggalIso(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Widget _halaman(String idLahan) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: TabJadwal(idLahan: idLahan)),
);

Future<void> _tungguMuat(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('Jadwal memakai cache saat API cuaca & jadwal gagal', (
    tester,
  ) async {
    final sekarang = DateTime.now();
    final tanggal = _tanggalIso(sekarang);

    SharedPreferences.setMockInitialValues({
      'feature_tour_completed_pages': <String>['jadwal'],
      'cuaca_cache_lahan-uji': jsonEncode({
        'at': sekarang.toIso8601String(),
        'data': {
          'sumber': 'Open-Meteo',
          'lokasi': {'kecamatan': 'Dlingo', 'kota_kabupaten': 'Bantul'},
          'prakiraan': [
            {
              'waktu_lokal': '$tanggal 12:00:00',
              'suhu': 29,
              'suhu_max': 31,
              'suhu_min': 24,
              'kelembapan': 80,
              'cuaca': 'Cerah Berawan',
              'ikon': 'cloud_rounded',
              'kecepatan_angin': 8,
              'kemungkinan_hujan': false,
              'kemungkinan_hujan_persen': 20,
              'curah_hujan_mm': 0.4,
            },
          ],
        },
      }),
      'jadwal_cache_lahan-uji': jsonEncode({
        'at': sekarang.toIso8601String(),
        'siram': [
          {'id': 's1', 'tanggal_jadwal': tanggal, 'status': 'pending'},
        ],
        'pupuk': [
          {
            'id': 'p1',
            'tanggal_jadwal': tanggal,
            'jenis_pupuk': 'NPK',
            'status': 'pending',
          },
        ],
        'kegiatan': [
          {
            'id': 'k1',
            'nama_kegiatan': 'Cek hama',
            'tanggal_jadwal': tanggal,
            'deskripsi': 'Periksa daun',
            'status': 'pending',
          },
        ],
      }),
    });

    await tester.pumpWidget(_halaman('lahan-uji'));
    await _tungguMuat(tester);

    expect(find.text('Jadwal & Cuaca'), findsOneWidget);
    expect(find.text('Cerah Berawan'), findsOneWidget);
    expect(find.textContaining('Menampilkan data tersimpan'), findsOneWidget);
    expect(find.textContaining('3 agenda'), findsOneWidget);

    // Buka detail hari ini: agenda siram, pupuk, dan kegiatan tampil.
    await tester.tap(find.text('Cerah Berawan'));
    await tester.pump();
    expect(find.text('Penyiraman'), findsOneWidget);
    expect(find.text('Pemupukan • NPK'), findsOneWidget);
    expect(find.text('Cek hama'), findsOneWidget);
  });

  testWidgets('Jadwal menampilkan error + Coba lagi tanpa cache', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'feature_tour_completed_pages': <String>['jadwal'],
    });

    await tester.pumpWidget(_halaman('lahan-tanpa-cache'));
    await _tungguMuat(tester);

    expect(find.text('Cuaca tidak tersedia'), findsOneWidget);
    expect(find.text('Jadwal lahan tidak tersedia'), findsOneWidget);
    expect(find.text('Coba lagi'), findsNWidgets(2));
    expect(find.text('Cuaca belum tersedia'), findsNothing);
    expect(
      find.textContaining('Jadwal tidak tersedia. Silakan perbarui jadwal'),
      findsOneWidget,
    );
  });

  testWidgets('Jadwal berikutnya tidak dibatasi 14 hari kalender', (
    tester,
  ) async {
    final sekarang = DateTime.now();
    final jauh = sekarang.add(const Duration(days: 21));

    SharedPreferences.setMockInitialValues({
      'feature_tour_completed_pages': <String>['jadwal'],
      'cuaca_cache_lahan-jauh': jsonEncode({
        'at': sekarang.toIso8601String(),
        'data': {'sumber': 'Open-Meteo', 'prakiraan': []},
      }),
      'jadwal_cache_lahan-jauh': jsonEncode({
        'at': sekarang.toIso8601String(),
        'siram': [
          {
            'id': 's-jauh',
            'tanggal_jadwal': _tanggalIso(jauh),
            'status': 'pending',
          },
        ],
        'pupuk': [],
        'kegiatan': [],
      }),
    });

    await tester.pumpWidget(_halaman('lahan-jauh'));
    await _tungguMuat(tester);

    // Kartu tanggal jauh tetap muncul walau di luar prakiraan 14 hari.
    expect(find.text('Di luar prakiraan cuaca'), findsOneWidget);
    expect(find.textContaining('1 agenda'), findsOneWidget);
  });
}
