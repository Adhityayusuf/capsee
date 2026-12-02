import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_theme.dart';
import 'core/font_scale_scope.dart';
import 'core/theme_mode_scope.dart';
import 'screens/splash/splash_screen.dart';
import 'services/api_client.dart';
import 'widgets/feature_tour.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initBaseUrl();
  FeatureTour.register();

  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('app_theme_mode');
  final savedFont = prefs.getString('app_font_scale');

  final initialThemeMode = ThemeMode.values.firstWhere(
    (e) => e.name == savedTheme,
    orElse: () => ThemeMode.light,
  );

  final initialFontSize = AppFontSize.values.firstWhere(
    (e) => e.name == savedFont,
    orElse: () => AppFontSize.normal,
  );

  runApp(
    CapseeApp(
      initialThemeMode: initialThemeMode,
      initialFontSize: initialFontSize,
    ),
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
