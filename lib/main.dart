import 'package:flutter/material.dart';

import 'core/app_theme.dart';
import 'core/appearance_preferences.dart';
import 'core/font_scale_scope.dart';
import 'core/theme_mode_scope.dart';
import 'screens/splash/splash_screen.dart';
import 'services/api_client.dart';
import 'services/local_notification_service.dart';
import 'widgets/feature_tour.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await createApp());
}

/// Inisialisasi layanan lalu membuat widget root aplikasi.
///
/// Dipisah dari [main] agar E2E test (Patrol, di `patrol_test/`) bisa
/// menyalakan aplikasi yang sama tanpa memanggil `runApp()` dan
/// `WidgetsFlutterBinding.ensureInitialized()`, yang dilarang di dalam test.
Future<CapseeApp> createApp() async {
  await initBaseUrl();
  FeatureTour.register();
  await LocalNotificationService.init();
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => LocalNotificationService.mintaIzin(),
  );

  final appearance = await AppearancePreferences.load();

  return CapseeApp(
    initialThemeMode: appearance.themeMode,
    initialFontSize: appearance.fontSize,
  );
}

class CapseeApp extends StatefulWidget {
  final ThemeMode initialThemeMode;
  final AppFontSize initialFontSize;

  const CapseeApp({
    super.key,
    this.initialThemeMode = ThemeMode.light,
    this.initialFontSize = AppFontSize.normal,
  });

  @override
  State<CapseeApp> createState() => _CapseeAppState();
}

class _CapseeAppState extends State<CapseeApp> {
  late final ValueNotifier<ThemeMode> _themeMode;
  late final ValueNotifier<AppFontSize> _fontSize;

  @override
  void initState() {
    super.initState();
    _themeMode = ValueNotifier(widget.initialThemeMode);
    _fontSize = ValueNotifier(widget.initialFontSize);
  }

  @override
  void dispose() {
    _themeMode.dispose();
    _fontSize.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      notifier: _themeMode,
      child: FontScaleScope(
        notifier: _fontSize,
        child: ListenableBuilder(
          listenable: Listenable.merge([_themeMode, _fontSize]),
          builder: (context, _) {
            final scale = _fontSize.value.scale;
            return MaterialApp(
              title: 'Capsee',
              debugShowCheckedModeBanner: false,
              themeMode: _themeMode.value,
              theme: AppTheme.light(fontScale: scale),
              darkTheme: AppTheme.dark(fontScale: scale),
              home: const SplashScreen(),
            );
          },
        ),
      ),
    );
  }
}
