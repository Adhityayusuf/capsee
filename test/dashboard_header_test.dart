import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:capsee/core/app_theme.dart';
import 'package:capsee/core/font_scale_scope.dart';
import 'package:capsee/widgets/dashboard_header.dart';

void main() {
  testWidgets('header tidak overflow pada semua ukuran font', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fontSize = ValueNotifier(AppFontSize.normal);
    addTearDown(fontSize.dispose);

    await tester.pumpWidget(
      FontScaleScope(
        notifier: fontSize,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              appBar: PreferredSize(
                preferredSize: Size.fromHeight(
                  DashboardHeader.preferredHeight(context),
                ),
                child: SafeArea(
                  bottom: false,
                  child: const DashboardHeader(title: 'Akun Saya'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    for (final size in AppFontSize.values) {
      fontSize.value = size;
      await tester.pump();
      expect(tester.takeException(), isNull, reason: size.label);
    }
  });
}
