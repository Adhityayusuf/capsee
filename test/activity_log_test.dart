import 'package:flutter_test/flutter_test.dart';

import 'package:capsee/models/activity_log.dart';

void main() {
  test('maps server activity types to localized log categories', () {
    final siram = ActivityLog.fromMap({
      'jenis_aktivitas': 'siram',
      'deskripsi': 'Penyiraman selesai.',
      'terjadi_pada': '2026-01-02T03:04:00',
    });

    expect(siram.category, ActivityCategory.irrigation);
    expect(siram.badge, 'Penyiraman');
    expect(siram.description, 'Penyiraman selesai.');
    expect(siram.time, '2 Jan 2026 • 03:04');

    final kegiatan = ActivityLog.fromMap({
      'jenis_aktivitas': 'kegiatan_lain',
      'deskripsi': 'Pembersihan gulma.',
    });

    expect(kegiatan.category, ActivityCategory.other);
    expect(kegiatan.badge, 'Kegiatan Lain');
    expect(kegiatan.description, 'Pembersihan gulma.');
    expect(kegiatan.time, 'Waktu tidak tersedia');
  });
}
