import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:capsee/main.dart';
import 'package:capsee/models/land_data.dart';
import 'package:capsee/screens/lahan/detail_lahan_screen.dart';
import 'package:capsee/screens/lahan/tambah_lahan_page.dart';

void main() {
  testWidgets('Capsee membuka splash lalu halaman register', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const CapseeApp());

    expect(find.text('Capsee'), findsOneWidget);
    expect(find.text('Versi 1.0.0'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('Daftar Akun Capsee'), findsOneWidget);
  });

  testWidgets('Dashboard membuka tambah lahan dan tab jadwal', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TambahLahanPage()));
    expect(find.text('Tambah Data Lahan'), findsOneWidget);

    // Drain timer pending dari FeatureTour TambahLahanPage (timeout 3 detik
    // setelah jeda 350ms) sebelum mengganti widget root.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
    }

    await tester.pumpWidget(
      MaterialApp(
        home: LandDetailScreen(
          land: LandData(
            name: 'Petak Cabai Rawit Blok A',
            province: 'Jawa Barat',
            city: 'Bandung Barat',
            district: 'Lembang',
            plantAgeMonths: 3,
            lastWatered: DateTime(2024, 10, 26),
            lastFertilized: DateTime(2024, 10, 24),
            fertilizeIntervalWeeks: 1,
          ),
        ),
      ),
    );
    // Tab awal detail lahan adalah Riwayat.
    expect(find.text('Riwayat belum dapat dimuat'), findsOneWidget);
    expect(find.text('Tanaman Sehat & Bebas Hama'), findsNothing);

    await tester.tap(find.text('Jadwal'));
    await tester.pump();
    expect(find.text('Jadwal & Cuaca'), findsOneWidget);
    expect(find.text('Prakiraan & agenda harian'), findsOneWidget);

    await tester.tap(find.text('Scan'));
    await tester.pump();
    expect(find.text('Gambar Scan'), findsOneWidget);
    expect(find.text('Scan Tanaman'), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);
    expect(find.text('Buah'), findsOneWidget);

    // Drain timer pending dari FeatureTour LandDetailScreen.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
  });

  testWidgets('Detail lahan bisa dibuka langsung pada tab Scan', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LandDetailScreen(
          initialTab: 0,
          land: LandData(
            id: 'lahan-scan-test',
            name: 'Petak Cabai Blok B',
            province: 'Jawa Barat',
            city: 'Bandung Barat',
            district: 'Lembang',
            plantAgeMonths: 3,
            lastWatered: DateTime(2024, 10, 26),
            lastFertilized: DateTime(2024, 10, 24),
            fertilizeIntervalWeeks: 1,
          ),
        ),
      ),
    );

    expect(find.text('Gambar Scan'), findsOneWidget);
    expect(find.text('Hasil Scan Terakhir'), findsNothing);

    // Drain timer pending (mis. retry FeatureTour) agar test binding bersih.
    // FeatureTour.start memakai timeout 3 detik setelah jeda 350ms.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
  });
}
