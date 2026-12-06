import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_text.dart';
import '../core/app_theme.dart';
import 'brand_logo.dart';

/// Tinggi header yang ikut membesar ketika ukuran font global diperbesar.
///
/// Dipakai untuk `PreferredSize` app bar agar judul/logo tidak terpotong saat
/// pengguna memilih ukuran teks "Besar" atau "Ekstra Besar".
double capseeHeaderHeight(BuildContext context, {double base = 54}) {
  final scaled = AppText.scaledSize(context, 36) + 22;
  return scaled < base ? base : scaled;
}

class DashboardHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final VoidCallback? onBack;

  const DashboardHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.onBack,
  });

  static double preferredHeight(BuildContext context) =>
      math.max(54, AppText.scaledSize(context, 58));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          if (onBack != null) ...[
            DashboardHeaderAction(
              tooltip: 'Kembali',
              icon: Icons.arrow_back_rounded,
              onPressed: onBack!,
              backgroundColor: p.surfaceAlt,
              foregroundColor: p.accent,
            ),
            const SizedBox(width: 8),
          ],
          CapseeMark(
            size: AppText.scaledSize(context, 36)
                .clamp(30.0, 44.0)
                .toDouble(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Capsee',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.subtitle(
                    context,
                    color: p.title,
                  ).copyWith(
                    fontSize: AppText.scaledSize(context, 17),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.micro(context, color: p.subtitle),
                ),
              ],
            ),
          ),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            actions[i],
          ],
        ],
      ),
    );
  }
}

class DashboardHeaderAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color foregroundColor;

  const DashboardHeaderAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: backgroundColor,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: foregroundColor, size: 20),
        ),
      ),
    ),
  );
}
