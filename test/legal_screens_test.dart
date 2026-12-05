import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:capsee/core/app_theme.dart';
import 'package:capsee/core/font_scale_scope.dart';
import 'package:capsee/screens/legal/privasi_screen.dart';
import 'package:capsee/screens/legal/syarat_screen.dart';

void main() {
  testWidgets('halaman legal tetap terbaca di semua skala font', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fontSize = ValueNotifier(AppFontSize.normal);
    addTearDown(fontSize.dispose);

    for (final screen in [const SyaratScreen(), const PrivasiScreen()]) {
      await tester.pumpWidget(
        FontScaleScope(
          notifier: fontSize,
          child: MaterialApp(theme: AppTheme.light(), home: screen),
        ),
      );

      for (final size in AppFontSize.values) {
        fontSize.value = size;
        await tester.pump();
        final exception = tester.takeException();
        expect(
          exception,
          isNull,
          reason: '${screen.runtimeType} ${size.label}',
        );
      }
    }
  });
}
