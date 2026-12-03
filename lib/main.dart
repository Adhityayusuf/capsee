import 'package:flutter/material.dart';

import 'core/app_theme.dart';
import 'core/appearance_preferences.dart';
import 'core/font_scale_scope.dart';
import 'core/theme_mode_scope.dart';
import 'screens/splash/splash_screen.dart';
import 'services/api_client.dart';
import 'widgets/feature_tour.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initBaseUrl();
  FeatureTour.register();

  final appearance = await AppearancePreferences.load();

  runApp(
    CapseeApp(
      initialThemeMode: appearance.themeMode,
      initialFontSize: appearance.fontSize,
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
        child: MaterialApp(
          title: 'Capsee',
          debugShowCheckedModeBanner: false,
          // MaterialApp stays mounted while appearance settings change. The
          // reactive Theme below updates only the app content subtree.
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.system,
          home: const SplashScreen(),
          builder: (context, child) {
            return ListenableBuilder(
              listenable: Listenable.merge([_themeMode, _fontSize]),
              builder: (context, _) {
                final brightness = switch (_themeMode.value) {
                  ThemeMode.light => Brightness.light,
                  ThemeMode.dark => Brightness.dark,
                  ThemeMode.system => MediaQuery.platformBrightnessOf(context),
                };
                final scale = _fontSize.value.scale;
                final theme = brightness == Brightness.dark
                    ? AppTheme.dark(fontScale: scale)
                    : AppTheme.light(fontScale: scale);

                return Theme(
                  data: theme,
                  child: child ?? const SizedBox.shrink(),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
