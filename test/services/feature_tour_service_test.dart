import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:capsee/services/feature_tour_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('markAllCompleted skips every tutorial page', () async {
    await FeatureTourService.markAllCompleted();

    for (final pageKey in [
      'dashboard',
      'riwayat_scan',
      'lahan',
      'notifikasi',
      'akun',
      'detail_lahan',
      'jadwal',
      'tambah_lahan',
      'bantuan_faq',
    ]) {
      expect(await FeatureTourService.shouldShow(pageKey), isFalse);
    }
  });
}
