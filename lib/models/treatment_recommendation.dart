import 'package:flutter/material.dart';

/// Ringkasan hasil diagnosis yang ditampilkan di bagian atas halaman.
class DiagnosisSummary {
  final String diagnosisId;
  final String plantName;
  final String statusLabel;
  final String diseaseName;
  final String latinName;
  final String dateTime;
  final String severityLabel;
  final double severityProgress; // 0.0 - 1.0, untuk bar visual
  final int aiAccuracyPercent;

  const DiagnosisSummary({
    required this.diagnosisId,
    required this.plantName,
    required this.statusLabel,
    required this.diseaseName,
    required this.latinName,
    required this.dateTime,
    required this.severityLabel,
    required this.severityProgress,
    required this.aiAccuracyPercent,
  });
}

/// Satu poin penanganan dari tabel `penanganan` (satu baris = satu langkah).
///
/// Kolom baru (`judul`, `isi`, `urutan`, `jenis`) dipakai untuk data 9 kelas
/// penyakit. Kolom lama (`nama_produk`, `dosis`, `cara_pakai`,
/// `waktu_aplikasi`, `frekuensi`) masih didukung sebagai fallback.
class TreatmentPoint {
  final int urutan;
  final String jenis; // budidaya | mekanis | hayati | organik | kimia
  final String judul;
  final String isi;
  final String namaProduk; // legacy
  final String dosis; // legacy
  final String waktuAplikasi; // legacy
  final String frekuensi; // legacy
  final bool direkomendasikan;

  const TreatmentPoint({
    this.urutan = 1,
    this.jenis = '',
    this.judul = '',
    this.isi = '',
    this.namaProduk = '',
    this.dosis = '',
    this.waktuAplikasi = '',
    this.frekuensi = '',
    this.direkomendasikan = false,
  });

  factory TreatmentPoint.fromJson(Map<String, dynamic> json) {
    String str(Object? v) => v?.toString().trim() ?? '';
    final urutan = int.tryParse(str(json['urutan'])) ?? 1;
    return TreatmentPoint(
      urutan: urutan,
      jenis: str(json['jenis']).toLowerCase(),
      judul: str(json['judul']).isNotEmpty
          ? str(json['judul'])
          : str(json['nama_produk']),
      isi: str(json['isi']).isNotEmpty ? str(json['isi']) : str(json['cara_pakai']),
      namaProduk: str(json['nama_produk']),
      dosis: str(json['dosis']),
      waktuAplikasi: str(json['waktu_aplikasi']),
      frekuensi: str(json['frekuensi']),
      direkomendasikan: json['direkomendasikan'] == true,
    );
  }

  /// Info tambahan (dosis / waktu / frekuensi) bila baris memakai kolom lama.
  bool get hasMeta =>
      dosis.isNotEmpty || waktuAplikasi.isNotEmpty || frekuensi.isNotEmpty;
}

/// Satu poin deskripsi/gejala dari tabel `deskripsi` (dulu `pencegahan`).
class DescriptionPoint {
  final int urutan;
  final String judul;
  final String isi;

  const DescriptionPoint({this.urutan = 1, this.judul = '', this.isi = ''});

  factory DescriptionPoint.fromJson(Map<String, dynamic> json) {
    String str(Object? v) => v?.toString().trim() ?? '';
    return DescriptionPoint(
      urutan: int.tryParse(str(json['urutan'])) ?? 1,
      judul: str(json['judul']),
      isi: str(json['isi']).isNotEmpty ? str(json['isi']) : str(json['deskripsi']),
    );
  }
}

/// Satu langkah dari tabel `langkah_tindakan`.
class ActionStep {
  final int urutan;
  final String judul;
  final String isi;

  const ActionStep({this.urutan = 1, this.judul = '', this.isi = ''});

  factory ActionStep.fromJson(Map<String, dynamic> json) {
    String str(Object? v) => v?.toString().trim() ?? '';
    return ActionStep(
      urutan: int.tryParse(str(json['urutan'])) ?? 1,
      judul: str(json['judul']),
      isi: str(json['isi']).isNotEmpty ? str(json['isi']) : str(json['deskripsi']),
    );
  }
}

/// Urutan tab penanganan sesuai urutan rekomendasi agronomi.
const List<String> treatmentJenisOrder = [
  'budidaya',
  'mekanis',
  'hayati',
  'organik',
  'kimia',
  'lainnya',
];

/// Label tampilan untuk kolom `jenis` penanganan.
String treatmentJenisLabel(String jenis) {
  switch (jenis) {
    case 'budidaya':
      return 'Budidaya';
    case 'mekanis':
      return 'Mekanis';
    case 'hayati':
      return 'Hayati';
    case 'organik':
      return 'Organik';
    case 'kimia':
      return 'Kimia';
    default:
      return 'Lainnya';
  }
}

/// Ikon tampilan untuk kolom `jenis` penanganan.
IconData treatmentJenisIcon(String jenis) {
  switch (jenis) {
    case 'budidaya':
      return Icons.agriculture_outlined;
    case 'mekanis':
      return Icons.content_cut_rounded;
    case 'hayati':
      return Icons.pest_control_outlined;
    case 'organik':
      return Icons.eco_outlined;
    case 'kimia':
      return Icons.science_outlined;
    default:
      return Icons.tips_and_updates_outlined;
  }
}
