import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'font_scale_scope.dart';

/// Penyimpanan preferensi tampilan (tema & ukuran huruf) berbasis SharedPreferences.
class AppearancePreferences {
  AppearancePreferences._();

  static const String themeModeKey = 'app_theme_mode';
  static const String fontScaleKey = 'app_font_scale';

  /// Memuat preferensi tema dan ukuran huruf tersimpan, dengan fallback aman.
  static Future<({ThemeMode themeMode, AppFontSize fontSize})> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(themeModeKey);
    final savedFont = prefs.getString(fontScaleKey);

    final themeMode = ThemeMode.values.firstWhere(
      (e) => e.name == savedTheme,
      orElse: () => ThemeMode.light,
    );
    final fontSize = AppFontSize.values.firstWhere(
      (e) => e.name == savedFont,
      orElse: () => AppFontSize.normal,
    );

    return (themeMode: themeMode, fontSize: fontSize);
  }

  /// Menyimpan preferensi tema dan/atau ukuran huruf ke SharedPreferences.
  static Future<void> save({
    ThemeMode? themeMode,
    AppFontSize? fontSize,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (themeMode != null) {
      await prefs.setString(themeModeKey, themeMode.name);
    }
    if (fontSize != null) {
      await prefs.setString(fontScaleKey, fontSize.name);
    }
  }
}
