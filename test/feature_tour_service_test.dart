import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:capsee/services/feature_tour_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FeatureTourService', () {
    test('install/build baru: coach mark tutorial tampil', () async {
      SharedPreferences.setMockInitialValues({});

      expect(await FeatureTourService.shouldShow('dashboard'), isTrue);
      expect(await FeatureTourService.shouldShow('akun'), isTrue);
    });

    test('lewati semua: seluruh tutorial tidak muncul lagi', () async {
      SharedPreferences.setMockInitialValues({});
      await FeatureTourService.skipAll();

      for (final page in FeatureTourService.allPageKeys) {
        expect(
          await FeatureTourService.shouldShow(page),
          isFalse,
          reason: 'halaman "$page" seharusnya sudah ditandai selesai',
        );
      }
    });

    test('akun baru melihat tutorial lagi walau perangkat sudah dilewati',
        () async {
      SharedPreferences.setMockInitialValues({});
      await FeatureTourService.mulaiAkunBaru('lama@example.com');
      await FeatureTourService.skipAll();
      expect(await FeatureTourService.shouldShow('dashboard'), isFalse);

      await FeatureTourService.mulaiAkunBaru('baru@example.com');

      expect(await FeatureTourService.shouldShow('dashboard'), isTrue);
      expect(await FeatureTourService.shouldShow('akun'), isTrue);
    });

    test('akun yang sama tetap tersembunyi setelah pindah akun dan kembali',
        () async {
      SharedPreferences.setMockInitialValues({});
      await FeatureTourService.mulaiAkunBaru('a@example.com');
      await FeatureTourService.skipAll();

      // Akun lain memakai perangkat yang sama.
      await FeatureTourService.syncAccount('b@example.com');
      expect(await FeatureTourService.shouldShow('dashboard'), isTrue);

      // Pemilik akun pertama masuk lagi → statusnya dipulihkan.
      await FeatureTourService.syncAccount('a@example.com');
      expect(await FeatureTourService.shouldShow('dashboard'), isFalse);
      expect(await FeatureTourService.shouldShow('lahan'), isFalse);
    });

    test('update aplikasi: status lama tanpa akun diwariskan', () async {
      SharedPreferences.setMockInitialValues({
        FeatureTourService.completedPagesKey: <String>['dashboard', 'lahan'],
      });

      await FeatureTourService.syncAccount('a@example.com');

      expect(await FeatureTourService.shouldShow('dashboard'), isFalse);
      expect(await FeatureTourService.shouldShow('lahan'), isFalse);
      expect(await FeatureTourService.shouldShow('akun'), isTrue);
    });

    test('dariProfil memakai id lalu fallback ke email', () {
      expect(FeatureTourService.dariProfil(null), isEmpty);
      expect(FeatureTourService.dariProfil({'email': 'a@b.c'}), 'a@b.c');
      expect(
        FeatureTourService.dariProfil({'id': 7, 'email': 'a@b.c'}),
        '7',
      );
    });
  });
}
