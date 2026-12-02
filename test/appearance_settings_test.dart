import 'package:capsee/core/app_text.dart';
import 'package:capsee/core/appearance_preferences.dart';
import 'package:capsee/core/font_scale_scope.dart';
import 'package:capsee/core/theme_mode_scope.dart';
import 'package:capsee/screens/akun/akun_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppearancePreferences', () {
    test('memakai nilai default saat SharedPreferences kosong atau rusak', () async {
      SharedPreferences.setMockInitialValues({
        AppearancePreferences.themeModeKey: 'invalid_mode',
        AppearancePreferences.fontScaleKey: 'unknown_size',
      });

      final loaded = await AppearancePreferences.load();
      expect(loaded.themeMode, ThemeMode.light);
      expect(loaded.fontSize, AppFontSize.normal);
    });

    test('menyimpan dan memuat tema serta ukuran huruf dengan benar', () async {
      SharedPreferences.setMockInitialValues({});

      await AppearancePreferences.save(
        themeMode: ThemeMode.dark,
        fontSize: AppFontSize.besar,
      );

      final loaded = await AppearancePreferences.load();
      expect(loaded.themeMode, ThemeMode.dark);
      expect(loaded.fontSize, AppFontSize.besar);
    });
  });

  group('FontScaleScope & AkunScreen tampilan', () {
    testWidgets('mengubah skala ukuran teks via FontScaleScope', (tester) async {
      final fontNotifier = ValueNotifier(AppFontSize.normal);
      double? measuredSize;

      await tester.pumpWidget(
        FontScaleScope(
          notifier: fontNotifier,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                measuredSize = AppText.scaledSize(context, 16);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(measuredSize, 16.0);

      fontNotifier.value = AppFontSize.ekstraBesar;
      await tester.pump();
      expect(measuredSize, 20.0);

      fontNotifier.dispose();
    });

    testWidgets('simpan pengaturan tampilan menyimpan pilihan, tutup tanpa simpan membatalkan pratinjau', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final themeNotifier = ValueNotifier(ThemeMode.light);
      final fontNotifier = ValueNotifier(AppFontSize.normal);

      await tester.pumpWidget(
        ThemeModeScope(
          notifier: themeNotifier,
          child: FontScaleScope(
            notifier: fontNotifier,
            child: const MaterialApp(
              home: AkunScreen(isActive: false),
            ),
          ),
        ),
      );
      await tester.pump();

      // Buka modal Ukuran Teks & Tema
      await tester.tap(find.text('Ukuran Teks & Tema'));
      await tester.pumpAndSettle();

      // Pilih Gelap + Ekstra Besar sebagai pratinjau lalu tutup tanpa simpan
      await tester.tap(find.text('Gelap'));
      await tester.tap(find.text('Ekstra Besar'));
      await tester.pumpAndSettle();
      expect(themeNotifier.value, ThemeMode.dark);
      expect(fontNotifier.value, AppFontSize.ekstraBesar);

      // Tutup modal dengan back / tap barrier
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(themeNotifier.value, ThemeMode.light);
      expect(fontNotifier.value, AppFontSize.normal);

      // Buka lagi, pilih Besar + Gelap, lalu klik Simpan & Terapkan
      await tester.tap(find.text('Ukuran Teks & Tema'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelap'));
      await tester.tap(find.text('Besar'));
      await tester.pumpAndSettle();

      final saveBtn = find.text('Simpan & Terapkan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(themeNotifier.value, ThemeMode.dark);
      expect(fontNotifier.value, AppFontSize.besar);

      final persisted = await AppearancePreferences.load();
      expect(persisted.themeMode, ThemeMode.dark);
      expect(persisted.fontSize, AppFontSize.besar);

      themeNotifier.dispose();
      fontNotifier.dispose();
    });
  });
}
