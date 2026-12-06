import 'package:flutter/material.dart';

import '../core/app_colors.dart';

/// Kategori aktivitas dalam kronologi, menentukan warna & ikon default.
enum ActivityCategory { scan, irrigation, alert, fertilizer, other }

extension ActivityCategoryStyle on ActivityCategory {
  Color get color {
    switch (this) {
      case ActivityCategory.scan:
        return AppColors.primary;
      case ActivityCategory.irrigation:
        return AppColors.info;
      case ActivityCategory.alert:
        return AppColors.error;
      case ActivityCategory.fertilizer:
        return AppColors.primary;
      case ActivityCategory.other:
        return AppColors.info;
    }
  }

  Color get softColor {
    switch (this) {
      case ActivityCategory.scan:
        return AppColors.primarySoft;
      case ActivityCategory.irrigation:
        return AppColors.infoSoft;
      case ActivityCategory.alert:
        return AppColors.errorContainer;
      case ActivityCategory.fertilizer:
        return AppColors.primarySoft;
      case ActivityCategory.other:
        return AppColors.infoSoft;
    }
  }
}

/// Satu chip kecil pada baris statistik footer (mis. "23Â°C", "Lengas 74%").
class StatItem {
  final IconData icon;
  final String label;
  const StatItem(this.icon, this.label);
}

/// Footer berupa foto sampel + keterangan + tautan (mis. "Lihat >").
class PhotoResult {
  final String caption;
  final String subtitle;
  final String linkLabel;
  const PhotoResult({
    required this.caption,
    required this.subtitle,
    required this.linkLabel,
  });
}

/// Footer berupa kartu hijau "tindakan selesai" + tautan (mis. "Detail >").
class ActionResult {
  final String title;
  final String subtitle;
  final String linkLabel;
  const ActionResult({
    required this.title,
    required this.subtitle,
    required this.linkLabel,
  });
}

/// Satu entri pada Kronologi Aktivitas.
class ActivityLog {
  final ActivityCategory category;
  final IconData icon;
  final String badge;
  final String time;
  final String title;
  final String description;

  /// Isi hanya SATU dari tiga footer berikut (boleh semua null).
  final List<StatItem>? stats;
  final PhotoResult? photo;
  final ActionResult? action;

  const ActivityLog({
    required this.category,
    required this.icon,
    required this.badge,
    required this.time,
    required this.title,
    required this.description,
    this.stats,
    this.photo,
    this.action,
  });

  factory ActivityLog.fromMap(Map<String, dynamic> data) {
    final type = (data['jenis_aktivitas'] ?? '').toString().toLowerCase();
    late final ActivityCategory category;
    late final IconData icon;
    late final String label;

    switch (type) {
      case 'scan':
        category = ActivityCategory.scan;
        icon = Icons.document_scanner_outlined;
        label = 'Hasil Scan';
        break;
      case 'siram':
        category = ActivityCategory.irrigation;
        icon = Icons.water_drop_outlined;
        label = 'Penyiraman';
        break;
      case 'pupuk':
        category = ActivityCategory.fertilizer;
        icon = Icons.eco_outlined;
        label = 'Pemupukan';
        break;
      case 'peringatan':
        category = ActivityCategory.alert;
        icon = Icons.warning_amber_rounded;
        label = 'Peringatan';
        break;
      default:
        category = ActivityCategory.other;
        icon = Icons.history_rounded;
        label = 'Kegiatan Lain';
    }

    final description = (data['deskripsi'] ?? '').toString().trim();
    return ActivityLog(
      category: category,
      icon: icon,
      badge: label,
      time: _formatActivityTime(data['terjadi_pada']),
      title: '',
      description: description.isEmpty
          ? 'Tidak ada keterangan aktivitas.'
          : description,
    );
  }
}

String _formatActivityTime(Object? value) {
  final raw = value?.toString();
  final date = DateTime.tryParse(raw ?? '');
  if (date == null) {
    return raw != null && raw.isNotEmpty ? raw : 'Waktu tidak tersedia';
  }

  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final local = date.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.day} ${months[local.month - 1]} ${local.year} • $hour:$minute';
}
